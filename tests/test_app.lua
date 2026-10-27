local T = require("tests.t")
local App = require("src.app")
local Timer = require("src.timer")

local fakes = require("tests.fakes")

local LEN = { focus = 25, short = 5, long = 15 }
local MIN = 60000
local ENTER, ESC = 1, 2

-- A fake picocalc with a scripted clock and key queue, plus recorders.
local function world(opts)
    opts = opts or {}
    local w = { now = 1000, logs = {}, toasts = {}, flushes = 0, idle = 0, keys = {},
                frames = {}, events = {}, played = {}, menu = {} }
    local store = opts.config or {}
    local pc = {}
    pc.sys = {
        getTimeMs = function() return w.now end,
        sleep = function(ms) w.now = w.now + ms end,
        log = function(s) w.logs[#w.logs + 1] = s end,
        resetIdleTimer = function() w.idle = w.idle + 1 end,
    }
    if not opts.no_menu then
        pc.sys.addMenuOption = function(label, _, _, cb) w.menu[label] = cb end
    end
    pc.input = {
        BTN_ENTER = ENTER, BTN_ESC = ESC,
        update = function() end,
        pollEvent = function() return table.remove(w.keys, 1) end,
    }
    pc.display = { flush = function() w.flushes = w.flushes + 1 end }
    pc.ui = { toast = function(t) w.toasts[#w.toasts + 1] = t end }
    pc.config = {
        get = function(k) return store[k] end,
        set = function(k, v) store[k] = v end,
        save = function() end,
    }
    w.store = store
    pc.fs = fakes.fs()
    pc.fs.appPath = function(n) return "/data/" .. n end
    pc.json = fakes.json()
    if not opts.no_sound then
        w.players = 0
        pc.sound = {
            sample = function()
                if opts.bad_sample then return nil, "boom" end
                return { wav = true }
            end,
            -- The mixer's 8 voices: a 9th player is nil.
            sampleplayer = function(sample)
                assert(sample and sample.wav, "a player of the bell")
                if w.players >= (opts.voices or 8) then return nil, "at most 8 sampleplayers" end
                w.players = w.players + 1
                local p = {}
                function p:setVolume(v) self.vol = v end
                function p:setRate(r) self.rate = r end
                function p:play(n) w.played[#w.played + 1] = { self.vol, self.rate, n } end
                return p
            end,
        }
    end
    w.pc = pc
    w.fs = pc.fs
    w.session = "/data/session.json"
    -- The scene is a recorder, only while an app is built.
    function w.build()
        local real_scene = package.loaded["src.scenes.koi.scene"]
        package.loaded["src.scenes.koi.scene"] = {
            new = function()
                return {
                    frame = function(_, view, t_s, dt_s, dt_ms)
                        w.frames[#w.frames + 1] = { view = view, t_s = t_s, dt_s = dt_s, dt_ms = dt_ms }
                    end,
                    event = function(_, ev) w.events[#w.events + 1] = ev.type end,
                }
            end,
        }
        local app = App.new(pc, "id", "/app")
        package.loaded["src.scenes.koi.scene"] = real_scene
        return app
    end
    w.app = w.build()
    return w
end

local function world_step(w, dt)
    w.now = w.now + (dt or 33)
    return w.app:step(w.now)
end

-- Queues one raw event.
local function raw(w, ev) w.keys[#w.keys + 1] = ev end
-- A tap: the key's down, then its up, as the keyboard sends them.
local function key(w, k)
    raw(w, k)
    local up = {}
    for f, v in pairs(k) do up[f] = v end
    up.type = "up"
    raw(w, up)
end
local function count(w, prefix)
    local n = 0
    for _, l in ipairs(w.logs) do if l:sub(1, #prefix) == prefix then n = n + 1 end end
    return n
end
local function pause_config() return { config = { on_exit = "pause" } } end

return {
  test_chime_for = function()
    T.eq(App.chime_for({ { type = "focus_done", skipped = false } }), "long")
    T.eq(App.chime_for({ { type = "break_done", skipped = false } }), "short")
    T.eq(App.chime_for({ { type = "focus_done", skipped = false },
                         { type = "break_done", skipped = false } }), "short")
    T.eq(App.chime_for({ { type = "focus_done", skipped = true } }), nil)
    T.eq(App.chime_for({ { type = "began" } }), nil)
    T.eq(App.chime_for({}), nil)
  end,
  test_chime_for_ignores_a_skipped_last_event = function()
    T.eq(App.chime_for({ { type = "focus_done", skipped = false },
                         { type = "break_done", skipped = true } }), "long")
  end,
  test_needs_confirm = function()
    local idle = Timer.new(LEN)
    local busy = Timer.new(LEN)
    busy:enter(0)
    T.eq(App.needs_confirm("skip", idle, { on_exit = "pause" }), true)
    T.eq(App.needs_confirm("restart", idle, { on_exit = "pause" }), true)
    T.eq(App.needs_confirm("enter", busy, { on_exit = "end" }), false)
    T.eq(App.needs_confirm("exit", busy, { on_exit = "end" }), true)
    T.eq(App.needs_confirm("exit", idle, { on_exit = "end" }), false)
    T.eq(App.needs_confirm("exit", busy, { on_exit = "pause" }), false)
  end,
  test_one_chime_for_a_long_gap = function()
    local w = world()
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    -- Focus and the short break both end inside one frame.
    w.now = w.now + 25 * MIN + 5 * MIN + 10
    key(w, { type = "down", key = 0 })
    world_step(w, 0)
    T.eq(count(w, "BT:CHIME"), 1)
    T.eq(count(w, "BT:CHIME short"), 1)
    T.eq(count(w, "BT:EVENT focus_done"), 1)
    T.eq(count(w, "BT:EVENT break_done"), 1)
  end,
  test_chime_plays_the_sample = function()
    local w = world()
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    world_step(w, 25 * MIN)
    T.eq(count(w, "BT:CHIME long"), 1)
    for _ = 1, 100 do world_step(w) end
    T.eq(#w.played, 6)
    T.eq(w.players, 6, "the pool, made once")
    T.eq(count(w, "BT:NOSOUND"), 0)
  end,
  test_no_free_voice_runs_silently = function()
    local w = world({ voices = 0 })
    T.eq(count(w, "BT:NOSOUND"), 1)
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    world_step(w, 25 * MIN)
    T.eq(count(w, "BT:CHIME long"), 1)
    for _ = 1, 100 do world_step(w) end
    T.eq(#w.played, 0)
  end,
  test_skip_is_silent_and_needs_two_presses = function()
    local w = world()
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    key(w, { type = "down", key = 115 })
    world_step(w)
    T.eq(count(w, "BT:HINT skip"), 1)
    T.eq(count(w, "BT:EVENT focus_done"), 0)
    T.eq(w.frames[#w.frames].view.hint, "press S again to skip")
    key(w, { type = "down", key = 115 })
    world_step(w)
    T.eq(count(w, "BT:EVENT focus_done"), 1)
    T.eq(count(w, "BT:CHIME"), 0)
  end,
  test_held_key_repeats_do_not_press = function()
    local w = world()
    world_step(w)
    raw(w, { type = "down", key = 115 })
    raw(w, { type = "down", key = 115, ["repeat"] = true })
    world_step(w)
    T.eq(count(w, "BT:HINT skip"), 1)
  end,
  -- The real keyboard: a held S repeats as plain downs every 100 ms, with
  -- no up until it is released.
  test_held_s_on_the_real_keyboard_hints_but_never_skips = function()
    local w = world()
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    for _ = 1, 10 do                    -- about 1 s held, 3 frames per repeat
      raw(w, { type = "down", key = 115 })
      world_step(w); world_step(w); world_step(w)
    end
    T.eq(count(w, "BT:HINT skip"), 1)
    T.eq(count(w, "BT:EVENT focus_done"), 0)
    T.eq(w.frames[#w.frames].view.phase, "focus")
    T.eq(w.frames[#w.frames].view.hint, "press S again to skip")
    raw(w, { type = "up", key = 115 })
    raw(w, { type = "down", key = 115 })
    world_step(w)
    T.eq(count(w, "BT:EVENT focus_done"), 1, "a fresh press confirms")
  end,
  test_held_enter_on_the_real_keyboard_toggles_once = function()
    local w = world()
    world_step(w)
    for _ = 1, 10 do
      raw(w, { type = "down", key = 10, button = ENTER })
      world_step(w); world_step(w); world_step(w)
    end
    T.eq(count(w, "BT:EVENT began"), 1)
    T.eq(count(w, "BT:EVENT paused"), 0)
  end,
  test_time_for_the_scene_is_since_start = function()
    local w = world()
    world_step(w, 0)
    world_step(w, 1500)
    T.near(w.frames[2].t_s, 1.5, 1e-9)
    T.near(w.frames[2].dt_s, 1.5, 1e-9)
    T.eq(w.frames[2].dt_ms, 1500); T.eq(math.type(w.frames[2].dt_ms), "integer")
    T.eq(w.frames[1].dt_ms, 0)
  end,
  test_ready_is_logged_once_after_the_first_frame = function()
    local w = world()
    world_step(w)
    world_step(w)
    T.eq(count(w, "BT:READY"), 1)
  end,
  test_periodic_save_only_while_running_in_pause_mode = function()
    local w = world(pause_config())
    world_step(w)
    world_step(w, 61 * 1000)             -- waiting: no save
    T.eq(w.fs.files[w.session], nil)
    key(w, { type = "down", button = ENTER })
    world_step(w)                        -- began event saves
    local first = w.fs.files[w.session]
    T.ok(first ~= nil)
    w.fs.files[w.session] = nil
    world_step(w, 30 * 1000)
    T.eq(w.fs.files[w.session], nil)     -- not yet 60 s
    world_step(w, 31 * 1000)
    T.ok(w.fs.files[w.session] ~= nil, "saved after 60 s of running")
    key(w, { type = "down", button = ENTER })
    world_step(w)                        -- paused (saves on event)
    w.fs.files[w.session] = nil
    world_step(w, 120 * 1000)
    T.eq(w.fs.files[w.session], nil, "no save while paused")
  end,
  test_no_periodic_save_in_end_mode = function()
    local w = world()
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    world_step(w, 120 * 1000)
    T.eq(w.fs.files[w.session], nil)
  end,
  test_switching_on_exit_saves_or_clears = function()
    local w = world()
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    w.menu["On exit"](nil, 2)
    T.eq(count(w, "BT:SET on_exit=pause"), 1)
    T.ok(w.fs.files[w.session] ~= nil, "saved at once")
    T.eq(w.store.on_exit, "pause")
    w.menu["On exit"](nil, 1)
    T.eq(w.fs.files[w.session], nil, "cleared")
  end,
  test_length_change_applies_to_waiting_digits = function()
    local w = world()
    world_step(w)
    w.menu["Focus"](nil, 5)   -- 30 min
    world_step(w)
    T.eq(w.frames[#w.frames].view.remaining_ms, 30 * MIN)
    T.eq(w.store.focus_min, "30")
  end,
  test_confirmed_esc_in_end_mode_clears = function()
    local w = world()
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    w.fs.files[w.session] = "stale"
    key(w, { type = "down", button = ESC })
    T.eq(world_step(w), false)
    T.eq(count(w, "BT:HINT exit"), 1)
    T.eq(w.frames[#w.frames].view.hint, "press ESC again to end the session")
    key(w, { type = "down", button = ESC })
    T.eq(world_step(w), true)
    T.eq(count(w, "BT:EXIT end"), 1)
    T.eq(w.fs.files[w.session], nil)
  end,
  test_esc_leaves_at_once_when_idle = function()
    local w = world()
    world_step(w)
    key(w, { type = "down", button = ESC })
    T.eq(world_step(w), true)
    T.eq(count(w, "BT:EXIT end"), 1)
  end,
  test_esc_in_pause_mode_saves_and_resumes_paused = function()
    local w = world(pause_config())
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    world_step(w, 5 * MIN)
    key(w, { type = "down", button = ESC })
    T.eq(world_step(w), true)
    T.eq(count(w, "BT:EXIT pause"), 1)
    T.ok(w.fs.files[w.session] ~= nil)
    -- A new app on the same device resumes the session, paused.
    local again = w.build()
    local v = again.timer:view(w.now)
    T.eq(v.phase, "focus")
    T.eq(v.paused, true)
    T.near(v.remaining_ms, 20 * MIN, 100)
  end,
  test_fallback_toast_without_menu_option = function()
    local w = world({ no_menu = true })
    T.eq(count(w, "BT:FALLBACK"), 1)
    T.eq(#w.toasts, 1)
    T.eq(w.toasts[1], "Update PicoDeck to change timer lengths")
    local ok = world_step(w)
    T.eq(ok, false)
  end,
  test_no_fallback_with_menu_option = function()
    local w = world()
    T.eq(count(w, "BT:FALLBACK"), 0)
    T.eq(#w.toasts, 0)
  end,
  test_missing_sample_runs_silently = function()
    local w = world({ bad_sample = true })
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    world_step(w, 25 * MIN)
    T.eq(count(w, "BT:CHIME long"), 1)
    T.eq(#w.played, 0)
  end,
  test_no_sound_api_runs_silently = function()
    local w = world({ no_sound = true })
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    world_step(w, 25 * MIN)
    T.eq(count(w, "BT:EVENT focus_done"), 1)
  end,
  test_failed_save_is_logged_and_retried = function()
    local w = world(pause_config())
    world_step(w)
    key(w, { type = "down", button = ENTER })
    world_step(w)
    local real = w.fs.open
    w.fs.open = function() return nil end
    world_step(w, 61 * 1000)
    T.eq(count(w, "BT:SAVEFAIL"), 1)
    for _ = 1, 60 do world_step(w) end  -- 2 s: no retry every frame
    T.eq(count(w, "BT:SAVEFAIL"), 1)
    world_step(w, 59 * 1000)            -- the next minute's save retries
    T.eq(count(w, "BT:SAVEFAIL"), 2)
    key(w, { type = "down", button = ENTER })
    world_step(w)                       -- a pause saves at once
    T.eq(count(w, "BT:SAVEFAIL"), 3)
    w.fs.open = real
    key(w, { type = "down", button = ENTER })
    world_step(w)                       -- and so does the resume
    T.ok(w.fs.files[w.session] ~= nil)
    T.eq(count(w, "BT:SAVEFAIL"), 3)
  end,
  test_idle_timer_is_reset_regularly = function()
    local w = world()
    for _ = 1, 40 do world_step(w, 1000) end
    T.ok(w.idle >= 7, "resetIdleTimer called " .. w.idle)
  end,
  test_run_paces_and_leaves = function()
    local w = world()
    key(w, { type = "down", button = ESC })
    w.app:run()
    T.eq(count(w, "BT:EXIT end"), 1)
  end,
}
