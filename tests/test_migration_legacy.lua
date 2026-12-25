-- v0.1 saved settings with the old fixed 640 default and qwerty layout migrate
-- to responsive sizing and the FPS layout, while preserving other choices.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq = H.check, H.eq

local env = H.boot({
	seed = {
		settings = {
			width = 640,
			keys = "qwerty",
			detail = "low",
			sound = false,
			autoOpen = false,
			mouseSens = 2.5,
			alwaysRun = false,
			keysHint = true,
		},
	},
})
local db, settings, UI = select(1, env.UI._GetDB()), select(2, env.UI._GetDB()), env.UI
eq(db.version, 3, "DB version bumped")
eq(settings.sizeMode, "auto", "old 640 default becomes auto")
eq(settings.width, 1037, "auto width computed at 1920x1080")
eq(settings.keys, "fps", "old qwerty becomes fps")
eq(settings.detail, "low", "detail preference preserved")
eq(settings.sound, false, "sound preference preserved")
eq(settings.autoOpen, false, "autoOpen preserved")
eq(settings.mouseSens, 2.5, "sensitivity preserved")
eq(settings.alwaysRun, false, "alwaysRun preserved")
eq(settings.keysHint, true, "keysHint preserved")
eq(settings.autoClose, true, "missing defaults still filled")

env.command("")
eq(UI._GetState(), "prompt", "card opens")
local frame = env.refreshFrame()
eq(frame.w, 1045, "migrated auto window is large")
check(env.controls().card:GetScale() > 1.5, "card is scaled for the larger window")
check(env.controls().resume.label, "controls exist")

H.finish("test_migration_legacy")
