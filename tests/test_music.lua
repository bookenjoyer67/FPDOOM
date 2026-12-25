-- Freedoom soundtrack playback: level/intermission/finale tracks, stop on
-- pause/landing, music toggle, failure handling, and presence of all OGG files.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot()
local M, D, UI, G = env.M, env.D, env.UI, env.G
local db, settings = UI._GetDB()
eq(settings.music, true, "music on by default")
eq(settings.mouseSens, 2.5, "new mouse-look default is 2.5")

-- All 38 shipped music files exist and are Ogg Vorbis streams.
for ep = 1, 4 do
	for map = 1, 9 do
		local path = H.ROOT .. "/FlightpathDoom/music/d_e" .. ep .. "m" .. map .. ".ogg"
		local f = io.open(path, "rb")
		check(f ~= nil, "missing music file " .. path)
		local head = f:read(4)
		local size = f:seek("end")
		f:close()
		eq(head, "OggS", "Ogg header in " .. path)
		check(size > 10000, "non-trivial music file " .. path)
	end
end
for _, name in ipairs({ "d_inter", "d_victor" }) do
	local path = H.ROOT .. "/FlightpathDoom/music/" .. name .. ".ogg"
	local f = io.open(path, "rb")
	check(f ~= nil, "missing music file " .. path)
	eq(f:read(4), "OggS", "Ogg header in " .. path)
	f:close()
end

local function trackName(path)
	if type(path) ~= "string" then return nil end
	return path:match("([^\\]+)%.ogg$")
end
local function current() return trackName(M.music.playing) end

-- Card and menus are silent; music starts with the first level tick.
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "card open")
eq(current(), nil, "no music on the card")
env.click("new")
eq(G.state, "menu", "engine menu")
env.seconds(0.2)
eq(current(), nil, "no music in the game menu")
eq(#M.music.plays, 0, "PlayMusic not called for menu")
env.press("ENTER"); env.press("ENTER"); env.press("ENTER")
eq(G.state, "level", "E1M1 running")
env.seconds(0.15)
eq(current(), "d_e1m1", "E1M1 track playing")
contains(M.music.playing, "Interface\\AddOns\\FlightpathDoom\\music\\d_e1m1.ogg", "full addon music path")
local plays = #M.music.plays
eq(plays, 1, "one PlayMusic call")

-- Same track does not restart.
env.seconds(1.0)
eq(#M.music.plays, plays, "loop is left to PlayMusic; no repeated calls")
eq(current(), "d_e1m1", "track still playing")

-- SFX toggle does not affect music.
env.command("sound")
eq(D.Sound.enabled, false, "SFX off")
eq(current(), "d_e1m1", "music unaffected by SFX toggle")
eq(#M.music.plays, plays, "no music restart from SFX toggle")
env.command("sound")
eq(D.Sound.enabled, true, "SFX on")

-- Pause stops; resume restarts the current track.
env.press("ESCAPE")
eq(UI._GetState(), "paused", "paused")
eq(current(), nil, "pause stops music")
check(M.music.stops > 0, "StopMusic called on pause")
env.click("resume")
eq(current(), "d_e1m1", "resume restarts E1M1 track")
eq(#M.music.plays, plays + 1, "resume issued one new PlayMusic")

-- /fpdoom music toggles music while playing.
plays = #M.music.plays
env.command("music")
eq(settings.music, false, "music disabled")
eq(current(), nil, "turning music off stops current track")
contains(H.lastMessage(), "music: off", "music off feedback")
env.seconds(0.3)
eq(current(), nil, "no music while disabled")
eq(#M.music.plays, plays, "no PlayMusic while disabled")
env.command("music")
eq(settings.music, true, "music enabled")
eq(current(), "d_e1m1", "re-enabling music starts current track")
contains(H.lastMessage(), "music: on", "music on feedback")

-- Level -> intermission switches to the intermission track.
G.ExitLevel()
env.step(1 / 35)
eq(G.state, "intermission", "intermission")
eq(current(), "d_inter", "intermission track playing")
-- Use/Space advances stats; second press loads the next level.
env.press("SPACE")
eq(G.state, "intermission", "first Use finishes stats count-up")
env.press("SPACE")
eq(G.state, "level", "second Use starts E1M2")
eq(G.gamemap, 2, "on E1M2")
env.step(1 / 35)
eq(current(), "d_e1m2", "E1M2 track playing")
env.seconds(0.1)

-- Final map: level music -> intermission -> finale fanfare -> title silence.
G.InitNew(2, 1, 8)
env.steps(2, 1 / 35)
eq(current(), "d_e1m8", "E1M8 track playing")
G.ExitLevel()
env.step(1 / 35)
eq(current(), "d_inter", "intermission track for final map")
env.press("SPACE")
env.press("SPACE")
eq(G.state, "finale", "finale reached")
env.step(1 / 35)
eq(current(), "d_victor", "finale track playing")
env.press("SPACE")
eq(G.state, "title", "finale returns to title")
env.step(1 / 35)
eq(current(), nil, "title screen silent")
eq(UI._GetState(), "playing", "still captured on title screen")

-- Starting a new level from title/menu and landing stops the music.
G.InitNew(2, 1, 1)
env.steps(2, 1 / 35)
eq(current(), "d_e1m1", "new run starts E1M1 track")
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing closes")
eq(current(), nil, "landing stops music")
eq(M.music.playing, nil, "no track active while hidden")

-- Next flight's Continue restarts the saved level track.
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "card on next flight")
eq(current(), nil, "card is silent again")
env.click("resume")
eq(UI._GetState(), "playing", "resumed saved level")
eq(current(), "d_e1m1", "continue restarts level track")
env.seconds(0.15)

-- Failure of PlayMusic: one warning, no retry loop, no crash.
env.press("ESCAPE")
eq(current(), nil, "paused before failure test")
M.music.fail = true
M.messages = {}
local attemptsBefore = M.music.attempts
env.click("resume")
eq(M.music.attempts, attemptsBefore + 1, "PlayMusic attempted once on resume")
eq(UI._GetState(), "playing", "game runs even if music cannot start")
env.seconds(0.5)
eq(M.music.attempts, attemptsBefore + 1, "failed PlayMusic is not retried every frame")
local warned = false
for _, m in ipairs(M.messages) do
	if m:find("could not start background music", 1, true) then warned = true end
end
check(warned, "music failure is reported once")
M.music.fail = false

-- Turning music off and on again retries and recovers.
env.command("music")
eq(settings.music, false, "music off after failure")
env.command("music")
eq(settings.music, true, "music on again")
eq(current(), "d_e1m1", "music recovers after a failed start")
eq(UI._GetState(), "playing", "still playing")

-- Status reports music and sensitivity.
M.messages = {}
env.command("status")
local foundMusic, foundSens = false, false
for _, m in ipairs(M.messages) do
	if m:find("music=on", 1, true) then foundMusic = true end
	if m:find("sens=2.5", 1, true) then foundSens = true end
end
check(foundMusic, "status shows music=on")
check(foundSens, "status shows sensitivity")

H.finish("test_music")
