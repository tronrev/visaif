#!/usr/bin/env bash
# update_goldens.sh
# Capture fresh baseline screenshots and commit them to integration_test/goldens/.
#
# Run this:
#   - On the FIRST run (no baselines exist yet).
#   - After intentional UI changes that change how pages look before/after autofill.
#
# Usage:
#   bash scripts/update_goldens.sh
#
# What it does:
#   Runs all integration tests with UPDATE_GOLDENS=true, which causes
#   test_helpers.dart::compareWithGolden() to COPY each screenshot into
#   integration_test/goldens/ instead of comparing.

set -euo pipefail

cd "$(dirname "$0")/.."

echo "=== Visaif — Updating Golden Baselines ==="
echo "Screenshots will be written to integration_test/goldens/"
echo ""

UPDATE_GOLDENS=true flutter test \
  integration_test/autofill_tdac_test.dart \
  integration_test/autofill_tm30_test.dart \
  integration_test/autofill_evus_test.dart \
  -d macos \
  --reporter expanded

echo ""
echo "=== Baselines updated. Commit integration_test/goldens/ to version control. ==="
