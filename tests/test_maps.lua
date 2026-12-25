-- All 36 maps in all four load-on-demand episode addons start, render and
-- (for each episode's final map) reach the finale and mark the episode cleared.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq = H.check, H.eq

local env = H.boot()
local M, D, UI, G = env.M, env.D, env.UI, env.G
env.openAndPlayFirstLevel()
local _, _, profile = UI._GetDB()

local function errorsSince(mark)
	for i = mark + 1, #M.messages do
		local m = M.messages[i]
		if m:find("render error", 1, true) or m:find("could not load", 1, true) or m:find("is not available", 1, true) then
			return m
		end
	end
	return nil
end

local started = 0
for ep = 1, 4 do
	for map = 1, 9 do
		local mark = #M.messages
		G.InitNew(2, ep, map) -- Hurt me plenty
		eq(G.state, "level", "level state for E" .. ep .. "M" .. map)
		eq(G.gameepisode, ep, "episode for E" .. ep .. "M" .. map)
		eq(G.gamemap, map, "map for E" .. ep .. "M" .. map)
		check(G.player.mo ~= nil, "player mobj spawned for E" .. ep .. "M" .. map)
		env.steps(3, 1 / 35)
		check(D.MAPS["E" .. ep .. "M" .. map] ~= nil, "map data loaded for E" .. ep .. "M" .. map)
		local err = errorsSince(mark)
		check(err == nil, "no error on E" .. ep .. "M" .. map .. ": " .. tostring(err))
		eq(UI._GetState(), "playing", "still playing on E" .. ep .. "M" .. map)
		started = started + 1
	end

	-- Final map -> stats -> finale -> wrapper clears the episode marker.
	local mark = #M.messages
	G.InitNew(2, ep, 8)
	env.steps(2, 1 / 35)
	G.ExitLevel()
	env.steps(2, 1 / 35)
	eq(G.state, "intermission", "E" .. ep .. "M8 enters intermission")
	eq(G.nextmap, nil, "E" .. ep .. "M8 has no next map")
	G.Continue() -- finish the stats count-up
	G.Continue() -- WorldDone -> finale
	env.steps(2, 1 / 35)
	eq(G.state, "finale", "E" .. ep .. "M8 enters finale")
	check(profile.cleared[ep] == true, "episode " .. ep .. " marked cleared at finale")
	check(profile.save == nil, "episode " .. ep .. " finale clears the active run save")
	local err = errorsSince(mark)
	check(err == nil, "no error at episode " .. ep .. " finale: " .. tostring(err))
	-- Leave the finale through the title so the next InitNew starts clean.
	G.Continue()
	eq(G.state, "title", "finale returns to title")
end
eq(started, 36, "all 36 maps were started")

-- The marker survives a new run; clearedLine lists all four afterwards and
-- the card's description mentions them.
check(profile.cleared[1] and profile.cleared[2] and profile.cleared[3] and profile.cleared[4], "all episodes cleared")
G.InitNew(2, 1, 1)
env.steps(2, 1 / 35)
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing after the map tour hides the game")
eq(profile.save.map, 1, "save from the final tour level was flushed")
env.command("")
eq(UI._GetState(), "prompt", "manual card after the tour")
local desc = env.texts().desc.text
check(desc:find("Episodes 1, 2, 3, 4 cleared", 1, true) ~= nil, "card lists all cleared episodes: " .. desc)
env.click("close")
eq(UI._GetState(), "hidden", "card closed")

H.assertSerializable(UI._GetDB(), "FlightpathDoomDB after map tour")
H.finish("test_maps")
