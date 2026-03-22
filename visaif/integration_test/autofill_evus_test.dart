import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'app_test_main.dart';
import 'test_helpers.dart';

/// Integration test: EVUS (US Electronic Visa Update System) autofill screenshot flow.
///
/// Navigates to https://www.evus.gov/evus/#/enrollment/create/individual,
/// captures before/after autofill screenshots, and compares against baselines.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('EVUS autofill — screenshot comparison', (tester) async {
    await launchApp();
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Navigate to EVUS via the URL bar.
    final urlField = find.byWidgetPredicate(
      (w) => w is TextField,
    );
    await tester.enterText(
      urlField.first,
      'https://www.evus.gov/evus/#/enrollment/create/individual',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(seconds: 12));

    // ── Before autofill ──────────────────────────────────────────
    await captureScreenshot(binding, 'evus_before_autofill');

    final autofillBtn = find.text('Autofill');
    if (autofillBtn.evaluate().isNotEmpty) {
      await tester.tap(autofillBtn);
      await tester.pump(const Duration(seconds: 15));
    } else {
      debugPrint('[test] Autofill button not found — skipping tap.');
    }

    // ── After autofill ───────────────────────────────────────────
    await captureScreenshot(binding, 'evus_after_autofill');

    // ── Golden comparison ────────────────────────────────────────
    await compareWithGolden('evus_before_autofill');
    await compareWithGolden('evus_after_autofill');
  });
}
