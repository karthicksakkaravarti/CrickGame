#!/usr/bin/env bash
# Only for an ephemeral GitHub-hosted macOS runner using a pre-existing profile.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && ${RUNNER_OS:-} == macOS && ${RUNNER_ENVIRONMENT:-} == github-hosted ]] || {
    echo "This helper requires a disposable GitHub-hosted Mac." >&2
    exit 1
}
: "${P12_BASE64:?Set IOS_P12_BASE64}" "${P12_PASSWORD:?Set IOS_P12_PASSWORD}" "${PROFILE_BASE64:?Set IOS_PROFILE_BASE64}"
umask 077
temp=$(mktemp -d "$RUNNER_TEMP/signing.XXXXXX")
keychain="$temp/signing.keychain-db"
profile=""
cleanup() {
    security delete-keychain "$keychain" >/dev/null 2>&1 || true
    if [[ -n $profile ]]; then rm -f "$profile"; fi
    rm -rf "$temp"
}
trap cleanup EXIT
printf '%s' "$P12_BASE64" | base64 -D > "$temp/signing.p12"
printf '%s' "$PROFILE_BASE64" | base64 -D > "$temp/app.mobileprovision"
unset P12_BASE64 PROFILE_BASE64
security cms -D -i "$temp/app.mobileprovision" > "$temp/profile.plist"
uuid=$(/usr/libexec/PlistBuddy -c 'Print :UUID' "$temp/profile.plist")
[[ $uuid =~ ^[a-fA-F0-9-]{36}$ ]] || { echo "Invalid provisioning profile UUID" >&2; exit 1; }
IOS_PROFILE_NAME=$(/usr/libexec/PlistBuddy -c 'Print :Name' "$temp/profile.plist")
export IOS_PROFILE_NAME
profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profile_dir"
[[ ! -e "$profile_dir/$uuid.mobileprovision" ]] || { echo "Profile already installed." >&2; exit 1; }
profile="$profile_dir/$uuid.mobileprovision"
cp "$temp/app.mobileprovision" "$profile"

password=$(openssl rand -hex 32)
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 2400 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$temp/signing.p12" -P "$P12_PASSWORD" -k "$keychain" -T /usr/bin/codesign -T /usr/bin/security
unset P12_PASSWORD
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
unset password
security list-keychains -d user -s "$keychain"
GITHUB_OUTPUT="$temp/result" bash tools/ios/build.sh app-store
directory=$(sed -n 's/^directory=//p' "$temp/result")
cp "$directory/distribution/CreaseXI.ipa" "$RUNNER_TEMP/CreaseXI.ipa"
