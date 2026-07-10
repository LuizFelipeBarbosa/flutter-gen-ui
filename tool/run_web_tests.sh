#!/usr/bin/env bash
set -euo pipefail

# Run web-critical tests on Chrome to catch dart2js bitwise-int corruption that
# VM tests cannot detect. A local Chrome browser is required; set
# CHROME_EXECUTABLE to a non-default Chrome binary when needed.
flutter test --platform chrome \
  test/directions/encoded_polyline_test.dart \
  test/transit/transit_lines_test.dart
