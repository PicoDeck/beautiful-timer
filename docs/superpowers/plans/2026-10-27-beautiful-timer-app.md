# Beautiful Timer (app) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Pomodoro timer app for PicoDeck whose koi-pond scene tells the time: a koi laps the pond once per sprint, the corner lotuses bloom one per sprint, and the breaks bring rain. It ends each stretch with a synthesised wind chime.

**Architecture:** Pure-Lua core modules with no `picocalc` at load time: timer state machine, confirm-press keys, settings, session store, LCD digit layout and chime phrase. Each is tested on the host under system Lua and `lua32`. A scene module draws the whole screen from a `view` table. `src/app.lua` wires input, timer, chime, settings, session and scene in the frame loop. Scenes live under `src/scenes/<name>/`, so a second scene is a new folder.

**Tech Stack:** Lua 5.4 on PicoDeck (`picocalc.chargrid`, `picocalc.display`, `picocalc.sound`, `picocalc.config`, `picocalc.fs`, `picocalc.json`), host tests in plain Lua (pattern from `~/Projects/PicoDeck/picosurf`), pytest E2E against the PicoDeck simulator with virtual time, Python 3 (stdlib only) for the bell sample.

**Spec:** `docs/superpowers/specs/2026-10-27-beautiful-timer-design.md` (with the images and `mockup.lua` next to it).

**Depends on:** the firmware plan `docs/superpowers/plans/2026-10-27-menu-option-firmware.md` (`picocalc.sys.addMenuOption`). Tasks 1-6 don't need it. Task 7's menu tests need a simulator built from that branch: set `PICODECK_SIM_BINARY` to the worktree's `build_sim/picodeck_simulator`.

## Global Constraints

- Repo `~/Projects/PicoDeck/beautiful-timer`, branch `main` (one commit so far: the design). Work on a feature branch or worktree per superpowers:using-git-worktrees.
- `app.json`: `{ "id": "net.picodeck.beautifultimer", "name": "Beautiful Timer", "description": "A Pomodoro timer in a koi pond at night", "version": "0.1.0", "author": "PicoDeck", "category": "tools", "requirements": ["audio"] }`.
- Font: Spleen 5x8 (`spleen-5x8.pfn`, `LICENSE-spleen.txt` copied from `~/Projects/PicoDeck/ascii-scene`) → a 64×40 grid on 320×320.
- Four sprints per session; short break after sprints 1-3, long break after 4; the next sprint never starts by itself.
- Menu rows and options (exact):
  - `Focus`: 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 75, 90 min, default 25.
  - `Short break`: 3, 4, 5, 6, 7, 8, 10, 15 min, default 5.
  - `Long break`: 10, 15, 20, 25, 30, 45, 60 min, default 15.
  - `On exit`: End session / Pause, default End session.

  Option strings are `"<n> min"`.
- A changed length applies from the next focus or break. In waiting, the digits show the new focus length at once.
- Keys: Enter begins, pauses and resumes. S skips. R restarts. Esc leaves. S and R always need a second press within 2000 ms. Esc needs one only when `On exit` is End session and a session is in progress. A held key's repeat events never count as a press.
- Hint copy (exact): `press S again to skip`, `press R again to restart`, `press ESC again to end the session`. Waiting hint: `press ENTER to begin`.
- Labels (exact): `FOCUS`, `BREAK`, `LONG BREAK`, `SPRINT n OF 4`, `PAUSED`.
- The digits are `MM:SS`, rounded up to the whole second. They read `25:00` at the start of a 25-minute sprint, and `00:00` only once the phase is over.
- A skipped sprint still blooms. Skips are silent.
- Chime: a long phrase (~3-4 s of ringing) at the end of a sprint, a short one (about half that) at the end of a break. Fixed gentle level; no volume setting. Strikes are played at once (`playAt` ignores `when`) and staggered by the app; mono, no panning.
- Fallback: if `picocalc.sys.addMenuOption` is nil, run with the defaults and show one toast `Update PicoDeck to change timer lengths`.
- Screen: call `picocalc.sys.resetIdleTimer()` at least every 10 s in every phase.
- Times are integer milliseconds from `picocalc.sys.getTimeMs()`. Only differences of them ever become floats (Review Focus 1).
- Testability: the app logs `BT:` lines with `picocalc.sys.log` (formats in Task 7). E2E tests read them.

## Review Focus

1. **Long uptime.** `getTimeMs()` exceeds 2^24 ms (4.6 h) on a desk that's been on all day, and it wraps negative after 24.8 days. Floats then lose milliseconds, and naive comparisons break across the wrap. Expected: the timer is exact either way. Pinned in Task 1 (`test_exact_after_float_range`, `test_crosses_the_32bit_wrap`, run under `lua32`).
2. **A gap longer than the phase.** The system menu stays open (the app is frozen) or a frame stalls past the end of a phase, or past the next one too. Expected: each phase ends at its true time, the next starts from that time (not from "now"), it stops at waiting, and one chime plays (the latest). Pinned in Task 1 (`test_gap_crosses_focus_and_break`) and Task 7 (`chime_for`).
3. **Corrupt or stale saved files.** A power cut mid-write, a hand-edited `config.json`, or a session from an older version. Expected: bad settings fall back to defaults per key, and a bad session means a fresh start. Never an error screen. Pinned in Task 2.
4. **A held S or R.** Letters auto-repeat as fresh presses on this keyboard. Expected: holding S shows the hint once and never confirms itself. Pinned in Task 2 (`test_repeat_events_are_ignored`).
5. **The clock text at phase edges.** Expected: `25:00` before the first second has passed, `00:01` in the last second, `90:00` for the longest focus. Pinned in Task 1 (`test_clock_text`).

---

### Task 1: Repo scaffold, host test harness, timer state machine

