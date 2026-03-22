#!/usr/bin/env bash
# run_integration_tests.sh
# Run all Visaif integration tests on macOS and compare screenshots against baselines.
#
# Usage:
#   bash scripts/run_integration_tests.sh
#
# Prerequisites:
#   1. Run scripts/update_goldens.sh FIRST to capture baselines.
#   2. Ensure a macOS device (or simulator) is connected/available.

set -euo pipefail

cd "$(dirname "$0")/.."

echo "=== Visaif Integration Tests ==="
echo "Comparing screenshots against baselines in integration_test/goldens/"
echo ""

flutter test \
  integration_test/autofill_tdac_test.dart \
  integration_test/autofill_tm30_test.dart \
  integration_test/autofill_evus_test.dart \
  -d macos \
  --reporter expanded

echo ""
echo "=== Done. Screenshots saved to build/integration_test_screenshots/ ==="
