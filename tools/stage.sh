#!/bin/sh
# Copies only the files the app ships into a folder (default build/stage), for
# the release zip. Keep it in step with APP_FILES in tests/e2e/conftest.py.
set -e
cd "$(dirname "$0")/.."
out="${1:-build/stage}"
files="app.json main.lua icon.png spleen-5x8.pfn LICENSE-spleen.txt"
dirs="src assets"
for f in $files $dirs; do
    if [ ! -e "$f" ]; then
        echo "stage.sh: missing $f" >&2
        exit 1
    fi
done
rm -rf "$out"
mkdir -p "$out"
cp $files "$out"/
cp -r $dirs "$out"/
echo "staged into $out:"
(cd "$out" && find . -type f | sort)
