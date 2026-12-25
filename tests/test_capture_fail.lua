-- If WoW refuses SetPropagateKeyboardInput (combat lockdown), the addon must
-- not enable the keyboard anyway; it stays safely paused with an explanation.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot()
local M, UI, G = env.M, env.UI, env.G
env.openAndPlayFirstLevel()
local frame = env.refreshFrame()
env.seconds(0.2)

-- Pause normally.
env.press("ESCAPE")
eq(UI._GetState(), "paused", "paused normally")
eq(frame.keyboardEnabled, false, "keyboard disabled")

-- Simulate the restricted call failing.
frame.SetPropagateKeyboardInput = function() error("SetPropagateKeyboardInput is forbidden") end
env.click("resume")
eq(UI._GetState(), "paused", "failed capture leaves the pause card up")
eq(frame.keyboardEnabled, false, "keyboard NOT enabled when consumption cannot be installed")
eq(G.paused, true, "engine stays paused")
eq(G.input.forward, false, "input stays clear")
contains(env.texts().msg.text, "Could not take the keyboard safely", "failure explained on the card")
eq(env.controls().resume:IsShown(), true, "player can retry")

-- Retrying once the restriction is gone works.
frame.SetPropagateKeyboardInput = nil -- fall back to the class method
env.click("resume")
eq(UI._GetState(), "playing", "retry succeeds")
eq(frame.keyboardEnabled, true, "keyboard enabled on retry")
eq(G.paused, false, "engine unpaused on retry")
env.seconds(0.2)

-- Same check for Continue from the flight card: the save loads, capture fails,
-- and the game must end up paused rather than half-captured.
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landed")
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "card on next flight")
frame.SetPropagateKeyboardInput = function() error("restricted") end
env.click("resume")
eq(UI._GetState(), "paused", "Continue falls back to the pause card if capture fails")
eq(frame.keyboardEnabled, false, "keyboard still not enabled on failed Continue")
eq(G.state, "level", "save was loaded")
eq(G.paused, true, "loaded level held paused")
eq(G.input.forward, false, "no held input")
contains(env.texts().msg.text, "Could not take the keyboard safely", "Continue failure explained")
frame.SetPropagateKeyboardInput = nil
env.click("resume")
eq(UI._GetState(), "playing", "Resume from that pause works")
eq(frame.keyboardEnabled, true, "keyboard enabled")
eq(G.paused, false, "engine running")
env.seconds(0.1)
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing closes cleanly")
eq(frame.keyboardEnabled, false, "keyboard disabled")

H.finish("test_capture_fail")
