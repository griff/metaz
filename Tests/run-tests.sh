#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
for suite in build provider configuration workflow subtitle; do
    test_script="Tests/run-$suite-tests.sh"
    if [[ -x "$test_script" ]]; then "$test_script"; fi
done
