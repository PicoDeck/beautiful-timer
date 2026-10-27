local T = require("tests.t")
local fakes = require("tests.fakes")
local Session = require("src.session")
local P = "/sd/bt/session.json"

return {
  test_save_load_round_trip = function()
    local store = Session.new(fakes.fs(), fakes.json(), P)
    local snap = { v = 1, phase = "focus", sprint = 2, bloomed = 1, elapsed_ms = 600000, length_ms = 1500000 }
    T.eq(store:save(snap), true)
    local got = store:load()
    for k, v in pairs(snap) do T.eq(got[k], v, k) end
  end,
  test_missing_is_nil = function()
    T.eq(Session.new(fakes.fs(), fakes.json(), P):load(), nil)
  end,
  test_corrupt_is_nil = function()
    local fs = fakes.fs()
    fs.files[P] = '{"v":1,"phase":'
    T.eq(Session.new(fs, fakes.json(), P):load(), nil)
  end,
  test_clear_removes = function()
    local store = Session.new(fakes.fs(), fakes.json(), P)
    store:save({ v = 1 }); store:clear()
    T.eq(store:load(), nil)
  end,
  test_save_fails_when_open_fails = function()
    local fs = fakes.fs()
    fs.open = function() return nil, "denied" end
    T.eq(Session.new(fs, fakes.json(), P):save({ v = 1 }), false)
  end,
}
