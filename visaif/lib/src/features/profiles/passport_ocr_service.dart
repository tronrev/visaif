import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:mrz_parser/mrz_parser.dart';
import 'package:Visaif/src/features/profiles/profile.dart';
import 'package:windows_ocr/windows_ocr.dart' as win_ocr;

class PassportOcrService {
  Future<PassportProfile> parseImage(String imagePath) async {
    if (kIsWeb) {
      throw UnimplementedError('OCR not supported on Web yet');
    }

    if (Platform.isWindows) {
      return await _runWindowsOcr(imagePath);
    } else {
      throw UnsupportedError(
        'OCR from image is only supported on Windows. Use live scan for other platforms.',
      );
    }
  }

  Future<PassportProfile> _runWindowsOcr(String imagePath) async {
    final mrz = await win_ocr.WindowsOcr.getMrz(imagePath);
    if (mrz == null) {
      throw Exception('Could not extract MRZ from image on Windows');
    }

    // windows_ocr Mrz fields map almost directly.
    // Format dates from YYMMDD to YYYY-MM-DD
    String formatDate(String mrzDate) {
      if (mrzDate.length != 6) return mrzDate;
      try {
        final year = int.parse(mrzDate.substring(0, 2));
        final month = mrzDate.substring(2, 4);
        final day = mrzDate.substring(4, 6);

        // Heuristic for century
        final currentYear = DateTime.now().year % 100;
        final century = year <= currentYear + 10 ? '20' : '19';
        return '$century${year.toString().padLeft(2, '0')}-$month-$day';
      } catch (e) {
        return mrzDate;
      }
    }

    return PassportProfile(
      id: '',
      passportNo: mrz.docNumber,
      issuingCountry: mrz.country,
      nationality: mrz.nationality,
      givenName: mrz.name,
      surname: mrz.lastName,
      middleName: null,
      sex: mrz.sex.isEmpty
          ? 'Unknown'
          : (mrz.sex.toUpperCase().startsWith('M') ? 'Male' : 'Female'),
      dateOfBirthIso: formatDate(mrz.birthDate),
      placeOfBirth: null,
      issueDateIso: null,
      expiryDateIso: formatDate(mrz.expDate),
      phone: null,
      phoneNumbers: const [],
      email: null,
    );
  }

  PassportProfile parseFromText(String text) {
    final lines = text
        .split('\n')
        .map((e) => e.trim().replaceAll(' ', ''))
        .where(
          (e) => e.length >= 30,
        ) // MRZ lines are usually 30, 36, or 44 chars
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
        sex: mrzResult.sex.name[0].toUpperCase() +
            mrzResult.sex.name.substring(1).toLowerCase(),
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
    return "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }
}
