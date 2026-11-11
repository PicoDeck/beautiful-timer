"""Beautiful Timer in the PicoDeck simulator.

Uses PicoDeck's E2E harness from $PICODECK_ROOT (default
~/Projects/PicoDeck/picodeck); the simulator binary is $PICODECK_SIM_BINARY or
that checkout's build_sim/picodeck_simulator (make simulator there)."""
import os
import shutil
import sys
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parents[2]
PICODECK = Path(os.environ.get("PICODECK_ROOT", Path.home() / "Projects" / "PicoDeck" / "picodeck"))
sys.path.insert(0, str(PICODECK / "tests" / "e2e"))

from picodeck_simulator import PicodeckSimulator  # noqa: E402

APP, APP_ID = "beautifultimer", "net.picodeck.beautifultimer"
APP_FILES = ("app.json", "main.lua", "icon.png", "src", "assets", "spleen-5x8.pfn", "LICENSE-spleen.txt")
SCENE_FIXTURE = Path(__file__).resolve().parent / "scene_fixture" / "main.lua"


def stage_app(dest: Path, scene_fixture: bool = False):
    """Copy the app to dest: those of APP_FILES that exist (main.lua comes
    later than the scene). With scene_fixture, the fixture is its main.lua."""
    dest.mkdir(parents=True, exist_ok=True)
    for name in APP_FILES:
        src = REPO / name
        if src.is_dir():
            shutil.copytree(src, dest / name, dirs_exist_ok=True)
        elif src.is_file():
            shutil.copy(src, dest / name)
    if scene_fixture:
        shutil.copy(SCENE_FIXTURE, dest / "main.lua")


@pytest.fixture
def sim(tmp_path):
    """start(scene_fixture=False) -> (sim, data_dir): a fresh SD card with the
    app staged (with scene_fixture, tests/e2e/scene_fixture/main.lua as its
    main.lua) and a running test-mode simulator on virtual time. data_dir is
    the app's /data directory on the host, created empty."""
    started = []

    def start(scene_fixture=False):
        sd = tmp_path / f"sd{len(started)}"
        stage_app(sd / "apps" / APP, scene_fixture)
        data = sd / "data" / APP_ID
        data.mkdir(parents=True, exist_ok=True)
        s = PicodeckSimulator(binary_path=os.environ.get("PICODECK_SIM_BINARY"),
                              sd_card_path=str(sd), test_mode=True, virtual_time=True)
        s.start()
        started.append(s)
        return s, data

    yield start
    for s in started:
        s.stop()
