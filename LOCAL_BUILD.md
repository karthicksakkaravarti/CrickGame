# Build and test Crease XI locally

Use this guide for the Godot project in [CrickGame](https://github.com/karthicksakkaravarti/CrickGame). It covers version 0.5. The game runs offline. You need internet access for the first checkout, tool downloads and initial web install.

**If you only have an iPhone**, use the Safari preview or ask someone with a computer to serve the web build over HTTPS. For a signed app with a hosted Mac, see [the iPhone guide](tools/ios/README.md). An iPhone cannot run the Godot desktop editor or Xcode.

## 1. Get the source

Install [Git](https://git-scm.com/downloads), [Godot 4.7.2 Standard](https://godotengine.org/download/archive/4.7.2-stable/) and [Python 3.10 or newer](https://www.python.org/downloads/). The Standard editor runs GDScript. Blender is optional, since the game builds its player rigs at runtime.

For the first checkout, run these commands in a terminal.

```sh
git clone https://github.com/karthicksakkaravarti/CrickGame.git
cd CrickGame
```

If you already have a clone, open a terminal in the folder containing `project.godot`. Save local work before updating.

```sh
git status
git switch main
git pull --ff-only origin main
```

Run the rest of the commands from that folder. If Git reports that the branches have diverged, review your local commits before integrating them.

## 2. Launch the game

The quickest route on Windows, macOS or Linux is to open Godot, choose **Import**, select `project.godot`, wait for asset import to finish and press **F5**. Expect a landscape title screen with Quick Match and Practice.

For command-line use, put the Godot executable on your PATH as `godot`. With a standard macOS installation you can instead run the following in your terminal.

```sh
export PATH="/Applications/Godot.app/Contents/MacOS:$PATH"
```

Run these commands on macOS or Linux.

```sh
godot --version
godot --headless --import
godot
```

On a case-sensitive Mac filesystem, use the exact executable name `Godot`. For Windows PowerShell, adjust the sample path to your extracted console executable.

```powershell
$env:GODOT = "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
& $env:GODOT --version
& $env:GODOT --headless --import
& $env:GODOT
```

## 3. Run automated tests

The test runner uses the Python standard library and Godot. Set `GODOT` to the full executable path if needed. On macOS it also checks the standard application folder.

```sh
python3 tools/test.py
```

On Windows use `py -3 tools/test.py`. Wait for **All three Godot suites passed.** A failed check, script error or timeout returns a nonzero exit code. Gameplay tests use their own temporary save and preferences files.

| Suite | What it checks |
| --- | --- |
| `tests/rules.gd` | Scoring, dismissals, extras, strike changes, match results and 50 simulations |
| `tests/motion.gd` | 384 mirrored contact cases, late and timed swings at 60 Hz, bat direction, elbows, running, bowling and replay alignment |
| `tests/gameplay.gd` | Back navigation, rapid taps, sound modes, three complete matches, replay, save and resume, and practice isolation |

To debug a single suite, run `godot --headless --script tests/motion.gd` after import. Substitute either other script path as needed. Inspect the first assertion or script error in the output.

## 4. Test the controls and sound

1. From Home, tap Settings twice quickly. Use **Back**. Open it again and use **Done**. Both should take you home.
2. Start Practice and pause the match. Open Settings, How to Play and Scorecard in turn. Each Back button should return to the pause menu. Resume should continue the same ball. In a separate browser tab, check browser Back from Settings too.
3. Compare **Gentle** and **Standard** at the same device volume. Listen for the muted wooden taps and a single reaction on a wicket. Pause and check that the background sound fades out.
4. Try **Off**, relaunch the game and verify it stays muted. Unmute from Home. Settings should show the previous sound level.

### Check the batting motion by eye

1. Open **Practice → Batting**. Use the opening right-hander. Aim right for a square cut, left for a pull and straight up for a drive.
2. Tap **Play Ball**. Watch the bat lift as the batter shifts weight. Tap **Ground** in the green band, then repeat with a late tap. The hands and bat should keep moving through impact.
3. Try **Loft** and **Defend**. Check for a high finish on the loft and a short finish on defence. Leave one delivery without tapping and check that it scores no bat runs.
4. Tap **Run** after contact. Watch the batter release the top hand and carry the bat into the first stride. Try again with a delayed run.
5. Choose **Replay → Side on**. Pause and scrub across impact. The blade should meet the ball at the instant it changes direction. Check a short ball and a fuller one.
6. Play a one-over **Quick Match**. After a completed ball, use **Save & Exit**, restart the game and choose **Resume Match**. Confirm the score and batter.

## 5. Build and test the offline web version

Install matching Godot export templates using **Editor → Manage Export Templates**. The following shell commands work on Linux and macOS with `godot` and `python3` on PATH. The shell scripts expect a lowercase `godot` command.

```sh
sh tools/build-web.sh
python3 tools/web.py serve
```

Open [http://localhost:3000/v5/](http://localhost:3000/v4/) on that computer. The server listens on port 3000 on all interfaces. Use it on a trusted network and stop it with **Ctrl+C**.

On PowerShell, use the following equivalent export and serve commands after setting `$env:GODOT` as in step 2.

```powershell
New-Item -ItemType Directory -Force builds/web | Out-Null
New-Item -ItemType File -Force builds/.gdignore | Out-Null
& $env:GODOT --headless --import
& $env:GODOT --headless --export-release Web
py -3 tools/web.py prepare
py -3 tools/web.py serve
```

Wait for **Offline ready**, stop the server, then reload the same URL. Verify that you can start a practice session. A new build needs another online load to refresh the cache.

### Optional automated browser test

After building the web version, use a Python virtual environment. The browser test starts and stops its own local server. It verifies offline reload, touch, Back from Settings, browser Back, saved sound preferences, save recovery and aiming at a phone-sized viewport.

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install playwright pillow
python -m playwright install chromium webkit
python tests/web_offline.py
BROWSER=webkit python tests/web_offline.py
```

On Linux, Playwright may prompt for missing system dependencies. Follow its installation instructions. A desktop WebKit run cannot measure iPhone frame rate or battery use.

### Test on iPhone

Serve the contents of `builds/web/` on an HTTPS host with WebAssembly served as `application/wasm`. Open the hosted URL in Safari in landscape. On your phone, `localhost` refers to the phone itself. Plain HTTP on a computer's LAN address will not enable offline service workers.

Use **Share → Add to Home Screen**, launch from the icon while online and wait for **Offline ready**. Switch to airplane mode, fully close the app and reopen it. Play and resume a match. Repeat the batting checks at normal speed and in replay. Browser storage can be evicted.

## 6. Optional native builds

**iPhone** requires a Mac or a hosted macOS runner, Xcode with the iOS SDK and Apple signing for device installation. Follow [the iPhone instructions](tools/ios/README.md) for the team ID and bundle ID. Run `bash tools/ios/build.sh project` after setting those values. Open the generated `builds/ios/run.*/CreaseXI.xcodeproj`, select your signing team and paired iPhone, then press **Run**. Keep the exported folder intact.

**Android** uses the ARM64 preset. On Linux, configure Java and the Android SDK in Godot's editor settings following [Godot's Android export guide](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html). Install the matching templates and Android build tools, make `apksigner` and `adb` available on PATH and configure a debug keystore. Connect an ARM64 device with USB debugging enabled.

```sh
godot --headless --import
sh tools/android.sh
adb install -r builds/CreaseXI-test.apk
```

The script accepts `APKSIGNER` and `KEYSTORE` paths. Its default keystore is `~/.local/share/godot/keystores/debug.keystore` with the standard Android debug alias and password. Use this APK for testing only. Keep private signing files and credentials out of Git.

## Common fixes

| Symptom | What to check |
| --- | --- |
| Godot executable missing | Check the version, PATH and the full executable path in `GODOT`. |
| Missing fonts or textures | Run the headless import from the repository root and wait for it to finish. |
| Missing export template | Install the template set that exactly matches the editor version. |
| Blank browser screen | Use the local server or HTTPS. Opening `index.html` directly from Files cannot load this game. Check WebGL 2 support. |
| Older build appears | Reconnect, refresh the versioned URL and reopen it after the new worker activates. Clearing site data erases local saves. |
| Port 3000 is occupied | Stop an earlier preview server before starting another. |