**Files:**
- Create: `Makefile`, `tests/run.lua`, `tests/t.lua`, `tools/build_lua32.sh` (copy from `~/Projects/PicoDeck/picosurf`; keep `make test`, `make test-host`, `make test-lua32`, `make e2e`, `make clean`), `.gitignore` (`build/`, `__pycache__/`, `.superpowers/`)
- Create: `src/timer.lua`
- Test: `tests/test_timer.lua`

**Interfaces:**
- Produces `src/timer.lua`:
  - `Timer.new(lengths) -> timer`. `lengths = { focus = minutes, short = minutes, long = minutes }`.
  - `timer:set_lengths(lengths)`
  - `timer:enter(now) -> events`: waiting → focus; running → paused; paused → resumed.
  - `timer:skip(now) -> events`
  - `timer:restart(now) -> events`
  - `timer:update(now) -> events`
  - `timer:view(now) -> { phase = "waiting"|"focus"|"short"|"long", paused = bool, sprint = 1..4, bloomed = 0..4, progress = 0..1, remaining_ms = int, length_ms = int }`
  - `timer:in_progress() -> bool`: false only in waiting with `sprint == 1` and `bloomed == 0`.
  - `timer:snapshot(now) -> { v = 1, phase, sprint, bloomed, elapsed_ms, length_ms }`
  - `Timer.restore(snap, lengths) -> timer | nil, err`
  - `Timer.clock_text(remaining_ms) -> "MM:SS"`
- Events are tables:
  - `{ type = "began" }`, `{ type = "paused" }`, `{ type = "resumed" }`, `{ type = "restarted" }`
  - `{ type = "focus_done", sprint = n, skipped = bool }`
  - `{ type = "break_done", long = bool, skipped = bool }`
- `sprint` is the running or next focus sprint. In a break after sprint k, `sprint == k == bloomed`. When the long break ends: `break_done{long=true}`, then `sprint = 1`, `bloomed = 0`, phase waiting.
- In waiting, `length_ms` is the current focus length and `remaining_ms == length_ms`.
- Restored focus and break phases come back paused. A restored waiting phase stays waiting.

- [ ] **Step 1: Scaffold and check the harness runs**

Copy the four harness files from picosurf, then write `tests/test_timer.lua` returning `{}`.
Run: `make test`
Expected: `0 passed, 0 failed (Lua 5.4, 64-bit numbers)` then the same with `32-bit` (first run builds `build/lua32`).

- [ ] **Step 2: Write the failing tests in `tests/test_timer.lua`**

