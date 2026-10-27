# Beautiful Timer

A Pomodoro timer for [PicoDeck](https://picodeck.net) on the PicoCalc, set in a koi pond at night.

![Focus sprint](docs/screenshots/focus.png) ![Short break](docs/screenshots/break.png)

- **The koi** swims one lap of the pond per focus sprint.
- **Four lotuses**, one in each corner, bloom one per sprint.
- **Breaks** bring a drizzle; the long break brings heavy rain, the pond darkens and the koi dives.
- **A wind chime** marks the end of every sprint and break.

## Keys

| Key | Does |
|---|---|
| Enter | Start, pause, resume |
| S, twice | Skip to the next phase (silently; a skipped sprint still blooms) |
| R, twice | Start the session over from sprint 1 |
| Esc | Leave (twice while a session is in progress and On exit is End session) |

## Settings

Open the system menu (Sym) while the timer runs:

- **Focus:** 10 to 90 minutes (default 25)
- **Short break:** 3 to 15 minutes (default 5)
- **Long break:** 10 to 60 minutes (default 15)
- **On exit:** End session, or Pause and resume where you left off

The settings rows need PicoDeck 0.6.0 or later (`sys.addMenuOption`).

## Install

From the PicoDeck App Store, or copy the release zip's contents to `/apps/beautiful-timer/` on the SD card.

## Develop

    make test     # host tests under the system Lua and under lua32 (the device's numbers)
    make e2e      # simulator tests; needs PicoDeck's simulator (make simulator in a PicoDeck checkout)

`tools/stage.sh` copies the files the app ships; CI builds the zip from it and publishes a release for each `v*` tag.

The pond is drawn in [Spleen](https://github.com/fcambus/spleen) 5x8 (`LICENSE-spleen.txt`).
