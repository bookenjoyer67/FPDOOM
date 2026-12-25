-- autoClose = off: landing pauses and keeps the window open, without capture.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot({ seed = { settings = { autoClose = false } } })
local M, D, UI, G = env.M, env.D, env.UI, env.G
local _, settings = UI._GetDB()
eq(settings.autoClose, false, "seeded autoClose false")
eq(settings.autoOpen, true, "other defaults still filled")

env.openAndPlayFirstLevel()
local frame = env.refreshFrame()
eq(UI._GetState(), "playing", "playing in flight")
env.seconds(0.3)

-- Landing with autoClose off: keys are released, window remains on a pause card.
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "paused", "landing pauses instead of closing")
check(frame:IsShown(), "window stays visible after landing")
eq(frame.keyboardEnabled, false, "keyboard released after landing")
eq(frame.propagate, true, "propagation restored after landing")
eq(G.paused, true, "engine paused after landing")
local t = env.texts()
eq(t.kicker.text, "LANDED", "landed kicker")
eq(t.title.text, "Flight over", "landed title")
contains(t.desc.text, "E1M1", "landed overlay shows saved level")
check(env.controls().overlay:IsShown(), "overlay shown")
check(not env.controls().new:IsShown(), "no New Game on landing overlay")
local _, _, profile = UI._GetDB()
check(profile.save and profile.save.map == 1, "landing saved progress")

-- Resume after landing plays without a flight, still safely gated.
env.click("resume")
eq(UI._GetState(), "playing", "resume after landing")
eq(frame.keyboardEnabled, true, "keyboard captured after resume")
eq(G.paused, false, "engine running")
env.seconds(0.2)
eq(env.controls().status.text, "ON THE GROUND", "status reflects no flight")
env.press("P") -- header pause button is not used here; P releases cleanly
eq(UI._GetState(), "paused", "P pauses ground play")
eq(env.texts().title.text, "Keyboard released", "manual pause title, not landed")
env.click("resume")
env.seconds(0.1)

-- Closing explicitly hides.
env.click("close")
eq(UI._GetState(), "hidden", "close hides the window")
check(not frame:IsShown(), "window hidden")
eq(G.paused, true, "engine paused after close")
eq(frame.keyboardEnabled, false, "keyboard free after close")

-- Card open during landing: it stays, marked as ended.
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "new flight opens the card")
t = env.texts()
eq(t.kicker.text, "IN FLIGHT", "card kicker in flight")
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "prompt", "card stays open after landing with autoClose off")
check(frame:IsShown(), "window still shown")
eq(frame.keyboardEnabled, false, "card never captured the keyboard")
eq(t.kicker.text, "FLIGHT ENDED", "card kicker after landing")
env.click("close")
eq(UI._GetState(), "hidden", "Not now closes the card")

-- Turning autoClose back on makes the next landing close again.
env.command("autoclose on")
eq(settings.autoClose, true, "autoclose command sets true")
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "card on another flight")
env.click("resume")
eq(UI._GetState(), "playing", "continue run")
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "autoClose on closes on landing")
check(not frame:IsShown(), "window hidden after landing")
eq(frame.keyboardEnabled, false, "keyboard released")

H.finish("test_autoclose")
