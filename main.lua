-- Beautiful Timer: a Pomodoro timer in a koi pond at night.
if not require then
    picocalc.ui.splash("Beautiful Timer needs a newer PicoDeck", "Update the firmware to 0.5.0 or later")
    picocalc.sys.sleep(3000)
    return
end
local App = require("src.app")
App.new(picocalc, APP_ID, APP_DIR):run()
