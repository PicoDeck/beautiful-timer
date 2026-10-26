# Beautiful Timer — design

Date: 2026-10-27
Status: ready for approval (builder check done)

A Pomodoro timer for PicoDeck OS that is a pleasure to have running. The first
(and for now only) scene is a koi pond at night, built on the look of the
`pond` piece in `~/Projects/PicoDeck/ascii-scene`.

Images referred to below are in `2026-10-27-beautiful-timer/` next to this file:
`inspiration.png` is the user's original concept image; the `mockup-*.png`
files are simulator screenshots of a throwaway mockup the user approved as the
look (sprint 3 at 11:24, a short break, the long break, waiting to start).

## Why

The PicoCalc sits on the desk beside the keyboard. The user wants a focus
timer that lives there as something calm and good to look at, glanced at rather
than operated, which tells the time through the scene as much as through the
digits, and ends each stretch with a pleasant sound instead of an alarm.

## Goals

- A complete Pomodoro cycle: four focus sprints, a short break after each of
  the first three, a long break after the fourth, then back to the start.
- The scene carries the timer: a koi's place on its lap shows how far through
  the sprint you are; the corner lotuses show how far through the session.
- A soft, synthesised wind chime when a sprint ends and when a break ends.
- Focus, short-break and long-break lengths, and what happens on leaving the
  app, set from the PicoDeck system menu, inline (like Brightness), and
  remembered.
- Scenes are swappable: the timer, settings and sound know nothing about koi.
  Adding a second scene later means adding a scene, not reworking the app.

## Non-goals (this version)

- Any scene other than the koi pond, and any UI for choosing scenes.
- Counting time while the app is closed (see "Leaving the app").
- Statistics, history, streaks, task lists.
- A configurable number of sprints per session (it is four: one per corner).
- Publishing to the store or the web simulator.
- `addMenuOption` for native (C) apps; Lua only.

## Anti-goals (would make it a failure even if it works)

- Anything that nags: harsh beeps, flashing, red warnings, alarms that repeat.
- A koi that looks frozen. At one lap per 25 minutes it moves about one cell
  every 13 seconds; it must still look alive (below).
- System dialogs or boxy UI chrome dropped over the middle of the pond during
  normal use.
- Losing your place in a session to a single stray key press.

## Two parts, in this order

1. **Firmware:** a new system-menu item type, `picocalc.sys.addMenuOption`, in
   the PicoDeck firmware (`~/Projects/PicoDeck/picodeck`).
2. **The app:** Beautiful Timer, in its own repo at
   `~/Projects/PicoDeck/beautiful-timer` (this repo, which needs a `git init`;
   `main` branch, no remote yet), which needs part 1.

## Part 1 — `picocalc.sys.addMenuOption`

### Today

The system menu (`src/os/system_menu.c`) has one built-in row that holds a
value: `Brightness: 128 <>`. Left/Right change it in steps while the menu stays
open, the backlight follows live, and the value is saved once when the menu
closes. Apps can only add action rows (`picocalc.sys.addMenuItem(label,
callback)`, at most `SYSMENU_MAX_APP_ITEMS` = 4), whose callback runs after the
menu has fully closed (see "App item callbacks run last" in
`src/os/CLAUDE.md`).

### The addition

```lua
picocalc.sys.addMenuOption(label, options, current, callback)
```

- `label`: the row's name, e.g. `"Focus"`.
- `options`: an array of strings, e.g. `{ "15 min", "20 min", "25 min" }`.
- `current`: the string from `options` shown when the menu opens.
- `callback(value, index)`: called with the chosen string and its index.

Behaviour:

- The row draws as `<label>: <option> <>`, e.g. `Focus: 25 min <>`, in the
  same style as Brightness.
- Left/Right step through the options while the menu stays open; Enter steps
  forward and wraps (as Brightness does). *My call:* Left/Right stop at the
  ends rather than wrapping, matching Brightness.
- The callback runs after the menu has closed, in the same place app item
  callbacks run now, once per option row whose value differs from what it was
  when the menu opened, with the final value. No callbacks while the user is
  still stepping.
- If the user changes an option and then picks Exit App in the same menu
  visit, the changed-option callbacks still run before the app exits. Today
  Exit App calls `system_menu_clear_items()` first (`system_menu.c`, the
  `ITEM_EXIT` case), which would drop them; without this, switching
  `On exit` to Pause and leaving in one go would not save.
- The row remembers its current value across menu openings for the rest of the
  app's run (the app does not need to re-register it after each change).
- Option rows and action rows share the existing limit of 4 per app.
  `clearMenuItems()` and app exit clear both kinds.
- Argument errors (empty `options`, `current` not in `options`, a fifth row)
  behave the way `addMenuItem`'s do today. The builder settles the exact
  limits (number of options, string lengths) to fit the 200 px menu panel;
  `On exit: End session <>` is the longest row this app needs.

Deliverables: the menu code, the Lua binding (`src/os/lua_bridge_sys.c`), the
API doc section in `docs/API-System-and-Config.md` next to `addMenuItem`, and a
simulator e2e test alongside the existing `tests/e2e/test_menu_*.py`. Work in
a worktree on a branch off `develop` (chargrid is on `develop`, not `master`);
the main checkout is on `docs/update-2026-10` with uncommitted changes, so
leave it alone. How it reaches the device (merge, flash) is the user's call at
the end.

