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
                      'Reading passport...',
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

    try {
      // Save cropped image to temp file for ML Kit
      final tempDir = await path_provider.getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/passport_crop.png');
      await tempFile.writeAsBytes(croppedBytes);

      final inputImage = InputImage.fromFilePath(tempFile.path);
      final textRecognizer = TextRecognizer();
      final recognised = await textRecognizer.processImage(inputImage);
      await textRecognizer.close();

      // Clean up temp file
      try {
        await tempFile.delete();
      } catch (_) {}

      final rawLines = recognised.text.split('\n');
      final mrzLines = <String>[];

      for (var line in rawLines) {
        // MRZ lines are uppercase letters, numbers, and '<'
        // Cleanup: remove spaces and filter for MRZ candidate lines
        final clean = line.trim().replaceAll(' ', '').toUpperCase();
        if (clean.length >= 20 && clean.contains('<<')) {
          mrzLines.add(clean);
        }
      }

      if (mrzLines.isEmpty) {
        _showError(
            'No MRZ lines detected. Please ensure the lines are clear and aligned.');
        return;
      }

      // Try parsing the extracted lines
      final result = MRZParser.tryParse(mrzLines);
      if (result == null) {
        // One more try: maybe just raw filter of any line > 30 chars
        final fallbackLines = rawLines
            .map((e) => e.trim().replaceAll(' ', '').toUpperCase())
            .where((e) => e.length >= 30)
            .toList();

        final secondTry = MRZParser.tryParse(fallbackLines);
        if (secondTry == null) {
          _showError(
              'Could not parse MRZ. Please adjust alignment and try again.');
          return;
        }
        _onParsed(secondTry);
        return;
      }

      _onParsed(result);
    } catch (e) {
      _showError('Failed to process image: $e');
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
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
