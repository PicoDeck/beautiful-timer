# System-menu option rows (`picocalc.sys.addMenuOption`) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a Lua app add value rows to the PicoDeck system menu (`Focus: 25 min <>`) that the user steps through in place, like Brightness, with the app told the final value after the menu closes.

**Architecture:** A second kind of app row in `src/os/system_menu.c`, sharing the four app slots with action rows. Option strings are copied into one `umm_malloc` block per row (no new static SRAM beyond a few fields per slot). Changed rows' callbacks run in the same post-teardown spot as action callbacks, and also before an Exit App.

**Tech Stack:** C (Pico SDK firmware and SDL simulator from the same sources), Lua 5.4 bridge, pytest E2E against the simulator.

**Spec:** `~/Projects/PicoDeck/beautiful-timer/docs/superpowers/specs/2026-10-27-beautiful-timer-design.md`, "Part 1".

**Repo / branch:** `~/Projects/PicoDeck/picodeck`. The main checkout is on `docs/update-2026-10` with uncommitted changes: do not touch it. Create a worktree on a new branch `feature/menu-option` off `develop` (superpowers:using-git-worktrees), e.g. `.worktrees/menu-option`, and build the simulator there (`make simulator` → `build_sim/picodeck_simulator`). Merging and flashing are the user's call at the end.

## Global Constraints

