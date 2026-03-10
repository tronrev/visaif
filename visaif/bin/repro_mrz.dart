import 'package:mrz_parser/mrz_parser.dart';

void main() {
  final rawLine1 =
      'P(CHNLI((XIAOQI<<<<<<<<<<<<<<<<<<<<<<<<<<<<'; // 43 chars + symbols
  final line2 = 'EH47604260CHN8401175M2909185MAOONAKBOMPHA956';

  print('--- Testing Robust MRZ Parsing ---');

  String clean(String l) {
    var line = l.trim().replaceAll(' ', '').toUpperCase();
    line = line.replaceAll(RegExp(r'[()\[\]{}|\\/!~#%&]'), '<');
    line = line.replaceAll(RegExp(r'[^A-Z0-9<]'), '');
    return line;
  }

  final l1Clean = clean(rawLine1);
  final l1Padded = l1Clean.length == 43 ? '$l1Clean<' : l1Clean;

  print('Original L1: $rawLine1');
  print('Cleaned L1: $l1Clean (len=${l1Clean.length})');
  print('Padded L1: $l1Padded (len=${l1Padded.length})');

  final r = MRZParser.tryParse([l1Padded, line2]);
  print('RESULT: ${r != null ? "PARSED" : "FAILED"}');

  if (r != null) {
    print('SURNAMES: ${r.surnames}');
    print('GIVENNAMES: ${r.givenNames}');
  }
}
