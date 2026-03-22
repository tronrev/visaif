import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'app_test_main.dart';
import 'test_helpers.dart';

/// Integration test: TDAC (Thailand Digital Arrival Card) autofill screenshot flow.
///
/// Workflow:
///   1. Launch the app (BrowserScreen defaults to tdac.immigration.go.th).
///   2. Wait for the page to load.
///   3. Capture screenshot BEFORE autofill.
///   4. Tap the "Autofill" button.
///   5. Wait for JS async fill to complete.
///   6. Capture screenshot AFTER autofill.
///   7. Compare both screenshots against golden baselines.
///
/// First run: set env UPDATE_GOLDENS=true to capture baselines.
/// Subsequent runs: baselines are compared automatically.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TDAC autofill — screenshot comparison', (tester) async {
    await launchApp();
    await tester.pumpAndSettle(const Duration(seconds: 3));

    // Navigate to TDAC arrival card page — it should be the default.
    // Give the webview extra time to load the page over real network.
    await tester.pump(const Duration(seconds: 8));

    // ── Before autofill ──────────────────────────────────────────
    await captureScreenshot(binding, 'tdac_before_autofill');

    // Tap the Autofill button (ElevatedButton labelled 'Autofill').
    final autofillBtn = find.text('Autofill');
    if (autofillBtn.evaluate().isNotEmpty) {
      await tester.tap(autofillBtn);
      // JS async fill takes several seconds; use a long settle with timeout.
      await tester.pump(const Duration(seconds: 20));
    } else {
      debugPrint('[test] Autofill button not found — skipping tap.');
    }

    // ── After autofill ───────────────────────────────────────────
    await captureScreenshot(binding, 'tdac_after_autofill');

    // ── Golden comparison ────────────────────────────────────────
    await compareWithGolden('tdac_before_autofill');
    await compareWithGolden('tdac_after_autofill');
  });
}