- Lua only. The native `PicoCalcAPI` struct, `sdk/native/os.h` and the Unicorn trampolines do not change; no `g_api.version` bump.
- Option rows and action rows share `SYSMENU_MAX_APP_ITEMS` (4). A fifth row of either kind raises `too many menu items (max 4)` (the existing message).
- Row text is `<label>: <value> <>`, drawn like `Brightness: %d <>`. Limits, so the longest row fits the 200 px panel in the 6x8 font: label ≤ 12 bytes, each option ≤ 14 bytes, 1–16 options.
- Left/Right step and stop at the ends; Enter steps forward and wraps (Brightness's behaviour).
- Callbacks run after the menu has closed, once per option row whose value differs from its value when the menu opened, in row order, before any action-row callback. Signature `callback(value, index)`, `index` 1-based.
- If the user picks Exit App, changed-option callbacks still run before the app exits.
- No new static SRAM beyond the per-slot fields (SRAM is effectively full; root `CLAUDE.md`, Memory Map). Option strings live in `umm_malloc`, freed by `system_menu_clear_items()`.
- Docs change in the same commit as the behaviour (`docs/API-System-and-Config.md`; root `CLAUDE.md` "System Menu"; `src/os/CLAUDE.md` "App item callbacks run last").
- Read `simulator/CLAUDE.md` before writing the E2E test.

## Review Focus

1. **A row the user steps away from and back to its opening value:** no callback (the comparison is against the value at menu entry, not "was touched").
2. **Change a row, then Exit App in the same visit:** the callback runs, then the app exits; the Enter that chose Exit App reaches neither the app nor the launcher.
3. **`clearMenuItems()` then re-adding rows in the same run:** the old option blocks are freed and the Lua refs (callback and options table) unref'd; no leak, and the new rows show the new values.
4. **A callback that raises or calls `sys.exit()`:** behaves as an action callback does today (error screen / exit); the remaining callbacks need not run, and the menu has already freed its blocks.
5. **Opening the menu again after a change:** the row shows the value chosen last time, and a further visit with no change calls back nothing.

Each is pinned by a test in Task 1 or Task 2.

---

### Task 1: Option rows in the menu, the Lua binding, docs

**Files:**
- Modify: `src/os/system_menu.h` (declarations and limits next to `system_menu_add_item`)
- Modify: `src/os/system_menu.c` (`app_item_t`, `item_type_t`, `build_items`, `draw_panel`'s label switch, `menu_loop` key handling and post-teardown callbacks, `system_menu_add_option`, `system_menu_clear_items`)
- Modify: `src/os/lua_bridge_sys.c` (`lua_callback_t`, `l_sys_addMenuOption`, an option trampoline, `l_sys_clearMenuItems`, the `luaL_Reg` table)
- Modify: `docs/API-System-and-Config.md` (new `picocalc.sys.addMenuOption` section right after `addMenuItem`; `clearMenuItems` says it clears both kinds)
- Modify: `CLAUDE.md` (root, "System Menu": one line on option rows), `src/os/CLAUDE.md` ("App item callbacks run last": option callbacks run there too, first, in row order)
- Test: `tests/e2e/test_menu_option.py`

**Interfaces:**
- Produces (C, `system_menu.h`):
  ```c
  #define SYSMENU_OPT_LABEL_MAX 12
  #define SYSMENU_OPT_VALUE_MAX 14
  #define SYSMENU_OPT_MAX 16
  // Copies label and options. current is 0-based. callback(user, index) runs
  // after the menu closes when the row's value changed during that visit.
  // Returns false when no slot is free or memory is short.
  bool system_menu_add_option(const char *label, const char *const *options,
                              int n, int current,
                              void (*callback)(void *user, int index),
                              void *user);
  ```
- Produces (Lua): `picocalc.sys.addMenuOption(label, options, current, callback)`; `callback(value: string, index: integer)`.

- [ ] **Step 1: Write the failing E2E test `tests/e2e/test_menu_option.py`**

Follow `tests/e2e/test_menu_restore.py`: `pytestmark = [pytest.mark.both, pytest.mark.timeout(300), pytest.mark.sd(fixtures=[], reserve=1)]`, the `target` fixture, `target.stage_lua_app(APP, FIXTURE, id=APP_ID)`, `target.launch_app(APP)`, `target.keypress(...)`, `target.log_cursor()`, `target.wait_for_log(pattern, timeout, since)`, `target.get_log_lines(since)`, `target.wait_for_exit()`. The fixture resets the idle timer every pass (see why in `test_menu_restore.py`).

Fixture app (`APP = "menu_option"`, `APP_ID = "net.picodeck.menu_option"`):

```lua
local sys, input = picocalc.sys, picocalc.input
sys.resetIdleTimer()
local function try(tag, f) local ok, err = pcall(f); sys.log("MO:" .. tag .. "=" .. (ok and "ok" or tostring(err))) end
try("empty", function() sys.addMenuOption("X", {}, "a", function() end) end)
try("notin", function() sys.addMenuOption("X", {"a", "b"}, "c", function() end) end)
try("longlabel", function() sys.addMenuOption("ThirteenChars", {"a"}, "a", function() end) end)
try("longvalue", function() sys.addMenuOption("X", {"FifteenCharsXYZ"}, "FifteenCharsXYZ", function() end) end)
local many = {} for i = 1, 17 do many[i] = tostring(i) end
try("many", function() sys.addMenuOption("X", many, "1", function() end) end)
sys.addMenuOption("Focus", {"15 min", "20 min", "25 min"}, "20 min",
    function(v, i) sys.log("MO:focus=" .. v .. "," .. i) end)
sys.addMenuOption("Mode", {"A", "B"}, "A", function(v, i) sys.log("MO:mode=" .. v .. "," .. i) end)
sys.addMenuItem("Item3", function() sys.log("MO:item3") end)
sys.addMenuItem("Item4", function() end)
try("fifth", function() sys.addMenuOption("X", {"a"}, "a", function() end) end)
sys.log("MO:READY")
while true do
    sys.resetIdleTimer()
    input.update()
    if input.getButtonsPressed() & input.BTN_ESC ~= 0 then return end
    sys.sleep(20)
end
```

Rows in the menu, top to bottom: Focus, Mode, Item3, Item4, then the built-ins; Exit App is last, so Up from Focus reaches it.

Tests (each launches the fixture and waits for `MO:READY`; "open" = `keypress("menu")` then a short settle, as `_open_menu` does by screenshot):

```python
def test_bad_arguments_raise(target):
    # after launch, from the log
    assert "MO:empty=" in log and "at least one option" in that line
    assert "MO:notin=" ... "not in options"
    assert "MO:longlabel=" ... "label too long (max 12)"
    assert "MO:longvalue=" ... "option too long (max 14)"
    assert "MO:many=" ... "too many options (max 16)"
    assert "MO:fifth=" ... "too many menu items (max 4)"

def test_right_steps_and_calls_back_only_after_close(target):
    open; keypress("right")            # Focus: 20 -> 25
    sleep 0.5; assert no "MO:focus" line since the cursor
    keypress("esc")
    wait_for_log(r"MO:focus=25 min,3")

def test_stepping_back_to_the_opening_value_calls_back_nothing(target):
    open; right; left; esc
    sleep 1.0; assert no "MO:" focus/mode line since the cursor

def test_right_and_left_stop_at_the_ends(target):
    open; right x5; esc -> "MO:focus=25 min,3"
    open; left x5; esc -> "MO:focus=15 min,1"

def test_enter_steps_forward_and_wraps(target):
    open; enter; enter; esc -> "MO:focus=15 min,1"   # 20 -> 25 -> 15

def test_row_keeps_its_value_between_visits(target):
    open; right; esc -> "MO:focus=25 min,3"
    open; esc; sleep 1.0 -> no new MO:focus line
    open; left; esc -> "MO:focus=20 min,2"

def test_option_callbacks_run_before_the_action_callback(target):
    open; right (Focus); down; right (Mode); down; enter (Item3)
    lines in order: "MO:focus=25 min,3", "MO:mode=B,2", "MO:item3"
```

- [ ] **Step 2: Run it to verify it fails**

Run (in the worktree, after `make simulator`): `SDL_VIDEODRIVER=dummy python3 -m pytest tests/e2e/test_menu_option.py -v`
Expected: FAIL. The fixture raises `attempt to call a nil value (field 'addMenuOption')`, so `MO:READY` never appears.

- [ ] **Step 3: Implement the menu side in `src/os/system_menu.c` and `system_menu.h`**

- `app_item_t` gains `bool is_option; char *opts; uint8_t n, cur, entry; void (*opt_cb)(void *user, int index);`. `opts` is one `umm_malloc` block of `n * (SYSMENU_OPT_VALUE_MAX + 1)` bytes.
- New `item_type_t` value `ITEM_APP_OPT`. `build_items` emits it for option slots (in slot order, where `ITEM_APP_CB` rows go now).
- Draw: `"%s: %s <>"` with the label and `opts + cur * (SYSMENU_OPT_VALUE_MAX + 1)`.
- At `menu_loop` entry, set each option slot's `entry = cur`. Left: `cur = cur > 0 ? cur - 1 : 0`. Right: `cur = cur + 1 < n ? cur + 1 : n - 1`. Enter: `cur = (cur + 1) % n`. Each sets `need_redraw`.
- After the teardown, before the existing `if (app_cb)`: for each option slot in order with `cur != entry`, call `opt_cb(user, cur)`.
- `system_menu_add_option` validates its arguments (returns false on a bad count/index; the Lua side has already raised for user errors), copies the label (truncated to `sizeof label - 1` as `system_menu_add_item` does) and options, and returns false if `umm_malloc` fails.
- `system_menu_clear_items` `umm_free`s every slot's `opts` and zeroes the slots.

- [ ] **Step 4: Implement the Lua side in `src/os/lua_bridge_sys.c`**

- `lua_callback_t` gains `int opts_ref` (`LUA_NOREF` for action rows).
- `l_sys_addMenuOption(L)`: `luaL_checkstring` label; `luaL_checktype(L, 2, LUA_TTABLE)`; `luaL_checkstring` current; `luaL_checktype(L, 4, LUA_TFUNCTION)`. Raise with `luaL_error`, using these exact messages (the test matches them): `menu option needs at least one option`, `too many options (max 16)`, `menu option label too long (max 12)`, `menu option too long (max 14)`, `current value not in options`, and `too many menu items (max 4)` when `s_lua_callback_count` is full. Also raise when an entry in `options` is not a string. Ref the function and the options table, build a `const char *[16]` from the table, and call `system_menu_add_option`. If that returns false, unref both and raise `out of memory for menu option`.
- Option trampoline `(void *user, int index)`: push the function, push `options[index + 1]` (via `opts_ref`), push `index + 1`, `lua_call(L, 2, 0)` (errors propagate, as with `lua_menu_trampoline`).
- `l_sys_clearMenuItems` also unrefs each `opts_ref` that is not `LUA_NOREF`.
- Register `{"addMenuOption", l_sys_addMenuOption}` next to `addMenuItem`.

- [ ] **Step 5: Run the new test and the existing menu tests**

Run: `make simulator && SDL_VIDEODRIVER=dummy python3 -m pytest tests/e2e/test_menu_option.py tests/e2e/test_menu_restore.py tests/e2e/test_menu_toggle.py tests/e2e/test_menu_memory.py -v`
Expected: all PASS.

- [ ] **Step 6: Build the firmware**

Run: `make build`
Expected: links `build/picodeck.uf2` with no new warnings in `system_menu.c` or `lua_bridge_sys.c`.

- [ ] **Step 7: Write the docs**

In `docs/API-System-and-Config.md`, after `addMenuItem`, add `#### picocalc.sys.addMenuOption(label, options, current, callback)` in the same format as its neighbours. Cover: the parameters and limits, the row text, Left/Right/Enter, when callbacks run (after close, changed rows only, row order, before an action row's callback), the shared limit of 4, and an example:

```lua
picocalc.sys.addMenuOption("Focus", { "20 min", "25 min", "30 min" }, "25 min",
    function(value, index) focus_minutes = tonumber(value:match("%d+")) end)
```

Update `clearMenuItems` to say it removes both kinds. Add the one-line notes to the root `CLAUDE.md` and to `src/os/CLAUDE.md`.

- [ ] **Step 8: Commit**

```bash
git add src/os/system_menu.h src/os/system_menu.c src/os/lua_bridge_sys.c tests/e2e/test_menu_option.py docs/API-System-and-Config.md CLAUDE.md src/os/CLAUDE.md
git commit -m "feat(menu): option rows for apps (sys.addMenuOption)"
```

---

### Task 2: Changed options survive Exit App

**Files:**
- Modify: `src/os/system_menu.c` (the `ITEM_EXIT` case and the post-teardown block)
- Modify: `docs/API-System-and-Config.md` (one sentence in the `addMenuOption` section), `src/os/CLAUDE.md` (the same bullet)
- Test: `tests/e2e/test_menu_option.py`

**Interfaces:**
- Consumes: Task 1's option slots and post-teardown callback loop.
- Produces: nothing new. `menu_loop` still returns `exit_requested`, and `system_menu_show` still raises the exit after it.

- [ ] **Step 1: Write the failing tests**

```python
def test_exit_app_runs_changed_option_callbacks_first(target):
    cursor = target.log_cursor()
    open; keypress("right")              # Focus 20 -> 25
    keypress("up")                       # wraps to Exit App, the last row
    keypress("enter")
    target.wait_for_log(r"MO:focus=25 min,3", since=cursor)
    out = target.wait_for_exit(timeout=15)
    assert out["result"] in ("exit_sentinel", "returned"), out
    # the Enter that chose Exit App does not start an app at the launcher
    for 1 s: assert target.status()["app"] == "launcher"

def test_clear_and_re_add_rows_shows_the_new_values(target):
    # fixture variant: menu item "Reset rows" calls sys.clearMenuItems() and
    # re-adds Focus with current "15 min" (+ the Reset item), logging MO:RESET
    open; select "Reset rows"; enter -> wait_for_log("MO:RESET")
    open; right; esc -> "MO:focus=20 min,2"     # from 15, so the new row is live
```

For the second test, stage a second fixture (`APP2 = "menu_option_reset"`), or give the Task 1 fixture a mode switch read from a staged file. Either works; keep Task 1's row order unchanged.

- [ ] **Step 2: Run them to verify the first fails**

Run: `SDL_VIDEODRIVER=dummy python3 -m pytest tests/e2e/test_menu_option.py -k "exit_app or re_add" -v`
Expected: `test_exit_app_runs_changed_option_callbacks_first` FAILS (no `MO:focus` line: `ITEM_EXIT` clears the slots inside the loop). `test_clear_and_re_add…` may already pass; keep it as the leak/refs guard.

- [ ] **Step 3: Implement**

`ITEM_EXIT` only sets `exit_requested` and `running = false` (no clear inside the loop). After the teardown: run the changed-option callbacks (Task 1), then the action callback if any, then `if (exit_requested) system_menu_clear_items();`, then return. Update the doc sentence and the `src/os/CLAUDE.md` bullet.

- [ ] **Step 4: Run the whole menu suite and the build**

Run: `SDL_VIDEODRIVER=dummy python3 -m pytest tests/e2e/test_menu_option.py tests/e2e/test_menu_restore.py tests/e2e/test_menu_toggle.py tests/e2e/test_menu_memory.py -v && make build`
Expected: all PASS; firmware builds.

- [ ] **Step 5: Commit**

```bash
git add src/os/system_menu.c tests/e2e/test_menu_option.py docs/API-System-and-Config.md src/os/CLAUDE.md
git commit -m "fix(menu): run changed option callbacks before Exit App"
```

---

### Finish

Run the whole simulator E2E suite once (`SDL_VIDEODRIVER=dummy python3 -m pytest tests/e2e -n auto`) and `make test-unit`. Report any failures that also fail on `develop`, so they aren't blamed on this branch. Then use superpowers:finishing-a-development-branch. Ask the user before merging into `develop` or flashing the device.
