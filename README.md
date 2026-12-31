# Crease XI

A single-player 3D cricket game for landscape touchscreens. Version 0.5 includes two-innings Quick Matches against an on-device opponent and single-over batting and bowling practice. The game includes all ten IPL franchise names, original team kits, 150 fictional squad members, a day/night stadium and local sound effects. This is an independent prototype with no league or team affiliation.

[Build and test locally](LOCAL_BUILD.md) · [iPhone installation](tools/ios/README.md)

## Updated in 0.5

- Settings has a wider **Back** button and a **Done** button. Either returns to Home or to the paused match menu. Rapid taps no longer change the return screen. Escape and Android Back follow the same routes. In a standalone browser tab, Back dismisses open menus.
- **Settings → Game sound** offers Gentle, Standard and Off. Gentle is the default. The speaker on Home toggles mute and restores the last volume choice. Existing mute preferences stay in effect.
- The game uses new local recordings for menu taps, steps, impacts and the crowd. Stadium ambience fades out while you use a menu. A wicket gets a single reaction.
- For an existing Home Screen install, reopen it online to fetch the update, close it and relaunch. Look for **Gentle** in Settings. Wait for **Offline ready** before disconnecting. Clearing site data can erase local matches.

## Updated in 0.4

- The batter moves in guard during the run-up. Footwork, backlift and shoulder rotation overlap with the downswing.
- Cuts, pulls and drives carry through contact along continuous paths. Late taps, lofts and defensive strokes blend into the moving pose. The batter lowers the bat after the follow-through or transfers it to one hand to run.
- The motion suite checks late and timed swings frame by frame. Run all three local suites with `python3 tools/test.py`.

## Updated in 0.3

- Try **Practice → Batting**. With the opening right-hander, drag right for a square cut and left for a pull. Aim up for a straight drive. The shot label follows your direction. On short, high balls the pull becomes a hook. A left-hander mirrors the actions.
- The batter changes guard, loads the bat, steps onto the front or back foot and rotates through impact. Both gloves track the handle. The non-striker rests the bat at the other crease.
- The bowler has separate pace and spin actions. The ball releases from the hand, and both the ball and the batting rig use the same predicted bounce and contact positions.
- Use **Replay → Side on** to inspect the blade through contact. Drag the timeline to freeze the action.
- The player model has smoother joints, more detailed faces and helmets, and shaped gloves. The included Blender lineup shows the cut, pull, non-striker and bowling release.

## Features from 0.2

- New opening artwork, team selection, ten original crests, illustrated practice cards and a redesigned scoreboard.
- New stadium lighting and crowd, live LED scoreboards, a detailed outfield and pitch, articulated players with team-specific shirts, pads, helmets and bats, and animated match officials.
- A field map inside the batting control, aiming directly on the pitch, a ball trail, running progress, two replay angles and a draggable slow-motion replay timeline.
- A local history of the last five completed Quick Matches. Practice does not overwrite a match or its history.

## Play on iPhone

1. Open the private preview in Safari with internet access. Turn off Portrait Orientation Lock and turn the phone sideways.
2. For a Home Screen shortcut choose Share → Add to Home Screen. Open the saved shortcut once while connected. Wait for **Offline ready** on the title screen before disconnecting. The browser can evict stored game files and saves, and the preview may require authentication again. A signed installation is the reliable option for long-term offline play.
3. Select **Quick Match**. The default is CSK against RCB for one over each. Tap a team card to see the full list or use the arrows to cycle through teams. Pick 1, 2, 5, 10 or 20 overs. Tap two names in Edit Playing XI to reorder or substitute players. Call the toss.
4. Match results and scorecards follow both innings. Pause to inspect the scorecard, change settings, review the controls or leave. Resume restores the last completed ball. Starting play in another Quick Match replaces the previous save. Use the bar chart on the title screen for recent results.
5. For a shorter session choose **Practice**, select difficulty and lighting, then start batting or bowling. Retry repeats the drill. You can leave through Pause at any time.

### Controls

