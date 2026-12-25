-- A missing or incompatible saved run fails gracefully on the card.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local badSave = { version = 999, episode = 1, map = 1, skill = 2 }
local env = H.boot({
	seed = {
		settings = {},
		profiles = {
			["Tester - TestRealm"] = { save = badSave },
		},
	},
})
local M, UI, G = env.M, env.UI, env.G
local _, _, profile = UI._GetDB()
eq(profile.save, badSave, "seeded bad save loaded")

env.command("")
eq(UI._GetState(), "prompt", "card opens")
local c = env.controls()
eq(c.resume:IsShown(), true, "Continue is visible for a saved table")
eq(c.resume.label.text, "Continue - E1M1", "Continue names the map even for old save")
env.click("resume")
eq(UI._GetState(), "prompt", "incompatible save keeps the card open")
eq(G.state, "title", "engine not left in a broken level")
local frame = env.refreshFrame()
eq(frame.keyboardEnabled, false, "keyboard not captured on load failure")
eq(frame.propagate, true, "propagation untouched on load failure")
local t = env.texts()
contains(t.msg.text, "Could not load", "load failure shown on the card")
contains(t.msg.text, "no compatible save", "underlying reason shown")
eq(profile.save, badSave, "bad save left alone for inspection/overwrite")

-- The player can still start a new game over the bad save.
env.click("new")
env.press("ENTER"); env.press("ENTER"); env.press("ENTER")
env.seconds(0.2)
eq(UI._GetState(), "playing", "new game works despite bad save")
eq(G.state, "level", "new level running")
eq(profile.save.version, 3, "new checkpoint replaces the bad save")
eq(profile.save.map, 1, "new checkpoint is E1M1")

-- Landing and next flight can continue the new good save.
M.taxi = true
env.steps(2, 0.2)
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landed")
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "card after recovery")
env.click("resume")
eq(UI._GetState(), "playing", "good save loads")
eq(G.state, "level", "level restored")
UIA = nil
H.finish("test_badsave")
