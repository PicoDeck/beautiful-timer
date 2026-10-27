"""The koi pond scene in the simulator, through the scene fixture app
(scene_fixture/main.lua): each test writes a view, launches, waits for
SCENE:READY and checks screenshot pixels. Pixels are RGB565, so colours match
within TOLERANCE per channel. Every screenshot is saved to
tests/e2e/out/<test>.png for a human look."""
import io
import json
import time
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
LONG = {"phase": "long", "paused": False, "sprint": 4, "bloomed": 4, "progress": 0.5,
        "remaining_ms": 760000, "length_ms": 1200000}

# Pad centres in pixels: cells (7, 5), (57, 5) and (7, 35).
TOP_LEFT, TOP_RIGHT, BOTTOM_LEFT = (37, 44), (287, 44), (37, 284)


def near(rgb, want):
    return all(abs(a - b) <= TOLERANCE for a, b in zip(rgb, want))


def pink(rgb):
    r, g, b = rgb
    return r > 180 and g < 140 and b > 120


def orange(rgb):
    """The koi's orange body."""
    r, g, b = rgb
    return r > 200 and 60 < g < 160 and b < 80


def pale(rgb):
    """Pale rain."""
    r, g, b = rgb
    return b > 180 and r > 130


def ramp(stops, n):
    """A colour ramp of n entries over hex stops, as pond.lua builds it."""
    out = []
    for i in range(n):
        f = i / (n - 1) * (len(stops) - 1)
        k = min(int(f), len(stops) - 2)
        a, b = stops[k], stops[k + 1]
        out.append(tuple(int(int(a[j:j + 2], 16) + (int(b[j:j + 2], 16) - int(a[j:j + 2], 16)) * (f - k) + 0.5)
                         for j in (1, 3, 5)))
    return out


def rgb565(rgb):
    r, g, b = rgb
    return r >> 3, g >> 2, b >> 3


# The colours only the dived koi (MOSS) and the rain (RAIN) use: their ramps
# in pond.lua, compared as the RGB565 the screen holds. No other ramp shares
# one of these entries.
MOSS = {rgb565(c) for c in ramp(["#0e1e12", "#1a3220", "#2a4a2c", "#3e6238"], 8)}
RAIN = {rgb565(c) for c in ramp(["#2a4656", "#4c7286", "#7ea4b8", "#b8d4e2", "#e4f2f8"], 8)}


def moss(rgb):
    return rgb565(rgb) in MOSS


def rain(rgb):
    return rgb565(rgb) in RAIN


def any_pixel_near(img, centre, pred, reach=12):
    cx, cy = centre
    return any(pred(img.getpixel((x, y)))
               for y in range(cy - reach, cy + reach + 1)
               for x in range(cx - reach, cx + reach + 1))


def cell_box(x, y, cells):
    """Pixel box (x0, y0, x1, y1) of `cells` cells either side of cell (x, y),
    whose centre is at pixel (5x + 2.5, 8y)."""
    cx, cy = round(x * 5 + 2.5), round(y * 8)
    return cx - 5 * cells, cy - 8 * cells, cx + 5 * cells, cy + 8 * cells


def pixels_in(img, box, pred):
    """The set of pixels inside box (clipped to the screen) that satisfy pred."""
    x0, y0, x1, y1 = box
    return {(x, y)
            for y in range(max(0, y0), min(img.height, y1 + 1))
            for x in range(max(0, x0), min(img.width, x1 + 1))
            if pred(img.getpixel((x, y)))}


def save(request, png, suffix=""):
    OUT.mkdir(exist_ok=True)
    (OUT / f"{request.node.name}{suffix}.png").write_bytes(png)
    return Image.open(io.BytesIO(png)).convert("RGB")


def launch(sim, view):
    """A simulator running the scene fixture on `view`, past its first frame."""
    s, data = sim(scene_fixture=True)
    (data / "view.json").write_text(json.dumps(view))
    s.launch_app(APP)
    try:
        s.wait_for_log(r"^SCENE:READY", timeout=20, src="lua")
    except TimeoutError:
        errors = [l["text"] for l in s.get_log_lines() if l.get("src") == "err"]
        pytest.fail(f"no SCENE:READY; errors: {errors}")
    return s


