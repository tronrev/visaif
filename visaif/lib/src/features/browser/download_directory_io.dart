import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<String?> resolveDownloadDirectory(String? configuredPath) async {
  if (configuredPath != null) {
    final directory = Directory(configuredPath);
    return await directory.exists() ? directory.path : null;
  }

  if (Platform.isAndroid || Platform.isIOS) return null;

  if (Platform.isMacOS) {
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      final downloads = Directory('$home${Platform.pathSeparator}Downloads');
      if (await downloads.exists()) return downloads.path;
    }
  }

  try {
    final downloads = await getDownloadsDirectory();
    if (downloads != null && await downloads.exists()) return downloads.path;
  } on UnsupportedError {
    return null;
  }

  return null;
}

Future<String?> saveBytesToDownloadDirectory({
  required String directory,
  required String fileName,
  required Uint8List bytes,
}) async {
  final path = '$directory${Platform.pathSeparator}$fileName';
  var destination = File(path);
  if (await destination.exists()) {
    final extensionIndex = fileName.lastIndexOf('.');
    final baseName =
        extensionIndex > 0 ? fileName.substring(0, extensionIndex) : fileName;
    final extension =
        extensionIndex > 0 ? fileName.substring(extensionIndex) : '';
    var suffix = 1;
    do {
      destination = File(
        '$directory${Platform.pathSeparator}$baseName ($suffix)$extension',
      );
      suffix++;
    } while (await destination.exists());
  }

  try {
    await destination.writeAsBytes(bytes, flush: true);
    return destination.path;
  } on FileSystemException {
    return null;
  }
}
