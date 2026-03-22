import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'app_test_main.dart';
import 'test_helpers.dart';

/// Integration test: TM30 (Thailand Residence Notification) autofill screenshot flow.
///
/// Navigates to https://tm30.immigration.go.th/tm30/, captures before/after
/// autofill screenshots, and compares against golden baselines.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TM30 autofill — screenshot comparison', (tester) async {
    await launchApp();
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Navigate to TM30 using the URL bar.
    final urlField = find.byWidgetPredicate(
      (w) => w is TextField,
    );
    await tester.enterText(urlField.first, 'https://tm30.immigration.go.th/tm30/');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(seconds: 10));

    // ── Before autofill ──────────────────────────────────────────
    await captureScreenshot(binding, 'tm30_before_autofill');

    final autofillBtn = find.text('Autofill');
    if (autofillBtn.evaluate().isNotEmpty) {
      await tester.tap(autofillBtn);
      await tester.pump(const Duration(seconds: 15));
    } else {
      debugPrint('[test] Autofill button not found — skipping tap.');
    }

    // ── After autofill ───────────────────────────────────────────
    await captureScreenshot(binding, 'tm30_after_autofill');

    // ── Golden comparison ────────────────────────────────────────
    await compareWithGolden('tm30_before_autofill');
    await compareWithGolden('tm30_after_autofill');
  });
}
