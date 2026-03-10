import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_mrz_scanner/flutter_mrz_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mrz_parser/mrz_parser.dart';
import 'package:path_provider/path_provider.dart' as path_provider;
import 'package:Visaif/src/features/profiles/passport_crop_screen.dart';
import 'package:Visaif/src/features/profiles/profile.dart';

class MrzScanScreen extends StatefulWidget {
  final bool debug;
  const MrzScanScreen({super.key, this.debug = false});

  @override
  State<MrzScanScreen> createState() => _MrzScanScreenState();
}

class _MrzScanScreenState extends State<MrzScanScreen> {
  MRZController? _controller;
  bool _isParsed = false;
  bool _isProcessing = false;
  bool _isPicking = false; // guards against concurrent pickImage() calls

  static const _macosOcrChannel = MethodChannel('mrz_ocr');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Passport MRZ'),
        actions: [
          IconButton(
            icon: const Icon(Icons.photo_library),
            tooltip: 'Select from album',
            onPressed: (_isProcessing || _isPicking) ? null : _pickFromAlbum,
          ),
        ],
      ),
      body: Stack(
        children: [
          MRZScanner(
            withOverlay: true,
            onControllerCreated: (controller) {
              _controller = controller;
              _controller?.onParsed = (mrz) {
                if (_isParsed) return;
                _isParsed = true;
                _onParsed(mrz);
              };
              _controller?.startPreview();
            },
          ),
          if (_isProcessing)
            Container(
              color: Colors.black54,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 16),
                    Text(
                      'Analyzing passport image...',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickFromAlbum() async {
    if (_isPicking) return; // guard - iOS allows only one picker at a time
    setState(() => _isPicking = true);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;

      setState(() => _isProcessing = true);
      try {
        // On iOS, delegate to the native Vision + ML Kit pipeline – the same
        // recogniser used by the live camera scanner.
        // Show PassportCropScreen first so the user can rotate/zoom/align the
        // MRZ zone, matching what the camera overlay does automatically.
        // On iOS or macOS, delegate to native Vision pipeline.
        final isApple = Platform.isIOS || Platform.isMacOS;

        if (isApple) {
          if (!mounted) return;
          final croppedBytes = await Navigator.push<Uint8List>(
            context,
            MaterialPageRoute(
              builder: (_) => PassportCropScreen(imagePath: picked.path),
            ),
          );
          if (croppedBytes == null || !mounted) return;

          // Write cropped image to a temp file for the native pipeline.
          final tempDir = await path_provider.getTemporaryDirectory();
          if (!await tempDir.exists()) {
            await tempDir.create(recursive: true);
          }
          final tempFile = File(
            '${tempDir.path}/passport_crop_${DateTime.now().millisecondsSinceEpoch}.png',
          );
          await tempFile.writeAsBytes(croppedBytes);

          String? rawText;
          if (Platform.isIOS && _controller != null) {
            rawText = await _controller!.parseImagePath(tempFile.path);
          } else if (Platform.isMacOS) {
            try {
              rawText = await _macosOcrChannel.invokeMethod<String>(
                  'recognizeText', {'path': tempFile.path});
            } catch (e) {
              debugPrint('[MRZ-MACOS] OCR error: $e');
            }
          }

          // Clean up temp file.
          try {
            await tempFile.delete();
          } catch (_) {}
          debugPrint('[MRZ-NATIVE] rawText from native pipeline:\n$rawText');

          if (rawText == null || rawText.isEmpty) {
            debugPrint(
                '[MRZ-NATIVE] rawText is null or empty - no text detected');
            _showError('No MRZ detected. Try aligning the passport better.');
            return;
          }

          // 1. Split, clean noise chars, filter empty, track source indices
          final rawLines = rawText.split('\n');
          final log = StringBuffer();
          if (widget.debug) {
            log.writeln('=== MRZ Native Parsing Debug ===');
            log.writeln('Raw OCR lines:');
            for (var i = 0; i < rawLines.length; i++) {
              log.writeln('  [$i] "${rawLines[i]}"');
            }
          }

          // Helper to track where a candidate came from to avoid using the same
          // image line twice.
          final candidates = <_MRZCandidate>[];

          for (int i = 0; i < rawLines.length; i++) {
            var line = rawLines[i].trim().replaceAll(' ', '').toUpperCase();
            if (line.isEmpty) continue;

            // Pre-process symbols often confused with '<'
            line = line.replaceAll(RegExp(r'[()\[\]{}|\\/!~#%&]'), '<');

            // Clean noise characters
            final mrzNoiseRegex = RegExp(r'[^A-Z0-9<]');
            line = line.replaceAll(mrzNoiseRegex, '');

            if (line.length < 10) continue;

            // mrz_parser is strict about 44 chars. If we have trailing noise
            // (e.g. 46 chars because of edge-of-page symbols), truncate.
            if (line.length > 44) {
              final truncated = line.substring(0, 44);
              if (widget.debug) {
                log.writeln(
                    'Truncated candidate line from ${line.length} to 44: "$truncated"');
              }
              line = truncated;
            }

            candidates.add(_MRZCandidate(text: line, sourceIndices: {i}));

            // If line is 43 chars, try padding with < (common OCR miss at end)
            if (line.length == 43) {
              candidates.add(_MRZCandidate(text: '$line<', sourceIndices: {i}));
            }
          }

          // 2. Try merging adjacent short lines to reconstruct a full MRZ line
          // (Vision detection can split a single MRZ line into multiple observations)
          final initialCount = candidates.length;
          for (int i = 0; i < initialCount - 1; i++) {
            final c1 = candidates[i];
            final c2 = candidates[i + 1];
            final mergedStr = c1.text + c2.text;

            if (mergedStr.length >= 25 && mergedStr.length <= 44) {
              candidates.add(_MRZCandidate(
                text: mergedStr,
                sourceIndices: {...c1.sourceIndices, ...c2.sourceIndices},
              ));
              if (mergedStr.length == 43) {
                candidates.add(_MRZCandidate(
                  text: '$mergedStr<',
                  sourceIndices: {...c1.sourceIndices, ...c2.sourceIndices},
                ));
              }
            }

            if (i < initialCount - 2) {
              final c3 = candidates[i + 2];
              final mergedStr3 = c1.text + c2.text + c3.text;
              if (mergedStr3.length >= 25 && mergedStr3.length <= 44) {
                candidates.add(_MRZCandidate(
                  text: mergedStr3,
                  sourceIndices: {
                    ...c1.sourceIndices,
                    ...c2.sourceIndices,
                    ...c3.sourceIndices
                  },
                ));
                if (mergedStr3.length == 43) {
                  candidates.add(_MRZCandidate(
                    text: '$mergedStr3<',
                    sourceIndices: {
                      ...c1.sourceIndices,
                      ...c2.sourceIndices,
                      ...c3.sourceIndices
                    },
                  ));
                }
              }
            }
          }

          // 3. Apply OCR substitutions to generate corrected variants.
          final expandedCandidates = <_MRZCandidate>[...candidates];

          String fixNameLine(String line) {
            if (line.length < 5) return line;

            // Support identifying name lines even if separators were misread
            // (already handled above by symbol mapping, but let's be safe)
            bool isProbablyNameLine = line.contains('<<') ||
                line.startsWith('P') ||
                line.startsWith('V') ||
                line.startsWith('A');

            if (!isProbablyNameLine) return line;

            var prefix = line.substring(0, 5);
            // Fix doc type prefix common confusions
            if (prefix.startsWith('E')) {
              prefix = 'P' + prefix.substring(1);
            } else if (prefix.startsWith('8')) {
              prefix = 'B' + prefix.substring(1);
            } else if (prefix.startsWith('0')) {
              prefix = 'O' + prefix.substring(1);
            }

            // Positions 1-4: confused O/0 -> < (Doc type / filler)
            var pList = prefix.split('');
            for (int i = 1; i < 5; i++) {
              if (pList[i] == '0' || pList[i] == 'O') {
                pList[i] = '<';
              }
            }
            prefix = pList.join('');

            // Everything after position 4 is name: 0-9 → letters, but trailing digits → <
            final namePartChars = line.substring(5).split('');
            final lastNonBracket =
                namePartChars.lastIndexWhere((c) => c != '<');

            final fixedNamePart = namePartChars.asMap().entries.map((entry) {
              final idx = entry.key;
              final c = entry.value;

              // Trailing characters misread as numbers/letters
              if (idx > lastNonBracket && (c == '0' || c == 'O' || c == 'Q')) {
                return '<';
              }

              switch (c) {
                case '0':
                  return 'O';
                case '1':
                  return 'I';
                case '5':
                  return 'S';
                case '8':
                  return 'B';
                default:
                  return c;
              }
            }).join('');

            return prefix + fixedNamePart;
          }

          for (final cand in candidates) {
            final text = cand.text;
            if (text.length >= 30) {
              // Name line candidate corrections
              final fixed = fixNameLine(text);
              if (fixed != text) {
                debugPrint('[MRZ-NATIVE] 🔧 Name-line fix: "$text" → "$fixed"');
                expandedCandidates.add(cand.copyWith(text: fixed));
              }

              // Data line variants
              final variants = _dataLineVariants(text);
              for (final v in variants) {
                if (v != text) {
                  expandedCandidates.add(cand.copyWith(text: v));
                }
              }
            }
          }

          // Deduplicate
          final seen = <String>{};
          final finalCandidates = expandedCandidates.where((c) {
            final key = '${c.text}_${c.sourceIndices.join(",")}';
            return seen.add(key);
          }).toList();

          if (widget.debug) {
            log.writeln(
                'Total candidates incl. substitutions (${finalCandidates.length}):');
            for (int i = 0; i < finalCandidates.length; i++) {
              log.writeln(
                  '  [$i] "${finalCandidates[i].text}" (src=${finalCandidates[i].sourceIndices})');
            }
          }
          debugPrint(
              '[MRZ-NATIVE] total candidates incl. substitutions (${finalCandidates.length}):');
          for (int i = 0; i < finalCandidates.length; i++) {
            debugPrint(
                '[MRZ-NATIVE]   [$i] "${finalCandidates[i].text}" (src=${finalCandidates[i].sourceIndices})');
          }

          // 4. Exhaustive search across candidates with validation
          MRZResult? finalResult;

          bool isValid(MRZResult r) {
            // Validation: Country codes must NOT contain digits
            final alphaRegex = RegExp(r'^[A-Z<]+$');
            if (!alphaRegex.hasMatch(r.countryCode)) return false;
            if (!alphaRegex.hasMatch(r.nationalityCountryCode)) return false;

            // Prevent obvious data lines misidentified as names
            // (Real names are rarely all digits, but a data line is)
            if (RegExp(r'\d{5,}').hasMatch(r.surnames)) return false;

            return true;
          }

          bool overlap(Iterable<int> a, Iterable<int> b) =>
              a.any((e) => b.contains(e));

          outer:
          for (int a = 0; a < finalCandidates.length; a++) {
            for (int b = 0; b < finalCandidates.length; b++) {
              if (a == b) continue;
              final candA = finalCandidates[a];
              final candB = finalCandidates[b];

              if (overlap(candA.sourceIndices, candB.sourceIndices)) continue;

              final r = MRZParser.tryParse([candA.text, candB.text]);
              if (r != null && isValid(r)) {
                debugPrint('[MRZ-NATIVE] ✅ Parsed with candidates [$a, $b]');
                finalResult = r;
                break outer;
              }
            }
          }

          if (finalResult == null) {
            outer3:
            for (int a = 0; a < finalCandidates.length; a++) {
              for (int b = 0; b < finalCandidates.length; b++) {
                for (int c = 0; c < finalCandidates.length; c++) {
                  if (a == b || b == c || a == c) continue;
                  final candA = finalCandidates[a];
                  final candB = finalCandidates[b];
                  final candC = finalCandidates[c];

                  if (overlap(candA.sourceIndices, candB.sourceIndices) ||
                      overlap(candB.sourceIndices, candC.sourceIndices) ||
                      overlap(candA.sourceIndices, candC.sourceIndices))
                    continue;

                  final r =
                      MRZParser.tryParse([candA.text, candB.text, candC.text]);
                  if (r != null && isValid(r)) {
                    debugPrint(
                        '[MRZ-NATIVE] ✅ Parsed with candidates [$a, $b, $c]');
                    finalResult = r;
                    break outer3;
                  }
                }
              }
            }
          }

          if (finalResult == null) {
            if (widget.debug) {
              log.writeln('All parse attempts failed.');
              _showDebugLog(log.toString());
            }
            debugPrint('[MRZ-NATIVE] All parse attempts failed.');
            _showError(
                'Could not parse MRZ. Please ensure the MRZ is clear and not cropped.');
            return;
          }
          _onParsed(finalResult);
          return;
        }

        // --- Non-iOS fallback: crop screen + Flutter TextRecognizer ---
        if (!mounted) return;
        final croppedBytes = await Navigator.push<Uint8List>(
          context,
          MaterialPageRoute(
            builder: (_) => PassportCropScreen(imagePath: picked.path),
          ),
        );
        if (croppedBytes == null || !mounted) return;

        TextRecognizer? textRecognizer;
        try {
          final tempDir = await path_provider.getTemporaryDirectory();
          if (!await tempDir.exists()) {
            await tempDir.create(recursive: true);
          }
          final tempFile = File(
              '${tempDir.path}/passport_crop_${DateTime.now().millisecondsSinceEpoch}.png');
          await tempFile.writeAsBytes(croppedBytes);

          final inputImage = InputImage.fromFilePath(tempFile.path);
          textRecognizer = TextRecognizer();
          final recognised = await textRecognizer.processImage(inputImage);

          try {
            await tempFile.delete();
          } catch (_) {}

          final mrzNoiseRegex = RegExp(r'[^A-Z0-9<]');
          final mrzCandidates = <String>[];
          final blocks = recognised.blocks.toList()
            ..sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));

          for (var block in blocks) {
            for (var line in block.lines) {
              var text = line.text.trim().replaceAll(' ', '').toUpperCase();
              text = text.replaceAll(mrzNoiseRegex, '');
              if (text.length >= 25) mrzCandidates.add(text);
            }
          }

          if (mrzCandidates.isEmpty) {
            _showError(
                'No MRZ lines detected. Please ensure lines are inside the frame.');
            return;
          }

          var result = MRZParser.tryParse(mrzCandidates);
          if (result == null && mrzCandidates.length > 2) {
            result = MRZParser.tryParse(
                mrzCandidates.sublist(mrzCandidates.length - 2));
          }
          if (result == null && mrzCandidates.length > 3) {
            result = MRZParser.tryParse(
                mrzCandidates.sublist(mrzCandidates.length - 3));
          }

          if (result == null) {
            _showError(
                'Could not read MRZ. Please adjust alignment and rotation.');
            return;
          }
          _onParsed(result);
        } finally {
          await textRecognizer?.close();
        }
      } catch (e) {
        _showError('Processing failed: $e');
      } finally {
        if (mounted) setState(() => _isProcessing = false);
      }
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 4)),
    );
  }

  void _showDebugLog(String text) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            children: [
              const ListTile(title: Text('MRZ Parsing Debug Log')),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    text,
                    style: const TextStyle(fontFamily: 'Courier', fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onParsed(MRZResult mrz) {
    final profile = PassportProfile(
      id: '',
      passportNo: mrz.documentNumber,
      issuingCountry: mrz.countryCode,
      nationality: mrz.nationalityCountryCode,
      givenName: mrz.givenNames,
      surname: mrz.surnames,
      middleName: null,
      sex: mrz.sex.name[0].toUpperCase() +
          mrz.sex.name.substring(1).toLowerCase(),
      dateOfBirthIso: _formatDate(mrz.birthDate),
      placeOfBirth: null,
      issueDateIso: null,
      expiryDateIso: _formatDate(mrz.expiryDate),
      phone: null,
      phoneNumbers: const [],
      email: null,
    );

    if (!mounted) return;
    Navigator.pop(context, profile);
  }

  /// Generates variants of a TD3 data line by:
  /// 1. Fixing strictly-numeric positions (check digits, DOB, expiry) where
  ///    letters are definite OCR errors.
  /// 2. Trying every single O↔0 swap in the optional data zone (positions 28-41)
  ///    where OCR commonly confuses the two. mrz_parser's check-digit validation
  ///    will accept only the correct variant.
  List<String> _dataLineVariants(String line) {
    if (line.length < 44) return [line];

    // Step 1: fix strictly-numeric positions
    const numericPos = [
      9,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      21,
      22,
      23,
      24,
      25,
      26,
      27,
      42,
      43
    ];
    final chars = line.split('');
    for (final pos in numericPos) {
      if (pos < chars.length) {
        switch (chars[pos]) {
          case 'O':
            chars[pos] = '0';
            break;
          case 'I':
            chars[pos] = '1';
            break;
          case 'S':
            chars[pos] = '5';
            break;
          case 'B':
            chars[pos] = '8';
            break;
        }
      }
    }
    final base = chars.join('');

    // Step 2: generate variants by swapping each O↔0 in optional data (28-41)
    final variants = <String>{base};
    for (int i = 28; i <= 41 && i < base.length; i++) {
      if (base[i] == 'O' || base[i] == '0') {
        final v = base.split('');
        v[i] = base[i] == 'O' ? '0' : 'O';
        variants.add(v.join(''));
      }
    }

    // Also try all-O→0 swap in optional zone
    final allZero = base.split('');
    bool hasO = false;
    for (int i = 28; i <= 41 && i < allZero.length; i++) {
      if (allZero[i] == 'O') {
        allZero[i] = '0';
        hasO = true;
      }
    }
    if (hasO) variants.add(allZero.join(''));

    // Also try all-0→O swap in optional zone (often needed for Chinese passports)
    final allO = base.split('');
    bool hasZero = false;
    for (int i = 28; i <= 41 && i < allO.length; i++) {
      if (allO[i] == '0') {
        allO[i] = 'O';
        hasZero = true;
      }
    }
    if (hasZero) variants.add(allO.join(''));

    return variants.toList();
  }

  String _formatDate(DateTime date) {
    return "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }

  @override
  void dispose() {
    super.dispose();
  }
}

class _MRZCandidate {
  final String text;
  final Set<int> sourceIndices;

  const _MRZCandidate({
    required this.text,
    required this.sourceIndices,
  });

  _MRZCandidate copyWith({String? text, Set<int>? sourceIndices}) {
    return _MRZCandidate(
      text: text ?? this.text,
      sourceIndices: sourceIndices ?? this.sourceIndices,
    );
  }
}
