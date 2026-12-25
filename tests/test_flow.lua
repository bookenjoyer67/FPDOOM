-- Core flight lifecycle: card on takeoff, click-to-capture, save on landing,
-- continue on the next flight, pause/release, manual open.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot()
local M, D, UI, G = env.M, env.D, env.UI, env.G
local db, settings, profile = UI._GetDB()
check(settings ~= nil and profile ~= nil, "DB and profile initialized")
eq(settings.autoOpen, true, "autoOpen default")
eq(settings.autoClose, true, "autoClose default")
eq(settings.detail, "auto", "detail default")
eq(settings.sizeMode, "auto", "responsive size default")
eq(settings.width, 1037, "responsive width default at 1920x1080 UI units")
eq(settings.keys, "fps", "FPS key layout default")
eq(UI._GetState(), "hidden", "starts hidden")
eq(profile.name, "Tester", "character name in profile")

-- No taxi: polling does nothing.
env.steps(5, 0.2)
eq(UI._GetState(), "hidden", "no card on the ground")

-- Takeoff needs two samples; the card opens paused and does not capture keys.
M.taxi = true
env.step(0.2)
eq(UI._GetState(), "hidden", "one taxi sample is not enough")
env.step(0.2)
eq(UI._GetState(), "prompt", "card opens on the second sample")
local frame = env.refreshFrame()
check(frame:IsShown(), "window is shown")
eq(frame.keyboardEnabled, false, "keyboard not captured on the card")
eq(frame.propagate, true, "key propagation left alone on the card")
local c = env.controls()
eq(c.overlay:IsShown(), true, "overlay card is shown")
eq(c.resume:IsShown(), false, "no Continue without a save")
eq(c.new:IsShown(), true, "New Game is offered")
eq(c.new.label.text, "Start New Game", "New Game label")
eq(c.close.label.text, "Not now", "dismiss label")
eq(c.status.text, "IN FLIGHT", "status badge")
eq(c.pause:IsShown(), false, "pause button hidden on card")
local t = env.texts()
eq(t.kicker.text, "IN FLIGHT", "card kicker")
contains(t.desc.text, "No saved run", "card describes missing save")
contains(t.controls.text, "WASD", "controls hint")

-- "Not now" closes the card for this flight and does not reopen.
env.click("close")
eq(UI._GetState(), "hidden", "Not now hides the window")
check(not frame:IsShown(), "window hidden after Not now")
env.steps(4, 0.2)
eq(UI._GetState(), "hidden", "card stays closed for the rest of the flight")

-- Landing, then a new flight opens the card again.
env.taxiOff()
eq(UI._GetState(), "hidden", "landing while hidden stays hidden")
env.taxiOn()
eq(UI._GetState(), "prompt", "second flight opens the card")
env.click("new")
eq(UI._GetState(), "playing", "New Game starts captured play")
eq(G.state, "menu", "New Game opens the engine menu")
eq(G.menu.page, "main", "main menu page")
eq(frame.keyboardEnabled, true, "keyboard captured while playing")
eq(frame.propagate, false, "key events stop propagating while playing")
c = env.controls()
eq(c.overlay:IsShown(), false, "card hidden while playing")
eq(c.pause:IsShown(), true, "pause button shown while playing")

-- Esc on the menu's top page pauses and releases.
env.press("ESCAPE")
eq(UI._GetState(), "paused", "Esc pauses the menu")
eq(frame.keyboardEnabled, false, "Esc releases the keyboard")
eq(frame.propagate, true, "propagation restored on pause")
eq(G.state, "menu", "engine menu preserved while paused")
eq(env.texts().title.text, "Keyboard released", "pause overlay title")
eq(c.resume.label.text, "Resume", "Resume label")
eq(c.new:IsShown(), false, "New Game hidden on pause overlay")
env.click("resume")
eq(UI._GetState(), "playing", "Resume returns to captured play")
eq(frame.keyboardEnabled, true, "keyboard captured again after Resume")

-- Start a real level through the engine menus.
env.press("ENTER") -- main -> episode
eq(G.menu.page, "episode", "episode page")
env.press("ENTER") -- episode 1 -> skill
eq(G.menu.page, "skill", "skill page")
env.press("ENTER") -- Hurt me plenty
eq(G.state, "level", "level started")
eq(G.gameepisode, 1, "episode 1")
eq(G.gamemap, 1, "map 1")
eq(G.gameskill, 2, "Hurt me plenty")
env.seconds(0.2)
profile = select(3, UI._GetDB())
check(profile.save and profile.save.episode == 1 and profile.save.map == 1, "new level checkpoint saved")
local savedTics = profile.save.leveltime
check(savedTics >= 0, "save has a level time")
H.assertSerializable(db, "FlightpathDoomDB")

-- Movement and firing flow through real key events.
local x0, y0 = G.player.mo.x, G.player.mo.y
env.key("W", true)
env.seconds(0.5)
env.key("W", false)
local moved = math.sqrt((G.player.mo.x - x0) ^ 2 + (G.player.mo.y - y0) ^ 2)
check(moved > 50, "W moves the player (moved " .. tostring(moved) .. ")")
env.key("LCTRL", true)
env.steps(10)
env.key("LCTRL", false)
local view = nil
for _, f in ipairs(M.Frames()) do
	if f.scripts and f.scripts.OnMouseWheel and f.parent == frame then view = f end
