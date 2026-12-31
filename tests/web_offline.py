"""Smoke test of a prepared Web export. Run with Playwright and a browser installed."""
from contextlib import contextmanager
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import os
from io import BytesIO

from PIL import Image
import threading

from playwright.sync_api import sync_playwright

WEB = Path(__file__).resolve().parents[1] / "builds" / "web"


@contextmanager
def server():
    handler = partial(SimpleHTTPRequestHandler, directory=str(WEB))
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as httpd:
        thread = threading.Thread(target=httpd.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{httpd.server_port}/"
        finally:
            httpd.shutdown()
            thread.join()


def yellow_coverage(screen, box):
    # Check stable regions of the action buttons, ignoring animated sparks.
    area = Image.open(BytesIO(screen)).convert("RGB").crop(box)
    pixels = iter(area.tobytes())
    count = sum(1 for r, g, b in zip(pixels, pixels, pixels) if r > 190 and g > 117 and b < 142)
    return count / (area.width * area.height)


def capture(page, name):
    data = page.screenshot()
    if os.environ.get("SCREENS"):
        (Path(os.environ["SCREENS"]) / f"{name}.png").write_bytes(data)
    return data


def test_game_offline():
    with sync_playwright() as engine:
        name = os.getenv("BROWSER", "chromium")
        options = {"headless": True}
        if os.getenv("BROWSER_PATH"):
            options["executable_path"] = os.environ["BROWSER_PATH"]
        if name == "chromium":
            options["args"] = ["--enable-unsafe-swiftshader", "--use-angle=swiftshader"]
        browser = getattr(engine, name).launch(**options)
        page = browser.new_page(viewport={"width": 844, "height": 390},
                                has_touch=True, is_mobile=True)
        errors = []
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("console", lambda msg: errors.append(msg.text) if "SCRIPT ERROR" in msg.text or
                "INVALID_OPERATION" in msg.text else None)
        ready = "!document.getElementById('status') && !!navigator.serviceWorker.controller"
        with server() as url:
            page.goto(url + "v5/")
            page.wait_for_function(ready, timeout=60000)
            count = page.evaluate("""async () => {
                const [key] = await caches.keys();
                return (await (await caches.open(key)).keys()).length;
            }""")
            assert count >= 14
        page.reload()
        page.wait_for_function(ready, timeout=60000)
        page.wait_for_timeout(1600)
        primary = (86, 273, 330, 282)
        assert yellow_coverage(capture(page, "title"), primary) > 0.5
        # The game is now offline. Exercise the real WebGL hit targets,
        # including the original arrow, the wider label and Safari Back.
        def tap(x, y):
            page.touchscreen.tap(x, y)
            page.wait_for_timeout(1050)

        settings_done = (618, 323, 741, 331)
        tap(774, 37)
        assert yellow_coverage(capture(page, "settings"), settings_done) > 0.6
        tap(66, 33)
        assert yellow_coverage(capture(page, "back_home"), primary) > 0.5
        tap(774, 37)
        tap(530, 109)  # Standard
        tap(682, 342)  # Done
        assert yellow_coverage(capture(page, "done_home"), primary) > 0.5
        tap(774, 37)
        assert page.evaluate("history.state") == "crease-xi-menu"
        page.go_back()
        page.wait_for_timeout(1250)
        assert yellow_coverage(capture(page, "browser_back"), primary) > 0.5
        for i, (x, y, delay) in enumerate([(144, 248, 1250), (662, 350, 1100),
                                            (310, 341, 2300), (387, 340, 6000)]):
            page.touchscreen.tap(x, y)
            page.wait_for_timeout(delay)
            if os.environ.get("SCREENS"):
                capture(page, f"step{i}")
        match = capture(page, "match")
        # The landscape HUD has either the round Ground button or the Bowl bar.
        assert yellow_coverage(match, (702, 305, 766, 345)) > 0.25
        tap(779, 34)  # Pause
        tap(420, 246)  # Settings
        assert yellow_coverage(capture(page, "match_settings"), settings_done) > 0.6
        tap(124, 32)
        resume_button = (333, 126, 500, 134)
        assert yellow_coverage(capture(page, "back_pause"), resume_button) > 0.6
        tap(421, 288)  # How to Play
        tap(105, 32)
        assert yellow_coverage(capture(page, "help_back"), resume_button) > 0.6
        tap(421, 146)  # Resume
        assert yellow_coverage(capture(page, "resumed_play"), (702, 305, 766, 345)) > 0.25
        page.reload()
        page.wait_for_function(ready, timeout=60000)
        page.wait_for_timeout(2400)
        resume = capture(page, "resume")
        assert yellow_coverage(resume, primary) < 0.16
        assert yellow_coverage(resume, (86, 220, 330, 231)) > 0.4, "Expected Resume Match"
        tap(774, 37)
        audio = Image.open(BytesIO(capture(page, "audio_saved"))).convert("RGB")
        assert audio.getpixel((489, 101))[2] > audio.getpixel((343, 101))[2] + 40
        tap(386, 107)  # Gentle
        tap(122, 35)
        # Launch practice beside the saved match and tap both square
        # directions. The gold stick should follow the intended shot.
        page.touchscreen.tap(210, 304)
        page.wait_for_timeout(1800)
        page.touchscreen.tap(166, 172)
        page.wait_for_timeout(4300)
        for stroke, x, other in [("cut", 176, 76), ("pull", 76, 176)]:
            page.touchscreen.tap(x, 265)
            page.wait_for_timeout(1300)
            pose = capture(page, stroke)
            assert yellow_coverage(pose, (x-4, 261, x+4, 269)) > .55, stroke
            assert yellow_coverage(pose, (other-4, 261, other+4, 269)) < .25, stroke
        assert not errors, errors
        browser.close()
        print(f"{name} offline startup, touch, Back, sound preferences, save and aiming checks passed.")


if __name__ == "__main__":
    test_game_offline()
