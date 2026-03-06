import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_mrz_scanner/flutter_mrz_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mrz_parser/mrz_parser.dart';
import 'package:path_provider/path_provider.dart' as path_provider;
import 'package:Visaif/src/features/profiles/passport_crop_screen.dart';
import 'package:Visaif/src/features/profiles/profile.dart';

class MrzScanScreen extends StatefulWidget {
  const MrzScanScreen({super.key});

  @override
  State<MrzScanScreen> createState() => _MrzScanScreenState();
}

class _MrzScanScreenState extends State<MrzScanScreen> {
  MRZController? _controller;
  bool _isParsed = false;
  bool _isProcessing = false;
  bool _isPicking = false; // guards against concurrent pickImage() calls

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
        if (Platform.isIOS && _controller != null) {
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
          final tempFile = File(
            '${tempDir.path}/passport_crop_${DateTime.now().millisecondsSinceEpoch}.png',
          );
          await tempFile.writeAsBytes(croppedBytes);

          final rawText = await _controller!.parseImagePath(tempFile.path);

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

          // 1. Split, clean noise chars (same regex as Flutter path), filter empty
          final mrzNoiseRegex = RegExp(r'[^A-Z0-9<]');
          final rawLines = rawText
              .split('\n')
              .map((l) => l
                  .trim()
                  .replaceAll(' ', '')
                  .toUpperCase()
                  .replaceAll(mrzNoiseRegex, ''))
              .where((l) => l.isNotEmpty)
              .toList();

          debugPrint('[MRZ-NATIVE] cleaned lines (${rawLines.length}):');
          for (int i = 0; i < rawLines.length; i++) {
            debugPrint(
                '[MRZ-NATIVE]   [$i] "${rawLines[i]}" (len=${rawLines[i].length})');
          }

          // 2. Try merging adjacent short lines to reconstruct a full MRZ line
          // (Vision detection can split a single MRZ line into multiple observations)
          final mergedCandidates = <String>[];

          // Keep lines that already look like a valid MRZ length (30, 36, or 44 chars)
          for (final line in rawLines) {
            if (line.length >= 25) mergedCandidates.add(line);
          }

          // Try concatenating consecutive pairs/triples of short lines
          for (int i = 0; i < rawLines.length - 1; i++) {
            final twoMerge = rawLines[i] + rawLines[i + 1];
            if (twoMerge.length >= 25) mergedCandidates.add(twoMerge);
            if (i < rawLines.length - 2) {
              final threeMerge =
                  rawLines[i] + rawLines[i + 1] + rawLines[i + 2];
              if (threeMerge.length >= 25) mergedCandidates.add(threeMerge);
            }
          }

          // Deduplicate while preserving order
          final seen = <String>{};
          final rawCandidates = mergedCandidates.where(seen.add).toList();

          // 3. Apply OCR substitutions to generate corrected variants.
          //    Rules derived from MRZ field constraints:
          //    - Name-line (starts with doc-type letter, e.g. P): positions 5+
          //      are the name field → only A-Z and < are valid, so any digit
          //      is an OCR error for a letter.
          //    - Data-line numeric-only positions (DoB, expiry): letters there
          //      are OCR errors for digits.
          String fixNameLine(String line) {
            if (line.length < 5) return line;
            // First char is doc type (must be letter), handle pos 1 (<→O confusion)
            final fixedPos1 = line[1] == 'O' ? '<' : line[1];
            final prefix = line[0] + fixedPos1 + line.substring(2, 5);
            // Everything after position 4 is name: 0-9 → letters
            final name = line.substring(5).split('').map((c) {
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
            return prefix + name;
          }

          // Expand candidates with their corrected variants
          final allCandidates = <String>[...rawCandidates];
          for (final c in rawCandidates) {
            if (c.length >= 30) {
              // Name line: starts with doc type (P, V, A, C, I)
              final docType = c[0];
              if ('PVACI'.contains(docType)) {
                final fixed = fixNameLine(c);
                if (fixed != c) {
                  debugPrint('[MRZ-NATIVE] 🔧 Name-line fix: "$c" → "$fixed"');
                  allCandidates.add(fixed);
                }
              } else {
                // Data line: fix strictly-numeric positions, then try O↔0 swaps
                // in the optional data zone (TD3 positions 28-41).
                // mrz_parser's check digit validation picks the right combo.
                final variants = _dataLineVariants(c);
                for (final v in variants) {
                  if (v != c && !allCandidates.contains(v)) {
                    debugPrint('[MRZ-NATIVE] 🔧 Data-line variant: "$v"');
                    allCandidates.add(v);
                  }
                }
              }
            }
          }

          debugPrint(
              '[MRZ-NATIVE] total candidates incl. substituted (${allCandidates.length}):');
          for (int i = 0; i < allCandidates.length; i++) {
            debugPrint(
                '[MRZ-NATIVE]   [$i] "${allCandidates[i]}" (len=${allCandidates[i].length})');
          }

          // 4. Exhaustive 2-line parse across all candidates (incl. corrected)
          MRZResult? finalResult;
          outer:
          for (int a = 0; a < allCandidates.length; a++) {
            for (int b = 0; b < allCandidates.length; b++) {
              if (a == b) continue;
              final attempt = [allCandidates[a], allCandidates[b]];
              final r = MRZParser.tryParse(attempt);
              if (r != null) {
                debugPrint('[MRZ-NATIVE] ✅ Parsed with candidates [$a, $b]');
                finalResult = r;
                break outer;
              }
            }
          }

          if (finalResult == null) {
            for (int a = 0; a < allCandidates.length; a++) {
              for (int b = 0; b < allCandidates.length; b++) {
                for (int c = 0; c < allCandidates.length; c++) {
                  if (a == b || b == c || a == c) continue;
                  final attempt = [
                    allCandidates[a],
                    allCandidates[b],
                    allCandidates[c]
                  ];
                  final r = MRZParser.tryParse(attempt);
                  if (r != null) {
                    debugPrint(
                        '[MRZ-NATIVE] ✅ Parsed with candidates [$a, $b, $c]');
                    finalResult = r;
                    break;
                  }
                }
                if (finalResult != null) break;
              }
              if (finalResult != null) break;
            }
          }

          if (finalResult == null) {
            debugPrint('[MRZ-NATIVE] All parse attempts failed.');
            _showError(
                'Could not parse MRZ. Please try again with better lighting.');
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
    for (int i = 28; i <= 41 && i < allZero.length; i++) {
      if (allZero[i] == 'O') allZero[i] = '0';
    }
    variants.add(allZero.join(''));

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
