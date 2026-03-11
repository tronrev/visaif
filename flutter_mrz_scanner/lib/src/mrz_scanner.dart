import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_mrz_scanner/src/camera_overlay.dart';
import 'package:mrz_parser/mrz_parser.dart';

/// MRZ scanner camera widget
class MRZScanner extends StatelessWidget {
  const MRZScanner({
    required this.onControllerCreated,
    this.withOverlay = false,
    Key? key,
  }) : super(key: key);

  /// Provides a controller for MRZ handling
  final void Function(MRZController controller) onControllerCreated;

  /// Displays MRZ scanner overlay
  final bool withOverlay;

  @override
  Widget build(BuildContext context) {
    final scanner = defaultTargetPlatform == TargetPlatform.iOS
        ? UiKitView(
            viewType: 'mrzscanner',
            onPlatformViewCreated: (int id) => onPlatformViewCreated(id),
            creationParamsCodec: const StandardMessageCodec(),
          )
        : defaultTargetPlatform == TargetPlatform.macOS
            ? AppKitView(
                viewType: 'mrzscanner',
                onPlatformViewCreated: (int id) => onPlatformViewCreated(id),
                creationParamsCodec: const StandardMessageCodec(),
              )
            : defaultTargetPlatform == TargetPlatform.android
                ? AndroidView(
                    viewType: 'mrzscanner',
                    onPlatformViewCreated: (int id) =>
                        onPlatformViewCreated(id),
                    creationParamsCodec: const StandardMessageCodec(),
                  )
                : Text(
                    '$defaultTargetPlatform is not supported by this plugin');
    return withOverlay ? CameraOverlay(child: scanner) : scanner;
  }

  void onPlatformViewCreated(int id) {
    final controller = MRZController._init(id);
    onControllerCreated(controller);
  }
}

class MRZController {
  MRZController._init(int id) {
    _channel = MethodChannel('mrzscanner_$id');
    _channel.setMethodCallHandler(_platformCallHandler);
  }

  late final MethodChannel _channel;

  void Function(MRZResult mrz)? onParsed;

  void Function(String text)? onError;

  void flashlightOn() {
    _channel.invokeMethod<void>('flashlightOn');
  }

  void flashlightOff() {
    _channel.invokeMethod<void>('flashlightOff');
  }

  Future<List<int>?> takePhoto({
    bool crop = true,
  }) async {
    final result = await _channel.invokeMethod<List<int>>('takePhoto', {
      'crop': crop,
    });
    return result;
  }

  Future<void> _platformCallHandler(MethodCall call) {
    switch (call.method) {
      case 'onError':
        onError?.call(call.arguments);
        break;
      case 'onParsed':
        debugPrint('[MRZ Scanner] Received onParsed: ${call.arguments}');
        if (onParsed != null) {
          final lines = _splitRecognized(call.arguments);
          debugPrint('[MRZ Scanner] Split lines: $lines');
          if (lines.isNotEmpty) {
            final result = MRZParser.tryParse(lines);
            if (result != null) {
              debugPrint('[MRZ Scanner] Successfully parsed MRZ!');
              onParsed!(result);
            } else {
              debugPrint(
                  '[MRZ Scanner] MRZParser.tryParse failed for these lines');
            }
          }
        }
        break;
    }
    return Future.value();
  }

