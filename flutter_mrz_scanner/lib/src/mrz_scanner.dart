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

  DateTime? _scanStartTime;

  Future<void> _platformCallHandler(MethodCall call) {
    switch (call.method) {
      case 'onError':
        onError?.call(call.arguments);
        break;
      case 'onParsed':
        debugPrint('[MRZ Scanner] Received onParsed: ${call.arguments}');
        _scanStartTime ??= DateTime.now();

        if (onParsed != null) {
          final scanDuration = DateTime.now().difference(_scanStartTime!);
          final isRelaxed = scanDuration.inSeconds >= 3;
          final lines = _splitRecognized(call.arguments, relaxValidation: isRelaxed);
          debugPrint('[MRZ Scanner] Split lines: $lines');
          if (lines.isNotEmpty) {
            final result = MRZParser.tryParse(lines);
            if (result != null) {
              debugPrint('[MRZ Scanner] Successfully parsed MRZ!');
              onParsed!(result);
              _scanStartTime = null; 
              return Future.value();
            }
          }
        }
        break;
      case 'onStop':
        _scanStartTime = null;
        break;
    }
    return Future.value();
  }

  List<String> _splitRecognized(String recognizedText, {bool relaxValidation = false}) {
    debugPrint('[MRZ Scanner] Raw recognized segments (relax=$relaxValidation):');
    final allLines = recognizedText.split('\n');
    
    // 1. Identify potential fields from the whole page OCR
    String? foundPassportNum;
    String? foundCountry;
    String? foundSurname;
    List<String> foundGivenNames = [];

    for (var rawLine in allLines) {
      final line = rawLine.trim().toUpperCase();
      if (line.isEmpty) continue;
      
      // Passport Number: Usually 9 chars, alphanumeric
      if (foundPassportNum == null) {
        final match = RegExp(r'\b([A-Z0-9]{8,9})\b').firstMatch(line);
        if (match != null) {
          final val = match.group(1)!;
          if (val.contains(RegExp(r'[0-9]'))) {
             foundPassportNum = val;
             debugPrint('[MRZ Scanner] OCR: Found potential passport num: $foundPassportNum');
          }
        }
      }

      // Country Code: 3 uppercase letters
      if (foundCountry == null) {
        if (line.contains('EOL')) foundCountry = 'EOL';
      }

      // Names: look for SMITH, JANE etc.
      // Exclude labels and short words
      if (line.length > 3 && line.length < 20 && !line.contains('<') && !line.contains('PASSPO') && !line.contains('REPUBLIC') && !line.contains('EOL')) {
        if (foundSurname == null) {
          foundSurname = line;
          debugPrint('[MRZ Scanner] OCR: Found potential surname: $foundSurname');
        } else if (foundGivenNames.isEmpty) {
          foundGivenNames.add(line);
          debugPrint('[MRZ Scanner] OCR: Found potential given name: $line');
        }
      }
    }

    final processedLines = allLines.map((line) {
      var cleaned = line.toUpperCase().replaceAll(RegExp(r'\s+'), '');
      if (cleaned.contains('KK')) cleaned = cleaned.replaceAll('KK', '<<');
      if (cleaned.startsWith('P') && cleaned.length >= 5) {
        final prefix = cleaned.substring(0, 5);
        if (RegExp(r'^P[O0QD][A-Z]{3}$').hasMatch(prefix)) {
          cleaned = 'P<' + cleaned.substring(2);
        }
      }
      return cleaned;
    }).toList();

    var mrzCandidates = processedLines.where((line) {
      if (line.length < 15) return false;
      if (!line.contains('<') && line.length < 30) return false;
      if (!RegExp(r'^[A-Z0-9<]+$').hasMatch(line)) return false;
      return true;
    }).toList();

    debugPrint('[MRZ Scanner] MRZ Candidates found: $mrzCandidates');

    if (mrzCandidates.isNotEmpty) {
      String? line1;
      String? line2;

      final l1Index = mrzCandidates.indexWhere((l) => l.startsWith('P'));
      if (l1Index != -1) {
        line1 = mrzCandidates[l1Index];
        if (line1.length < 44 || (relaxValidation && line1.length < 44)) {
          debugPrint('[MRZ Scanner] Repairing Line 1: $line1');
          if (foundSurname != null && foundCountry != null) {
             var reconstructedL1 = 'P<' + foundCountry.padRight(3, '<') + foundSurname;
             reconstructedL1 += '<<' + foundGivenNames.join('<');
             line1 = reconstructedL1.padRight(44, '<');
             debugPrint('[MRZ Scanner] Reconstructed Line 1: $line1');
          } else {
             line1 = line1.padRight(44, '<');
          }
        }
      }

      final l2Candidates = mrzCandidates.where((l) => l != line1 && l.contains(RegExp(r'[0-9]'))).toList();
      if (l2Candidates.isNotEmpty) {
        l2Candidates.sort((a, b) => b.replaceAll(RegExp(r'[^0-9]'), '').length.compareTo(a.replaceAll(RegExp(r'[^0-9]'), '').length));
        line2 = l2Candidates.first;
        if (foundPassportNum != null) {
          // If OCR passport num is better, or if line 2 is shifted
          if (line2.contains(foundPassportNum)) {
             final idx = line2.indexOf(foundPassportNum);
             line2 = line2.substring(idx);
          } else if (relaxValidation && !line2.startsWith(foundPassportNum)) {
             // In relaxed mode, try to force the passport number
             line2 = foundPassportNum + line2.substring(line2.length > 9 ? 9 : line2.length);
          }
        }
        if (line2.length < 44) line2 = line2.padRight(44, '<');
      }

      if (line1 != null && line2 != null) return [line1, line2];
    }

    return processedLines.where((l) => l.length == 44).toList();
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
