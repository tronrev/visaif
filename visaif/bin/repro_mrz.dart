import 'package:mrz_parser/mrz_parser.dart';

void main() {
  // Line 2 from the user's passport
  final line2 = 'EH47604260CHN8401175M2909185MAOONAKBOMPHA956';

  // Simulated candidate from the failed OCR (where E was read as P and fixed by fixNameLine)
  final line1Fixed = 'PH47604260CHN8401175M2909185MAOONAKBOMPHA9S6';

  final attempt = [line1Fixed, line2];
  final result = MRZParser.tryParse(attempt);

  if (result != null) {
    // Apply the new validation logic
    bool isValid(MRZResult r) {
      final alphaRegex = RegExp(r'^[A-Z<]+$');
      if (!alphaRegex.hasMatch(r.countryCode)) return false;
      if (!alphaRegex.hasMatch(r.nationalityCountryCode)) return false;
      if (RegExp(r'\d').hasMatch(r.surnames) && r.surnames.length < 5)
        return false;
      return true;
    }

    if (isValid(result)) {
      print('❌ FAIL: The garbage result was ACCEPTED by the new validation!');
      print('Country: ${result.countryCode}');
    } else {
      print(
          '✅ SUCCESS: The garbage result was REJECTED by the new validation logic!');
    }
  } else {
    print('✅ SUCCESS: Parser rejected the combo outright.');
  }
}
