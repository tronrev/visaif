import 'package:flutter/material.dart';
import 'package:flutter_mrz_scanner/flutter_mrz_scanner.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Passport MRZ'),
      ),
      body: MRZScanner(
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
