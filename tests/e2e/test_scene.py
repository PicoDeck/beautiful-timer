"""The koi pond scene in the simulator, through the scene fixture app
(scene_fixture/main.lua): each test writes a view, launches, waits for
SCENE:READY and checks screenshot pixels. Pixels are RGB565, so colours match
within TOLERANCE per channel. Every screenshot is saved to
tests/e2e/out/<test>.png for a human look."""
import io
import json
from pathlib import Path

import pytest
from PIL import Image

from conftest import APP

OUT = Path(__file__).resolve().parent / "out"
TOLERANCE = 40
YELLOW = (242, 226, 122)
TEAL = (140, 226, 228)

# Sprint 3 at 11:24: the first two corners have bloomed.
FOCUS = {"phase": "focus", "paused": False, "sprint": 3, "bloomed": 2, "progress": 0.544,
         "remaining_ms": 684000, "length_ms": 1500000}
SHORT = {"phase": "short", "paused": False, "sprint": 3, "bloomed": 3, "progress": 0.36,
         "remaining_ms": 192000, "length_ms": 300000}
WAITING = {"phase": "waiting", "paused": False, "sprint": 1, "bloomed": 0, "progress": 0,
           "remaining_ms": 1500000, "length_ms": 1500000}

# Pad centres in pixels: cells (7, 5), (57, 5) and (7, 35).
TOP_LEFT, TOP_RIGHT, BOTTOM_LEFT = (37, 44), (287, 44), (37, 284)


def near(rgb, want):
    return all(abs(a - b) <= TOLERANCE for a, b in zip(rgb, want))


def pink(rgb):
    r, g, b = rgb
    return r > 180 and g < 140 and b > 120


def any_pixel_near(img, centre, pred, reach=12):
    cx, cy = centre
    return any(pred(img.getpixel((x, y)))
               for y in range(cy - reach, cy + reach + 1)
               for x in range(cx - reach, cx + reach + 1))


@pytest.fixture
def show(sim, request):
    """show(view) -> PIL image: the scene drawing `view`, saved to out/."""
    def run(view):
        s, data = sim(scene_fixture=True)
        (data / "view.json").write_text(json.dumps(view))
        s.launch_app(APP)
        try:
            s.wait_for_log(r"^SCENE:READY", timeout=20, src="lua")
        except TimeoutError:
            errors = [l["text"] for l in s.get_log_lines() if l.get("src") == "err"]
            pytest.fail(f"no SCENE:READY; errors: {errors}")
        png = s.screenshot()
        OUT.mkdir(exist_ok=True)
        (OUT / f"{request.node.name}.png").write_bytes(png)
        return Image.open(io.BytesIO(png)).convert("RGB")
    return run


def test_focus_digits_are_yellow(show):
    img = show(FOCUS)
    # The tidied first "1" of 11:24: x 104-108, y 125-142.
    px = img.getpixel((106, 133))
    assert near(px, YELLOW), px


def test_bloomed_corners_are_pink(show):
    img = show(FOCUS)
    assert any_pixel_near(img, TOP_LEFT, pink), "sprint 1's corner has no bloom"
    assert any_pixel_near(img, TOP_RIGHT, pink), "sprint 2's corner has no bloom"
    assert not any_pixel_near(img, BOTTOM_LEFT, pink), "sprint 4's corner should be a bud"


def test_short_break_digits_are_teal(show):
    img = show(SHORT)
    # The top segment of the "0" of 03:12.
    px = img.getpixel((106, 126))
    assert near(px, TEAL), px


def test_waiting_has_no_paused_dim(show):
    img = show(WAITING)
    # The lower-left segment of the "2" of 25:00.
    px = img.getpixel((96, 155))
    assert near(px, YELLOW), px


def test_paused_digits_are_dimmed(show):
    img = show(dict(FOCUS, paused=True))
    px = img.getpixel((106, 133))
    assert not near(px, YELLOW), px
    assert px[0] <= 242 // 2 + TOLERANCE, px