- **Batting** — Drag the compass to aim into gaps between the white fielding markers. The outer edge gives full power. Set footwork, tap Play Ball and watch the timing marker. Tap Ground, Loft or Defend once as it enters the green area. Try Easy for more reaction time. The camera button cycles through three views.
- **Running** — Tap Run after hitting the ball. Next queues one more run. Cancel clears a queued run or sends the batters back. Dive appears near the crease. Check the throw before committing.
- **Bowling** — Drag on the 3D pitch or the line and length diagram. Cycle through 12 variations with the arrows. Adjust power or spin and choose over or around the wicket. Tap Bowl and then Release in the green. A very early release risks a no-ball. Select the next bowler at the start of an over.
- **Fielding** — Set a preset or drag numbered fielders. Powerplay limits apply. Save Field stores a reusable arrangement. Apply updates the current match. The AI chases, fields and throws automatically.
- **Replay** — Choose Replay after a ball. Tap Ball cam or Side on, pause, or drag the timeline to stop on a frame. Press Play to continue or End Replay to return to the result.
- **Desktop** — Click or drag the same controls. Space advances the current action or plays a ground shot. Escape toggles pause.

The simulation uses a fixed 120 Hz clock, gravity, drag, bounce, movement off the surface and bat contact timing. The game uses simplified contact, LBW, catches, running, throw and fielding models. Short formats use proportionally shortened limits. It does not implement every professional match regulation or a full IPL season. Tournament and career modes are future work.

## Build

Use Godot 4.7.2 Standard with matching export templates and Python 3. Open project.godot or run the following from the project directory.

```sh
godot --headless --import
godot
```

- **Web** — Run `tools/build-web.sh`, then `python3 tools/web.py serve` on an available port 3000. For a hosted build, serve builds/web over HTTPS at a dedicated origin. Serve WASM as application/wasm. The web build is single-threaded WebGL 2. A service worker caches the game after the initial online load. The web ZIP contains ready-to-serve resources for a single directory. Local preparation also provides a /v5/ alias for previews so an older root service worker cannot load the previous build on the first visit. Opening index.html directly from Files will not run the WebAssembly game.
- **iOS** — The Xcode export includes the game pack and frameworks with placeholder identifiers. A signed build requires Apple provisioning, Xcode and macOS. See [iPhone build instructions](tools/ios/README.md) for the manual hosted Mac workflow and the local export script. Do not distribute a project with the placeholder identifiers.
- **Android** — Configure Java and the Android SDK in the editor. Run `tools/android.sh` on Linux with apksigner on PATH and Godot's debug key installed. The ARM64 APK is signed for testing. Use your own release keystore and production package ID before distribution.
- **Art** — models/CreaseXI-Players.blend contains editable posed examples for all ten kits and five additional roles. Godot builds the articulated players, stadium and animations procedurally from scripts/player.gd and scripts/ground.gd. The stadium textures, fonts, generated menu artwork, app icon and original sound effects live in art/. Editable vector originals of the crests, practice illustrations and title are in models/. The match rules live in scripts/match.gd and the 3D simulation in scripts/play.gd.
- **Storage** — One local match, one backup, recent results and preferences under Godot's user storage. The web build uses browser storage. The game has no required network services, advertising SDKs, account system or analytics.

## Verification

Run `python3 tools/test.py` after pulling the project. The gameplay suite uses separate test files to protect local saves. See [Build and test locally](LOCAL_BUILD.md) for editor setup, browser testing, device checks and troubleshooting.

The motion suite checks bat paths, grip, contact, mirrored stances, planted feet, pace and spin release, and alignment between live play and replay. The rule suite covers 50 simulated matches and scoring edge cases. The gameplay suite tests rapid Settings taps, Back navigation, mute and volume changes. It drives batting, bowling, field settings, running, replay seeking and camera changes, innings transitions and restore on three pitches. It also checks that both practice modes preserve a saved game and recent results. Browser checks used touch input in Chromium and Linux WebKit, including a reload with the test server stopped. Physical iPhone and Android frame rates, thermal behavior, native resume and safe-area layout need device testing. Test a cold launch in airplane mode after installation, quit after a completed ball and relaunch to verify the score. Check both landscape orientations.

## Credits

The sound effects use original foley and crowd audio generated with Sound, edited and mixed for offline play. Godot and its dependencies are credited in [Notices](art/Notices.txt). Barlow and Barlow Condensed are licensed under the [SIL Open Font License](art/OFL.txt). Team names belong to their respective owners. Review branding and distribution rights before public release.

To repeat the offline browser check, prepare the Web export and run `python3 tests/web_offline.py` with Python Playwright, Pillow and Chromium installed. Set `BROWSER=webkit` for WebKit. An optional `BROWSER_PATH` selects a local executable. The test serves the build on a temporary loopback port, waits for all assets to cache and stops the server. It covers touch input, menu and browser Back, pause, saved audio preferences, restoring a match, and selecting a cut and pull in practice.
