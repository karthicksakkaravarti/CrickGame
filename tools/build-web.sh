#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p builds/web
touch builds/.gdignore
godot --headless --import
godot --headless --export-release Web
python3 tools/web.py prepare
