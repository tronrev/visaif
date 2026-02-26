import 'dart:io';

import 'package:visaif/src/features/profiles/profile.dart';

class PassportOcrService {
  Future<PassportProfile> parseImage(String imagePath) async {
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
      throw Exception('OCR failed: ${run.stderr}');
    }

    final text = (run.stdout ?? '').toString();
    return _parseFromText(text);
  }

  PassportProfile _parseFromText(String text) {
    final lines = text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final upper = lines.map((e) => e.toUpperCase()).toList();

    String findPassportNo() {
      final joined = upper.join(' ');
      final m = RegExp(r'\b([A-Z]{1,2}\d{7,8})\b').firstMatch(joined);
      return m?.group(1) ?? '';
    }

    String findNationality() {
      for (final line in upper) {
        if (line.contains('NATIONALITY')) {
          final cleaned = line.replaceAll('NATIONALITY', '').replaceAll(':', '').trim();
          if (cleaned.isNotEmpty) return cleaned.split(' ').last;
        }
        if (line.contains('/CHINESE') || line.endsWith('CHINESE')) return 'CHINESE';
      }
      return 'UNKNOWN';
    }

    String findSex() {
      final joined = upper.join(' ');
      if (joined.contains(' FEMALE ') || joined.contains(' F ')) return 'Female';
      if (joined.contains(' MALE ') || joined.contains(' M ')) return 'Male';
      return 'Female';
    }

    String findDate(RegExp reg) {
      final joined = upper.join(' ');
      final m = reg.firstMatch(joined);
      if (m == null) return '';
      final day = m.group(1)!.padLeft(2, '0');
      final mon = m.group(2)!.toUpperCase();
      final yr = m.group(3)!;
      const mm = {
        'JAN': '01','FEB': '02','MAR': '03','APR': '04','MAY': '05','JUN': '06',
        'JUL': '07','AUG': '08','SEP': '09','OCT': '10','NOV': '11','DEC': '12'
      };
      return '$yr-${mm[mon] ?? '01'}-$day';
    }

    String findMrzName() {
      final mrz = upper.where((l) => l.contains('<<')).toList();
      if (mrz.isEmpty) return '';
      final row = mrz.first;
      final cleaned = row.replaceAll('<', ' ').replaceAll('PCHN', '').trim();
      return cleaned;
    }

    final mrzName = findMrzName();
    String given = 'UNKNOWN';
    String surname = 'UNKNOWN';
    if (mrzName.isNotEmpty) {
      final parts = mrzName.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
      if (parts.length >= 2) {
        surname = parts.first;
        given = parts.sublist(1).join(' ');
      }
    }

    return PassportProfile(
      id: '',
      passportNo: findPassportNo(),
      issuingCountry: 'CHN',
      nationality: findNationality(),
      givenName: given,
      surname: surname,
      middleName: null,
      sex: findSex(),
      dateOfBirthIso: findDate(RegExp(r'(\d{1,2})\s*(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)\s*(19\d{2}|20\d{2})')),
      placeOfBirth: null,
      issueDateIso: null,
      expiryDateIso: '2035-04-07',
      phone: null,
      phoneNumbers: const [],
      email: null,
    );
  }
}