```lua
local T = require("tests.t")
local Timer = require("src.timer")
local MIN = 60000
local L = { focus = 25, short = 5, long = 15 }
local function types(evs) local o = {} for i, e in ipairs(evs) do o[i] = e.type end return table.concat(o, ",") end

return {
  test_starts_waiting_for_sprint_1 = function()
    local t = Timer.new(L); local v = t:view(0)
    T.eq(v.phase, "waiting"); T.eq(v.sprint, 1); T.eq(v.bloomed, 0); T.eq(v.remaining_ms, 25 * MIN); T.eq(t:in_progress(), false)
  end,
  test_enter_begins_then_pauses_then_resumes = function()
    local t = Timer.new(L)
    T.eq(types(t:enter(1000)), "began")
    T.eq(t:view(1000 + 60000).remaining_ms, 24 * MIN)
    T.eq(types(t:enter(61000)), "paused")
    T.eq(t:view(999999).remaining_ms, 24 * MIN, "paused time does not run")
    T.eq(types(t:enter(999999)), "resumed")
    T.eq(t:view(999999 + MIN).remaining_ms, 23 * MIN)
  end,
  test_full_cycle = function()
    local t, now = Timer.new(L), 0
    for k = 1, 4 do
      t:enter(now); now = now + 25 * MIN
      local evs = t:update(now)
      T.eq(evs[1].type, "focus_done"); T.eq(evs[1].sprint, k); T.eq(evs[1].skipped, false)
      local v = t:view(now); T.eq(v.bloomed, k)
      T.eq(v.phase, k < 4 and "short" or "long")
      now = now + (k < 4 and 5 or 15) * MIN
      evs = t:update(now)
      T.eq(evs[1].type, "break_done"); T.eq(evs[1].long, k == 4)
      v = t:view(now); T.eq(v.phase, "waiting")
      T.eq(v.sprint, k < 4 and k + 1 or 1); T.eq(v.bloomed, k < 4 and k or 0)
    end
    T.eq(t:in_progress(), false)
  end,
  test_gap_crosses_focus_and_break = function()
    local t = Timer.new(L); t:enter(0)
    local evs = t:update(40 * MIN)              -- focus ended at 25, break at 30
    T.eq(types(evs), "focus_done,break_done")
    local v = t:view(40 * MIN); T.eq(v.phase, "waiting"); T.eq(v.sprint, 2)
  end,
  test_break_starts_when_focus_ended_not_now = function()
    local t = Timer.new(L); t:enter(0); t:update(27 * MIN)
    T.eq(t:view(27 * MIN).remaining_ms, 3 * MIN)
  end,
  test_skip = function()
    local t = Timer.new(L)
    T.eq(#t:skip(0), 0, "nothing to skip while waiting")
    t:enter(0)
    local evs = t:skip(MIN); T.eq(evs[1].type, "focus_done"); T.eq(evs[1].skipped, true)
    local v = t:view(MIN); T.eq(v.phase, "short"); T.eq(v.bloomed, 1); T.eq(v.remaining_ms, 5 * MIN)
    evs = t:skip(2 * MIN); T.eq(evs[1].type, "break_done"); T.eq(evs[1].skipped, true)
    T.eq(t:view(2 * MIN).phase, "waiting")
  end,
  test_skip_while_paused_runs_the_break = function()
    local t = Timer.new(L); t:enter(0); t:enter(MIN); t:skip(2 * MIN)
    local v = t:view(3 * MIN); T.eq(v.paused, false); T.eq(v.remaining_ms, 4 * MIN)
  end,
  test_restart = function()
    local t = Timer.new(L); t:enter(0); t:update(30 * MIN); t:enter(30 * MIN)
    T.eq(types(t:restart(31 * MIN)), "restarted")
    local v = t:view(31 * MIN); T.eq(v.phase, "waiting"); T.eq(v.sprint, 1); T.eq(v.bloomed, 0)
  end,
  test_lengths_apply_from_the_next_phase = function()
    local t = Timer.new(L); t:enter(0)
    t:set_lengths({ focus = 50, short = 10, long = 30 })
    T.eq(t:view(0).remaining_ms, 25 * MIN, "running focus unchanged")
    t:update(25 * MIN); T.eq(t:view(25 * MIN).remaining_ms, 10 * MIN, "break uses the new length")
  end,
  test_waiting_shows_new_focus_length_at_once = function()
    local t = Timer.new(L); t:set_lengths({ focus = 50, short = 5, long = 15 })
    T.eq(t:view(0).remaining_ms, 50 * MIN)
  end,
  test_in_progress = function()
    local t = Timer.new(L); t:enter(0); T.eq(t:in_progress(), true)
    t:update(30 * MIN); T.eq(t:in_progress(), true, "waiting for sprint 2 is still a session")
  end,
  test_snapshot_restore_comes_back_paused = function()
    local t = Timer.new(L); t:enter(0); t:update(30 * MIN); t:enter(30 * MIN); t:update(40 * MIN)
    local snap = t:snapshot(40 * MIN)
    local r = assert(Timer.restore(snap, L)); local v = r:view(123)
    T.eq(v.phase, "focus"); T.eq(v.sprint, 2); T.eq(v.bloomed, 1); T.eq(v.paused, true); T.eq(v.remaining_ms, 15 * MIN)
    T.eq(types(r:enter(5000)), "resumed"); T.eq(r:view(5000 + MIN).remaining_ms, 14 * MIN)
  end,
  test_restore_rejects_bad_snapshots = function()
    for _, bad in ipairs({ {}, { v = 2 }, { v = 1, phase = "nap", sprint = 1, bloomed = 0, elapsed_ms = 0, length_ms = 1 },
        { v = 1, phase = "focus", sprint = 5, bloomed = 4, elapsed_ms = 0, length_ms = MIN },
        { v = 1, phase = "focus", sprint = 2, bloomed = 0, elapsed_ms = 0, length_ms = MIN },
        { v = 1, phase = "short", sprint = 1, bloomed = 1, elapsed_ms = 2 * MIN, length_ms = MIN },
        { v = 1, phase = "long", sprint = 3, bloomed = 3, elapsed_ms = 0, length_ms = MIN } }) do
      T.eq(Timer.restore(bad, L), nil)
    end
  end,
  test_exact_after_float_range = function()
    local t, s = Timer.new(L), (1 << 25) + 7     -- beyond 2^24 ms
    t:enter(s); T.eq(t:view(s + 1).remaining_ms, 25 * MIN - 1)
  end,
  test_crosses_the_32bit_wrap = function()
    local t, s = Timer.new(L), 2147483647 - 1000  -- getTimeMs wraps negative on the device
    t:enter(s)
    local now = s + 61000                          -- wraps under lua32
    if math.maxinteger == 2147483647 then T.ok(now < 0) end
    T.eq(t:view(now).remaining_ms, 25 * MIN - 61000)
  end,
  test_clock_text = function()
    T.eq(Timer.clock_text(25 * MIN), "25:00"); T.eq(Timer.clock_text(25 * MIN - 1), "25:00")
    T.eq(Timer.clock_text(25 * MIN - 1000), "24:59"); T.eq(Timer.clock_text(1), "00:01")
    T.eq(Timer.clock_text(0), "00:00"); T.eq(Timer.clock_text(90 * MIN), "90:00")
  end,
}
```

- [ ] **Step 3: Run to verify they fail**

Run: `make test`
Expected: FAIL, `module 'src.timer' not found`.

- [ ] **Step 4: Implement `src/timer.lua`**

State: `phase, paused, sprint, bloomed, start_ms` (when running), `elapsed_ms` (when paused), `length_ms` (fixed when the phase starts), `lengths` in ms.
- Elapsed is `now - start_ms` in integer arithmetic. Under lua32 the subtraction wraps correctly across 2^31.
- `progress = elapsed / length_ms` is the only float, clamped to [0, 1].
- `update` loops while running and `elapsed >= length_ms`. Each pass ends the phase, appends its event, and starts the next phase at `start_ms + length_ms`. The loop stops at waiting.
- `clock_text` uses `(ms + 999) // 1000`.
- `restore` checks the consistency rules the bad-snapshot test encodes:
  - focus: `bloomed == sprint - 1`
  - short: `bloomed == sprint` and `sprint <= 3`
  - long: `sprint == bloomed == 4`
  - waiting: `bloomed == sprint - 1`
  - always: `0 <= elapsed_ms <= length_ms`, `length_ms > 0`, all integers.

- [ ] **Step 5: Run to verify they pass**

Run: `make test`
Expected: `16 passed, 0 failed` under both Luas.

- [ ] **Step 6: Commit**

```bash
git add Makefile .gitignore tests/run.lua tests/t.lua tools/build_lua32.sh src/timer.lua tests/test_timer.lua
git commit -m "feat: timer state machine with host test harness"
```

---

### Task 2: Settings, session store, confirm-press keys

**Files:**
- Create: `src/settings.lua`, `src/session.lua`, `src/keys.lua`, `tests/fakes.lua`
- Test: `tests/test_settings.lua`, `tests/test_session.lua`, `tests/test_keys.lua`