## Part 2 — the app

### Identity

- Name "Beautiful Timer", id `net.picodeck.beautifultimer`, category `tools`
  (*my call*), version 0.1.0.
- Font: Spleen 5x8 (`spleen-5x8.pfn` and `LICENSE-spleen.txt` from
  ascii-scene), giving a 64×40 character grid on the 320×320 screen.
- If `picocalc.sys.addMenuOption` is missing (older firmware), the app still
  runs with the default lengths and shows one toast saying the lengths can be
  changed after a firmware update (*my call*: a minimal fallback, no settings
  panel of its own).

### The cycle

Phases: **waiting**, **focus**, **short break**, **long break**, plus **paused**
over focus or a break.

1. The app opens in **waiting** for sprint 1: digits show the focus length,
   label `SPRINT 1 OF 4`, hint `press ENTER to begin`, koi at 12 o'clock.
2. Enter starts **focus**. When it runs out: chime (the longer phrase), the
   sprint's lotus snaps into full bloom, and a break starts by itself: a
   **short break** after sprints 1-3, the **long break** after sprint 4.
3. When a break runs out: chime (a shorter phrase), then **waiting** for the
   next sprint. The next sprint never starts by itself.
4. When the long break ends, the four blooms close back to buds and it waits
   for sprint 1 again.

Keys (*the user agreed to these as a guess*):

- **Enter**: begin (from waiting), pause, resume.
- **S**: skip, i.e. end the current focus or break now and move on as if it had
  run out. *My call:* a skipped sprint still blooms; skipping is silent (no
  chime).
- **R**: restart the session (back to waiting for sprint 1, blooms closed).
- **Esc**: leave the app (see "Leaving the app").

Keys that throw work away need a second press within a couple of seconds
(*the user chose this*), with a small in-scene hint such as
`press S again to skip`, so one stray key can't lose your place. No system
dialog.

- **S** and **R**: always.
- **Esc**: only when leaving would end a session in progress, i.e. `On exit`
  is End session and you are anywhere past "waiting for sprint 1 with no
  blooms". Otherwise (nothing in progress, or `On exit` is Pause) one press
  leaves.

Time is measured with the monotonic `picocalc.sys.getTimeMs()`.

### System menu rows

Four `addMenuOption` rows, filling all four app slots:

| Row | Options (*my call*; builder may adjust) | Default |
|---|---|---|
| `Focus` | 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 75, 90 min | 25 min |
| `Short break` | 3, 4, 5, 6, 7, 8, 10, 15 min | 5 min |
| `Long break` | 10, 15, 20, 25, 30, 45, 60 min | 15 min |
| `On exit` | End session, Pause | End session |

- Saved in the app's data directory (`picocalc.fs.appPath`) and restored on
  launch.
- A changed length applies from the next focus or break; the one running
  carries on unchanged. In **waiting**, the digits update to the new focus
  length straight away.

### Leaving the app

PicoDeck runs one app at a time, so nothing can chime while the app is closed.

- **On exit: End session** (default): leaving ends the session. Next launch
  starts fresh at sprint 1.
- **On exit: Pause**: leaving saves exactly where you are (phase, sprint,
  time left, which corners have bloomed). Next launch comes back **paused** at
  that moment; Enter carries on. Time away does not count (*my call*). It is
  saved to the SD card, so it survives a power-off.
- The system menu's Exit App, a power-off and a crash give the app no warning,
  so with Pause selected the app saves its state at every phase change, pause
  and resume, and periodically while running (around once a minute is enough;
  the builder picks), not only on Esc. Losing up to that interval after an
  unplanned exit is acceptable.

### The screen stays on

While the app is open it keeps the screen from idle-dimming
(`picocalc.sys.resetIdleTimer()`), in every phase, since it is meant to be
glanced at.

### The chime

- A soft wind chime: a few bell-like, slightly inharmonic tones struck
  at staggered moments, each ringing out and overlapping. Pleasant, never
  sharp. The longer phrase (sprint end) runs about 3-4 s; the shorter (break
  end) about half that.
- Synthesised, not a recording (*my call*). How is the builder's call. One
  route that fits the audio API: render a single bell tone into a WAV (offline
  by a script kept in the repo, or once at first run into the data directory),
  load it as a `picocalc.sound.sample`, and play the phrase as several
  strikes at different rates (pitches) and volumes, e.g. with
  `sample:playAt(0, vol, 0, rate)`. On this hardware `playAt` ignores its
  `when` (it starts at once) and output is mono, so the app staggers the
  strikes itself from its frame loop, and there is no panning. The mixer plays
  up to 8 samples at once. Samples keep at most 64 KB of data, so mind rate
  and bit depth. A randomised strike order keeps it from sounding identical
  each time.
- Loudness: the PicoCalc has a physical volume wheel, and PicoDeck has no
  system volume setting (`picocalc.audio.setVolume` is per app and resets to
  100, the maximum, when an app exits). The app plays the chime at a fixed,
  gentle level, set through the strikes' own volumes and tuned on the device
  with the wheel at a normal position. There is no volume setting in the app.

