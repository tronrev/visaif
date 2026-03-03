import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_mrz_scanner/flutter_mrz_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mrz_parser/mrz_parser.dart';
import 'package:path_provider/path_provider.dart' as path_provider;
import 'package:visaif/src/features/profiles/passport_crop_screen.dart';
import 'package:visaif/src/features/profiles/profile.dart';

class MrzScanScreen extends StatefulWidget {
  const MrzScanScreen({super.key});

  @override
  State<MrzScanScreen> createState() => _MrzScanScreenState();
}

class _MrzScanScreenState extends State<MrzScanScreen> {
  MRZController? _controller;
  bool _isParsed = false;
  bool _isProcessing = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Passport MRZ'),
        actions: [
          IconButton(
            icon: const Icon(Icons.photo_library),
            tooltip: 'Select from album',
            onPressed: _isProcessing ? null : _pickFromAlbum,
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
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;

    // Navigate to crop screen
    final croppedBytes = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(
        builder: (_) => PassportCropScreen(imagePath: picked.path),
      ),
    );

    if (croppedBytes == null || !mounted) return;

    setState(() => _isProcessing = true);

    TextRecognizer? textRecognizer;
    try {
      // Save cropped image to temp file for ML Kit
      final tempDir = await path_provider.getTemporaryDirectory();
      final tempFile = File(
          '${tempDir.path}/passport_crop_${DateTime.now().millisecondsSinceEpoch}.png');
      await tempFile.writeAsBytes(croppedBytes);

      final inputImage = InputImage.fromFilePath(tempFile.path);
      textRecognizer = TextRecognizer();
      final recognised = await textRecognizer.processImage(inputImage);

      // Cleanup temp file
      try {
        await tempFile.delete();
      } catch (_) {}

      // Robust MRZ Line Extraction
      final blocks = recognised.blocks.toList();
      // Sort blocks by their Y position (top to bottom)
      blocks.sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));

      final mrzCandidates = <String>[];
      // MRZ lines can contain letters, numbers, and the '<' character.
      // We also include characters that might be misread as '<' or letters.
      final mrzNoiseRegex = RegExp(r'[^A-Z0-9<]');

      for (var block in blocks) {
        for (var line in block.lines) {
          // 1. Basic cleanup: trim, remove spaces, uppercase
          var text = line.text.trim().replaceAll(' ', '').toUpperCase();

          // 2. Remove common OCR artifacts like dots, commas, pipes, etc.
          // These often appear at the end of lines or between sections.
          text = text.replaceAll(mrzNoiseRegex, '');

          // MRZ lines are usually 44 (Passport, TD3), 36 (Visa, TD2), or 30 (ID card, TD1) characters.
          if (text.length >= 25) {
            mrzCandidates.add(text);
          }
        }
      }

      if (mrzCandidates.isEmpty) {
        _showError(
            'No MRZ lines detected. Please ensure the lines are inside the frame and clear.');
        return;
      }

      // Try parsing with all extracted candidate lines
      var result = MRZParser.tryParse(mrzCandidates);

      // Fallback: try taking just the last two lines if multiple lines were picked up
      if (result == null && mrzCandidates.length > 2) {
        result =
            MRZParser.tryParse(mrzCandidates.sublist(mrzCandidates.length - 2));
      }

      // Secondary Fallback: try taking the last three lines (some passports have 3-line MRZ)
      if (result == null && mrzCandidates.length > 3) {
        result =
            MRZParser.tryParse(mrzCandidates.sublist(mrzCandidates.length - 3));
      }

      if (result == null) {
        _showError('Could not read MRZ. Please adjust alignment and rotation.');
        return;
      }

      _onParsed(result);
    } catch (e) {
      _showError('Processing failed: $e');
    } finally {
      await textRecognizer?.close();
      if (mounted) {
        setState(() => _isProcessing = false);
      }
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

  String _formatDate(DateTime date) {
    return "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }

  @override
  void dispose() {
    super.dispose();
  }
}
