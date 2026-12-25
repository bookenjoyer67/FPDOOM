-- A fresh session that starts at low (saved from an earlier slow session) tries
-- high again once frames have been cheap for 8 seconds.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot({ seed = { settings = { autoQuality = "low" } } })
local M, UI = env.M, env.UI
local _, settings = UI._GetDB()
eq(settings.autoQuality, "low", "seeded low quality")
eq(settings.detail, "auto", "auto detail filled from defaults")

env.openAndPlayFirstLevel()
env.command("fps")
local c = env.controls()
contains(c.fps.text, "160 cols", "starts at 160 cols in the readout")

-- Cheap frames (1 ms) for over 8 s: low -> high once.
M.cpuTick = 1
env.seconds(8.3)
eq(settings.autoQuality, "high", "auto quality returned to high")
env.seconds(1.1)
contains(c.fps.text, "320 cols", "fps readout shows 320 columns after upgrade")
local upgrades = 0
for _, m in ipairs(M.messages) do
	if m:find("restored full render detail", 1, true) then upgrades = upgrades + 1 end
end
eq(upgrades, 1, "upgrade message printed once")
eq(UI._GetState(), "playing", "game still running")

-- If it then turns slow, it drops and locks low for this session. Allow enough
-- time for a measurement window that still contains some cheap early frames.
M.cpuTick = 20
env.seconds(4.5)
eq(settings.autoQuality, "low", "slow frames drop back to low")
env.seconds(1.1)
contains(c.fps.text, "160 cols", "readout follows the second switch")
M.cpuTick = 1
env.seconds(8.5)
eq(settings.autoQuality, "low", "no second upgrade attempt after a drop")
eq(UI._GetState(), "playing", "gameplay unaffected by quality changes")

H.finish("test_auto_upgrade")
