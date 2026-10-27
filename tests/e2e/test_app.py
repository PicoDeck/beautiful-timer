"""The whole app in the simulator, through the real main.lua, on virtual time.
Needs a simulator with sys.addMenuOption (PICODECK_SIM_BINARY); the menu
tests skip when the app logs BT:FALLBACK."""
import io
import json
import time

import pytest
from PIL import Image

from conftest import APP

YELLOW = (242, 226, 122)
TEAL = (140, 226, 228)
TOLERANCE = 40
# The lower-left segment of the first digit: lit in "2", dark in "3".
DIGIT_PROBE = (96, 155)


def near(rgb, want):
    return all(abs(a - b) <= TOLERANCE for a, b in zip(rgb, want))


def texts(s):
    return [l.get("text", "") for l in s.get_log_lines()]


def count(s, prefix):
    return sum(t.startswith(prefix) for t in texts(s))


def wait_log(s, pattern, timeout=15):
    try:
        return s.wait_for_log(pattern, timeout=timeout, src="lua")
    except TimeoutError:
        errors = [l["text"] for l in s.get_log_lines() if l.get("src") == "err"]
        pytest.fail(f"no log {pattern!r}; BT lines: "
                    f"{[t for t in texts(s) if t.startswith('BT:')]}; errors: {errors}")


def settle(s, frames=3):
    """With the clock paused, let a few frames see the current time."""
    for _ in range(frames):
        s.step_time(40)
        time.sleep(0.05)


def launch(sim_start):
    s, data = sim_start()
    s.launch_app(APP)
    ready = wait_log(s, r"^BT:READY")
    s.set_time_multiplier(0)
    return s, data, ready


def relaunch(s):
    s.wait_for_exit(timeout=15)
    s.clear_log()
    s.launch_app(APP)
    ready = wait_log(s, r"^BT:READY")
    s.set_time_multiplier(0)
    return ready


def tap(s, key, expect=None):
    s.keypress(key)
    if expect:
        for _ in range(100):
            if any(t.startswith(expect) for t in texts(s)):
                return
            settle(s, 1)
        pytest.fail(f"no {expect!r} after {key}: {[t for t in texts(s) if t.startswith('BT:')]}")


def img_of(s):
    return Image.open(io.BytesIO(s.screenshot())).convert("RGB")


def open_menu(s):
    s.keypress("menu")
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        time.sleep(0.1)
        settle(s, 1)
        # Menu open: the panel is drawn over the centre, so the digit probe
        # is no longer the digit colour.
        if not near(img_of(s).getpixel(DIGIT_PROBE), YELLOW):
            return
    pytest.fail("the system menu did not appear")


def close_menu(s):
    s.keypress("esc")
    settle(s, 4)


def skip_without_menu(s, data):
    if any(t.startswith("BT:FALLBACK") for t in texts(s)):
        pytest.skip("the simulator needs the firmware branch (addMenuOption)")


def test_launch_waits_for_sprint_1(sim):
    s, _, ready = launch(sim)
    assert ready == "BT:READY phase=waiting paused=false remaining=1500000"


def test_enter_then_25_minutes_blooms_and_chimes(sim):
    s, _, _ = launch(sim)
    tap(s, "enter", "BT:EVENT began")
    s.step_time(25 * 60 * 1000)
    settle(s)
    wait_log(s, r"^BT:EVENT focus_done")
    wait_log(s, r"^BT:CHIME long")
    settle(s, 80)                       # the phrase rings out on pooled players
    assert count(s, "BT:NOSOUND") == 0, texts(s)
    errors = [l["text"] for l in s.get_log_lines() if l.get("src") == "err"]
    assert not errors, errors
    px = img_of(s).getpixel((106, 126))
    # The top segment of the "0" of 05:00 (short break), teal.
    assert near(px, TEAL), px


def test_skip_needs_two_presses(sim):
    s, _, _ = launch(sim)
    tap(s, "enter", "BT:EVENT began")
    tap(s, "s", "BT:HINT skip")
    assert count(s, "BT:EVENT focus_done") == 0
    tap(s, "s", "BT:EVENT focus_done")
    settle(s)
    assert count(s, "BT:CHIME") == 0


def test_esc_mid_session_needs_two_presses_and_ends(sim):
    s, _, _ = launch(sim)
    tap(s, "enter", "BT:EVENT began")
    tap(s, "esc", "BT:HINT exit")
    assert count(s, "BT:EXIT") == 0
    tap(s, "esc", "BT:EXIT end")
    ready = relaunch(s)
    assert ready.startswith("BT:READY phase=waiting")


def test_esc_with_nothing_in_progress_leaves_at_once(sim):
    s, _, _ = launch(sim)
    tap(s, "esc", "BT:EXIT end")


def test_menu_focus_row_changes_waiting_digits_and_persists(sim):
    s, data, _ = launch(sim)
    skip_without_menu(s, data)
    settle(s)
    assert near(img_of(s).getpixel(DIGIT_PROBE), YELLOW)
    open_menu(s)
    s.keypress("right")
    close_menu(s)
    wait_log(s, r"^BT:SET focus=30")
    settle(s)
    px = img_of(s).getpixel(DIGIT_PROBE)
    assert not near(px, YELLOW), px
    tap(s, "esc", "BT:EXIT")
    cfg = json.loads((data / "config.json").read_text())
    assert int(cfg["focus_min"]) == 30  # picocalc.config stores strings


def test_focus_length_survives_a_relaunch(sim):
    s, data, _ = launch(sim)
    skip_without_menu(s, data)
    settle(s)
    open_menu(s)
    s.keypress("right")
    close_menu(s)
    wait_log(s, r"^BT:SET focus=30")
    tap(s, "esc", "BT:EXIT")
    ready = relaunch(s)
    assert ready == "BT:READY phase=waiting paused=false remaining=1800000"


def test_pause_on_exit_resumes_paused(sim):
    s, data, _ = launch(sim)
    skip_without_menu(s, data)
    settle(s)
    open_menu(s)
    for _ in range(3):
        s.keypress("down")
        settle(s, 2)
    s.keypress("right")
    settle(s, 2)
    close_menu(s)
    wait_log(s, r"^BT:SET on_exit=pause")
    tap(s, "enter", "BT:EVENT began")
    s.step_time(5 * 60 * 1000)
    settle(s)
    tap(s, "esc", "BT:EXIT pause")
    # Time away does not count: the clock moves on while the app is closed.
    s.wait_for_exit(timeout=15)
    s.step_time(10 * 60 * 1000)
    ready = relaunch(s)
    # 20:00 less the few 40 ms frames settle() stepped before Esc (at most 5).
    assert ready.startswith("BT:READY phase=focus paused=true remaining=")
    assert 1199800 <= int(ready.rsplit("=", 1)[1]) <= 1200000, ready
    tap(s, "enter", "BT:EVENT resumed")
