#!/usr/bin/env bash
# Exports the web build to build/web/ and zips it for itch.io as build/illustro-web.zip.
# itch.io: upload the zip as an HTML game and tick "This file will be played in the browser".
# The build uses the no-threads web template, so itch.io's SharedArrayBuffer option stays off.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build/web build/illustro-web.zip
mkdir -p build/web
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . --export-release "Web" build/web/index.html
(cd build/web && python3 -m zipfile -c ../illustro-web.zip *)
ls -lh build/web build/illustro-web.zip
