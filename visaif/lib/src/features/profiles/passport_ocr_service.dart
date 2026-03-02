import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:mrz_parser/mrz_parser.dart';
import 'package:visaif/src/features/profiles/profile.dart';

class PassportOcrService {
  final _textRecognizer = TextRecognizer();

  Future<PassportProfile> parseImage(String imagePath) async {
    if (kIsWeb) {
      throw UnimplementedError('OCR not supported on Web yet');
    }

    String text = '';

    if (Platform.isMacOS) {
      text = await _runMacOSSwiftOcr(imagePath);
    } else if (Platform.isWindows) {
      text = await _runWindowsPowerShellOcr(imagePath);
    } else if (Platform.isIOS || Platform.isAndroid) {
      text = await _runMobileMlKitOcr(imagePath);
    } else {
      throw UnsupportedError('Platform not supported for OCR');
    }

    return parseFromText(text);
  }

  Future<String> _runMacOSSwiftOcr(String imagePath) async {
    const script = '''
import Foundation
import Vision
import AppKit

let path = CommandLine.arguments[1]
let url = URL(fileURLWithPath: path)
guard let image = NSImage(contentsOf: url) else {
  print("ERR:LOAD")
  exit(2)
}
guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let cg = rep.cgImage else {
  print("ERR:CG")
  exit(3)
}

let req = VNRecognizeTextRequest()
req.recognitionLevel = .accurate
req.usesLanguageCorrection = true
req.recognitionLanguages = ["en-US", "zh-Hans", "th-TH"]

let handler = VNImageRequestHandler(cgImage: cg, options: [:])
try handler.perform([req])
let lines = (req.results ?? []).compactMap { \$0.topCandidates(1).first?.string }
print(lines.joined(separator: "\\n"))
''';

    final run = await Process.run('swift', ['-e', script, imagePath]);
    if (run.exitCode != 0) {
      throw Exception('macOS OCR failed: ${run.stderr}');
    }
    return run.stdout.toString();
  }

  Future<String> _runWindowsPowerShellOcr(String imagePath) async {
    // Escape single quotes for PowerShell
    final escapedPath = imagePath.replaceAll("'", "''");
    final psCommand = '''
[void][Windows.Media.Ocr.OcrEngine, Windows.Media.Ocr, ContentType = WindowsRuntime]
[void][Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
[void][Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType = WindowsRuntime]

async function Run-Ocr {
  param(\$path)
  \$file = [Windows.Storage.StorageFile]::GetFileFromPathAsync(\$path).GetAwaiter().GetResult()
  \$stream = \$file.OpenAsync([Windows.Storage.FileAccessMode]::Read).GetAwaiter().GetResult()
  \$decoder = [Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync(\$stream).GetAwaiter().GetResult()
  \$bitmap = \$decoder.GetSoftwareBitmapAsync().GetAwaiter().GetResult()
  
  \$engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
  if (\$null -eq \$engine) {
    throw "OCR Engine could not be created."
  }
  
  \$result = \$engine.RecognizeAsync(\$bitmap).GetAwaiter().GetResult()
  return \$result.Text
}

try {
  Run-Ocr -path '$escapedPath'
} catch {
  Write-Error \$_
  exit 1
}
''';

    final run = await Process.run('powershell', ['-Command', psCommand]);
    if (run.exitCode != 0) {
      throw Exception('Windows OCR failed: ${run.stderr}');
    }
    return run.stdout.toString();
  }

  Future<String> _runMobileMlKitOcr(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final recognizedText = await _textRecognizer.processImage(inputImage);
    return recognizedText.text;
  }

  PassportProfile parseFromText(String text) {
    final lines = text
        .split('\n')
        .map((e) => e.trim().replaceAll(' ', ''))
        .where(
            (e) => e.length >= 30) // MRZ lines are usually 30, 36, or 44 chars
        .toList();

    if (lines.isEmpty) {
      throw Exception('No MRZ lines found in OCR text');
    }

    try {
      final mrzResult = MRZParser.parse(lines);
      return PassportProfile(
        id: '',
        passportNo: mrzResult.documentNumber,
        issuingCountry: mrzResult.countryCode,
        nationality: mrzResult.nationalityCountryCode,
        givenName: mrzResult.givenNames,
        surname: mrzResult.surnames,
        middleName: null,
        sex: mrzResult.sex.name.split('.').last,
        dateOfBirthIso: _formatDate(mrzResult.birthDate),
        placeOfBirth: null,
        issueDateIso: null,
        expiryDateIso: _formatDate(mrzResult.expiryDate),
        phone: null,
        phoneNumbers: const [],
        email: null,
      );
    } catch (e) {
      throw Exception('MRZ parsing failed: \$e');
    }
  }

  String _formatDate(DateTime date) {
    return "\${date.year}-\${date.month.toString().padLeft(2, '0')}-\${date.day.toString().padLeft(2, '0')}";
  }

  void dispose() {
    _textRecognizer.close();
  }
}
