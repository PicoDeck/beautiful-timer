-- Scene fixture: staged as the app's main.lua by tests/e2e/conftest.py.
-- Draws the koi scene from the view in /data/<APP_ID>/view.json, read on
-- start and again on Enter, every frame with t from getTimeMs. Logs
-- SCENE:READY after the first flush. Esc leaves.
local pc = picocalc
local disp, input, sys = pc.display, pc.input, pc.sys
local Scene = require("src.scenes.koi.scene")

local function load_view()
    return pc.json.decode(assert(pc.fs.readFile(pc.fs.appPath("view.json")), "no view.json"))
end

local scene = Scene.new(pc, APP_DIR)
local view = load_view()
local last, ready = sys.getTimeMs(), false

while true do
    input.update()
    local pressed = input.getButtonsPressed()
    if pressed & input.BTN_ESC ~= 0 then return end
    if pressed & input.BTN_ENTER ~= 0 then view = load_view() end
    local now = sys.getTimeMs()
    scene:frame(view, now / 1000, (now - last) / 1000, now - last)
    last = now
    disp.flush()
    if not ready then
        ready = true
        sys.log("SCENE:READY")
    end
    sys.sleep(30)
end
