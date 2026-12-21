#!/usr/bin/env bash
# Flutter writes the three part version from pubspec.yaml into data/flutter_assets/version.json.
# The standalone updater reads that file, so put the full versionName from version.txt there
# (1.0.5.1, not 1.0.5). Usage: scripts/patch-version-json.sh <folder that holds data/>
set -euo pipefail
cd "$(dirname "$0")/.."
name=$(sed -n 's/^versionName=//p' version.txt | head -1 | tr -d '\r')
file="$1/data/flutter_assets/version.json"
[ -f "$file" ] || { echo "missing $file" >&2; exit 1; }
sed -i -E "s/\"version\" *: *\"[^\"]*\"/\"version\":\"$name\"/" "$file"
grep -q "\"version\":\"$name\"" "$file" || { echo "version.json was not patched: $(cat "$file")" >&2; exit 1; }
echo "version.json -> $name"
