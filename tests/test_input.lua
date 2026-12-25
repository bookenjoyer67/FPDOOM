-- Keyboard/mouse capture safety and game controls.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq = H.check, H.eq

local env = H.boot()
local M, D, UI, G = env.M, env.D, env.UI, env.G

-- Build the prompt without capturing anything.
M.taxi = true
env.step(0.2); env.step(0.2)
eq(UI._GetState(), "prompt", "card open")
local frame = env.refreshFrame()
local function findView()
	for _, f in ipairs(M.Frames()) do
		if f.scripts and f.scripts.OnMouseWheel and f.parent == frame then return f end
	end
end
local view = findView()
check(view ~= nil, "view frame exists")

-- Keys received while the card is open must do nothing.
frame.scripts.OnKeyDown(frame, "W")
frame.scripts.OnKeyDown(frame, "ESCAPE")
eq(G.input.forward, false, "W ignored before clicking Play")
eq(UI._GetState(), "prompt", "Esc ignored before clicking Play")
frame.scripts.OnKeyUp(frame, "W")

-- Start a level through the real New Game flow.
env.startLevel()
eq(G.state, "level", "level running")
eq(frame.keyboardEnabled, true, "keyboard enabled while playing")
eq(frame.propagate, false, "keyboard propagation suppressed while playing")

-- Holding W moves; a repeated keydown does not disturb the held action.
local x0, y0 = G.player.mo.x, G.player.mo.y
frame.scripts.OnKeyDown(frame, "W")
eq(G.input.forward, true, "W sets forward")
frame.scripts.OnKeyDown(frame, "W")
env.seconds(0.4)
eq(G.input.forward, true, "held W remains active")
local moved = math.sqrt((G.player.mo.x - x0) ^ 2 + (G.player.mo.y - y0) ^ 2)
check(moved > 40, "held W moves the player (" .. moved .. ")")
frame.scripts.OnKeyUp(frame, "W")
eq(G.input.forward, false, "key up clears forward")
env.seconds(0.1)

-- Arrow keys, strafing and turning are wired up.
local ax = G.player.mo.angle
frame.scripts.OnKeyDown(frame, "LEFT")
env.steps(10)
frame.scripts.OnKeyUp(frame, "LEFT")
check(G.player.mo.angle ~= ax, "arrow key turns the player")
frame.scripts.OnKeyDown(frame, "A")
env.steps(15)
frame.scripts.OnKeyUp(frame, "A")
eq(G.input.strafeleft, false, "A releases strafe")
frame.scripts.OnKeyDown(frame, "SPACE")
eq(G.input.use, true, "Space maps to use")
frame.scripts.OnKeyUp(frame, "SPACE")
frame.scripts.OnKeyDown(frame, "F")
eq(G.input.use, true, "F maps to use")
frame.scripts.OnKeyUp(frame, "F")
frame.scripts.OnKeyDown(frame, "TAB") -- automap
env.step(1 / 35)
frame.scripts.OnKeyUp(frame, "TAB")
env.steps(2)
frame.scripts.OnKeyDown(frame, "TAB")
env.step(1 / 35)
frame.scripts.OnKeyUp(frame, "TAB")
env.steps(2)

-- Weapon selection uses number keys.
frame.scripts.OnKeyDown(frame, "2")
eq(G.input.weapon, 1, "2 selects weapon slot 2")
env.step(1 / 35)
frame.scripts.OnKeyUp(frame, "2")
env.steps(3)

-- Left mouse fires while held; releasing outside still clears it.
view.scripts.OnMouseDown(view, "LeftButton")
eq(G.input.fire, true, "left mouse down fires")
env.steps(2)
view.scripts.OnMouseUp(view, "LeftButton")
eq(G.input.fire, false, "left mouse up stops firing")

-- Right-drag turns by the cursor delta.
local before = G.player.mo.angle
M.cursorX = 100
view.scripts.OnMouseDown(view, "RightButton")
M.cursorX = 160
env.steps(6)
view.scripts.OnMouseUp(view, "RightButton")
check(G.player.mo.angle ~= before, "right-drag turns")
local afterTurn = G.player.mo.angle
M.cursorX = 400
env.steps(6)
eq(G.player.mo.angle, afterTurn, "releasing right mouse stops turning")

-- Pause (P this time) releases everything and clears held actions.
frame.scripts.OnKeyDown(frame, "W")
frame.scripts.OnKeyDown(frame, "LCTRL")
env.steps(2)
env.press("P")
eq(UI._GetState(), "paused", "P pauses the level")
eq(frame.keyboardEnabled, false, "keyboard disabled on pause")
eq(frame.propagate, true, "key propagation restored on pause")
eq(G.input.forward, false, "held movement cleared on pause")
eq(G.input.fire, false, "held fire cleared on pause")
eq(G.paused, true, "engine paused")
-- A stray keyup after release does not restart anything.
frame.scripts.OnKeyUp(frame, "W")
eq(G.input.forward, false, "stray keyup ignored while paused")
-- Keys are ignored on the pause overlay.
frame.scripts.OnKeyDown(frame, "W")
eq(G.input.forward, false, "keys ignored while paused")
frame.scripts.OnKeyUp(frame, "W")

-- Resume with the button, then hold W and simulate landing + control gain.
env.click("resume")
eq(UI._GetState(), "playing", "Resume captures again")
eq(frame.keyboardEnabled, true, "keyboard enabled after Resume")
eq(frame.propagate, false, "propagation suppressed after Resume")
frame.scripts.OnKeyDown(frame, "W")
env.steps(3)
eq(G.input.forward, true, "W held before landing")
M.taxi = false
M.SendEvent("PLAYER_CONTROL_GAINED")
eq(UI._GetState(), "hidden", "control gained + taxi false closes the window")
check(not frame:IsShown(), "window hidden")
eq(frame.keyboardEnabled, false, "keyboard disabled on landing signal")
eq(frame.propagate, true, "propagation restored on landing signal")
eq(G.input.forward, false, "held W cleared on landing signal")
eq(G.paused, true, "engine paused on landing signal")
local _, _, profile = UI._GetDB()
check(profile.save ~= nil and profile.save.map == 1, "landing signal saved the level")
frame.scripts.OnKeyUp(frame, "W")
eq(G.input.forward, false, "late keyup after landing does nothing")
frame.scripts.OnKeyDown(frame, "W")
eq(G.input.forward, false, "keydown while hidden does nothing")

-- A stray PLAYER_CONTROL_GAINED while hidden is harmless.
M.SendEvent("PLAYER_CONTROL_GAINED")
eq(UI._GetState(), "hidden", "control event while hidden does nothing")

-- Manual open and close keep capture strictly click-gated.
env.command("")
eq(UI._GetState(), "prompt", "manual card on the ground")
eq(frame.keyboardEnabled, false, "manual card does not capture")
frame.scripts.OnKeyDown(frame, "W")
eq(G.input.forward, false, "manual card ignores W")
env.click("close")
eq(UI._GetState(), "hidden", "manual card closed")
eq(frame.keyboardEnabled, false, "no capture after closing card")

H.finish("test_input")
