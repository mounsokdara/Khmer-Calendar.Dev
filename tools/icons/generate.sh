#!/usr/bin/env bash
# Regenerates tools/icons/{update,bg}.{png,ico} and uninstall.ico from the app icon (icon-512.png) and the badges in svg/.
# Works on any machine/CI runner: uses Pillow and resvg if present, else installs them in a throwaway venv.
set -euo pipefail
cd "$(dirname "$0")"
PY=$(command -v python3 || command -v python)
if ! "$PY" -c 'import PIL, resvg_py' 2>/dev/null; then
  V="${TMPDIR:-/tmp}/khmer-icons-venv"
  "$PY" -m venv "$V"
  PY="$V/bin/python"; [ -x "$PY" ] || PY="$V/Scripts/python"
  "$PY" -m pip install --quiet pillow resvg_py==0.5.0
fi
"$PY" make_icons.py "$@"
