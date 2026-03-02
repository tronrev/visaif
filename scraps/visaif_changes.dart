// Add to lib/main.dart

import 'package:shared_preferences/shared_preferences.dart';

void main async () {
  final prefs = await SharedPreferences.getInstance();
  final hasSeenGuide = prefs.getBool('has_seen_guide') ?? false;

  if (!hasSeenGuide) {
    runApp(const WelcomeScreen());
  } else {
    runApp(
      ProviderScope(
        child: MaterialApp(
          home: PassportPromptScreen(),
        ),
      ),
    );
  }
}

// Create new file: lib/screens/welcome_screen.dart

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  void _showGuide(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const PassportPromptScreen()),
    );
  }

  void _skipGuide(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const PassportApp()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Visa Application Guide')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Welcome to Visaif!',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text(
              'This app helps you apply for a visa by scanning your passport and filling out the application form.',
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _showGuide(context),
                    child: const Text('Import Passport Now'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _skipGuide(context),
                    child: const Text('Skip'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// Update lib/main.dart to remove hardcoded data and add guide logic

// Remove any hardcoded passport data from:
// - lib/main.dart
// - lib/models/passport_data.dart
// - Any data files in visaif/lib