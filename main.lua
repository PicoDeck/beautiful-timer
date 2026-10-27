-- Beautiful Timer: a Pomodoro timer in a koi pond at night.
-- It needs require and picocalc.chargrid, which older firmware lacks.
if not require or not picocalc.chargrid then
    picocalc.ui.splash("Beautiful Timer needs a newer PicoDeck", "Update the firmware")
    picocalc.sys.sleep(3000)
    return
end
local App = require("src.app")
App.new(picocalc, APP_ID, APP_DIR):run()
