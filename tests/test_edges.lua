-- Intermission/finale handling, carry-over, reset, failed saves.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot()
local M, D, UI, G = env.M, env.D, env.UI, env.G

------------------------------------------------------------------------ 1. exit level -> land -> next level starts saved
env.openAndPlayFirstLevel()
local frame = env.refreshFrame()
local _, _, profile = UI._GetDB()
-- Give the player some carried state and a keycard that must be stripped.
G.player.armorpoints = 42
G.player.ammo[0] = 33
G.player.cards[0] = true
G.ExitLevel()
env.step(1 / 35)
eq(G.state, "intermission", "level exit enters intermission")
eq(G.nextmap, 2, "next map is E1M2")
eq(G.wi.tic < 100, true, "stats are still ticking")

M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing on the stats screen closes")
check(not frame:IsShown(), "window hidden")
eq(frame.keyboardEnabled, false, "keyboard released")
eq(G.state, "level", "intermission was advanced on landing")
eq(G.gamemap, 2, "engine advanced to E1M2")
check(profile.save ~= nil, "next level was checkpointed")
eq(profile.save.episode, 1, "save episode 1")
eq(profile.save.map, 2, "save map 2 (completion preserved)")
eq(profile.save.player.armorpoints, 42, "armor carried into the next level save")
eq(profile.save.player.ammo[1], 33, "ammo carried into the next level save (index 0 -> 1)")
eq(profile.save.player.cards[1], false, "keycards stripped by level completion")
eq(G.paused, true, "checkpointed next level is paused after landing")
H.assertSerializable(profile.save, "intermission-checkpoint save")

------------------------------------------------------------------------ 2. continue that save on the next flight
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "card on next flight")
local c = env.controls()
eq(c.resume.label.text, "Continue - E1M2", "Continue offers E1M2")
env.click("resume")
eq(UI._GetState(), "playing", "continue playing")
eq(G.gamemap, 2, "loaded into E1M2")
eq(G.player.armorpoints, 42, "loaded armor")
eq(G.player.ammo[0], 33, "loaded ammo")
eq(G.player.cards[0], false, "loaded cards are stripped")
eq(G.paused, false, "loaded game resumes unpaused")
eq(frame.keyboardEnabled, true, "keyboard captured after continue")
env.seconds(0.2)

------------------------------------------------------------------------ 3. pause on the stats screen advances and checkpoints too
G.ExitLevel()
env.step(1 / 35)
eq(G.state, "intermission", "E1M2 exit enters intermission")
eq(G.nextmap, 3, "next map E1M3")
env.press("ESCAPE")
eq(UI._GetState(), "paused", "Esc on stats screen pauses")
eq(G.state, "level", "pause advanced past stats and saved the next level")
eq(G.gamemap, 3, "engine now on E1M3")
eq(profile.save.map, 3, "E1M3 start checkpoint saved")
eq(env.texts().title.text, "Keyboard released", "pause overlay shown")
eq(frame.keyboardEnabled, false, "keyboard free while paused")
env.click("resume")
eq(UI._GetState(), "playing", "resume from stats-screen pause")
eq(G.gamemap, 3, "still on E1M3")
eq(frame.keyboardEnabled, true, "keyboard recaptured")
env.seconds(0.15)

------------------------------------------------------------------------ 4. logout on the stats screen saves the next level
G.ExitLevel()
env.step(1 / 35)
eq(G.nextmap, 4, "next map E1M4")
M.SendEvent("PLAYER_LOGOUT")
eq(profile.save.map, 4, "logout on stats screen checkpointed E1M4")
eq(G.gamemap, 4, "engine advanced as part of the logout save")
eq(G.state, "level", "engine on E1M4 after logout handling")
M.SendEvent("PLAYER_LEAVING_WORLD")
eq(UI._GetState(), "hidden", "leaving world hides")
eq(frame.keyboardEnabled, false, "keyboard released on logout path")
M.SendEvent("PLAYER_ENTERING_WORLD", false, true) -- new session/world after logout
eq(UI._GetState(), "hidden", "entering world after logout does not auto-open")