**Interfaces:**
- Consumes: `Timer` snapshot shape (Task 1). `Session` stores it opaquely; `Timer.restore` validates it.
- Produces `src/settings.lua`:
  - `Settings.ROWS`: an array in menu order. Each row is `{ key, label, choices = {strings}, values = {values}, default }`. Keys: `focus`, `short`, `long`, `on_exit`.
    - `values` are minutes (integers) for the lengths and `"end"`/`"pause"` for `on_exit`.
    - `choices` are the menu strings: `"25 min"`, `"End session"`, `"Pause"`.
  - `Settings.load(config) -> s`. `config` has `get(key)`; config keys are `focus_min`, `short_min`, `long_min`, `on_exit`. A value not in its row's `values` gives that row's default.
  - `Settings.save(config, s)`: calls `config.set` for each key, then `config.save()`.
  - `Settings.lengths(s) -> { focus, short, long }`
  - `Settings.register(sys, s, on_change) -> bool`. It returns false, registering nothing, when `sys.addMenuOption` is nil. Otherwise it adds the four rows in order, and each row's callback calls `on_change(key, value)`.
- Produces `src/session.lua`:
  - `Session.new(fs, json, path) -> store`
  - `store:save(snap) -> bool`
  - `store:load() -> snap | nil`: nil when missing, unreadable or undecodable.
  - `store:clear()`
- Produces `src/keys.lua`:
  - `Keys.action_for(ev, btn) -> "enter"|"skip"|"restart"|"exit"|nil`
    - `btn = { ENTER = n, ESC = n }`.
    - Only `ev.type == "down"` with `not ev["repeat"]` counts.
    - Enter and Esc match by `ev.button`. Skip is `ev.key` 115 or 83 (`s`/`S`); restart is 114 or 82 (`r`/`R`).
  - `Keys.new(window_ms) -> confirm`
  - `confirm:press(action, now, needs_confirm) -> bool`: true means act now; false means it was armed by this first press. A press of a different action re-arms for that action.
  - `confirm:armed(now) -> action | nil`
  - `confirm:cancel()`
  - `Keys.HINT = { skip = "press S again to skip", restart = "press R again to restart", exit = "press ESC again to end the session" }`

- [ ] **Step 1: Write the failing tests**

`tests/test_settings.lua`: a fake config, `{ store = {}, get = function(k) return store[k] end, set = …, save = function() saved = saved + 1 end }`, and a fake `sys` that records `addMenuOption(label, options, current, cb)` calls.

```lua
test_defaults_when_empty: Settings.load(fake{}) == { focus = 25, short = 5, long = 15, on_exit = "end" }
test_bad_values_fall_back_per_key: load(fake{ focus_min = 26, short_min = "x", long_min = 60, on_exit = "nap" })
    -> focus 25, short 5, long 60, on_exit "end"
test_save_round_trip: save then load gives the same table; config.save called once
test_register_rows_in_order: labels {"Focus","Short break","Long break","On exit"};
    Focus options[1] == "10 min", #options == 13, current == "25 min"; On exit options == {"End session","Pause"}
test_register_callback_parses: calling the Focus row's cb("30 min", 5) -> on_change("focus", 30);
    On exit cb("Pause", 2) -> on_change("on_exit", "pause")
test_register_without_addMenuOption: Settings.register({}, s, f) == false
```

`tests/fakes.lua` (new) provides `fakes.fs()` and `fakes.json()`.
- `fakes.fs()` keeps a table of path → string, with `open(path, mode)`, `write(h, s)`, `close(h)`, `readFile(path)`, `exists(path)` and `delete(path)`: `picocalc.fs`'s names and argument order.
- `fakes.json()`: `encode(t)` stores a deep copy under a fresh token string and returns the token; `decode(s)` returns a copy for a known token and raises `bad json` for any other string.

`tests/test_session.lua` uses both:

```lua
test_save_load_round_trip: save({v=1, phase="focus", sprint=2, bloomed=1, elapsed_ms=600000, length_ms=1500000}) then load() equals it
test_missing_is_nil: load() == nil with no file
test_corrupt_is_nil: file content '{"v":1,"phase":' -> load() == nil (decode raising is caught)
test_clear_removes: save, clear, load() == nil
```

`tests/test_keys.lua`:

```lua
local BTN = { ENTER = 1, ESC = 2 }
test_action_for: down+button ENTER -> "enter"; down+button ESC -> "exit"; down key 115 -> "skip"; key 82 -> "restart";
    up events -> nil; char events -> nil; key 120 -> nil
test_repeat_events_are_ignored: { type = "down", key = 115, ["repeat"] = true } -> nil
test_confirm_needs_second_press_in_window:
    c = Keys.new(2000); c:press("skip", 0, true) == false; c:armed(100) == "skip"; c:press("skip", 1500, true) == true; c:armed(1600) == nil
test_confirm_window_expires: press at 0 -> false; press at 2500 -> false (re-armed); armed(2600) == "skip"
test_other_action_rearms: press("skip",0,true); press("restart",100,true) == false; armed(200) == "restart"
test_no_confirm_acts_at_once: press("exit", 0, false) == true
```

- [ ] **Step 2: Run to verify they fail**

Run: `make test`
Expected: FAIL, modules not found.

- [ ] **Step 3: Implement the three modules**

`session.lua` wraps decode in `pcall`. It writes the file with `fs.open(path, "w")`, `fs.write` and `fs.close`. `settings.lua` builds `choices` as `n .. " min"`.

- [ ] **Step 4: Run to verify they pass**

Run: `make test`
Expected: all pass under both Luas.

- [ ] **Step 5: Commit**

```bash
git add src/settings.lua src/session.lua src/keys.lua tests/test_settings.lua tests/test_session.lua tests/test_keys.lua tests/fakes.lua
git commit -m "feat: settings rows, session store and confirm-press keys"
```

---

### Task 3: LCD digit widget

**Files:**
- Create: `src/lcd.lua`
- Test: `tests/test_lcd.lua`