end
check(view ~= nil, "game view frame found")
view.scripts.OnMouseDown(view, "LeftButton")
env.step(1 / 35)
eq(G.input.fire, true, "left click holds fire while captured")
view.scripts.OnMouseUp(view, "LeftButton")
eq(G.input.fire, false, "left mouse up releases fire")

-- Periodic checkpoint advances during play.
env.seconds(2.2)
profile = select(3, UI._GetDB())
check(profile.save.leveltime > savedTics, "periodic checkpoint advances the save")

-- Esc during a level pauses, saves and releases.
local beforePause = G.player.mo.x
env.key("W", true)
env.steps(3)
env.press("ESCAPE")
eq(UI._GetState(), "paused", "Esc pauses a level")
eq(frame.keyboardEnabled, false, "keyboard released")
eq(G.paused, true, "engine paused")
eq(G.input.forward, false, "held movement cleared on pause")
eq(env.texts().title.text, "Keyboard released", "pause overlay title")
profile = select(3, UI._GetDB())
check(profile.save and profile.save.leveltime > savedTics, "pause saves progress")
check(math.abs(G.player.mo.x - beforePause) > 0, "player moved before pause")
-- Keys do nothing on the pause overlay.
env.key("W", true); env.step(1 / 35); env.key("W", false)
eq(UI._GetState(), "paused", "keys are ignored while paused")
eq(G.input.forward, false, "no movement while paused")
env.click("resume")
eq(UI._GetState(), "playing", "Resume continues the level")
eq(G.paused, false, "engine unpaused")
env.seconds(0.1)

-- Enter also pauses (and releases) during a level.
env.press("ENTER")
eq(UI._GetState(), "paused", "Enter pauses a level")
env.click("resume")
eq(UI._GetState(), "playing", "Resume after Enter pause")

-- Landing in a level saves, pauses, releases and closes.
local preLandingX = G.player.mo.x
env.seconds(0.3)
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing closes the window")
check(not frame:IsShown(), "window hidden on landing")
eq(frame.keyboardEnabled, false, "keyboard free after landing")
eq(frame.propagate, true, "propagation restored after landing")
eq(G.paused, true, "engine paused on landing")
profile = select(3, UI._GetDB())
check(profile.save and profile.save.episode == 1 and profile.save.map == 1, "landing save exists")
H.assertSerializable(profile.save, "profile.save")

-- Next flight offers Continue with the saved level.
env.taxiOn()
eq(UI._GetState(), "prompt", "third flight opens the card")
c = env.controls()
eq(c.resume:IsShown(), true, "Continue is offered next flight")
eq(c.resume.label.text, "Continue - E1M1", "Continue names the saved level")
eq(c.new.label.text, "New Game", "New Game label with save present")
t = env.texts()
contains(t.desc.text, "E1M1", "card shows saved level")
contains(t.desc.text, "Hurt me plenty", "card shows saved difficulty")
env.click("resume")
eq(UI._GetState(), "playing", "Continue loads and captures")
eq(G.state, "level", "saved level loaded")
eq(G.gameepisode, 1, "loaded episode 1")
eq(G.gamemap, 1, "loaded map 1")
eq(G.paused, false, "loaded game unpaused")
eq(frame.keyboardEnabled, true, "keyboard captured after Continue")
check(math.abs(G.player.mo.x - preLandingX) < 300, "loaded position is near landing position")
env.seconds(0.2)

-- A manual close while playing saves and hides; /fpdoom reopens the card.
local saveTicsBeforeClose = profile.save.leveltime
env.click("pause") -- header pause button
eq(UI._GetState(), "paused", "header pause button pauses")
env.click("resume")
env.seconds(0.2)
env.command("") -- toggle closed while playing
eq(UI._GetState(), "hidden", "/fpdoom closes a running game")
check(not frame:IsShown(), "window hidden by command toggle")
eq(frame.keyboardEnabled, false, "keyboard released by command close")
profile = select(3, UI._GetDB())
check(profile.save.leveltime >= saveTicsBeforeClose, "progress saved")
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "no card after closing manually and landing")
env.command("") -- manual open on the ground
eq(UI._GetState(), "prompt", "/fpdoom opens the card on the ground")
t = env.texts()
eq(t.kicker.text, "READY WHEN YOU ARE", "manual card kicker")
eq(c.resume.label.text, "Continue - E1M1", "manual card has Continue")
env.command("") -- toggle closed
eq(UI._GetState(), "hidden", "/fpdoom closes the card")

-- Debug taxi command drives the same detection path.
M.taxi = false
env.command("debug taxi on")
eq(UI._GetState(), "hidden", "debug taxi uses normal debounce (sample 1)")
env.step(0.2)
eq(UI._GetState(), "prompt", "debug taxi opens the card on sample 2")
env.command("debug taxi off")
eq(UI._GetState(), "hidden", "debug taxi off closes the card")
env.command("debug taxi auto")
env.steps(3, 0.2)
eq(UI._GetState(), "hidden", "debug taxi auto returns to real polling")

H.assertSerializable(db, "FlightpathDoomDB at end")
H.finish("test_flow")
