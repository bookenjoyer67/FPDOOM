-- Combat, loading screens, logout and death always release the keyboard.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot()
local M, D, UI, G = env.M, env.D, env.UI, env.G

env.openAndPlayFirstLevel()
local frame = env.refreshFrame()
env.seconds(0.2)
env.key("W", true)
env.steps(2)
eq(G.input.forward, true, "W held while playing")
local _, _, profile = UI._GetDB()
profile.save = nil
env.seconds(2.1) -- let the periodic checkpoint write a save
check(profile.save ~= nil, "periodic save before combat")

-- Combat: release first, save, hide. No auto-open when combat ends.
M.combat = true
M.SendEvent("PLAYER_REGEN_DISABLED")
eq(UI._GetState(), "hidden", "combat closes the game")
check(not frame:IsShown(), "window hidden in combat")
eq(frame.keyboardEnabled, false, "keyboard released in combat")
eq(frame.propagate, true, "propagation restored in combat")
eq(G.input.forward, false, "held movement cleared in combat")
eq(G.paused, true, "engine paused in combat")
check(profile.save ~= nil and profile.save.map == 1, "combat checkpoint saved")
contains(H.lastMessage(), "combat started", "combat message")

-- The card cannot be reopened while in combat, real or simulated.
env.command("")
eq(UI._GetState(), "hidden", "/fpdoom refuses during combat")
contains(H.lastMessage(), "in combat", "combat refusal message")
eq(frame.keyboardEnabled, false, "still no capture in combat")

-- Flight start during combat is deferred/suppressed, not popped over combat.
M.taxi = true
env.steps(3, 0.2)
eq(UI._GetState(), "hidden", "flight does not open the card during combat")
eq(frame.keyboardEnabled, false, "no capture during combat")

-- Combat ends while still on the flight: the player can open the card manually.
M.combat = false
M.SendEvent("PLAYER_REGEN_ENABLED")
eq(UI._GetState(), "hidden", "combat end does not pop the window open")
env.command("")
eq(UI._GetState(), "prompt", "manual card works after combat")
eq(env.texts().kicker.text, "IN FLIGHT", "still recognised as in flight")
env.click("resume")
eq(UI._GetState(), "playing", "resume after combat")
eq(frame.keyboardEnabled, true, "keyboard captured after resume")
env.seconds(0.1)

-- A loading screen while flying pauses, saves and closes.
env.key("W", true)
env.steps(2)
profile.save = nil
M.SendEvent("PLAYER_LEAVING_WORLD")
eq(UI._GetState(), "hidden", "leaving world closes the game")
check(not frame:IsShown(), "window hidden on loading screen")
eq(frame.keyboardEnabled, false, "keyboard released on loading screen")
eq(frame.propagate, true, "propagation restored on loading screen")
eq(G.input.forward, false, "held input cleared on loading screen")
check(profile.save ~= nil, "progress saved before leaving world")
local savedMap = profile.save.map

-- Entering the world while UnitOnTaxi is still true re-detects the flight and
-- offers the saved run again once the normal debounce has passed.
M.SendEvent("PLAYER_ENTERING_WORLD", false, true)
eq(UI._GetState(), "hidden", "entering world does not instantly capture or open")
M.Advance(0.2); M.UpdateFrames(0.2)
eq(UI._GetState(), "hidden", "first sample after re-entering world")
M.Advance(0.2); M.UpdateFrames(0.2)
eq(UI._GetState(), "prompt", "flight re-detected after loading screen")
check(env.controls().resume:IsShown(), "saved run still offered")
contains(env.texts().desc.text, "E1M" .. savedMap, "saved map shown")
env.click("resume")
eq(UI._GetState(), "playing", "resumed after loading screen")
eq(G.state, "level", "level loaded again")
eq(frame.keyboardEnabled, true, "keyboard captured again")
env.seconds(0.2)

-- Logout / reload saves synchronously before the game serializes SavedVariables.
local ticsBeforeLogout = profile.save and profile.save.leveltime or 0
env.seconds(2.1)
M.SendEvent("PLAYER_LOGOUT")
profile = select(3, UI._GetDB())
check(profile.save and profile.save.leveltime > ticsBeforeLogout, "logout checkpoint is current")
H.assertSerializable(profile.save, "profile.save after logout")
M.SendEvent("PLAYER_LEAVING_WORLD")
eq(UI._GetState(), "hidden", "leaving world after logout releases and hides")
eq(frame.keyboardEnabled, false, "keyboard disabled after logout path")
-- In a real client a new session (or another world) starts after logout/reload.
M.SendEvent("PLAYER_ENTERING_WORLD", false, true)
eq(UI._GetState(), "hidden", "entering world after logout stays hidden until a poll")

-- Landing while hidden; manual play on the ground; death closes and keeps the
-- last checkpoint.
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "card on a new flight")
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "card closed on landing")
env.command("") -- manual open on the ground
eq(UI._GetState(), "prompt", "manual card after logout path")
eq(env.texts().kicker.text, "READY WHEN YOU ARE", "ground card kicker")
env.click("resume")
eq(UI._GetState(), "playing", "manual ground play")
eq(frame.keyboardEnabled, true, "ground play captures after click")
env.seconds(2.1)
local saveBeforeDeath = profile.save and profile.save.leveltime or 0
G.player.playerstate = "dead"
M.SendEvent("PLAYER_DEAD")
eq(UI._GetState(), "hidden", "death closes the game")
check(not frame:IsShown(), "window hidden on death")
eq(frame.keyboardEnabled, false, "keyboard released on death")
profile = select(3, UI._GetDB())
check(profile.save and profile.save.leveltime >= saveBeforeDeath, "last checkpoint survives death")

-- Manual close by clicking the header X also saves and releases cleanly.
G.player.playerstate = "live"
env.command("")
eq(UI._GetState(), "prompt", "manual card for close test")
env.click("resume")
eq(UI._GetState(), "playing", "playing before header close")
env.key("W", true)
env.steps(2)
env.click("headerClose")
eq(UI._GetState(), "hidden", "header X closes the game")
eq(frame.keyboardEnabled, false, "header X releases the keyboard")
eq(frame.propagate, true, "header X restores propagation")
eq(G.input.forward, false, "header X clears held input")
eq(G.paused, true, "header X pauses the engine")

H.finish("test_combat")
