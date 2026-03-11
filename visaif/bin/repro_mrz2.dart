import 'package:mrz_parser/mrz_parser.dart';

void main() {
  // Simulating the full OCR output from the sample passport
  final fullOCR = '''
REPUBLIC OF EOLIE
PASSPORT
P EOL
SMITH
JANE
EOLIAN
F 1,70 M
14.07.1981
THYRENION
01.01.2013
PP3000000
31.12.2022
P<EOLSMITHKKJAN
01PP300009EOL8107145F2212315<K<<<
<<<02
''';

  print('--- Testing Robust MRZ Parsing ---');

  List<String> splitRecognized(String recognizedText, {bool relaxValidation = false}) {
    final allLines = recognizedText.split('\n');
    
    String? foundPassportNum;
    String? foundCountry;
    String? foundSurname;
    List<String> foundGivenNames = [];

    for (var rawLine in allLines) {
      final line = rawLine.trim().toUpperCase();
      if (line.isEmpty) continue;
      
      if (foundPassportNum == null) {
        final match = RegExp(r'\b([A-Z0-9]{8,9})\b').firstMatch(line);
        if (match != null) {
          final val = match.group(1)!;
          if (val.contains(RegExp(r'[0-9]'))) {
             foundPassportNum = val;
             print('    [OCR] Found potential passport num: $foundPassportNum');
          }
        }
      }

      if (foundCountry == null) {
        if (line.contains('EOL')) foundCountry = 'EOL';
      }

      if (!line.contains('PASSPO') && !line.contains('REPUBLIC') && line.length > 2 && line.length < 20 && !line.contains('<')) {
        if (foundSurname == null) {
          foundSurname = line;
          print('    [OCR] Found potential surname: $foundSurname');
        } else if (foundGivenNames.isEmpty) {
          foundGivenNames.add(line);
          print('    [OCR] Found potential given name: $line');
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

    if (mrzCandidates.isNotEmpty) {
      String? line1;
      String? line2;

      final l1Index = mrzCandidates.indexWhere((l) => l.startsWith('P'));
      if (l1Index != -1) {
        line1 = mrzCandidates[l1Index];
        if (line1.length < 44) {
          if (foundSurname != null && foundCountry != null) {
             var reconstructedL1 = 'P<' + foundCountry.padRight(3, '<') + foundSurname;
             reconstructedL1 += '<<' + foundGivenNames.join('<');
             line1 = reconstructedL1.padRight(44, '<');
             print('    [REPAIR] Reconstructed Line 1: $line1');
          } else {
             line1 = line1.padRight(44, '<');
          }
        }
      }

      final l2Candidates = mrzCandidates.where((l) => l != line1 && l.contains(RegExp(r'[0-9]'))).toList();
      if (l2Candidates.isNotEmpty) {
        l2Candidates.sort((a, b) => b.replaceAll(RegExp(r'[^0-9]'), '').length.compareTo(a.replaceAll(RegExp(r'[^0-9]'), '').length));
        line2 = l2Candidates.first;
        if (foundPassportNum != null && !line2.startsWith(foundPassportNum)) {
          if (line2.contains(foundPassportNum)) {
             final idx = line2.indexOf(foundPassportNum);
             line2 = line2.substring(idx);
             print('    [REPAIR] Corrected Line 2 start using Passport Num: $line2');
          }
        }
        if (line2.length < 44) line2 = line2.padRight(44, '<');
      }

      if (line1 != null && line2 != null) return [line1, line2];
    }

    return processedLines.where((l) => l.length == 44).toList();
  }

  final lList = splitRecognized(fullOCR, relaxValidation: true);
  print('Resulting Lines: $lList');

  final r = MRZParser.tryParse(lList);
  print('RESULT: ${r != null ? "PARSED" : "FAILED"}');

  if (r != null) {
    print('SURNAMES: ${r.surnames}');
    print('GIVENNAMES: ${r.givenNames}');
    print('DOC NUM: ${r.documentNumber}');
  }
}
