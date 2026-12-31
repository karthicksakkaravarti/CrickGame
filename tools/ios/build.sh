#!/usr/bin/env bash
# Godot project export, optional Xcode archive or App Store Connect package.
set -euo pipefail
die() { echo "Crease XI: $*" >&2; exit 1; }
root=$(cd "$(dirname "$0")/../.." && pwd)
mode=${1:-project}
case "$mode" in
    project) ;;
    archive|app-store)
        [[ $(uname -s) == Darwin ]] || die "A signed build requires macOS with Xcode."
        xcrun --sdk iphoneos --show-sdk-version >/dev/null || die "Select Xcode with the iOS SDK installed."
        ;;
    *) die "Usage: tools/ios/build.sh [project|archive|app-store]" ;;
esac
[[ ${APPLE_TEAM_ID:-} =~ ^[A-Z0-9]{10}$ ]] || die "Set APPLE_TEAM_ID to the ten-character team identifier."
[[ ${BUNDLE_ID:-} =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] || die "Set BUNDLE_ID to your unique reverse-DNS app identifier."
export BUILD_NUMBER=${BUILD_NUMBER:-5}
[[ $BUILD_NUMBER =~ ^[1-9][0-9]{0,3}$ ]] || die "Set BUILD_NUMBER to an integer from 1 to 9999."
if [[ -z ${GODOT:-} ]]; then
    GODOT=$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)
fi
[[ $("$GODOT" --version) == 4.7.2.stable* ]] || die "Set GODOT to your Godot 4.7.2 stable executable."

# Import in an isolated copy, without caches, prior builds, signing files or test code.
work=$(mktemp -d "${TMPDIR:-/tmp}/crease-xi.XXXXXX")
trap 'rm -rf "$work"' EXIT
python3 - "$root" "$work" <<'PY'
from pathlib import Path
import os, re, shutil, sys
root, stage = map(Path, sys.argv[1:])
for name in ("art", "scripts"):
    shutil.copytree(root / name, stage / name)
for name in ("project.godot", "game.tscn"):
    shutil.copy2(root / name, stage / name)
cfg = (root / "export_presets.cfg").read_text()
preset = re.search(r'(?m)^\[preset\.(\d+)\]\s*\nname="iOS"$', cfg)
if not preset:
    raise SystemExit("Missing iOS export preset")
header = f"[preset.{preset.group(1)}.options]"
left, sep, right = cfg.partition(header)
if not sep:
    raise SystemExit("Missing iOS options")
options, next_header, tail = right.partition("\n[")
for key, value in {
    "app_store_team_id": '"' + os.environ["APPLE_TEAM_ID"] + '"',
    "bundle_identifier": '"' + os.environ["BUNDLE_ID"] + '"',
    "version": '"' + os.environ["BUILD_NUMBER"] + '"',
    "export_project_only": "true",
}.items():
    options, found = re.subn(rf"(?m)^application/{key}=.*$", f"application/{key}={value}", options)
    if found != 1:
        raise SystemExit(f"Expected iOS application/{key} exactly once")
(stage / "export_presets.cfg").write_text(left + sep + options + next_header + tail)
PY

mkdir -p "$root/builds/ios"
out=$(mktemp -d "$root/builds/ios/run.XXXXXX")
project="$out/CreaseXI.xcodeproj"
"$GODOT" --headless --path "$work" --import
"$GODOT" --headless --path "$work" --export-release iOS "$project"
[[ -s "$project/project.pbxproj" && -s "$out/CreaseXI.pck" ]] || die "Godot export incomplete. Check the iOS template and application icon."
echo "Xcode project: $project"
if [[ -n ${GITHUB_OUTPUT:-} ]]; then printf 'directory=%s\n' "$out" >> "$GITHUB_OUTPUT"; fi
if [[ $mode == project ]]; then exit 0; fi

# With an installed profile, no Apple account log-in is needed on the build runner.
archive="$out/CreaseXI.xcarchive"
if [[ -n ${IOS_PROFILE_NAME:-} ]]; then
    signing=(CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=Apple Distribution" "PROVISIONING_PROFILE_SPECIFIER=$IOS_PROFILE_NAME")
    export_flags=()
else
    signing=(CODE_SIGN_STYLE=Automatic "CODE_SIGN_IDENTITY=Apple Development" -allowProvisioningUpdates)
    export_flags=(-allowProvisioningUpdates)
fi
xcodebuild -project "$project" -scheme CreaseXI -configuration Release -sdk iphoneos \
    -destination 'generic/platform=iOS' -archivePath "$archive" \
    "DEVELOPMENT_TEAM=$APPLE_TEAM_ID" "${signing[@]}" archive
app="$archive/Products/Applications/CreaseXI.app"
codesign --verify --deep --strict "$app"
[[ -s "$app/embedded.mobileprovision" ]] || die "No device provisioning profile in signed archive."
echo "Signed archive: $archive"
if [[ $mode == archive ]]; then exit 0; fi

python3 - "$work/ExportOptions.plist" <<'PY'
import os, plistlib, sys
options = dict(method="app-store-connect", destination="export",
               teamID=os.environ["APPLE_TEAM_ID"], manageAppVersionAndBuildNumber=False)
profile = os.environ.get("IOS_PROFILE_NAME")
if profile:
    options.update(signingStyle="manual", signingCertificate="Apple Distribution",
                   provisioningProfiles={os.environ["BUNDLE_ID"]: profile})
else:
    options.update(signingStyle="automatic")
with open(sys.argv[1], "wb") as f:
    plistlib.dump(options, f)
PY
# Empty-array expansion works around nounset on the Bash 3.2 shipped with macOS.
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out/distribution" \
    -exportOptionsPlist "$work/ExportOptions.plist" ${export_flags[@]+"${export_flags[@]}"}
[[ -s "$out/distribution/CreaseXI.ipa" ]] || die "Xcode did not export CreaseXI.ipa."
echo "App Store package: $out/distribution/CreaseXI.ipa"
