# Implementation Plan: Automated Integration Test Framework (macOS)

Visaif already has `integration_test` in its [pubspec.yaml](file:///d:/SRC/26/workspace/visaif/pubspec.yaml) and a stub in [test_driver/integration_test.dart](file:///d:/SRC/26/workspace/visaif/test_driver/integration_test.dart).
We will build on that foundation to create a **full screenshot-before/after autofill + golden comparison** test suite that runs headlessly on macOS.

## User Review Required

> [!IMPORTANT]
> Integration tests that load real websites (TDAC, TM30, EVUS) over the network will **require an internet connection** at test time and may be **slow** (~30–90 s each depending on site load). The tests will still produce screenshots even if autofill finds zero fields (sites may have changed).

> [!IMPORTANT]
> The first time tests run, there are **no baseline goldens**. You must run `scripts/update_goldens.sh` first to capture baselines, then subsequent runs compare against them.

> [!NOTE]
> Tests target **macOS** (the `InAppWebView` uses macOS's WKWebView). Run with `flutter test integration_test/ -d macos`.

## Proposed Changes

---

### 1 — pubspec.yaml

#### [MODIFY] [pubspec.yaml](file:///d:/SRC/26/workspace/visaif/pubspec.yaml)

Add `image` package as a dev dependency for pixel-level screenshot diffing:
```yaml
dev_dependencies:
  image: ^4.2.0        # pixel diff for golden comparison
```

---

### 2 — Test App Entry Point

#### [NEW] [app_test_main.dart](file:///d:/SRC/26/workspace/visaif/integration_test/app_test_main.dart)

A thin wrapper over [main.dart](file:///d:/SRC/26/workspace/visaif/lib/main.dart) that pre-seeds `SharedPreferences` with a test [PassportProfile](file:///d:/SRC/26/workspace/visaif/lib/src/features/profiles/profile.dart#1-85) so tests don't depend on real device storage or manual setup.

---

### 3 — Shared Test Helpers

#### [NEW] [test_helpers.dart](file:///d:/SRC/26/workspace/visaif/integration_test/test_helpers.dart)

Provides:
- `testProfile` — a fixed [PassportProfile](file:///d:/SRC/26/workspace/visaif/lib/src/features/profiles/profile.dart#1-85) (Chinese passport, name ZHANG SAN, DOB 1990-01-01)
- `screenshotPath(name)` — returns `build/integration_test_screenshots/<name>.png`  
- `captureScreenshot(binding, name)` — calls `binding.takeScreenshot()` and writes the PNG bytes to the path
- `compareWithGolden(name)` — loads the saved screenshot + the golden from `integration_test/goldens/<name>.png`, computes per-pixel diff using the `image` package, asserts diff < threshold (default 5%)

---

### 4 — Integration Tests

#### [NEW] [autofill_tdac_test.dart](file:///d:/SRC/26/workspace/visaif/integration_test/autofill_tdac_test.dart)

```
testWidgets('TDAC autofill screenshot comparison', (tester) async {
  1. Launch app via app_test_main (profile pre-seeded)
  2. Wait for BrowserScreen to settle (url bar shows tdac.immigration.go.th)
  3. captureScreenshot(binding, 'tdac_before_autofill')
  4. Tap the ElevatedButton 'Autofill'
  5. pumpAndSettle(Duration(seconds: 30))   // wait for JS async fill
  6. captureScreenshot(binding, 'tdac_after_autofill')
  7. compareWithGolden('tdac_before_autofill')
  8. compareWithGolden('tdac_after_autofill')
});
```

#### [NEW] [autofill_tm30_test.dart](file:///d:/SRC/26/workspace/visaif/integration_test/autofill_tm30_test.dart)

Same pattern, navigates to `https://tm30.immigration.go.th/tm30/`.

#### [NEW] [autofill_evus_test.dart](file:///d:/SRC/26/workspace/visaif/integration_test/autofill_evus_test.dart)

Same pattern, navigates to `https://www.evus.gov/evus/#/enrollment/create/individual`.

---

### 5 — Golden Baselines Directory

#### [NEW] `integration_test/goldens/` (directory, initially empty)

Committed once the first baseline run is done.

---

### 6 — Shell Scripts

#### [NEW] [run_integration_tests.sh](file:///d:/SRC/26/workspace/visaif/scripts/run_integration_tests.sh)

```bash
#!/usr/bin/env bash
# Run all integration tests on macOS
set -e
cd "$(dirname "$0")/.."
flutter test integration_test/ -d macos --reporter expanded
```

#### [NEW] [update_goldens.sh](file:///d:/SRC/26/workspace/visaif/scripts/update_goldens.sh)

```bash
#!/usr/bin/env bash
# Re-capture baseline screenshots and copy them into integration_test/goldens/
set -e
cd "$(dirname "$0")/.."
UPDATE_GOLDENS=true flutter test integration_test/ -d macos --reporter expanded
```

The `UPDATE_GOLDENS` env var is checked inside `compareWithGolden()`: when `true`, the helper **copies** the freshly captured screenshot into `integration_test/goldens/` instead of comparing.

---

## Verification Plan

### Automated Tests

Run from your macOS terminal (not Windows, since target is macOS):

```bash
# One-time: capture golden baselines
bash scripts/update_goldens.sh

# Every subsequent run: compare against baselines
bash scripts/run_integration_tests.sh
```

Equivalent manual `flutter` commands:
```bash
# Capture goldens (first run only)
UPDATE_GOLDENS=true flutter test integration_test/ -d macos --reporter expanded

# Run comparison tests
flutter test integration_test/ -d macos --reporter expanded
```

Expected output:
- `✓ TDAC autofill screenshot comparison`
- `✓ TM30 autofill screenshot comparison`
- `✓ EVUS autofill screenshot comparison`
- Screenshots saved to `build/integration_test_screenshots/*.png`

### Manual Verification

After running, open `build/integration_test_screenshots/` and visually inspect:
- `tdac_before_autofill.png` — form should be empty
- `tdac_after_autofill.png` — form fields should be filled
- Same for `tm30_*` and `evus_*`