**Interfaces:**
- Produces:
  - `Lcd.DIGIT_W, Lcd.DIGIT_H, Lcd.SEG, Lcd.GAP, Lcd.COLON_W` = 26, 44, 5, 6, 10.
  - `Lcd.width(text) -> px`
  - `Lcd.rects(text, x, y) -> { {x, y, w, h}, ... }`: the lit segments, left edge at `x`.
  - `Lcd.draw(display, text, cx, y, color, shadow)`: centred on `cx`. Each lit rect is drawn first at (+1, +2) in `shadow`, then in `color`. It uses `display.fillRect`.
- Geometry: take it from `timer_lcd` in `docs/superpowers/specs/2026-10-27-beautiful-timer/mockup.lua`. No ghost segments.
- The colon is two 5×5 squares at y+12 and y+28, inset 2 px.
- Tidy 1s: a `1` draws its b and c segments at `x + (DIGIT_W - SEG) // 2`.

- [ ] **Step 1: Write the failing tests**

```lua
test_width: Lcd.width("25:00") == 132; Lcd.width("1") == 26
test_eight_has_seven_segments: #Lcd.rects("8", 0, 0) == 7
test_one_is_centred: rects("1", 0, 0) has 2 rects, both x == 10
test_colon: rects(":", 0, 0) == two 5x5 rects at y 12 and 28
test_advance: rects("88", 0, 0) second digit's leftmost x == 32
test_draw_calls_shadow_then_colour: fake display records fillRect(x, y, w, h, c) calls;
    Lcd.draw(fake, "1", 160, 0, 7, 9) -> 4 calls with colours 9, 7, 9, 7 (each rect: shadow at +1,+2, then colour);
    the colour rects have x == 160 - 13 + 10 == 157
```

- [ ] **Step 2: Run to verify they fail** — `make test` → FAIL, module missing.
- [ ] **Step 3: Implement `src/lcd.lua`.**
- [ ] **Step 4: Run to verify they pass** — `make test` → all pass.
- [ ] **Step 5: Commit** — `git add src/lcd.lua tests/test_lcd.lua && git commit -m "feat: seven-segment LCD digit widget"`

---

### Task 4: Wind chime (bell sample and phrase)

**Files:**
- Create: `tools/make_bell.py`, `assets/bell.wav` (generated, committed), `src/chime.lua`
- Test: `tests/test_chime.lua`

**Interfaces:**
- Produces:
  - `Chime.SCALE = { 1, 9/8, 5/4, 3/2, 5/3, 2 }`
  - `Chime.VOL_MIN, Chime.VOL_MAX = 28, 45`
  - `Chime.phrase(kind, rnd) -> { { at_ms = int, rate = number, vol = int }, ... }`. `kind` is `"long"` or `"short"`; `rnd()` returns a value in [0, 1).
  - `Chime.new(sample, rnd) -> chime`. `sample` has `:playAt(when, vol, rightvol, rate)`.
  - `chime:play(kind, now) -> phrase`: replaces a phrase in progress and returns the strikes it scheduled.
  - `chime:update(now)`: plays every due strike, as `sample:playAt(0, vol, 0, rate)`.
- `make_bell.py` (stdlib `wave`, `struct`, `math`): `python3 tools/make_bell.py assets/bell.wav`.
  - Format: 16000 Hz, 16-bit, mono, 2.0 s, i.e. 64,000 data bytes (under the 64 KB sample limit).
  - Sound: f0 = 784 Hz with partials at 1, 2.76 and 5.40 × f0, amplitudes 1, 0.45 and 0.2, decays (τ) 0.9 s, 0.45 s and 0.2 s, a 5 ms linear attack, and a peak of 0.7 full scale.
  - The output is deterministic (no randomness).

- [ ] **Step 1: Write the failing tests**

```lua
local function seq(...) local v, i = { ... }, 0 return function() i = i % #v + 1 return v[i] end end
test_long_phrase_shape: p = Chime.phrase("long", seq(0.1, 0.7, 0.3, 0.9, 0.5))
    #p == 6; p[1].at_ms == 0; p[#p].at_ms <= 2600; every gap in [250, 700]
test_short_phrase_is_about_half: #p == 3; p[#p].at_ms <= 1300
test_rates_from_scale_no_repeats: every rate is in Chime.SCALE; p[i].rate ~= p[i-1].rate
test_volumes_gentle: every vol in [Chime.VOL_MIN, Chime.VOL_MAX]
test_update_plays_due_strikes_once: fake sample records playAt calls; p = c:play("short", 1000);
    c:update(1000) -> 1 call (when 0, rightvol 0, rate p[1].rate); c:update(1000 + p[2].at_ms) -> 2 calls total; update again same time -> still 2
test_play_replaces_phrase: play("long", 0); update(0); play("short", 100); update(100) -> next strike is the short phrase's first
test_bell_wav_header: read assets/bell.wav with io.open: "RIFF", "WAVE", fmt PCM(1), channels 1, rate 16000, bits 16, data size <= 65536
```

- [ ] **Step 2: Run to verify they fail** — `make test` → FAIL.
- [ ] **Step 3: Implement**

Write `make_bell.py`, run it, and commit the WAV. Then write `src/chime.lua`. The phrase picks rates by drawing from `SCALE` without repeating the previous one; gaps come from `250 + rnd() * 450`.

- [ ] **Step 4: Run to verify they pass** — `make test` → all pass.
- [ ] **Step 5: Commit** — `git add tools/make_bell.py assets/bell.wav src/chime.lua tests/test_chime.lua && git commit -m "feat: synthesised wind chime"`

---

### Task 5: Koi scene I: pond, lotuses, frogs, timer text, scene harness

