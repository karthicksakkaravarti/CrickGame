#!/bin/sh
# Builds a locally installable ARM64 test package signed with Godot's debug key.
set -eu
cd "$(dirname "$0")/.."
mkdir -p builds
touch builds/.gdignore
godot --headless --export-release Android builds/base.apk
: "${APKSIGNER:=apksigner}"
: "${KEYSTORE:=$HOME/.local/share/godot/keystores/debug.keystore}"
"$APKSIGNER" sign --ks "$KEYSTORE" --ks-key-alias androiddebugkey --ks-pass pass:android --out builds/CreaseXI-test.apk builds/base.apk
"$APKSIGNER" verify --verbose builds/CreaseXI-test.apk
