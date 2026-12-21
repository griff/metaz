#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./build.sh --universal
bash Scripts/package-release.bash
ruby -c Scripts/release-notes.rb
python3 Scripts/security-audit.py
