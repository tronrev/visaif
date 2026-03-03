import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:visaif/src/features/profiles/mrz_scan_screen.dart';
import 'package:visaif/src/features/profiles/passport_ocr_service.dart';
import 'package:visaif/src/features/profiles/profile.dart';
import 'package:visaif/src/features/profiles/profile_providers.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _ocr = PassportOcrService();
  bool _isProcessing = false;

  Future<void> _completeOnboarding(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_completed', true);
    if (mounted) {
      context.go('/');
    }
  }

  Future<void> _importPassport() async {
    final platform = Theme.of(context).platform;
    final isMobileOrMac =
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.android;

    if (isMobileOrMac) {
      final result = await Navigator.push<PassportProfile>(
        context,
        MaterialPageRoute(builder: (c) => const MrzScanScreen()),
      );
      if (result != null) {
        _onProfileCreated(result);
        if (mounted) {
          await _completeOnboarding(context);
        }
      }
    } else {
      // Windows or other - use file picker + OCR
      const typeGroup = XTypeGroup(
        label: 'images',
        extensions: ['jpg', 'jpeg', 'png', 'heic'],
      );
      final file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (file == null) return;

      setState(() => _isProcessing = true);

      try {
        final parsed = await _ocr.parseImage(file.path);
        _onProfileCreated(parsed);

        if (mounted) {
          await _completeOnboarding(context);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not parse passport image: $e')),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isProcessing = false);
        }
      }
    }
  }

  void _onProfileCreated(PassportProfile profile) {
    ref.read(profilesProvider.notifier).add(profile);

    final updated = ref.read(profilesProvider);
    final match = updated.lastOrNull;
    if (match != null) {
      ref.read(activeProfileIdProvider.notifier).state = match.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.indigo.shade900,
              Colors.indigo.shade700,
              Colors.blue.shade900,
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(),
                const Icon(
                  Icons.airplane_ticket_outlined,
                  size: 100,
                  color: Colors.white,
                ),
                const SizedBox(height: 40),
                const Text(
                  'Welcome to Visaif',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                const Text(
                  'Your intelligent companion for visa applications. Autofill forms instantly using your passport data.',
                  style: TextStyle(color: Colors.white70, fontSize: 18),
                  textAlign: TextAlign.center,
                ),
                const Spacer(),
                if (_isProcessing)
                  const CircularProgressIndicator(color: Colors.white)
                else ...[
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.indigo.shade900,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: _importPassport,
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text(
                        'Import Passport Now',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => _completeOnboarding(context),
                    child: const Text(
                      'Skip for now',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ),
                ],
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

extension<T> on Iterable<T> {
  T? get lastOrNull => isEmpty ? null : last;
}
