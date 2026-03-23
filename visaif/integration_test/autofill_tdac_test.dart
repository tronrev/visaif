import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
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
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TDAC autofill — screenshot comparison', (tester) async {
    await launchApp();
    await tester.pumpAndSettle(const Duration(seconds: 3));

    // Navigate to TDAC arrival card page — it should be the default.
    // Give the webview extra time to load the page over real network.
    // Cloudflare challenges can take 5-10 seconds to appear/resolve.
    await tester.pump(const Duration(seconds: 15));

    // Handle Cloudflare if detected.
    final hasChallenge = await _detectCloudflare(tester);
    if (hasChallenge) {
      debugPrint('[test] Cloudflare challenge detected. Waiting for resolution...');
      // Wait up to 30 more seconds for manual or automatic resolution.
      await tester.pump(const Duration(seconds: 30));
    }

    // ── Before autofill ──────────────────────────────────────────
    await captureScreenshot(tester, 'tdac_before_autofill');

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
    await captureScreenshot(tester, 'tdac_after_autofill');

    // ── Golden comparison ────────────────────────────────────────
    await compareWithGolden('tdac_before_autofill');
    await compareWithGolden('tdac_after_autofill');
  });
}

/// Detects if a Cloudflare challenge is present on the page.
Future<bool> _detectCloudflare(WidgetTester tester) async {
  try {
    find.byType(InAppWebView).evaluate().first.widget as InAppWebView;
    // We can't directly access the controller from the widget, but we can search the context.
    // However, in integration tests, it's easier to check for the absence of the 'Autofill' button
    // or the presence of Cloudflare signatures if we had a way to get the HTML.
    // Since we can't easily get HTML without the controller, we rely on the absence of the 'Autofill' button
    // as a proxy for 'page not fully loaded/shielded'.
    return find.text('Autofill').evaluate().isEmpty;
  } catch (_) {
    return false;
  }
}
