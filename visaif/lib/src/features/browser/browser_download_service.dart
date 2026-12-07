import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:Visaif/src/features/browser/download_directory.dart'
    as download_directory;

class BrowserDownloadService {
  static const downloadDirectoryPreferenceKey = 'browser.downloadDirectory';
  static const blobChunkHandlerName = 'visaifBlobDownloadChunk';
  static const blobFailureHandlerName = 'visaifBlobDownloadFailed';
  static const blobCompleteHandlerName = 'visaifBlobDownloadComplete';
  static const _blobChunkSize = 24 * 1024;
  static const _maxBlobChunks = 4096;

  final Map<String, _BlobTransfer> _blobTransfers = {};
  final Set<String> _blobPreviewNavigations = {};
  final Set<String> _completedBlobDownloads = {};

  Future<String?> configuredDownloadDirectory() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(downloadDirectoryPreferenceKey);
  }

  Future<String?> defaultDownloadDirectory() async =>
      download_directory.resolveDownloadDirectory(null);

  String get blobDownloadHooksScript => '''
      (() => {
        if (window.__visaifBlobDownloadHooksInstalled) return;
        window.__visaifBlobDownloadHooksInstalled = true;

        const blobsByUrl = new Map();
        const revokedUrls = new Set();
        const activeDownloads = new Map();
        const completedDownloads = new Set();
        const originalCreateObjectURL = URL.createObjectURL.bind(URL);
        const originalRevokeObjectURL = URL.revokeObjectURL.bind(URL);

        URL.createObjectURL = function(blob) {
          const url = originalCreateObjectURL(blob);
          if (blob instanceof Blob) blobsByUrl.set(url, blob);
          return url;
        };
        URL.revokeObjectURL = function(url) {
          if (blobsByUrl.has(url)) revokedUrls.add(url);
          blobsByUrl.delete(url);
          completedDownloads.delete(url);
          return originalRevokeObjectURL(url);
        };

        const downloadBlob = (url, fileName) => {
          if (completedDownloads.has(url)) return Promise.resolve(true);
          if (activeDownloads.has(url)) return activeDownloads.get(url);

          const blob = blobsByUrl.get(url);
          if (!blob) {
            window.flutter_inappwebview.callHandler(
              '$blobFailureHandlerName',
              { message: 'The page no longer has access to this downloaded file.' }
            );
            return Promise.resolve(false);
          }

          const task = (async () => {
            const bytes = new Uint8Array(await blob.arrayBuffer());
            const chunkSize = $_blobChunkSize;
            const total = Math.max(1, Math.ceil(bytes.length / chunkSize));
            const id = Date.now().toString(36) + '-' +
              Math.random().toString(36).slice(2);

            for (let index = 0; index < total; index++) {
              const part = bytes.subarray(index * chunkSize,
                Math.min((index + 1) * chunkSize, bytes.length));
              const accepted = await window.flutter_inappwebview.callHandler(
                '$blobChunkHandlerName',
                {
                  id,
                  index,
                  total,
                  fileName,
                  mimeType: blob.type,
                  data: Array.from(part)
                }
              );
              if (accepted !== true) throw new Error('Unable to save downloaded file');
            }
            const previewUrl = revokedUrls.has(url)
              ? URL.createObjectURL(blob)
              : url;
            const completed = await window.flutter_inappwebview.callHandler(
              '$blobCompleteHandlerName',
              { url: previewUrl, sourceUrl: url, fileName, mimeType: blob.type }
            );
            if (completed === true) {
              completedDownloads.add(url);
              completedDownloads.add(previewUrl);
              window.location.href = previewUrl;
            } else if (previewUrl !== url) {
              URL.revokeObjectURL(previewUrl);
            }
            return true;
          })().catch(error => {
            window.flutter_inappwebview.callHandler(
              '$blobFailureHandlerName',
              { message: String(error) }
            );
            return false;
          }).finally(() => activeDownloads.delete(url));

          activeDownloads.set(url, task);
          return task;
        };

        window.__visaifDownloadBlob = downloadBlob;
        document.addEventListener('click', event => {
          const anchor = event.target instanceof Element
            ? event.target.closest('a[href^="blob:"]')
            : null;
          if (!anchor) return;
          event.preventDefault();
          downloadBlob(anchor.href, anchor.download || '');
        }, true);

        const originalOpen = window.open;
        window.open = function(url, ...args) {
          if (typeof url === 'string' && url.startsWith('blob:')) {
            downloadBlob(url, '');
            return null;
          }
          return originalOpen.apply(this, [url, ...args]);
        };
      })();
    ''';

  Future<void> installBlobDownloadHooks(
    InAppWebViewController controller,
  ) async {
    await controller.evaluateJavascript(source: blobDownloadHooksScript);
  }

  Future<void> downloadBlobFromPage(
    InAppWebViewController controller, {
    required String url,
    required String fileName,
  }) async {
    final encodedUrl = jsonEncode(url);
    final encodedName = jsonEncode(fileName);
    await controller.evaluateJavascript(
      source: '''
        if (typeof window.__visaifDownloadBlob === 'function') {
          window.__visaifDownloadBlob($encodedUrl, $encodedName);
        } else {
          window.flutter_inappwebview.callHandler(
            '$blobFailureHandlerName',
            { message: 'The download handler is unavailable.' }
          );
        }
      ''',
    );
  }

  bool allowBlobPreviewNavigation(String url) =>
      _blobPreviewNavigations.remove(url);

  bool prepareBlobPreviewNavigation({
    required String url,
    required String sourceUrl,
    required String fileName,
    required String mimeType,
  }) {
    final uri = Uri.tryParse(url);
    if (uri?.scheme != 'blob') return false;
    _completedBlobDownloads.add(url);
    _completedBlobDownloads.add(sourceUrl);
    if (!isPreviewableBlob(mimeType: mimeType, fileName: fileName)) {
      return false;
    }

    _blobPreviewNavigations.add(url);
    return true;
  }

  bool isBlobDownloadComplete(String url) =>
      _completedBlobDownloads.contains(url);

  @visibleForTesting
  static Uint8List decodeBlobChunkBytes(Object? rawData) {
    if (rawData is! List || rawData.length > _blobChunkSize) {
      throw const FormatException('Invalid download data');
    }

    final bytes = Uint8List(rawData.length);
    for (var offset = 0; offset < rawData.length; offset++) {
      final value = rawData[offset];
      if (value is! int || value < 0 || value > 255) {
        throw const FormatException('Invalid byte in download data');
      }
      bytes[offset] = value;
    }
    return bytes;
  }

  static bool isPreviewableBlob({
    required String mimeType,
    required String fileName,
  }) {
    final extension = fileName.toLowerCase().split('.').lastOrNull;
    const archives = {'zip', 'rar', '7z', 'tar', 'gz', 'bz2', 'xz', 'tgz'};
    if (archives.contains(extension)) return false;

    final type = mimeType.split(';').first.trim().toLowerCase();
    return type == 'application/pdf' ||
        extension == 'pdf' ||
        type.startsWith('image/') ||
        type.startsWith('text/') ||
        type.startsWith('audio/') ||
        type.startsWith('video/');
  }

  Future<bool> acceptBlobChunk({
    required BuildContext context,
    required Map<dynamic, dynamic> chunk,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final id = chunk['id']?.toString() ?? '';
    final index = chunk['index'];
    final total = chunk['total'];
    if (id.isEmpty ||
        index is! int ||
        total is! int ||
        total < 1 ||
        total > _maxBlobChunks ||
        index < 0 ||
        index >= total) {
      throw const FormatException('Invalid download data');
    }
    final bytes = decodeBlobChunkBytes(chunk['data']);

    final transfer = _blobTransfers.putIfAbsent(
      id,
      () => _BlobTransfer(
        fileName: chunk['fileName']?.toString() ?? '',
        mimeType: chunk['mimeType']?.toString() ?? '',
        totalChunks: total,
      ),
    );
    if (transfer.totalChunks != total || transfer.nextIndex != index) {
      _blobTransfers.remove(id);
      throw const FormatException('Download data arrived out of order');
    }

    transfer.bytes.add(bytes);
    transfer.nextIndex++;
    if (transfer.nextIndex < transfer.totalChunks) return true;

    _blobTransfers.remove(id);
    await _saveBytes(
      messenger,
      transfer.bytes.takeBytes(),
      suggestedName: transfer.fileName,
      mimeType: transfer.mimeType,
    );
    return true;
  }

  void discardBlobTransfer(Map<dynamic, dynamic> chunk) {
    final id = chunk['id']?.toString();
    if (id != null) _blobTransfers.remove(id);
  }

  Future<void> downloadRequest({
    required BuildContext context,
    required InAppWebViewController controller,
    required DownloadStartRequest request,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final uri = Uri.tryParse(request.url.toString());
    if (uri == null) throw const FormatException('Invalid download URL');

    if (uri.scheme == 'blob') {
      if (isBlobDownloadComplete(uri.toString())) return;
      await downloadBlobFromPage(
        controller,
        url: uri.toString(),
        fileName: request.suggestedFilename ?? '',
      );
      return;
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw const FormatException('Unsupported download URL');
    }

    final cookies = await CookieManager.instance().getCookies(
      url: WebUri(uri.toString()),
      webViewController: controller,
    );
    final headers = <String, String>{};
    if (request.userAgent?.isNotEmpty == true) {
      headers['User-Agent'] = request.userAgent!;
    }
    if (cookies.isNotEmpty) {
      headers['Cookie'] = cookies.map((cookie) {
        return '${cookie.name}=${cookie.value ?? ''}';
      }).join('; ');
    }
    final referer = await controller.getUrl();
    if (referer != null) headers['Referer'] = referer.toString();

    final response = await http.get(uri, headers: headers);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Download failed with HTTP ${response.statusCode}');
    }
    await _saveBytes(
      messenger,
      response.bodyBytes,
      suggestedName: request.suggestedFilename ??
          _filenameFromContentDisposition(
            response.headers['content-disposition'],
          ) ??
          uri.pathSegments.lastOrNull,
      mimeType: request.mimeType ?? response.headers['content-type'],
    );
  }

  Future<bool> _saveBytes(
    ScaffoldMessengerState? messenger,
    Uint8List bytes, {
    required String? suggestedName,
    required String? mimeType,
  }) async {
    final fileName = sanitizeFileName(
      suggestedName?.isNotEmpty == true
          ? suggestedName!
          : _defaultFileName(mimeType),
    );

    if (kIsWeb) {
      await XFile.fromData(bytes, name: fileName, mimeType: mimeType)
          .saveTo(fileName);
      _showMessage(messenger, 'Downloaded $fileName');
      return true;
    }

    final preferences = await SharedPreferences.getInstance();
    final configuredPath =
        preferences.getString(downloadDirectoryPreferenceKey);
    final directory =
        await download_directory.resolveDownloadDirectory(configuredPath);
    if (directory != null) {
      final savedPath = await download_directory.saveBytesToDownloadDirectory(
        directory: directory,
        fileName: fileName,
        bytes: bytes,
      );
      if (savedPath != null) {
        _showMessage(messenger, 'Downloaded ${_fileNameFromPath(savedPath)}');
        return true;
      }
    }

    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      final location = await FilePicker.platform.saveFile(
        fileName: fileName,
        bytes: bytes,
      );
      if (location == null) return false;
      _showMessage(messenger, 'Downloaded $fileName');
      return true;
    }
    final location = await getSaveLocation(
      initialDirectory: directory,
      suggestedName: fileName,
      confirmButtonText: 'Save',
    );
    if (location == null) return false;
    await XFile.fromData(bytes, name: fileName, mimeType: mimeType)
        .saveTo(location.path);
    _showMessage(messenger, 'Downloaded $fileName');
    return true;
  }

  static String sanitizeFileName(String fileName) {
    final leaf = fileName.split(RegExp(r'[/\\]')).last;
    final sanitized = leaf
        .replaceAll(RegExp(r'[\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'[<>:"|?*]'), '_')
        .trim();
    if (sanitized.isEmpty || sanitized == '.' || sanitized == '..') {
      return 'download';
    }
    return sanitized;
  }

  String? _filenameFromContentDisposition(String? header) {
    if (header == null) return null;
    final encoded = RegExp(
      r"filename\*\s*=\s*UTF-8''([^;]+)",
      caseSensitive: false,
    ).firstMatch(header)?.group(1);
    if (encoded != null) return Uri.decodeComponent(encoded.trim());
    return RegExp(
      r'''filename\s*=\s*"?([^";]+)"?''',
      caseSensitive: false,
    ).firstMatch(header)?.group(1)?.trim();
  }

  String _defaultFileName(String? mimeType) {
    final extension = switch (mimeType?.split(';').first.trim().toLowerCase()) {
      'application/pdf' => '.pdf',
      'image/jpeg' => '.jpg',
      'image/png' => '.png',
      'text/csv' => '.csv',
      _ => '',
    };
    return 'download$extension';
  }

  String _fileNameFromPath(String path) {
    return path.split(RegExp(r'[/\\]')).last;
  }

  void showFailure(BuildContext context) {
    _showMessage(
      ScaffoldMessenger.maybeOf(context),
      'Download failed. Please try again.',
    );
  }

  void _showMessage(ScaffoldMessengerState? messenger, String message) {
    if (messenger == null || !messenger.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

class _BlobTransfer {
  _BlobTransfer({
    required this.fileName,
    required this.mimeType,
    required this.totalChunks,
  });

  final String fileName;
  final String mimeType;
  final int totalChunks;
  final BytesBuilder bytes = BytesBuilder(copy: false);
  int nextIndex = 0;
}