------------------------------------------------------------------------ 5. finish the episode via landing on the final stats screen
M.taxi = false
env.step(0.2)
env.command("")
eq(UI._GetState(), "prompt", "manual card on the ground")
env.click("resume")
eq(UI._GetState(), "playing", "continue E1M4")
G.InitNew(2, 1, 8) -- jump to the episode's final map
env.seconds(0.1)
env.command("save")
eq(profile.save.map, 8, "E1M8 checkpoint exists before the finale")
G.ExitLevel()
env.step(1 / 35)
eq(G.state, "intermission", "final map stats")
eq(G.nextmap, nil, "final map has no next map")
-- Pretend a flight is in progress, then land on the final stats screen.
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "playing", "still playing when the simulated flight starts")
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing on final stats closes")
eq(G.state, "finale", "final stats advanced to the finale")
eq(profile.save, nil, "finished episode save is cleared")
eq(profile.cleared[1], true, "episode 1 marked cleared")
H.assertSerializable(profile, "profile after finale")

------------------------------------------------------------------------ 6. next flight reports the cleared episode and offers a fresh game
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "card after finale")
c = env.controls()
eq(c.resume:IsShown(), false, "no Continue after episode cleared")
eq(c.new.label.text, "Start New Game", "fresh game label")
contains(env.texts().desc.text, "Episode 1 cleared", "card mentions cleared episode")
contains(env.texts().desc.text, "No run in progress", "card explains no run")
env.click("new")
env.press("ENTER"); env.press("ENTER"); env.press("ENTER")
env.seconds(0.15)
eq(G.state, "level", "new game running")
eq(profile.save.map, 1, "new run checkpointed at E1M1")
eq(profile.cleared[1], true, "cleared marker survives starting a new run")

------------------------------------------------------------------------ 7. /fpdoom reset asks for confirmation, then clears everything
env.command("reset")
check(profile.save ~= nil, "reset without confirm keeps the run")
contains(H.lastMessage(), "reset confirm", "reset asks for confirmation")
env.command("reset confirm")
eq(UI._GetState(), "hidden", "confirmed reset closes the window")
check(not frame:IsShown(), "window hidden by reset")
eq(frame.keyboardEnabled, false, "keyboard free after reset")
eq(frame.propagate, true, "propagation restored by reset")
eq(profile.save, nil, "confirmed reset clears the save")
eq(profile.cleared[1], nil, "confirmed reset clears episode marks")
eq(G.state, "title", "confirmed reset returns the engine to title")
eq(G.paused, false, "engine not left paused after reset")
M.taxi = false
env.step(0.2)
env.command("")
eq(UI._GetState(), "prompt", "manual card after reset")
contains(env.texts().desc.text, "No saved run", "card confirms no run after reset")
env.click("close")

------------------------------------------------------------------------ 8. a dead player cannot be saved, and pausing must not crash or lie
env.command("")
env.click("new")
env.press("ENTER"); env.press("ENTER"); env.press("ENTER")
env.seconds(0.15)
eq(G.state, "level", "level for failed-save test")
local before = profile.save.leveltime
G.player.playerstate = "dead"
env.press("P")
eq(UI._GetState(), "paused", "pause still works when the engine refuses a save")
eq(frame.keyboardEnabled, false, "keyboard released even when save fails")
eq(G.input.forward, false, "input cleared even when save fails")
check(profile.save and profile.save.leveltime == before, "previous good checkpoint is kept")
G.player.playerstate = "live"
env.click("resume")
eq(UI._GetState(), "playing", "resume after failed-save pause")
eq(frame.keyboardEnabled, true, "keyboard captured after resume")
env.seconds(0.1)

------------------------------------------------------------------------ 9. no functions, cycles or weird keys reach SavedVariables
H.assertSerializable(UI._GetDB(), "FlightpathDoomDB")
H.finish("test_edges")