**Files:**
- Create: `src/scenes/koi/scene.lua`, `src/scenes/koi/pond.lua`, `src/scenes/koi/lotus.lua`, `src/scenes/koi/frogs.lua`
- Create: `spleen-5x8.pfn`, `LICENSE-spleen.txt` (from `~/Projects/PicoDeck/ascii-scene`)
- Create: `tests/e2e/conftest.py`, `tests/e2e/scene_fixture/main.lua`, `tests/e2e/test_scene.py`
- Test: `tests/test_lotus.lua`

**Interfaces:**
- Consumes:
  - `timer:view()` shape (Task 1), plus `view.hint` (string or nil, set by the app).
  - `Lcd.draw` (Task 3) and `Timer.clock_text` (Task 1).
- Produces:
  - `Pond.new(grid, pc) -> pond`, with:
    - `pond.col(ramp, level) -> palette index`: a plain function, `level` in 0-1. Fish and weather take it as `col`.
    - `pond:draw(t_s, dim)`: blits the base and runs the shader.
    - `pond.corners`: four `{x, y}` cell centres, in sprint order.
  - `Scene.new(pc, app_dir) -> scene`
  - `scene:frame(view, t_s, dt_s)`: draws the whole screen (grid, then digits, label and hint) and does not flush.
  - `scene:event(ev, view)`: ignored in this task; Task 6 fills it.
- Every scene in `src/scenes/<name>/scene.lua` has this interface; the app requires `"src.scenes." .. name .. ".scene"`.
- `Lotus.stage(progress) -> 0|1|2`, the bud stages while a sprint runs, at thresholds 1/3 and 2/3. 3 is the bloom (bloomed corners).
- Corners for sprints 1-4 are top-left, top-right, bottom-right and bottom-left.

What to build: port the look from `mockup.lua` and the approved `mockup-*.png`.
- `pond.lua`: the ramps, the base build that leaves the middle clear and the lap band (`tr` in 0.8..1.25) free of ripple marks, the shader, and the corner and scattered pads.
- `lotus.lua`: the art and colours for bud, stages 1-2 and bloom, by corner.
- `frogs.lua`: a few frogs hopping between pads. Adapt `pond_hop`, `pond_ring` and the frog sprites from `~/Projects/PicoDeck/ascii-scene/main.lua` (lines 1024-1146).
- `scene.lua`: the grid, palette, font and render order.
  - Label row 13, digits at y 124 centred on x 160, hint row 23.
  - Label and digit colours by phase, per the spec's table. Focus and waiting: digits `rgb(242,226,122)`. Short break: `rgb(140,226,228)`. Long break: `rgb(176,206,222)`. Paused: the phase colour at about 50%, blinking with a 1.6 s period.
  - Label text: `FOCUS`, `BREAK`, `LONG BREAK`, `SPRINT n OF 4` (waiting) or `PAUSED`.
  - Hint: `view.hint`, else `press ENTER to begin` in waiting, else none.

E2E harness:
- `conftest.py`: modelled on `picosurf/tests/e2e/conftest.py`. Its `stage_app` copies `app.json`, `main.lua`, `src`, `assets`, `spleen-5x8.pfn` and `LICENSE-spleen.txt`. A `sim` fixture uses `PicodeckSimulator(binary_path=os.environ.get("PICODECK_SIM_BINARY"), sd_card_path=..., test_mode=True, virtual_time=True)` and can stage `scene_fixture/main.lua` as the app's `main.lua` in place of the real one.
- The fixture app: it reads the view from `/data/net.picodeck.beautifultimer/view.json` (via `picocalc.json`) on start and whenever Enter is pressed, renders it every frame with `t` from `getTimeMs`, logs `SCENE:READY` after the first flush, and leaves on Esc.

- [ ] **Step 1: Write the failing tests**

`tests/test_lotus.lua`: `Lotus.stage(0) == 0`, `stage(0.34) == 1`, `stage(0.67) == 2`, `stage(1) == 2`.

`tests/e2e/test_scene.py` writes a view, launches, waits for `SCENE:READY`, then checks screenshot pixels. It allows ±40 per channel, as `test_menu_restore.py` does, and saves every screenshot to `tests/e2e/out/<test>.png` for a human look.
- `test_focus_digits_are_yellow`: view `{phase="focus", paused=false, sprint=3, bloomed=2, progress=0.544, remaining_ms=684000, length_ms=1500000}`. The pixel at (106, 133) is near (242, 226, 122). That is inside the first `1`'s upper segment: the digits start at x 94 and the tidied `1` sits at x 104-108, y 125-142.
- `test_bloomed_corners_are_pink`: same view. Within ±12 px of the top-left and top-right pad centres (cells (7,5) and (57,5) → px (37,44) and (287,44)) there is a pixel with R > 180, G < 140, B > 120. The bottom-left corner has none.
- `test_short_break_digits_are_teal`: phase short, `remaining_ms=192000` (`03:12`). The pixel at (106, 126), inside the `0`'s top segment, is near (140, 226, 228).
- `test_waiting_has_no_paused_dim`: phase waiting. The digits are full yellow.

- [ ] **Step 2: Run to verify they fail**

Run: `make test` (lotus FAIL) and `make e2e` (FAIL: no scene module).

- [ ] **Step 3: Implement the four scene files and the fixture.**

- [ ] **Step 4: Run to verify they pass**

Run: `make test && make e2e`
Expected: all pass. Open `tests/e2e/out/*.png` and compare them with `mockup-focus-lcd.png` and `mockup-short-break.png`. They should read as the same scene (the koi and rain come in Task 6).

- [ ] **Step 5: Commit** — `git add src/scenes spleen-5x8.pfn LICENSE-spleen.txt tests/e2e tests/test_lotus.lua && git commit -m "feat: koi pond scene: pond, lotuses, frogs, timer text"` (add `tests/e2e/out/` to `.gitignore`).

---

### Task 6: Koi scene II: the koi, its wake, weather, transitions

