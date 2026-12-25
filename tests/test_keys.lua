-- keys wow: use the character's WoW movement binds (AZERTY-style here) and
-- action-bar number keys, while unbound QWERTY fallbacks still work.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq = H.check, H.eq

local env = H.boot()
local M, UI, G = env.M, env.UI, env.G
M.bindings = {
	MOVEFORWARD = { "Z" },
	MOVEBACKWARD = { "S" },
	STRAFELEFT = { "Q" },
	STRAFERIGHT = { "D" },
	TURNLEFT = { "A" },
	TURNRIGHT = { "E" },
	ACTIONBUTTON1 = { "1" },
	ACTIONBUTTON2 = { "2" },
	ACTIONBUTTON3 = { "3" },
	ACTIONBUTTON4 = { "4" },
}
env.command("keys wow")
eq(select(2, UI._GetDB()).keys, "wow", "wow layout selected")
M.taxi = true
env.steps(2, 0.2)
env.startLevel()
eq(G.state, "level", "level running in wow layout")
local frame = env.refreshFrame()

-- Z moves forward (from MOVEFORWARD); W is not bound and not needed.
env.key("Z", true)
eq(G.input.forward, true, "Z = forward from WoW MOVEFORWARD")
env.seconds(0.25)
env.key("Z", false)
eq(G.input.forward, false, "Z releases")
env.key("W", true)
eq(G.input.forward, false, "W is not forward in wow layout")
env.key("W", false)

-- Q strafes left (strafe maps hold Alt-style strafe); A turns left.
env.key("Q", true)
eq(G.input.strafeleft, true, "Q = strafe left from WoW STRAFELEFT")
env.key("Q", false)
eq(G.input.strafeleft, false, "Q releases strafe")
env.key("A", true)
eq(G.input.left, true, "A = turn left from WoW TURNLEFT")
env.key("A", false)
eq(G.input.left, false, "A releases turn")

-- Number keys come from the action bar binds.
env.key("4", true)
eq(G.input.weapon, 3, "4 selects weapon slot 4 from ACTIONBUTTON4")
env.step(1 / 35)
env.key("4", false)
env.steps(2)

-- Esc still pauses and releases regardless of layout.
env.press("ESCAPE")
eq(UI._GetState(), "paused", "Esc pauses in wow layout")
eq(frame.keyboardEnabled, false, "keyboard released")
env.click("resume")
eq(UI._GetState(), "playing", "resume in wow layout")

-- Changing layout while a key is held clears the held action.
env.key("Z", true)
eq(G.input.forward, true, "Z held before layout switch")
env.command("keys qwerty")
eq(G.input.forward, false, "held action cleared on layout switch")
env.key("Z", false)
env.key("W", true)
eq(G.input.forward, true, "qwerty W is forward again")
env.key("W", false)

-- UPDATE_BINDINGS with changed WoW binds while in wow mode clears held state
-- when the meaning of a held key changes.
env.command("keys wow")
env.key("Z", true)
eq(G.input.forward, true, "Z held under first wow binding set")
M.bindings.MOVEFORWARD = { "Y" }
M.SendEvent("UPDATE_BINDINGS")
eq(G.input.forward, false, "UPDATE_BINDINGS clears input when a bind changed")
env.key("Z", false)
env.key("Y", true)
eq(G.input.forward, true, "new MOVEFORWARD key Y is picked up")
env.key("Y", false)

M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing closes")
H.finish("test_keys")
