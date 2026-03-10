import 'package:mrz_parser/mrz_parser.dart';

void main() {
  final rawLine1 = 'POCHNLI<<XIAOQI<<<<<<<<<<<<<<<<<<<<<<<<<<<<<';
  final line2 = 'EH47604260CHN8401175M2909185MA00NAKB0MPHA956';

  print('--- Testing Robust MRZ Parsing ---');

  String cleanAndRepair(String l, bool isLine1) {
    int mrzWeight(int index) {
      const weights = [7, 3, 1];
      return weights[index % 3];
    }

    int charValue(String c) {
      if (RegExp(r'[0-9]').hasMatch(c)) return int.parse(c);
      if (RegExp(r'[A-Z]').hasMatch(c)) return c.codeUnitAt(0) - 'A'.codeUnitAt(0) + 10;
      return 0; // '<' is 0
    }

    int calculateChecksum(String s) {
      int sum = 0;
      for (int i = 0; i < s.length; i++) {
        sum += charValue(s[i]) * mrzWeight(i);
      }
      return sum % 10;
    }

    var cleaned = l.trim().toUpperCase().replaceAll(' ', '');

    // Prefix repair
    if (isLine1 && cleaned.startsWith('P') && cleaned.length >= 5) {
      final prefix = cleaned.substring(0, 5);
      if (RegExp(r'^P[O0QD]CHN$').hasMatch(prefix)) {
        print('    [REPAIR] Prefix $prefix -> P<CHN');
        cleaned = 'P<' + cleaned.substring(2);
      }
    }

    // Padding repair
    if (cleaned.length == 43) {
      final count = cleaned.split('<').length - 1;
      if (count > 15) {
        print('    [REPAIR] Padding 43->44');
        cleaned += '<';
      }
    }

    // Optional repair (Line 2)
    if (!isLine1 && cleaned.length == 44) {
      final totalCD = int.tryParse(cleaned.substring(43, 44));
      if (totalCD != null) {
        final composite = cleaned.substring(0, 10) +
            cleaned.substring(13, 20) +
            cleaned.substring(21, 28) +
            cleaned.substring(28, 43);
        if (calculateChecksum(composite) != totalCD) {
          final emptyOptionalComposite = cleaned.substring(0, 10) +
              cleaned.substring(13, 20) +
              cleaned.substring(21, 28) +
              '<<<<<<<<<<<<<<<';
          if (calculateChecksum(emptyOptionalComposite) == totalCD) {
            print('    [REPAIR] Cleaning noisy Optional field');
            cleaned = cleaned.substring(0, 28) + '<<<<<<<<<<<<<<<' + cleaned.substring(43, 44);
          }
        }
      }
    }
    return cleaned;
  }

  final l1 = cleanAndRepair(rawLine1, true);
  final l2 = cleanAndRepair(line2, false);

  print('Resulting L1: $l1');
  print('Resulting L2: $l2');

  final r = MRZParser.tryParse([l1, l2]);
  print('RESULT: ${r != null ? "PARSED" : "FAILED"}');

  if (r != null) {
    print('SURNAMES: ${r.surnames}');
    print('GIVENNAMES: ${r.givenNames}');
  }
}