@pytest.fixture
def show(sim, request):
    """show(view) -> PIL image: the scene drawing `view`, saved to out/."""
    def run(view):
        return save(request, launch(sim, view).screenshot())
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


def test_koi_is_where_progress_says(show):
    img = show(dict(FOCUS, progress=0.25))
    # The lap: 3 o'clock is cell (55, 19.5), 12 o'clock cell (32, 6.3).
    assert pixels_in(img, cell_box(55, 19.5, 3), orange), "no koi at 3 o'clock"
    assert not pixels_in(img, cell_box(32, 6.3, 3), orange), "a koi at 12 o'clock"


def test_long_break_has_rain_and_no_orange_koi(show):
    img = show(LONG)
    assert not pixels_in(img, (0, 0, 319, 319), orange), "the koi has not dived"
    # The dived koi: a moss shape low in the water, around cell (28, 30).
    dived = pixels_in(img, cell_box(28, 30, 6), moss)
    assert len(dived) > 100, f"only {len(dived)} moss pixels: no dived koi"
    # Rain everywhere: pale pixels in most 40 px tiles (without rain, the
    # ripple marks make about a third), leaving out the middle
    # (label and digits) and the corner lotuses, whose petals are pale too.
    def kept(x, y):
        if 80 <= x < 240 and 96 <= y < 176:
            return False
        return all(abs(x - cx) > 48 or abs(y - cy) > 48
                   for cx, cy in (TOP_LEFT, TOP_RIGHT, BOTTOM_LEFT, (287, 284)))
    tiles = wet = 0
    for ty in range(0, 320, 40):
        for tx in range(0, 320, 40):
            if not kept(tx + 20, ty + 20):
                continue
            tiles += 1
            if any(kept(x, y) for x, y in pixels_in(img, (tx, ty, tx + 39, ty + 39), pale)):
                wet += 1
    assert wet >= 0.6 * tiles, f"rain in only {wet} of {tiles} tiles"


def test_short_break_has_drizzle_and_a_resting_koi(show):
    img = show(SHORT)
    # Drizzle all over (RAIN's colours, which the short break uses for
    # nothing else), in many cells.
    cells = {(x // 5, y // 8) for x, y in pixels_in(img, (0, 0, 319, 319), rain)}
    assert len(cells) >= 10, f"drizzle in only {len(cells)} cells"
    # The koi rests by the pad nearest 3 o'clock: its head near cell (54.6,
    # 17), its body trailing up and to the left.
    assert pixels_in(img, cell_box(53, 15, 4), orange), "no resting koi"


def _quiet(s):
    """With the clock paused, return once no frame is still in flight."""
    n = s.present_count()
    while True:
        time.sleep(0.1)
        m = s.present_count()
        if m == n:
            return
        n = m


def _frame_after(s, ms):
    """Move the paused clock by `ms` and return the screenshot of the frame
    drawn at the new time (the fixture draws one frame per 30 ms sleep)."""
    n = s.present_count()
    s.step_time(ms)
    deadline = time.monotonic() + 10
    while s.present_count() <= n:
        assert time.monotonic() < deadline, "no frame after step_time"
        time.sleep(0.01)
    return s.screenshot()


def test_paused_koi_holds_still(sim, request):
    s = launch(sim, dict(FOCUS, paused=True, progress=0.3))
    s.set_time_multiplier(0)
    _quiet(s)
    a = save(request, _frame_after(s, 30), "_a")
    b = save(request, _frame_after(s, 2000), "_b")
    # The koi at progress 0.3 is near cell (53.9, 23.6); its body trails up.
    box = cell_box(54, 22, 7)
    koi_a, koi_b = pixels_in(a, box, orange), pixels_in(b, box, orange)
    assert koi_a, "no koi in its box"
    assert koi_a == koi_b, f"the koi moved: {len(koi_a ^ koi_b)} pixels changed"
    # ... while the water moved on.
    moved = sum(a.getpixel((x, y)) != b.getpixel((x, y))
                for y in range(0, 320, 4) for x in range(0, 320, 4))
    assert moved > 200, f"only {moved} sampled pixels changed: the frames are the same"
