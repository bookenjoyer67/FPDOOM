-- Shared harness for headless Flightpath Doom tests (LuaJIT + mock_wow.lua).
local H = {}
local ROOT = os.getenv("FPD_ROOT") or "/home/computing/wow-addons"
H.ROOT = ROOT

function H.boot(opts)
	opts = opts or {}
	local M = dofile(ROOT .. "/FlightpathDoom/tests/mock_wow.lua")
	M.playerName = opts.playerName or "Tester"
	M.realm = opts.realm or "TestRealm"
	if opts.taxi ~= nil then M.taxi = opts.taxi end
	if opts.combat ~= nil then M.combat = opts.combat end
	if opts.seed then FlightpathDoomDB = opts.seed end
	M.LoadAddon(ROOT .. "/FlightpathDoom", "FlightpathDoom.toc")
	M.SendEvent("ADDON_LOADED", "FlightpathDoom")
	M.SendEvent("PLAYER_LOGIN")
	M.SendEvent("PLAYER_ENTERING_WORLD", true, false)
	local D = FPDEngine
	local env = { M = M, D = D, G = D.G, UI = D.UI, frame = nil, view = nil }
	H.env = env

	function env.refreshFrame()
		env.frame = env.UI._GetFrame()
		return env.frame
	end
	function env.controls()
		env.refreshFrame()
		return env.UI._GetControls()
	end
	function env.texts()
		return env.UI._GetOverlayText()
	end
	function env.step(dt)
		dt = dt or (1 / 35)
		M.Advance(dt)
		M.UpdateFrames(dt)
	end
	function env.steps(n, dt)
		for _ = 1, n do env.step(dt) end
	end
	function env.seconds(sec, dt)
		dt = dt or (1 / 35)
		local elapsed = 0
		while elapsed < sec - 1e-9 do
			local d = math.min(dt, sec - elapsed)
			env.step(d)
			elapsed = elapsed + d
		end
	end
	function env.key(k, down)
		local f = env.refreshFrame()
		assert(f, "frame does not exist")
		if down then
			f.scripts.OnKeyDown(f, k)
		else
			f.scripts.OnKeyUp(f, k)
		end
	end
	function env.press(k, settle)
		env.key(k, true)
		if settle ~= false then env.step(1 / 35) end
		env.key(k, false)
	end
	function env.click(name)
		local c = env.controls()
		local b = c[name]
		assert(b, "no control named " .. tostring(name))
		assert(b:IsShown(), "clicked hidden control " .. tostring(name))
		b:Click()
	end
	function env.taxiOn()
		M.taxi = true
		env.step(0.2); env.step(0.2)
	end
	function env.taxiOff()
		M.taxi = false
		env.step(0.2)
	end
	function env.command(msg)
		SlashCmdList.FLIGHTPATHDOOM(msg)
	end
	function env.startLevel()
		-- Card -> New Game -> Episode 1 -> Hurt me plenty -> E1M1.
		env.click("new")
		env.press("ENTER") -- main menu: New Game
		env.press("ENTER") -- episode menu: Episode 1
		env.press("ENTER") -- skill menu: Hurt me plenty
		env.seconds(0.15)
	end
	function env.openAndPlayFirstLevel()
		env.taxiOn()
		assert(env.UI._GetState() == "prompt", "flight card did not open")
		env.startLevel()
		env.refreshFrame()
		assert(env.G.state == "level", "did not enter a level, state=" .. tostring(env.G.state))
	end

	M.messages = {}
	return env
end

function H.check(cond, msg)
	if not cond then error("FAIL: " .. tostring(msg), 2) end
end

function H.eq(actual, expected, msg)
	if actual ~= expected then
		error(string.format("FAIL: %s (expected %s, got %s)", tostring(msg), tostring(expected), tostring(actual)), 2)
	end
end

function H.contains(haystack, needle, msg)
	if type(haystack) ~= "string" or not haystack:find(needle, 1, true) then
		error(string.format("FAIL: %s (%q does not contain %q)", tostring(msg), tostring(haystack), tostring(needle)), 2)
	end
end

function H.lastMessage()
	local M = H.env.M
	return M.messages[#M.messages]
end

-- SavedVariables can only hold plain data: no functions, userdata, threads,
-- metatables or cyclic tables.
function H.assertSerializable(value, label)
	local seen = {}
	local function walk(v, path)
		local t = type(v)
		if t == "nil" or t == "boolean" or t == "number" or t == "string" then return end
		if t ~= "table" then error("FAIL: " .. path .. " is not serializable (" .. t .. ")", 2) end
		if seen[v] then error("FAIL: " .. path .. " contains a cycle or shared table reference", 2) end
		seen[v] = true
		for k, val in pairs(v) do
			local kt = type(k)
			if kt ~= "string" and kt ~= "number" then
				error("FAIL: " .. path .. " has a non-serializable key type " .. kt, 2)
			end
			walk(val, path .. "." .. tostring(k))
		end
		seen[v] = nil
	end
	walk(value, label or "root")
end

function H.finish(name)
	print(name .. ": ALL OK")
end

return H