**Files:**
- Create: `src/scenes/koi/fish.lua`, `src/scenes/koi/weather.lua`
- Modify: `src/scenes/koi/scene.lua` (render koi and weather; `scene:event`)
- Test: `tests/test_fish.lua`, `tests/e2e/test_scene.py`

**Interfaces:**
- Consumes: Task 5's scene and pond. Timer events (Task 1) through `scene:event(ev, view)`.
- Produces:
  - `Fish.CX, Fish.CY, Fish.RX, Fish.RY` = 32, 19.5, 23, 13.2 (cells).
  - `Fish.angle(progress) -> radians`: `-pi/2 + 2*pi*progress`.
  - `Fish.at(progress) -> x, y` in cells.
  - `Fish.facing(progress) -> "left"|"right"|"up"|"down"`: the direction of clockwise travel there.
  - `Fish.draw(grid, col, progress, t_s, opts)`, with `opts = { resting = bool, dived = bool }`.
  - `Weather.draw(grid, col, kind, t_s)`, where `kind` is `"drizzle"` or `"rain"`.

Behaviour (spec, "The koi" and "Breaks"). Port the fish and wake from `mockup.lua` (`koi`, `wake`), and add life:
- Focus: the koi's true spot is `Fish.at(view.progress)`.
  - Drawn wiggle and drift are at most 1.5 cells from it, using `t_s`-driven sines.
  - The tail glyph flicks: alternate the two tail glyphs every ~0.4 s.
  - A bubble `o` rises from beside the head every 4-9 s and fades over ~1.5 s.
  - The wake covers the swum arc, from 12 o'clock to just behind the koi, brighter near the koi.
- Paused: the koi is still (no wiggle, drift or bubbles). The water still moves.
- Waiting: the koi waits at progress 0 with gentle idle motion.
- Short break: drizzle. The koi rests beside the pad nearest 3 o'clock with idle motion and no wake.
- Long break: rain. The pond darkens (shader `dim` uniform 0.09). The koi has dived: a dim moss shape near (28, 30) that drifts slowly.
- Transitions via `scene:event`:
  - `focus_done`: that corner's lotus snaps from its stage to bloom, with a brief bright flash on the flower for ~0.5 s.
  - `break_done` with `long = true`: all four close back to buds over ~1 s.
  - `restarted`: all four close at once.
- Frame-rate independence: every animation reads `t_s`/`dt_s`, never a frame count.

- [ ] **Step 1: Write the failing tests**

`tests/test_fish.lua`:

```lua
test_lap_starts_at_12: x, y = Fish.at(0) -> near(x, 32), near(y, 19.5 - 13.2)
test_quarter_is_3_oclock: Fish.at(0.25) -> near(x, 55), near(y, 19.5)
test_half_is_6_oclock: Fish.at(0.5) -> near(y, 32.7)
test_facing: facing(0) == "right"; facing(0.25) == "down"; facing(0.5) == "left"; facing(0.75) == "up"
```

Add to `tests/e2e/test_scene.py`:
- `test_koi_is_where_progress_says`: focus with progress 0.25. Within ±3 cells of cell (55, 19.5) (px (277, 156) ± (15, 24)) there is an orange pixel (R > 200, 60 < G < 160, B < 80), and none within ±3 cells of 12 o'clock.
- `test_long_break_has_rain_and_no_orange_koi`: the long phase has many pale rain pixels (B > 180, R > 130) spread across the screen and no orange koi pixels.
- `test_paused_koi_holds_still`: paused focus at progress 0.3. Use `sim.set_time_multiplier(0)` and `sim.step_time(...)` as in `~/Projects/PicoDeck/picodeck/tests/e2e/test_panels.py`. Take two screenshots 2 s apart (virtual). The orange pixels inside the koi's box are the same set.

- [ ] **Step 2: Run to verify they fail** — `make test` (fish FAIL) and `make e2e` (the new tests FAIL).
- [ ] **Step 3: Implement `fish.lua`, `weather.lua`, and the scene changes.**
- [ ] **Step 4: Run to verify they pass**

Run: `make test && make e2e`
Expected: all pass. Compare `tests/e2e/out/*.png` with all four `mockup-*.png` files.

- [ ] **Step 5: Commit** — `git add src/scenes/koi tests/test_fish.lua tests/e2e/test_scene.py && git commit -m "feat: koi, wake, weather and lotus transitions"`

---

### Task 7: The app: loop, input, chime, settings, leaving and resuming

**Files:**
- Create: `app.json`, `main.lua`, `src/app.lua`
- Test: `tests/test_app.lua` (pure helpers), `tests/e2e/test_app.py`

**Interfaces:**
- Consumes everything above:
  - `Timer`, `Settings`, `Session`, `Keys`, `Chime`
  - the scene, via `require("src.scenes.koi.scene")`. `App.SCENE = "koi"` is the one place to change it.
- Produces:
  - `App.new(pc, app_id, app_dir) -> app`, and `app:run()`, which returns when the app should exit.
  - Pure helpers exported for tests:
    - `App.chime_for(events) -> "long"|"short"|nil`: the kind for the last unskipped `focus_done`/`break_done`.
    - `App.needs_confirm(action, timer, settings) -> bool`: true for skip and restart; for exit, true only when `settings.on_exit == "end"` and `timer:in_progress()`.
- `main.lua`: the picosurf pattern (a `require` guard with `ui.splash`), then `App.new(picocalc, APP_ID, APP_DIR):run()`.
- Log lines (exact prefixes; tests depend on them):
  - `BT:READY phase=<p> paused=<bool> remaining=<ms>` after the first frame.
  - `BT:EVENT <type>` per timer event.
  - `BT:HINT <action>` when a confirm arms.
  - `BT:SET <key>=<value>` per settings change.
  - `BT:CHIME <kind>`
  - `BT:EXIT <end|pause>`
  - `BT:FALLBACK` when `addMenuOption` is missing.

