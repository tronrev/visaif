import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:Visaif/src/app.dart';
import 'package:Visaif/src/features/profiles/profile_providers.dart';

import 'test_helpers.dart';

/// Launches the app with [testProfile] pre-seeded in SharedPreferences.
///
/// Call this at the start of each integration test's `setUp` or first thing
/// inside a `testWidgets` body.
Future<void> launchApp() async {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Pre-populate SharedPreferences with the test profile so the app has
  // something to autofill with immediately on first launch.
  SharedPreferences.setMockInitialValues({
    // The key used by SharedPrefsProfileRepository._key
    'passport_profiles': [jsonEncode(testProfile.toJson())],
    // activeProfileIdProvider reads profileRepositoryProvider.list().first
    // so no extra key is needed; profiles.first.id will be used automatically.
  });

  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const VisaifApp(),
    ),
  );
}
