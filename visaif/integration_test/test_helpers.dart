import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:Visaif/src/features/profiles/profile.dart';
import 'package:Visaif/src/app.dart';

/// A fixed Chinese passport profile used across all integration tests.
final testProfile = PassportProfile(
  id: 'test-id-001',
  passportNo: 'E12345678',
  issuingCountry: 'CHN',
  nationality: 'CHN',
  givenName: 'SAN',
  surname: 'ZHANG',
  sex: 'M',
  dateOfBirthIso: '1990-01-15',
  expiryDateIso: '2030-12-31',
  phone: '+8613800000000',
  phoneNumbers: ['+8613800000000'],
  placeOfBirth: 'BEIJING',
);

/// Returns the output path for a named screenshot.
/// Files are written to build/integration_test_screenshots/.
String screenshotPath(String name) {
  final dir = Directory('build/integration_test_screenshots');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  return '${dir.path}/$name.png';
}

/// Returns the golden baseline path for a named screenshot.
String goldenPath(String name) {
  return 'integration_test/goldens/$name.png';
}

/// Captures a screenshot via the integration test binding and writes to disk.
///
/// Returns the raw PNG bytes.
Future<Uint8List> captureScreenshot(
  WidgetTester tester,
  String name,
) async {
  Uint8List bytes;
  try {
    // Attempt standard integration_test screenshot (works on mobile/web-driven).
    final binding = IntegrationTestWidgetsFlutterBinding.instance;
    bytes = Uint8List.fromList(await binding.takeScreenshot(name));
  } catch (e) {
    // Fallback for desktop (macOS/Windows/Linux) when method channel is missing.
    // We capture the FIRST repaint boundary we find in the tree (usually root).
    final boundary = tester.allRenderObjects.whereType<RenderRepaintBoundary>().first;
    final image = await boundary.toImage(pixelRatio: tester.view.devicePixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    bytes = byteData!.buffer.asUint8List();
  }

  final file = File(screenshotPath(name));
  await file.writeAsBytes(bytes);
  // ignore: avoid_print
  print('[screenshot] Saved ${file.path} (${bytes.length} bytes)');
  return Uint8List.fromList(bytes);
}

/// Compares a captured screenshot against the stored golden baseline.
///
/// If the environment variable UPDATE_GOLDENS=true is set, the golden is
/// updated instead of compared (first-run baseline capture mode).
///
/// [diffThreshold] is a value from 0–1 representing the maximum allowable
/// fraction of pixels that may differ before the test fails. Default = 0.05.
Future<void> compareWithGolden(
  String name, {
  double diffThreshold = 0.05,
}) async {
  final updateGoldens =
      Platform.environment['UPDATE_GOLDENS']?.toLowerCase() == 'true';

  final capturedFile = File(screenshotPath(name));
  if (!capturedFile.existsSync()) {
    fail('[golden] No captured screenshot found at ${capturedFile.path}. '
        'Call captureScreenshot() before compareWithGolden().');
  }

  final goldenFile = File(goldenPath(name));

  if (updateGoldens) {
    // Update mode: copy current screenshot to golden.
    final goldenDir = goldenFile.parent;
    if (!goldenDir.existsSync()) goldenDir.createSync(recursive: true);
    await capturedFile.copy(goldenFile.path);
    // ignore: avoid_print
    print('[golden] Updated baseline: ${goldenFile.path}');
    return;
  }

  if (!goldenFile.existsSync()) {
    fail('[golden] No baseline found at ${goldenFile.path}. '
        'Run with UPDATE_GOLDENS=true first to capture baselines.');
  }

  final capturedBytes = await capturedFile.readAsBytes();
  final goldenBytes = await goldenFile.readAsBytes();

  final captured = img.decodePng(capturedBytes);
  final golden = img.decodePng(goldenBytes);

  if (captured == null || golden == null) {
    fail('[golden] Could not decode PNG for $name.');
  }

  // Resize golden to match captured if dimensions differ (device scaling).
  final resizedGolden = (captured.width != golden.width ||
          captured.height != golden.height)
      ? img.copyResize(golden, width: captured.width, height: captured.height)
      : golden;

  int diffPixels = 0;
  final totalPixels = captured.width * captured.height;

  for (int y = 0; y < captured.height; y++) {
    for (int x = 0; x < captured.width; x++) {
      final c = captured.getPixel(x, y);
      final g = resizedGolden.getPixel(x, y);
      final dr = (c.r - g.r).abs();
      final dg = (c.g - g.g).abs();
      final db = (c.b - g.b).abs();
      // Consider a pixel "different" if any channel diverges by more than 10.
      if (dr > 10 || dg > 10 || db > 10) diffPixels++;
    }
  }

  final diffRatio = diffPixels / totalPixels;
  // ignore: avoid_print
  print('[golden] $name: diff=$diffPixels/$totalPixels (${(diffRatio * 100).toStringAsFixed(2)}%)');

  if (diffRatio > diffThreshold) {
    fail('[golden] "$name" differs by ${(diffRatio * 100).toStringAsFixed(2)}% '
        '(threshold: ${(diffThreshold * 100).toStringAsFixed(0)}%). '
        'Run with UPDATE_GOLDENS=true to accept new baselines.');
  }
}
