import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_mrz_scanner/flutter_mrz_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mrz_parser/mrz_parser.dart';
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
    if (picked == null) return;

    setState(() => _isProcessing = true);

    try {
      final inputImage = InputImage.fromFilePath(picked.path);
      final textRecognizer = TextRecognizer();
      final recognised = await textRecognizer.processImage(inputImage);
      await textRecognizer.close();

      final lines = recognised.text
          .split('\n')
          .map((e) => e.trim().replaceAll(' ', ''))
          .where((e) => e.length >= 30)
          .toList();

      if (lines.isEmpty) {
        _showError('No MRZ lines found in the image');
        return;
      }

      final result = MRZParser.tryParse(lines);
      if (result == null) {
        _showError('Could not parse MRZ from the image');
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
