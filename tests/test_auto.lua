-- Adaptive detail: slow frames drop from 320 to 160 columns and stay there for
-- the session; the FPS readout follows the change.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot()
local M, UI = env.M, env.UI
local _, settings = UI._GetDB()

env.openAndPlayFirstLevel()
env.command("fps")
local c = env.controls()
eq(c.fps:IsShown(), true, "fps text visible")

-- At 35 fps with a simulated 20 ms of work per rendered frame, the 2 s high-
-- detail window should downgrade once and only once.
M.cpuTick = 20
env.seconds(2.2)
eq(settings.detail, "auto", "detail mode remains auto")
eq(settings.autoQuality, "low", "auto quality dropped to low")
env.seconds(1.1)
contains(c.fps.text, "fps", "fps readout populated")
contains(c.fps.text, "160 cols", "fps readout shows the low column count")
check(not c.fps.text:find("320 cols", 1, true), "fps readout no longer claims 320 columns")
local drops = 0
for _, m in ipairs(M.messages) do
	if m:find("reduced render detail", 1, true) then drops = drops + 1 end
end
eq(drops, 1, "detail warning printed once")

-- Even when frames become cheap, this session stays at low after having already
-- downgraded (no flapping). A 320-col upgrade only happens on a fresh session
-- that started low without a previous downgrade.
M.cpuTick = 1
env.seconds(8.6)
eq(settings.autoQuality, "low", "session that dropped stays at low")
contains(c.fps.text, "160 cols", "still low in the readout")

-- Rendering and saving still work after the detail switch.
M.cpuTick = 0
env.seconds(2.2)
local _, _, profile = UI._GetDB()
check(profile.save ~= nil and profile.save.map == 1, "gameplay continues after detail switch")
eq(UI._GetState(), "playing", "still playing after adaptive changes")

H.finish("test_auto")