Behaviour:
- **Start-up:**
  - Load the settings from `picocalc.config`.
  - The session file is `picocalc.fs.appPath("session.json")`. If `on_exit == "pause"`, `Timer.restore` the saved session, or start a new timer if that fails. If `on_exit == "end"`, clear any saved session and start a new timer.
  - `Settings.register(pc.sys, s, on_change)`. If it returns false, `pc.ui.toast("Update PicoDeck to change timer lengths")`.
  - Load `assets/bell.wav` with `pc.sound.sample(app_dir .. "/assets/bell.wav")`. If that fails, log it and run silently.
- **Each frame:**
  1. `input.update()`
  2. Drain `pollEvent` through `Keys.action_for`. A press of any other action cancels an armed confirm.
  3. Apply actions to the timer.
  4. `timer:update(now)`
  5. Pass events to `scene:event`. `chime:play(App.chime_for(evs))`. Save the session on events when `on_exit == "pause"`.
  6. Save the session every 60,000 ms while running and `on_exit == "pause"`.
  7. `chime:update(now)`
  8. The view gets `hint = Keys.HINT[confirm:armed(now)]`.
  9. `scene:frame`
  10. `display.flush()`
  11. `resetIdleTimer` every 5 s.
  12. Pace to ~30 fps with `sys.sleep(max(1, 33 - frame_ms))`.
- **Settings change** (`on_change`): `Settings.save`, then `timer:set_lengths(Settings.lengths(s))`. Switching to `on_exit = "pause"` saves a snapshot now; switching to `"end"` clears the file.
- **Exit:** on a confirmed (or confirm-free) exit, save the snapshot (`pause`) or clear the file (`end`), log `BT:EXIT`, and return.
- `app.json`: as in Global Constraints. No `system_clock_khz` (200 MHz default); the device check below decides.

- [ ] **Step 1: Write the failing tests**

`tests/test_app.lua` covers the pure helpers. The fake `pc` is only needed if `src/app.lua` touches it at load time, which it must not.

```lua
test_chime_for: {focus_done skipped=false} -> "long"; {break_done skipped=false} -> "short";
    {focus_done, break_done} -> "short" (last wins); {focus_done skipped=true} -> nil; {} -> nil
test_needs_confirm: skip/restart -> true; exit with on_exit "end" and in_progress -> true;
    exit with on_exit "end" and not in progress -> false; exit with on_exit "pause" -> false
```

`tests/e2e/test_app.py` uses the real `main.lua`, virtual time, and `PICODECK_SIM_BINARY` built with `addMenuOption`. If the log shows `BT:FALLBACK`, the menu tests skip and say the simulator needs the firmware branch.
- `test_launch_waits_for_sprint_1`: `BT:READY phase=waiting paused=false remaining=1500000`.
- `test_enter_then_25_minutes_blooms_and_chimes`:
  1. `keypress("enter")`, then `BT:EVENT began`.
  2. `set_time_multiplier(0)` and `step_time(25*60*1000)`, then a frame step.
  3. Expect `BT:EVENT focus_done`, `BT:CHIME long`.
  4. Screenshot: teal digits.
- `test_skip_needs_two_presses`: begin; one `s` gives `BT:HINT skip` and no `focus_done`; a second `s` gives `BT:EVENT focus_done` and no `BT:CHIME`.
- `test_esc_mid_session_needs_two_presses_and_ends`: begin; `esc` gives `BT:HINT exit`; `esc` gives `BT:EXIT end`. Relaunching gives `BT:READY phase=waiting`.
- `test_esc_with_nothing_in_progress_leaves_at_once`: `esc` gives `BT:EXIT end` at once.
- `test_menu_focus_row_changes_waiting_digits_and_persists`:
  1. Open the menu; Focus is the first row; `right`, then `esc`.
  2. Expect `BT:SET focus=30`. Screenshot: the pixel at (96, 155), in the first digit's lower-left segment (lit in `2`, dark in `3`), is no longer yellow. Check that it was yellow before the change.
  3. Exit; `/data/net.picodeck.beautifultimer/config.json` has `"focus_min": 30`.
- `test_pause_on_exit_resumes_paused`:
  1. Open the menu, go down 3 rows to On exit, `right`, `esc`; expect `BT:SET on_exit=pause`.
  2. `enter`, then `step_time(5*60*1000)`.
  3. A single `esc` gives `BT:EXIT pause`.
  4. Relaunch: `BT:READY phase=focus paused=true remaining=1200000`.
  5. `enter` gives `BT:EVENT resumed`.

- [ ] **Step 2: Run to verify they fail** — `make test` (app helpers FAIL), `make e2e` (test_app FAIL).
- [ ] **Step 3: Implement `app.json`, `main.lua`, `src/app.lua`.**
- [ ] **Step 4: Run to verify they pass**

Run: `make test && PICODECK_SIM_BINARY=<picodeck worktree>/build_sim/picodeck_simulator make e2e`
Expected: all pass.

- [ ] **Step 5: Commit** — `git add app.json main.lua src/app.lua tests/test_app.lua tests/e2e/test_app.py && git commit -m "feat: Beautiful Timer app loop, keys, chime, settings, resume"`

- [ ] **Step 6: Hand the device check to the user**

The user checks these on the PicoCalc (flashed with the firmware branch), and the results are recorded in the PR or commit notes:
- **Chime:** loudness at a normal wheel position, so `VOL_MIN`/`VOL_MAX` can be tuned.
- **Frame rate:** with Show FPS on. If the scene is below ~25 fps, set `system_clock_khz` to 250000 or 300000.
- **Look:** the koi reads as alive at a glance.

Don't drive the device with keypresses while the user may be using it.

---

### Finish

Run `make test` and `make e2e` once more on the branch, then use superpowers:finishing-a-development-branch. The repo has no remote. Publishing to the store or web-sim is out of scope.
