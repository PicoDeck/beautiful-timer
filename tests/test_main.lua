local T = require("tests.t")

-- Runs main.lua with a fake picocalc. opts.no_require: firmware without
-- require; opts.no_chargrid: firmware without picocalc.chargrid (v0.5.0).
local function run_main(opts)
    local r = { splash = nil, slept = nil, required = {}, ran = false }
    local pc = {
        ui = { splash = function(a, b) r.splash = { a, b } end },
        sys = { sleep = function(ms) r.slept = ms end },
    }
    if not opts.no_chargrid then pc.chargrid = {} end
    local env = { picocalc = pc, APP_ID = "id", APP_DIR = "/apps/bt" }
    if not opts.no_require then
        env.require = function(name)
            r.required[#r.required + 1] = name
            return { new = function(p, id, dir)
                T.eq(p, pc); T.eq(id, "id"); T.eq(dir, "/apps/bt")
                return { run = function() r.ran = true end }
            end }
        end
    end
    assert(loadfile("main.lua", "t", env))()
    return r
end

local function splashed(r)
    T.ok(r.splash, "a splash")
    T.eq(r.splash[1], "Beautiful Timer needs a newer PicoDeck")
    T.eq(r.splash[2], "Update the firmware")
    T.eq(r.slept, 3000)
    T.eq(#r.required, 0, "nothing required")
    T.eq(r.ran, false)
end

return {
  test_main_splashes_without_require = function()
    splashed(run_main({ no_require = true }))
  end,
  test_main_splashes_without_chargrid = function()
    splashed(run_main({ no_chargrid = true }))
  end,
  test_main_runs_the_app = function()
    local r = run_main({})
    T.eq(r.splash, nil)
    T.eq(r.required[1], "src.app")
    T.eq(r.ran, true)
  end,
}