### Scenes are swappable

Split the app so that:

- The **timer** (phases, cycle, pause, skip, restart, saving and restoring
  state), **settings** (menu rows, persistence), **chime** and **input** know
  nothing about the scene. The timer is plain Lua with an injectable clock so
  it can be tested on the host.
- A **scene** is one module that draws the whole screen each frame from what
  the timer tells it: the phase, how far through the current phase (0-1), the
  time left, which sprint (1-4), which sprints have bloomed, whether it is
  paused, and one-off events (sprint finished, break finished, skipped,
  restarted, resumed) so it can play transitions such as the bloom snapping
  open or the koi diving.
- The **LCD digits** are a shared widget any scene can place and colour.
- The koi pond is the only scene, and there is no UI for choosing one.

The exact interface is the builder's call.

### The koi pond scene

Reuse and adapt the `pond` piece from `ascii-scene/main.lua` (same
author, no licence issue): water built once into a base grid, one chargrid
shader stirring the water's colour each frame, pads and duckweed left alone by
the shader, colour ramps of hex stops. See `mockup-focus-lcd.png` for the look
the user approved.

**Layout**

- The whole screen is the pond: shimmering water, duckweed, ripple marks,
  scattered lily pads. The middle stays clear for the timer.
- A big lily pad in each corner holds that sprint's lotus: sprint 1 top-left,
  then clockwise (top-right, bottom-right, bottom-left).
- A few frogs hop between the pads, as in the pond piece, for life.

**The timer**

- Seven-segment LCD digits drawn over the grid (pixel rectangles after the
  grid draws, with a slight dark drop shadow), centred, about 26×44 px per
  digit, `MM:SS`. No ghost (unlit) segments; they read as dark blocks on the
  water.
- *My call:* tidy the 1s so that `11:24` doesn't look gappy (a real
  seven-segment 1 sits on the right of its slot).
- A small text label above the digits, and a hint line below when needed.
- Colours by phase:

| Phase | Digits | Label | Hint below |
|---|---|---|---|
| focus | warm yellow | `FOCUS` | — |
| short break | teal | `BREAK` | — |
| long break | pale rain-blue | `LONG BREAK` | — |
| waiting | warm yellow | `SPRINT n OF 4` | `press ENTER to begin` |
| paused | phase colour, dimmed, slowly blinking | `PAUSED` | — |

(The short-break mockup shows a key-hint line under the digits; *my call:*
drop it, so keys are not shown during normal use. The restart hint above is
the exception.)

**The koi (the sprint clock)**

- A classic ASCII fish, `<o)))><`: an orange body with a couple of cream
  patches, a dark eye, fins either side just behind the head, a forked tail.
  It faces the way it swims, horizontally or vertically (`mockup-focus-lcd.png`
  and `mockup-short-break.png`).
- It swims a clockwise elliptical lap around the middle, starting at 12
  o'clock, and completes exactly one lap per focus sprint, however long the
  sprint is set. Its place on the lap is always the true progress.
- A wake of `o ~ .` marks the part of the lap already swum, brighter near the
  koi and fading toward 12 o'clock. Keep the lap's band clear of the
  background ripple marks so the wake reads.
- It must look alive although it barely moves: the tail flicks, it wiggles and
  drifts a little around its true spot, and now and then a bubble rises.
- Paused: the water keeps moving, the koi holds still.

**The lotuses (the session clock)**

- Corners not reached yet: a closed bud.
- The current sprint's corner: the bud opens in stages as the sprint runs (the
  mockup has bud, two opening stages and bloom; the builder may add stages).
- Sprint finished: it snaps into full bloom, a pink star of petals with a
  yellow centre, with the chime.
- After the long break, all four close back to buds.

**Breaks**

- Short break: a light drizzle (sparse `'` and `,` with small splash rings),
  teal digits, the koi resting beside a pad (`mockup-short-break.png`).
- Long break: heavy rain (`/`, `|`, `'` streaks, many splashes), the pond
  darkens, and the koi dives: a dim moss-green shape low in the water
  (`mockup-long-break.png`).
- Waiting: the koi waits at 12 o'clock (`mockup-ready.png`).

**Frame rate and power**

ascii-scene runs at `system_clock_khz: 300000`. A timer may run for hours on
battery, so pick the lowest clock and frame rate that keep the water and koi
smooth.

## Testing

- Host tests for the timer, with a fake clock (cycle order, pause, skip,
  restart, length changes taking effect at the next phase, save/restore),
  following the pattern in `~/Projects/PicoDeck/picosurf` (`make test` under
  the system Lua and `lua32`).
- Simulator e2e: the app launches, each phase renders, the menu rows appear
  and their values persist.
- Part 1 gets its own e2e test in the picodeck repo.

## Left to the builder

Everything not settled above, including: the scene/timer interface; exact
colours, glyphs and animation timing; how the chime is synthesised and
mixed; exact option-list and label limits for `addMenuOption`; the save
format and interval; frame rate and clock.
