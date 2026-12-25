-- New FPS-style default controls: WASD + hold-RMB look + LMB fire + E use,
-- no letter turn keys, wheel weapon cycling, and wheel zoom on the automap.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq = H.check, H.eq

local env = H.boot()
local M, D, UI, G = env.M, env.D, env.UI, env.G
local _, settings = UI._GetDB()
eq(settings.keys, "fps", "default layout is fps")

env.openAndPlayFirstLevel()
local frame = env.refreshFrame()
local function findView()
	for _, f in ipairs(M.Frames()) do
		if f.scripts and f.scripts.OnMouseWheel and f.parent == frame then return f end
	end
end
local view = findView()
check(view ~= nil, "view frame found")

-- WASD movement / strafing.
local x0, y0 = G.player.mo.x, G.player.mo.y
env.key("W", true)
eq(G.input.forward, true, "W moves forward")
env.seconds(0.25)
env.key("W", false)
eq(G.input.forward, false, "W released")
local moved = math.sqrt((G.player.mo.x - x0) ^ 2 + (G.player.mo.y - y0) ^ 2)
check(moved > 20, "W actually moved the player (" .. moved .. ")")
env.key("A", true)
eq(G.input.strafeleft, true, "A strafes left")
env.key("A", false)
env.key("D", true)
eq(G.input.straferight, true, "D strafes right")
env.key("D", false)

-- E and F and Space all use.
env.key("E", true)
eq(G.input.use, true, "E uses")
env.key("E", false)
eq(G.input.use, false, "E released")
env.key("F", true)
eq(G.input.use, true, "F uses as backup")
env.key("F", false)
env.key("SPACE", true)
eq(G.input.use, true, "Space uses as backup")
env.key("SPACE", false)

-- Q and E do not turn any more (E is Use, Q is unmapped).
local angleBefore = G.player.mo.angle
env.key("Q", true)
env.seconds(0.2)
env.key("Q", false)
eq(G.player.mo.angle, angleBefore, "Q does not turn the player")
eq(G.input.left, false, "Q does not set turn-left")
eq(G.input.right, false, "Q does not set turn-right")
env.key("E", true)
env.seconds(0.15)
env.key("E", false)
eq(G.player.mo.angle, angleBefore, "E uses instead of turning")

-- Left Ctrl still fires.
env.key("LCTRL", true)
eq(G.input.fire, true, "Ctrl fires as backup")
env.key("LCTRL", false)
eq(G.input.fire, false, "Ctrl released")

-- Left mouse fires, right mouse looks, and both work at the same time.
M.cursorX = 100
view.scripts.OnMouseDown(view, "RightButton")
M.cursorX = 170
env.steps(4)
check(G.player.mo.angle ~= angleBefore, "holding right mouse turns the view")
local afterLook = G.player.mo.angle
eq(G.input.fire, false, "right mouse does not fire")
view.scripts.OnMouseDown(view, "LeftButton")
eq(G.input.fire, true, "left mouse fires while right mouse is held")
eq(D.AM.active, false, "automap is not active")
-- Right-button look continues while firing.
M.cursorX = 210
env.steps(3)
check(G.player.mo.angle ~= afterLook, "look continues while firing")
eq(G.input.fire, true, "firing stays held during look")
view.scripts.OnMouseUp(view, "RightButton")
local frozen = G.player.mo.angle
M.cursorX = 300
env.steps(4)
eq(G.player.mo.angle, frozen, "releasing right mouse stops turning")
eq(G.input.fire, true, "left mouse still fires after releasing look")
view.scripts.OnMouseUp(view, "LeftButton")
eq(G.input.fire, false, "releasing left mouse stops firing")

-- Mouse wheel cycles owned weapons.
local p = G.player
p.weaponowned[0], p.weaponowned[1] = true, true
p.weaponowned[2], p.weaponowned[3], p.weaponowned[4] = true, true, true
p.weaponowned[5], p.weaponowned[6] = false, false
D.AM.active = false

p.readyweapon = 1
G.input.weapon = nil
view.scripts.OnMouseWheel(view, 1)
eq(G.input.weapon, 2, "wheel up from pistol selects shotgun")

p.readyweapon = 2
G.input.weapon = nil
view.scripts.OnMouseWheel(view, -1)
eq(G.input.weapon, 1, "wheel down from shotgun selects pistol")

p.readyweapon = 3
G.input.weapon = nil
view.scripts.OnMouseWheel(view, 1)
eq(G.input.weapon, 4, "wheel up from chaingun selects rocket launcher")

p.readyweapon = 4
G.input.weapon = nil
view.scripts.OnMouseWheel(view, 1)
eq(G.input.weapon, 0, "wheel up wraps past unowned slots to fist/chainsaw")

p.readyweapon = 1
p.weaponowned[2] = false -- skip the unowned shotgun
G.input.weapon = nil
view.scripts.OnMouseWheel(view, 1)
eq(G.input.weapon, 3, "wheel skips weapons that are not owned")

p.weaponowned[2] = true
p.readyweapon = 1
G.input.weapon = nil
view.scripts.OnMouseWheel(view, 0)
eq(G.input.weapon, nil, "zero wheel delta does nothing")

-- The engine consumes the queued weapon selection and starts switching.
view.scripts.OnMouseWheel(view, 1)
eq(G.input.weapon, 2, "queued shotgun switch")
env.steps(2)
check(p.pendingweapon == 2 or p.readyweapon == 2, "engine accepted the wheel-selected weapon")

-- While the automap is open the wheel still zooms and does not queue a weapon.
D.AM.active = true
G.input.weapon = nil
local zoomBefore = D.AM.scale
view.scripts.OnMouseWheel(view, 1)
eq(G.input.weapon, nil, "wheel does not select a weapon on the automap")
check(D.AM.scale ~= zoomBefore, "wheel changes automap zoom")
D.AM.active = false
p.readyweapon = 2
p.pendingweapon = D.wp_nochange
G.input.weapon = nil
view.scripts.OnMouseWheel(view, 1)
eq(G.input.weapon, 3, "wheel selects weapons again after closing the automap")

-- Releasing capture with right mouse held clears look state and inputs.
M.cursorX = 150
view.scripts.OnMouseDown(view, "RightButton")
view.scripts.OnMouseDown(view, "LeftButton")
env.key("W", true)
env.steps(2)
env.press("ESCAPE")
eq(UI._GetState(), "paused", "Esc pauses while holding both mouse buttons")
env.click("resume")
env.steps(2)
local afterResume = G.player.mo.angle
M.cursorX = 400
env.steps(5)
eq(G.player.mo.angle, afterResume, "look state did not survive pause/resume")
eq(G.input.fire, false, "fire state did not survive pause/resume")
eq(G.input.forward, false, "movement did not survive pause/resume")
view.scripts.OnMouseUp(view, "RightButton")
view.scripts.OnMouseUp(view, "LeftButton")

-- If OnMouseUp is ever missed, the physical-button check stops looking.
local fakeRight = true
IsMouseButtonDown = function(button) return button == "RightButton" and fakeRight or false end
M.cursorX = 200
view.scripts.OnMouseDown(view, "RightButton")
M.cursorX = 250
env.steps(3)
local lookBeforeMiss = G.player.mo.angle
fakeRight = false -- button released without OnMouseUp reaching the view
M.cursorX = 350
env.steps(5)
eq(G.player.mo.angle, lookBeforeMiss, "look stops when the right button is no longer down")
G.input.fire = false
view.scripts.OnMouseUp(view, "RightButton")
IsMouseButtonDown = nil

H.finish("test_fps_controls")
