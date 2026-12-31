# Crease XI for iPhone

An Xcode project contains source and game assets. Installing the game on a real iPhone requires a signed build. This project targets iPhone in landscape, with the game assets included for offline play.

**Verified here** — Godot 4.7.2 exported a project on Linux with placeholder identifiers. The Xcode compilation, signing, hosted macOS run and iPhone installation have yet to be tested.

## If you only have an iPhone

1. Use a private GitHub repository containing this project. Copy `tools/ios/ios.yml` to `.github/workflows/ios.yml` on its default branch. Only manual runs are enabled. GitHub may bill for hosted Mac time.
2. Under **Actions → Crease XI iPhone build → Run workflow**, supply your [Apple team ID](https://developer.apple.com/help/account/manage-your-team/locate-your-team-id/) and unique bundle ID. Leave signing off for a compilation check with no certificate. The sample saves the zipped Xcode project as a workflow artifact for one day.
3. For TestFlight, join the Apple Developer Program, register the bundle ID, and create a matching app in App Store Connect. Use a trusted hosted Mac or your team's signing service to obtain an **Apple Distribution** certificate with its private key in a password-protected P12, and a matching [App Store Connect provisioning profile](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/).
4. Restrict a GitHub environment named `ios` to trusted branches and protect it with reviewer approval. Add environment secrets `IOS_P12_BASE64`, `IOS_P12_PASSWORD` and `IOS_PROFILE_BASE64`. Base64-encode the P12 and profile locally. Keep the password as plain text **inside the secret**. Never add these files to the repository or paste them into chat.
5. Run the workflow with signing enabled. It creates a temporary signing keychain and saves a distribution IPA for one day. The workflow does not submit it to Apple. Use [Transporter on a hosted Mac or an authorized build service](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/) to upload it to App Store Connect. After processing, add your account as an internal tester and install from **TestFlight** on your iPhone.

An App Store IPA cannot be installed by tapping it in Files. Installation and beta renewal require an internet connection. [TestFlight builds expire after 90 days](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/). Use App Store distribution for longer-term installation.

## Local or rented Mac

Install Xcode with the iOS SDK, Python 3, [Godot 4.7.2 and its matching export templates](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html). Sign in to Xcode for automatic signing. Run from the repository root after replacing both example identifiers.

```bash
export APPLE_TEAM_ID=ABCDE12345 BUNDLE_ID=com.example.creasexi BUILD_NUMBER=5
bash tools/ios/build.sh project
```

Open the resulting `builds/ios/run.*/CreaseXI.xcodeproj` in Xcode. Keep the entire output directory together. Select your team under **Signing & Capabilities**, select a paired iPhone, enable Developer Mode if prompted and press **Run**. A free personal team can test on its own devices with short-lived provisioning.

- Replace `project` with `archive` to produce a signed device archive, or `app-store` to also export a distribution IPA. Automatic signing can update Apple provisioning. Set `IOS_PROFILE_NAME` for an already installed matching manual distribution profile and certificate.
- Set `GODOT` if the executable is outside PATH and `/Applications/Godot.app`. The script imports a temporary source copy and leaves the checked-in preset intact. Increment `BUILD_NUMBER` for each distribution upload. The sample workflow uses its run number.
- After installation, enable airplane mode, cold-launch, play and save a match, force-quit, then relaunch to verify offline resume.