  List<String> _splitRecognized(String recognizedText) {
    int mrzWeight(int index) {
      const weights = [7, 3, 1];
      return weights[index % 3];
    }

    int charValue(String c) {
      if (RegExp(r'[0-9]').hasMatch(c)) return int.parse(c);
      if (RegExp(r'[A-Z]').hasMatch(c)) {
        return c.codeUnitAt(0) - 'A'.codeUnitAt(0) + 10;
      }
      return 0; // '<' is 0
    }

    int calculateChecksum(String s) {
      int sum = 0;
      for (int i = 0; i < s.length; i++) {
        sum += charValue(s[i]) * mrzWeight(i);
      }
      return sum % 10;
    }

    debugPrint('[MRZ Scanner] Raw recognized segments:');
    final processedLines = recognizedText.split('\n').map((line) {
      debugPrint('  - "$line" (len: ${line.length})');
      
      // Clean up whitespace and ensure uppercase
      var cleaned = line.toUpperCase().replaceAll(RegExp(r'\s+'), '');

      // Repair: If line starts with P followed by O/0/Q and then CHN, replace with <
      // Note: O, 0, Q might be filtered differently now by native, but we keep this as secondary safety.
      if (cleaned.startsWith('P') && cleaned.length >= 5) {
        final prefix = cleaned.substring(0, 5);
        if (RegExp(r'^P[O0QD]CHN$').hasMatch(prefix)) {
          debugPrint('[MRZ Scanner] Repairing prefix "$prefix" -> "P<CHN"');
          cleaned = 'P<' + cleaned.substring(2);
        }
      }

      // Repair: Auto-padding logic (43 -> 44)
      if (cleaned.length == 43) {
        final count = cleaned.split('<').length - 1;
        if (count > 15) {
          debugPrint(
              '[MRZ Scanner] Auto-padding line "$cleaned" (len: 43, "<" count: $count) to 44');
          cleaned += '<';
        }
      }

      // Repair: Optional Field Noise logic (Line 2 only)
      if (cleaned.length == 44 && !cleaned.startsWith('P')) {
        final totalCD = int.tryParse(cleaned.substring(43, 44));
        if (totalCD != null) {
          final composite = cleaned.substring(0, 10) + // DocNum + CD
              cleaned.substring(13, 20) + // DOB + CD
              cleaned.substring(21, 28) + // Expiry + CD
              cleaned.substring(28, 43); // Optional
          
          if (calculateChecksum(composite) != totalCD) {
            // Check if replacing optional field with fillers identifies a match
            final emptyOptionalComposite = cleaned.substring(0, 10) +
                cleaned.substring(13, 20) +
                cleaned.substring(21, 28) +
                '<<<<<<<<<<<<<<<';
            
            if (calculateChecksum(emptyOptionalComposite) == totalCD) {
              debugPrint('[MRZ Scanner] Repairing noisy Optional field in Line 2');
              cleaned = cleaned.substring(0, 28) + '<<<<<<<<<<<<<<<' + cleaned.substring(43, 44);
            }
          }
        }
      }
      
      return cleaned;
    }).toList();

    debugPrint('[MRZ Scanner] Cleaned lines:');
    for (var line in processedLines) {
      debugPrint('  - "$line" (len: ${line.length})');
    }

    final mrzLines = processedLines.where((line) {
      if (line.length != 30 && line.length != 36 && line.length != 44) {
        debugPrint(
            '[MRZ Scanner] Rejecting line "$line": invalid length ${line.length}');
        return false;
      }
      // Check for valid MRZ characters (digits, uppercase letters, and filler '<')
      if (!RegExp(r'^[A-Z0-9<]+$').hasMatch(line)) {
        debugPrint(
            '[MRZ Scanner] Rejecting line "$line": contains invalid characters');
        return false;
      }
      return true;
    }).toList();

    debugPrint('[MRZ Scanner] Found ${mrzLines.length} candidate MRZ lines');
    return mrzLines;
  }

  void startPreview({bool isFrontCam = false}) => _channel.invokeMethod<void>(
        'start',
        {
          'isFrontCam': isFrontCam,
        },
      );

  void stopPreview() => _channel.invokeMethod<void>('stop');

  /// Runs the native iOS Vision+MLKit pipeline on a still image file.
  /// Returns the raw recognised MRZ text, or null on failure.
  /// Only available on iOS; returns null on other platforms.
  Future<String?> parseImagePath(String filePath) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    return _channel.invokeMethod<String>('parseImagePath', {'path': filePath});
  }
}
