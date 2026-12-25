-- Flightpath Doom: flight-aware window, safe input capture, saves and commands.
-- The Doom engine and gameplay modules live in the other src/ files, adapted
-- from Freedoom Arcade 0.3.0 by petllama (GPL-2.0-or-later); see NOTICE.md.
local D = FPDEngine
local UI = {}
D.UI = UI
local G, R, Draw = D.G, D.R, D.Draw
local floor = math.floor

local ADDON_NAME = "FlightpathDoom"
local ADDON_LABEL = "Flightpath Doom"
local POLL_INTERVAL = 0.2
local AUTOSAVE_INTERVAL = 2
local MIN_WIDTH, MAX_WIDTH = 400, 1600
local AUTO_MIN_WIDTH = 560
local AUTO_HEIGHT_FRACTION = 0.72
local CARD_SCALE_MAX = 1.6
local SETTINGS_W = 600
local SETTINGS_ROW = 28
local SETTINGS_SECTION = 24
local SETTINGS_SCALE_MAX = 1.8

local SKILL_NAMES = {
	"I'm too young to die",
	"Hey, not too rough",
	"Hurt me plenty",
	"Ultra-Violence",
	"Nightmare!",
}

local DEFAULTS = {
	sizeMode = "auto", -- auto follows the screen; custom keeps a chosen width
	detail = "auto",
	autoQuality = "high",
	keys = "fps",
	sound = true,
	music = true,
	showFPS = false,
	autoOpen = true,
	autoClose = true,
	mouseSens = 2.5, -- v0.3 default; 1.0 was the old v0.1/v0.2 default
	alwaysRun = true,
}

------------------------------------------------------------------------ state
local db, settings, profile, profileKey

local frame, view, overlay, header, card, grip
local ovKicker, ovTitle, ovDesc, ovMsg, ovControls1, ovControls2
local cardResume, cardNew, cardClose, cardSettings
local hdrPause, hdrClose, hdrSettings, titleText, statusText, fpsText
local resizing, resizeStartX, resizeStartWidth = false, 0, 0

local settingsFrame, settingsBlocker
local settingsOpen, settingsUiScale = false, 1
local refreshSettings, layoutSettingsScale, hideSettingsOnly, createSettingsFrame
local settingsRefreshers, settingsControls, settingsSliders, resetRunArmed

local phase = "hidden" -- hidden | prompt | paused | playing
local capturing = false
local running = false
local pauseContext, promptNotice
local initialized, worldReady, inCombat = false, false, false
local accumulator, autosaveElapsed = 0, 0
local lastEngineState
local looking, lastCursorX
local fpsFrames, fpsTime, fpsValue = 0, 0, 0
local currentMusic, musicWarned
local autoState = { since = 0, frames = 0, cost = 0, noUpgrade = false }
local flight = { active = false, pending = nil, count = 0, poll = 0, sim = nil }
local eventFrame
local keymap = {}
local held = {}
local inp = G.input

-- Forward declarations for functions used before their definitions.
local clearInput, startCapture, stopCapture, refreshHeader, refreshOverlay, setOverlayMessage
local enterPrompt, beginPlaying, enterPaused, hideWindow, checkpoint
local applySize, applyDetail, applyPosition, resetAutoWindow, currentDetailLevel
local onFrameUpdate, onKeyDown, onKeyUp, onViewMouseDown, onViewMouseUp, onViewMouseWheel
local onEvent, onFlightUpdate, pollFlightNow, resetFlightTracking
local stopResize, onResizeUpdate

------------------------------------------------------------------------ helpers
local function nowSec()
	if type(GetTime) == "function" then return GetTime() end
	return 0
end

local function nowMs()
	if type(debugprofilestop) == "function" then return debugprofilestop() end
	return nil
end

local function clampWidth(w)
	w = tonumber(w) or 900
	w = floor(w + 0.5)
	if w < MIN_WIDTH then return MIN_WIDTH end
	if w > MAX_WIDTH then return MAX_WIDTH end
	return w
end

local function uiScreenSize()
	local sw, sh = 1920, 1080
	if UIParent and type(UIParent.GetWidth) == "function" then
		local v = UIParent:GetWidth()
		if type(v) == "number" and v > 0 then sw = v end
	end
	if UIParent and type(UIParent.GetHeight) == "function" then
		local v = UIParent:GetHeight()
		if type(v) == "number" and v > 0 then sh = v end
	end
	return sw, sh
end

-- Responsive default: the 4:3 game view takes about 72% of the available UI
-- height. Using UIParent's dimensions makes the result independent of the
-- player's UI scale: 1080p at scale 1 gives ~1037x778, and a 4K screen at a
-- high scale gives a proportionally similar window. It never exceeds 90% of
-- the screen width or the 1600-unit renderer/window cap.
local function computeAutoWidth()
	local sw, sh = uiScreenSize()
	local w = floor(sh * AUTO_HEIGHT_FRACTION * 4 / 3 + 0.5)
	local cap = floor(math.min(MAX_WIDTH, sw * 0.90))
	local low = math.min(AUTO_MIN_WIDTH, cap)
	if w > cap then w = cap elseif w < low then w = low end
	return clampWidth(w)
end

local function clampNumber(v, lo, hi, fallback)
	v = tonumber(v)
	if not v then return fallback end
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

local function charInfo()
	local name = "Player"
	local realm = "Realm"
	if type(UnitName) == "function" then
		local n = UnitName("player")
		if type(n) == "string" and n ~= "" then name = n end
	end
	if type(GetRealmName) == "function" then
		local r = GetRealmName()
		if type(r) == "string" and r ~= "" then realm = r end
	end
	return name, name .. " - " .. realm
end

local function loadProfile()
	local name, key = charInfo()
	profileKey = key
	local p = db.profiles[key]
	if type(p) ~= "table" then p = {}; db.profiles[key] = p end
	if type(p.cleared) ~= "table" then p.cleared = {} end
	if type(p.save) ~= "table" then p.save = nil end
	p.name = name
	profile = p
	return p
end

local function initDB()
	if type(FlightpathDoomDB) ~= "table" then FlightpathDoomDB = {} end
	db = FlightpathDoomDB
	if type(db.settings) ~= "table" then db.settings = {} end
	settings = db.settings

	-- Values from before sizeMode existed (v0.1): a stored 640 was the old
	-- fixed default, so move those saves to auto; anything else was a deliberate
	-- /fpdoom size choice and stays custom.
	local hadSizeMode = settings.sizeMode ~= nil
	local oldWidth = tonumber(settings.width)
	local oldVersion = tonumber(db.version) or 0
	local oldSens = tonumber(settings.mouseSens)

	for k, v in pairs(DEFAULTS) do
		if settings[k] == nil then settings[k] = v end
	end

	if settings.keys == "qwerty" then settings.keys = "fps" end
	if not UI.KEYS[settings.keys] then settings.keys = DEFAULTS.keys end

	if not hadSizeMode then
		if oldWidth == nil or oldWidth == 640 then
			settings.sizeMode = "auto"
		else
			settings.sizeMode = "custom"
		end
	end
	if settings.sizeMode ~= "auto" and settings.sizeMode ~= "custom" then settings.sizeMode = "auto" end
	if settings.sizeMode == "auto" then
		settings.width = computeAutoWidth()
	else
		settings.width = clampWidth(oldWidth or 900)
	end

	if settings.detail ~= "auto" and settings.detail ~= "high" and settings.detail ~= "low" then
		settings.detail = DEFAULTS.detail
	end
	if settings.autoQuality ~= "low" and settings.autoQuality ~= "high" then
		settings.autoQuality = "high"
	end
	-- v0.1/v0.2 shipped with a 1.0 look sensitivity that felt sluggish. Move
	-- only that old default to the new 2.5 default; keep deliberate values.
	if oldVersion < 3 and (oldSens == nil or math.abs(oldSens - 1.0) < 1e-9) then
		settings.mouseSens = DEFAULTS.mouseSens
	end
	settings.mouseSens = clampNumber(settings.mouseSens, 0.1, 10, DEFAULTS.mouseSens)
	settings.autoOpen = settings.autoOpen and true or false
	settings.autoClose = settings.autoClose and true or false
	settings.sound = settings.sound and true or false
	settings.music = settings.music and true or false
	settings.showFPS = settings.showFPS and true or false
	settings.alwaysRun = settings.alwaysRun and true or false
	if type(settings.pos) ~= "table" then settings.pos = nil end
	if type(db.profiles) ~= "table" then db.profiles = {} end
	db.version = 3
	loadProfile()
end

local function applySettingsToEngine()
	G.alwaysRun = settings.alwaysRun and true or false
	D.Sound.enabled = settings.sound and true or false
end

local function playClock(save)
	local tics = tonumber(save.leveltime) or 0
	local sec = floor(tics / 35)
	return string.format("%02d:%02d", floor(sec / 60) % 100, sec % 60)
end

local function saveLine(save)
	if type(save) ~= "table" then return nil end
	local ep, map = tonumber(save.episode), tonumber(save.map)
	if not ep or not map then return nil end
	local skill = SKILL_NAMES[(tonumber(save.skill) or 2) + 1] or "Hurt me plenty"
	return string.format("E%dM%d  |  %s  |  %s played", ep, map, skill, playClock(save))
end

local function clearedLine()
	local out = {}
	for ep = 1, 4 do
		if profile.cleared[ep] then out[#out + 1] = tostring(ep) end
	end
	if #out == 0 then return nil end
	return "Episode" .. (#out > 1 and "s " or " ") .. table.concat(out, ", ") .. " cleared"
end

local function markEpisodeCleared(ep)
	ep = tonumber(ep) or 1
	if profile then profile.cleared[ep] = true end
end

-- Saves the dedicated per-character run without writing to disk (WoW flushes
-- SavedVariables on logout/reload). During an intermission the stats screen is
-- advanced only when advanceIntermission is true, so the next level can be
-- checkpointed instead of losing the completed level.
checkpoint = function(advanceIntermission)
	if not profile then return false, "profile not loaded" end
	local st = G.state
	if st == "level" then
		local p = G.player
		if not (p and p.mo and p.playerstate == "live") then
			return false, "not while dead"
		end
		local ok, save, err = pcall(G.SaveGame)
		if not ok then return false, tostring(save) end
		if not save then return false, tostring(err or "could not save") end
		profile.save = save
		lastEngineState = st
		return true
	elseif st == "finale" then
		markEpisodeCleared(G.gameepisode)
		profile.save = nil
		lastEngineState = st
		return true
	elseif st == "intermission" and advanceIntermission then
		local guard = 0
		while G.state == "intermission" and guard < 3 do
			local ok, err = pcall(G.Continue)
			if not ok then return false, tostring(err) end
			guard = guard + 1
		end
		if G.state == "level" then
			return checkpoint(false)
		elseif G.state == "finale" then
			markEpisodeCleared(G.gameepisode)
			profile.save = nil
			lastEngineState = G.state
			return true
		end
		return false, "could not advance past the level summary"
	end
	return false, "nothing to save"
end

------------------------------------------------------------------------ detail / adaptive quality
currentDetailLevel = function()
	if settings.detail == "low" then return "low" end
	if settings.detail == "high" then return "high" end
	return settings.autoQuality == "low" and "low" or "high"
end

applyDetail = function()
	R.SetViewSize(currentDetailLevel() == "low" and 160 or 320, 168)
	if frame then refreshHeader() end
end

resetAutoWindow = function()
	autoState.since = nowSec()
	autoState.frames = 0
	autoState.cost = 0
end

local function adaptiveSample(cost)
	if settings.detail ~= "auto" then return end
	autoState.frames = autoState.frames + 1
	autoState.cost = autoState.cost + cost
	local elapsed = nowSec() - autoState.since
	local level = currentDetailLevel()
	if level == "high" then
		if elapsed >= 2 and autoState.frames >= 24 then
			local avg = autoState.cost / autoState.frames
			if avg > 15 then
				settings.autoQuality = "low"
				autoState.noUpgrade = true
				applyDetail()
				D.Print("frame time was high; reduced render detail.")
			end
			resetAutoWindow()
			fpsFrames, fpsTime = 0, 0
		end
	elseif elapsed >= 8 then
		if not autoState.noUpgrade and autoState.frames >= 40 and (autoState.cost / autoState.frames) < 6 then
			settings.autoQuality = "high"
			applyDetail()
			D.Print("frame time is low; restored full render detail.")
			fpsFrames, fpsTime = 0, 0
		end
		resetAutoWindow()
	end
end

------------------------------------------------------------------------ keyboard map (from Freedoom Arcade, adapted)
local ACTIONS = { "forward", "back", "left", "right", "strafeleft", "straferight", "strafe", "run", "fire", "use" }
local FIXED = {
	UP = "forward", DOWN = "back", LEFT = "left", RIGHT = "right",
	LCTRL = "fire", RCTRL = "fire", SPACE = "use",
	LSHIFT = "run", RSHIFT = "run", LALT = "strafe", RALT = "strafe",
}
local COMMANDS = { ESCAPE = true, ENTER = true, TAB = true, P = true, PAUSE = true, BACKSPACE = true }
local NOT_WEAPONS = { M = true, F = true }
-- FPS-style layouts: WASD/ZQSD move, E/Space use, and the mouse (right button
-- held) turns; there are no letter turn keys, freeing E for Use. Arrow keys,
-- Alt+arrows, Ctrl fire and Shift still work through FIXED below as fallbacks.
local LETTERS = {
	fps = { forward = { "W" }, back = { "S" }, strafeleft = { "A" }, straferight = { "D" }, use = { "E", "F" } },
	azerty = { forward = { "Z" }, back = { "S" }, strafeleft = { "Q" }, straferight = { "D" }, use = { "E", "F" } },
}
local WEAPONS = {
	fps = { { "1" }, { "2" }, { "3" }, { "4" }, { "5" }, { "6" }, { "7" } },
	azerty = { { "1", "&" }, { "2", "\195\169" }, { "3", '"' }, { "4", "'" }, { "5", "(" }, { "6", "-" }, { "7", "\195\168" } },
}
local WOW = { forward = "MOVEFORWARD", back = "MOVEBACKWARD", strafeleft = "STRAFELEFT", straferight = "STRAFERIGHT", left = "TURNLEFT", right = "TURNRIGHT" }
local MODIFIERS = { ALT = true, CTRL = true, SHIFT = true, META = true }

local function unreachable(key)
	return key:find("^BUTTON%d") or key:find("^MOUSEWHEEL") or key:find("^PAD")
end

UI.KEYS = {
	fps = "WASD, hold RMB to look, LMB fire, E/Space use",
	azerty = "ZQSD, hold RMB to look, LMB fire, E/Space use",
	wow = "your character's movement keys, hold RMB to look, E/Space use",
}
UI.KEY_ALIASES = { qwerty = "fps" }
UI.KEYS_HELP = "/fpdoom keys fps|azerty|wow - fps: WASD + mouse look + E use; wow: your character's movement keys"

local function normalizeKeys(value)
	value = UI.KEY_ALIASES[value] or value
	if UI.KEYS[value] then return value end
	return nil
end

local function wowKeys(binding)
	local out = {}
	if type(GetBindingKey) ~= "function" then return out end
	for _, key in ipairs({ GetBindingKey(binding) }) do
		local mod = type(key) == "string" and key:match("^(%u+)%-.")
		if type(key) == "string" and not (mod and MODIFIERS[mod]) and not unreachable(key) then
			out[#out + 1] = key
		end
	end
	return out
end

local function keysMode()
	if settings then
		local mode = normalizeKeys(settings.keys)
		if mode then return mode end
	end
	return DEFAULTS.keys
end

local function buildKeys()
	local map = {}
	local function free(key)
		return map[key] == nil and not FIXED[key] and not COMMANDS[key]
	end
	local mode = keysMode()
	local fromWow = {}
	if mode == "wow" then
		for action, binding in pairs(WOW) do
			for _, key in ipairs(wowKeys(binding)) do
				if free(key) then map[key] = action; fromWow[action] = true end
			end
		end
		for slot = 0, 6 do
			for _, key in ipairs(wowKeys("ACTIONBUTTON" .. (slot + 1))) do
				if free(key) and not NOT_WEAPONS[key] then map[key] = slot; fromWow[slot] = true end
			end
		end
	end
	for action, keys in pairs(LETTERS[mode] or LETTERS.fps) do
		if not fromWow[action] then
			for _, key in ipairs(keys) do
				if free(key) then map[key] = action end
			end
		end
	end
	for slot, keys in ipairs(WEAPONS[mode] or WEAPONS.fps) do
		if not fromWow[slot - 1] then
			for _, key in ipairs(keys) do
				if free(key) then map[key] = slot - 1 end
			end
		end
	end
	return map
end

local function actionOf(key)
	return FIXED[key] or keymap[key]
end

local function setAction(action, down)
	inp[action] = down
end

local function sameKeys(a, b)
	for k, v in pairs(a) do
		if b[k] ~= v then return false end
	end
	for k, v in pairs(b) do
		if a[k] ~= v then return false end
	end
	return true
end

clearInput = function()
	for k in pairs(held) do held[k] = nil end
	for _, action in ipairs(ACTIONS) do inp[action] = false end
	inp.mousex = 0
	inp.weapon = nil
	looking = false
	lastCursorX = nil
end

function UI.ApplyKeys()
	local new = buildKeys()
	if sameKeys(new, keymap) then return end
	clearInput()
	keymap = new
end

-- Once, in the default FPS layout, when the character moves forward in WoW
-- with a letter other than W (ZQSD on AZERTY): suggest the matching layout.
function UI.KeysHint()
	if not settings or settings.keysHint or keysMode() ~= "fps" then return end
	local key
	for _, k in ipairs(wowKeys("MOVEFORWARD")) do
		if k == "W" then return end
		if not FIXED[k] and not COMMANDS[k] then key = key or k end
	end
	if not key then return end
	settings.keysHint = true
	D.Print("you move forward with " .. key .. " in WoW: type /fpdoom keys wow to play with your WoW keys" .. (key == "Z" and ", or /fpdoom keys azerty for ZQSD." or "."))
end

-- Take the keyboard only after installing consumption. SetPropagateKeyboardInput
-- is restricted during combat, so failure here means we do not capture at all.
-- (If capture fails, the caller pauses and says so rather than letting keys leak
-- through to WoW bindings while Doom also acts on them.)
startCapture = function()
	if capturing then return true end
	if not frame then return false end
	if not frame.SetPropagateKeyboardInput then return false end
	local ok = pcall(function() frame:SetPropagateKeyboardInput(false) end)
	if not ok then return false end
	clearInput()
	frame:EnableKeyboard(true)
	capturing = true
	accumulator = 0
	return true
end

------------------------------------------------------------------------ music
-- Freedoom's D_* MIDI tracks were rendered to OGG and ship in music/. PlayMusic
-- loops them on WoW's Music channel; it is the only WoW API with gapless loop
-- playback and an explicit StopMusic. Music plays only while captured play is
-- active: level map track, intermission track, or finale track. Pausing or
-- closing calls StopMusic (PlayMusic cannot resume mid-track, so resuming
-- restarts the current track).
local function desiredMusic()
	if not settings or not settings.music then return nil end
	if phase ~= "playing" or not capturing then return nil end
	local st = G.state
	if st == "level" then
		local ep, map = tonumber(G.gameepisode), tonumber(G.gamemap)
		if ep and map and ep >= 1 and ep <= 4 and map >= 1 and map <= 9 then
			return "d_e" .. ep .. "m" .. map
		end
	elseif st == "intermission" then
		return "d_inter"
	elseif st == "finale" then
		return "d_victor"
	end
	return nil
end

local function stopCurrentMusic()
	if not currentMusic then return end
	currentMusic = nil
	if type(StopMusic) == "function" then pcall(StopMusic) end
end

local function updateMusic()
	local want = desiredMusic()
	if want == currentMusic then return end
	if currentMusic then
		currentMusic = nil
		if type(StopMusic) == "function" then pcall(StopMusic) end
	end
	if not want then return end
	currentMusic = want
	if type(PlayMusic) ~= "function" then
		currentMusic = nil
		return
	end
	local ok, willPlay = pcall(PlayMusic, D.ADDON_PATH .. "music\\" .. want .. ".ogg")
	if not ok or willPlay == false then
		-- Do not retry every frame; report once and continue without music.
		if not musicWarned then
			musicWarned = true
			D.Print("could not start background music; check the addon's music files and your in-game Music volume.")
		end
	end
end

-- Release by disabling keyboard dispatch. We deliberately do NOT call
-- SetPropagateKeyboardInput(true) here: it is restricted in combat, and when
-- pausing from inside OnKeyDown (Esc/Enter/P) flipping propagation there could
-- let that same keypress reach the game world and open the WoW menu.
stopCapture = function()
	if frame then frame:EnableKeyboard(false) end
	capturing = false
	clearInput()
	stopCurrentMusic()
end

------------------------------------------------------------------------ input
onKeyDown = function(self, key)
	if not capturing then return end
	if held[key] then return end
	held[key] = true
	local action = actionOf(key)
	local st = G.state

	if st == "level" then
		if key == "ESCAPE" or key == "ENTER" or key == "P" or key == "PAUSE" then
			UI.Pause("paused")
			return
		end
		if G.paused then return end
		if type(action) == "string" then
			setAction(action, true)
			return
		end
		if D.AM.active and (key == "=" or key == "+" or key == "EQUALS" or key == "NUMPADPLUS") then
			D.AM.Zoom(1)
		elseif D.AM.active and (key == "-" or key == "MINUS" or key == "NUMPADMINUS") then
			D.AM.Zoom(-1)
		elseif action then
			inp.weapon = action
		elseif key == "TAB" or key == "M" then
			D.AM.Toggle()
		end
		return
	end

	if st == "menu" then
		if key == "ESCAPE" or key == "BACKSPACE" then
			if G.menu.page == "main" then
				UI.Pause("paused")
			else
				G.MenuKey("back")
			end
		elseif key == "P" or key == "PAUSE" then
			if G.menu.page == "main" then UI.Pause("paused") end
		elseif action == "forward" then
			G.MenuKey("up")
		elseif action == "back" then
			G.MenuKey("down")
		elseif key == "ENTER" or key == "SPACE" or key == "LCTRL" then
			G.MenuKey("enter")
		end
		return
	end

	if st == "title" then
		if key == "ESCAPE" or key == "P" or key == "PAUSE" then
			UI.Pause("paused")
		else
			G.Continue()
		end
		return
	end

	-- intermission / finale
	if key == "ESCAPE" or key == "P" or key == "PAUSE" then
		UI.Pause("paused")
	elseif action == "use" or action == "fire" or key == "ENTER" or key == "SPACE" then
		G.Continue()
	end
end

onKeyUp = function(self, key)
	if not capturing then return end
	held[key] = nil
	local action = actionOf(key)
	if type(action) ~= "string" then return end
	for k in pairs(held) do
		if actionOf(k) == action then return end
	end
	setAction(action, false)
end

onViewMouseDown = function(_, button)
	if not capturing or phase ~= "playing" then return end
	if button == "LeftButton" then
		if G.state == "level" then
			inp.fire = true
		else
			G.Continue()
		end
	elseif button == "RightButton" then
		looking = true
		lastCursorX = GetCursorPosition()
	end
end

onViewMouseUp = function(_, button)
	if button == "LeftButton" then
		inp.fire = false
	elseif button == "RightButton" then
		looking = false
		lastCursorX = nil
	end
end

-- Mouse wheel cycles the owned weapon slots 0-6 (fist/pistol/shotgun/chaingun/
-- rocket/plasma/BFG; picking slot 0 uses the chainsaw when it is owned, as
-- Doom's weapon-change code does). While the automap is open the wheel zooms.
local function cycleWeapon(delta)
	local p = G.player
	local owned = p and p.weaponowned
	if not owned or not delta or delta == 0 then return end
	local cur = tonumber(p.readyweapon) or 1
	if cur < 0 or cur > 8 then cur = 1 end
	local step = delta > 0 and 1 or -1
	for i = 1, 7 do
		local slot = (cur + step * i) % 7
		if owned[slot] then
			inp.weapon = slot
			return
		end
	end
end

onViewMouseWheel = function(_, delta)
	if not capturing or phase ~= "playing" then return end
	if G.state ~= "level" then return end
	if D.AM.active then
		D.AM.Zoom(delta)
	else
		cycleWeapon(delta)
	end
end

------------------------------------------------------------------------ widgets
local BUTTON_STYLES = {
	primary = {
		normal = { 0.38, 0.25, 0.09, 0.98 }, hover = { 0.60, 0.39, 0.14, 1 }, pressed = { 0.28, 0.18, 0.06, 1 },
		text = { 1.00, 0.93, 0.80 },
	},
	secondary = {
		normal = { 0.14, 0.13, 0.12, 0.96 }, hover = { 0.24, 0.21, 0.17, 1 }, pressed = { 0.10, 0.09, 0.08, 1 },
		text = { 0.87, 0.84, 0.77 },
	},
	ghost = {
		normal = { 0.075, 0.072, 0.070, 0.90 }, hover = { 0.16, 0.15, 0.13, 0.96 }, pressed = { 0.05, 0.05, 0.05, 0.92 },
		text = { 0.68, 0.65, 0.60 },
	},
	header = {
		normal = { 0.12, 0.10, 0.09, 0.92 }, hover = { 0.27, 0.21, 0.14, 1 }, pressed = { 0.08, 0.07, 0.06, 1 },
		text = { 0.84, 0.79, 0.70 },
	},
}

local function makeButton(parent, text, styleName, width, height, font)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, height)
	b:EnableMouse(true)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(b)
	local label = b:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
	label:SetPoint("CENTER", b, "CENTER", 0, 0)
	label:SetText(text or "")
	b.label = label

	local function setColor(c)
		bg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
	end

	function b:SetStyle(name)
		local style = BUTTON_STYLES[name] or BUTTON_STYLES.secondary
		self.style = style
		self.styleName = name
		setColor(style.normal)
		local tc = style.text
		label:SetTextColor(tc[1], tc[2], tc[3])
	end

	function b:SetLabel(t)
		label:SetText(t)
	end

	b:SetScript("OnEnter", function(self)
		setColor(self.style.hover)
	end)
	b:SetScript("OnLeave", function(self)
		setColor(self.style.normal)
	end)
	b:SetScript("OnMouseDown", function(self)
		setColor(self.style.pressed)
	end)
	b:SetScript("OnMouseUp", function(self)
		if self:IsMouseOver() then setColor(self.style.hover) else setColor(self.style.normal) end
	end)
	b:SetStyle(styleName)
	return b
end

local function validPoint(p)
	return p == "TOPLEFT" or p == "TOP" or p == "TOPRIGHT" or p == "LEFT" or p == "CENTER"
		or p == "RIGHT" or p == "BOTTOMLEFT" or p == "BOTTOM" or p == "BOTTOMRIGHT"
end

applyPosition = function()
	if not frame then return end
	frame:ClearAllPoints()
	local p = settings and settings.pos
	if type(p) == "table" and validPoint(p.point) and validPoint(p.relPoint) and type(p.x) == "number" and type(p.y) == "number" then
		frame:SetPoint(p.point, UIParent, p.relPoint, p.x, p.y)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	end
end

applySize = function()
	if not frame then return end
	if settings.sizeMode == "auto" then settings.width = computeAutoWidth() end
	local w = clampWidth(settings.width)
	settings.width = w
	local h = floor(w * 0.75 + 0.5)
	frame:SetSize(w + 8, h + 32)
	view:SetSize(w, h)
	overlay:SetSize(w, h)
	if card then
		-- The card is laid out at a 400x300 design size; scale it up with the
		-- window so its title, buttons and hints don't look lost on a large view.
		local s = math.min(w / 680, h / 480)
		if s < 1 then s = 1 elseif s > CARD_SCALE_MAX then s = CARD_SCALE_MAX end
		card:SetScale(s)
	end
	Draw.SetScale(w, h)
end

-- Dragging the bottom-right corner switches from auto to a custom width. The
-- cursor delta is already in UIParent's UI units, the same units as the frame.
onResizeUpdate = function(self, elapsed)
	if not resizing or not frame or not settings then return end
	-- OnMouseUp normally ends the drag, but if the release happens outside the
	-- addon frame this catches it on the next update.
	if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
		stopResize()
		return
	end
	local cx = tonumber((GetCursorPosition())) or resizeStartX
	local target = clampWidth(resizeStartWidth + (cx - resizeStartX))
	if target ~= settings.width then
		settings.sizeMode = "custom"
		settings.width = target
		applySize()
		refreshHeader()
	end
end

stopResize = function()
	if not resizing then return end
	resizing = false
	if grip then grip:SetScript("OnUpdate", nil) end
	if settings then settings.width = clampWidth(settings.width) end
end

local function createFrame()
	if frame then return end

	frame = CreateFrame("Frame", "FlightpathDoomFrame", UIParent)
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:Hide()

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(frame)
	bg:SetColorTexture(0.075, 0.068, 0.060, 0.97)

	---------------------------------------------------------------- header
	header = CreateFrame("Frame", nil, frame)
	header:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	header:SetHeight(28)
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function() frame:StartMoving() end)
	header:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		local point, relativeTo, relPoint, x, y = frame:GetPoint(1)
		if type(point) == "string" and type(relPoint) == "string" and type(x) == "number" and type(y) == "number"
			and (relativeTo == UIParent or relativeTo == nil) then
			settings.pos = { point = point, relPoint = relPoint, x = x, y = y }
		else
			settings.pos = nil
		end
	end)

	local hbg = header:CreateTexture(nil, "BACKGROUND")
	hbg:SetAllPoints(header)
	hbg:SetColorTexture(0.105, 0.090, 0.074, 0.98)
	local accent = header:CreateTexture(nil, "BORDER")
	accent:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
	accent:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
	accent:SetHeight(1)
	accent:SetColorTexture(0.72, 0.48, 0.20, 0.92)

	local icon = header:CreateTexture(nil, "ARTWORK")
	icon:SetSize(20, 20)
	icon:SetPoint("LEFT", header, "LEFT", 6, 0)
	icon:SetTexture(D.ADDON_PATH .. "tex\\icon")
	icon:SetTexCoord(0.08, 0.92, 0.04, 0.96)

	titleText = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	titleText:SetPoint("LEFT", header, "LEFT", 30, 0)
	titleText:SetText("FLIGHTPATH DOOM")
	titleText:SetTextColor(0.93, 0.72, 0.36)

	statusText = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	statusText:SetPoint("LEFT", titleText, "RIGHT", 10, 0)
	statusText:SetText("ON THE GROUND")
	statusText:SetTextColor(0.62, 0.59, 0.54)

	fpsText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fpsText:SetPoint("RIGHT", header, "RIGHT", -80, 0)
	fpsText:SetJustifyH("RIGHT")
	fpsText:SetText("")

	hdrClose = makeButton(header, "X", "header", 22, 20, "GameFontNormalSmall")
	hdrClose:SetPoint("RIGHT", header, "RIGHT", -3, 0)
	hdrClose:SetScript("OnClick", function() UI.Close() end)

	hdrPause = makeButton(header, "II", "header", 22, 20, "GameFontNormalSmall")
	hdrPause:SetPoint("RIGHT", header, "RIGHT", -27, 0)
	hdrPause:SetScript("OnClick", function() UI.Pause("paused") end)
	hdrPause:Hide()

	hdrSettings = makeButton(header, "...", "header", 26, 20, "GameFontNormalSmall")
	hdrSettings:SetPoint("RIGHT", header, "RIGHT", -51, 0)
	hdrSettings:SetScript("OnClick", function() UI.OpenSettings() end)

	---------------------------------------------------------------- game view
	view = CreateFrame("Frame", nil, frame)
	view:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -28)
	if view.SetClipsChildren then view:SetClipsChildren(true) end
	local vbg = view:CreateTexture(nil, "BACKGROUND")
	vbg:SetAllPoints(view)
	vbg:SetColorTexture(0.02, 0.016, 0.012, 1)
	view:EnableMouse(true)
	view:SetScript("OnMouseDown", onViewMouseDown)
	view:SetScript("OnMouseUp", onViewMouseUp)
	view:EnableMouseWheel(true)
	view:SetScript("OnMouseWheel", onViewMouseWheel)

	---------------------------------------------------------------- overlay card
	overlay = CreateFrame("Frame", nil, frame)
	overlay:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -28)
	if overlay.SetFrameLevel then overlay:SetFrameLevel(view:GetFrameLevel() + 3000) end
	overlay:EnableMouse(true)
	overlay:Hide()

	local obg = overlay:CreateTexture(nil, "BACKGROUND")
	obg:SetAllPoints(overlay)
	obg:SetColorTexture(0.034, 0.032, 0.034, 0.965)
	local stripe = overlay:CreateTexture(nil, "BORDER")
	stripe:SetPoint("TOPLEFT", overlay, "TOPLEFT", 0, 0)
	stripe:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", 0, 0)
	stripe:SetHeight(2)
	stripe:SetColorTexture(0.78, 0.52, 0.22, 0.95)

	-- Scaled card content. Keeping every card widget under one frame lets one
	-- SetScale enlarge the whole overlay for the responsive default window.
	card = CreateFrame("Frame", nil, overlay)
	card:SetSize(400, 300)
	card:SetPoint("CENTER", overlay, "CENTER", 0, 0)
	if card.SetFrameLevel then card:SetFrameLevel(overlay:GetFrameLevel() + 10) end

	ovKicker = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	ovKicker:SetPoint("CENTER", card, "CENTER", 0, 128)
	ovKicker:SetJustifyH("CENTER")

	ovTitle = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	ovTitle:SetPoint("CENTER", card, "CENTER", 0, 98)
	ovTitle:SetJustifyH("CENTER")
	ovTitle:SetTextColor(0.95, 0.80, 0.55)

	ovDesc = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ovDesc:SetPoint("CENTER", card, "CENTER", 0, 70)
	ovDesc:SetWidth(360)
	ovDesc:SetWordWrap(true)
	ovDesc:SetJustifyH("CENTER")
	ovDesc:SetTextColor(0.74, 0.71, 0.66)

	cardResume = makeButton(card, "Continue", "primary", 272, 28)
	cardResume:SetScript("OnClick", function() UI.Continue() end)
	cardNew = makeButton(card, "New Game", "secondary", 272, 28)
	cardNew:SetScript("OnClick", function() UI.NewGame() end)
	cardClose = makeButton(card, "Not now", "ghost", 272, 28)
	cardClose:SetScript("OnClick", function() UI.Close() end)
	cardSettings = makeButton(card, "Settings", "secondary", 272, 28)
	cardSettings:SetScript("OnClick", function() UI.OpenSettings() end)

	ovMsg = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	ovMsg:SetPoint("CENTER", card, "CENTER", 0, -88)
	ovMsg:SetWidth(350)
	ovMsg:SetWordWrap(true)
	ovMsg:SetJustifyH("CENTER")
	ovMsg:SetTextColor(0.95, 0.55, 0.42)
	ovMsg:SetText("")

	ovControls1 = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	ovControls1:SetPoint("BOTTOM", card, "BOTTOM", 0, 24)
	ovControls1:SetWidth(380)
	ovControls1:SetWordWrap(true)
	ovControls1:SetJustifyH("CENTER")
	ovControls1:SetText("WASD move | Hold RMB look | LMB fire | E/Space use")
	ovControls1:SetTextColor(0.58, 0.55, 0.50)

	ovControls2 = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	ovControls2:SetPoint("BOTTOM", card, "BOTTOM", 0, 10)
	ovControls2:SetWidth(380)
	ovControls2:SetWordWrap(true)
	ovControls2:SetJustifyH("CENTER")
	ovControls2:SetText("Wheel / 1-7 weapons | Tab map | Esc releases the keyboard")
	ovControls2:SetTextColor(0.47, 0.45, 0.42)

	---------------------------------------------------------------- resize grip
	grip = makeButton(frame, "//", "header", 16, 16, "GameFontNormalSmall")
	if grip.SetFrameLevel then grip:SetFrameLevel(overlay:GetFrameLevel() + 30) end
	grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
	grip:SetScript("OnMouseDown", function(self)
		if not settings then return end
		resizing = true
		resizeStartX = tonumber((GetCursorPosition())) or 0
		resizeStartWidth = settings.width
		self:SetScript("OnUpdate", function(owner, elapsed) onResizeUpdate(owner, elapsed) end)
	end)
	grip:SetScript("OnMouseUp", function(self)
		stopResize()
	end)

	---------------------------------------------------------------- frame scripts
	frame:SetScript("OnUpdate", function(self, elapsed) onFrameUpdate(self, elapsed) end)
	frame:SetScript("OnKeyDown", function(self, key) onKeyDown(self, key) end)
	frame:SetScript("OnKeyUp", function(self, key) onKeyUp(self, key) end)
	frame:SetScript("OnHide", function()
		stopResize()
		running = false
		stopCapture()
	end)

	Draw.Init(view)
	applyPosition()
	applySize()
	applyDetail()
	R.Init()
end

local function ensureFrame()
	if not frame then createFrame() end
end

setOverlayMessage = function(text)
	if ovMsg then ovMsg:SetText(text or "") end
end

local function layoutButtons(buttons)
	local n = #buttons
	local total = n * 34 - 6
	-- Offset upward a little less than half the stack so four buttons (Continue,
	-- New Game, Settings, Not now) still leave a gap under the save line.
	local y = total / 2 - 21
	for _, b in ipairs(buttons) do
		b:ClearAllPoints()
		b:SetPoint("CENTER", card, "CENTER", 0, floor(y + 0.5))
		y = y - 34
	end
end

refreshOverlay = function()
	if not overlay then return end
	if phase == "hidden" or phase == "playing" then
		overlay:Hide()
		return
	end
	setOverlayMessage("")
	local save = profile and profile.save
	local saveText = save and saveLine(save) or nil
	local cleared = clearedLine()

	if phase == "prompt" then
		if flight.active then
			ovKicker:SetText("IN FLIGHT")
			ovKicker:SetTextColor(0.53, 0.84, 0.58)
		elseif promptNotice == "landed" then
			ovKicker:SetText("FLIGHT ENDED")
			ovKicker:SetTextColor(0.88, 0.65, 0.34)
		else
			ovKicker:SetText("READY WHEN YOU ARE")
			ovKicker:SetTextColor(0.68, 0.65, 0.60)
		end
		ovTitle:SetText("FLIGHTPATH DOOM")

		local buttons = {}
		if saveText then
			ovDesc:SetText(saveText .. (cleared and ("   |   " .. cleared) or ""))
			cardResume:SetLabel("Continue - E" .. (tonumber(save.episode) or 1) .. "M" .. (tonumber(save.map) or 1))
			cardResume:SetStyle("primary")
			cardResume:Show()
			buttons[#buttons + 1] = cardResume
		else
			local name = profile and profile.name or "this character"
			if cleared then
				ovDesc:SetText(cleared .. ". No run in progress for " .. name .. ".")
			else
				ovDesc:SetText("No saved run for " .. name .. ".")
			end
			cardResume:Hide()
		end
		cardNew:SetLabel(saveText and "New Game" or "Start New Game")
		cardNew:SetStyle(saveText and "secondary" or "primary")
		cardNew:Show()
		cardSettings:SetLabel("Settings")
		cardSettings:SetStyle("secondary")
		cardSettings:Show()
		cardClose:SetLabel("Not now")
		cardClose:SetStyle("ghost")
		cardClose:Show()
		buttons[#buttons + 1] = cardNew
		buttons[#buttons + 1] = cardSettings
		buttons[#buttons + 1] = cardClose
		layoutButtons(buttons)
	else
		local landed = pauseContext == "landed"
		ovKicker:SetText(landed and "LANDED" or "PAUSED")
		ovKicker:SetTextColor(0.88, 0.65, 0.34)
		ovTitle:SetText(landed and "Flight over" or "Keyboard released")
		if G.state == "menu" or G.state == "title" then
			ovDesc:SetText(saveText and ("Choosing a new game. Saved run: " .. saveText)
				or "Your keyboard is yours again. Resume when you are ready.")
		elseif saveText then
			ovDesc:SetText("Saved run: " .. saveText)
		else
			ovDesc:SetText("Your keyboard is yours again. Resume when you are ready.")
		end
		cardResume:SetLabel("Resume")
		cardResume:SetStyle("primary")
		cardResume:Show()
		cardNew:Hide()
		cardSettings:SetLabel("Settings")
		cardSettings:SetStyle("secondary")
		cardSettings:Show()
		cardClose:SetLabel("Close")
		cardClose:SetStyle("ghost")
		cardClose:Show()
		layoutButtons({ cardResume, cardSettings, cardClose })
	end
	overlay:Show()
end

refreshHeader = function()
	if not frame then return end
	if flight.active then
		statusText:SetText("IN FLIGHT")
		statusText:SetTextColor(0.53, 0.84, 0.58)
	else
		statusText:SetText("ON THE GROUND")
		statusText:SetTextColor(0.62, 0.59, 0.54)
	end
	if settings.showFPS then
		fpsText:SetText(string.format("%d fps | %d cols", fpsValue, currentDetailLevel() == "low" and 160 or 320))
	else
		fpsText:SetText("")
	end
	if phase == "playing" then hdrPause:Show() else hdrPause:Hide() end
end

------------------------------------------------------------------------ phases
hideWindow = function()
	if settingsOpen then hideSettingsOnly() end
	stopResize()
	stopCapture()
	if overlay then overlay:Hide() end
	if frame then frame:Hide() end
	phase = "hidden"
	running = false
	pauseContext = nil
	promptNotice = nil
	accumulator = 0
	autosaveElapsed = 0
	if G.state == "level" then G.paused = true end
end

enterPrompt = function(context)
	ensureFrame()
	stopCapture()
	if G.state == "level" then G.paused = true end
	phase = "prompt"
	pauseContext = nil
	promptNotice = context or "manual"
	accumulator = 0
	running = true
	if not frame:IsShown() then frame:Show() end
	refreshOverlay()
	refreshHeader()
end

beginPlaying = function()
	if settingsOpen then hideSettingsOnly() end
	ensureFrame()
	UI.ApplyKeys()
	UI.KeysHint()
	if not frame:IsShown() then frame:Show() end
	if G.state == "level" then
		G.paused = false
		G.keepPaused = false
	end
	if not startCapture() then
		-- Could not take the keyboard safely (normally only possible while the
		-- game is in combat lockdown). Keep the engine paused and show why.
		if G.state == "level" then G.paused = true end
		enterPaused("paused")
		setOverlayMessage("Could not take the keyboard safely right now. Try again in a moment.")
		return false
	end
	phase = "playing"
	pauseContext = nil
	promptNotice = nil
	overlay:Hide()
	running = true
	accumulator = 0
	autosaveElapsed = 0
	lastEngineState = G.state
	resetAutoWindow()
	refreshHeader()
	updateMusic()
	return true
end

enterPaused = function(context)
	ensureFrame()
	stopCapture()
	phase = "paused"
	pauseContext = context or "paused"
	promptNotice = nil
	running = true
	accumulator = 0
	if not frame:IsShown() then frame:Show() end
	refreshOverlay()
	refreshHeader()
end

-- Pause from gameplay (Esc/Enter/P, the pause button, or a landing signal).
function UI.Pause(context)
	if phase ~= "playing" then return end
	stopCapture()
	if G.state == "level" then G.paused = true end
	checkpoint(true)
	if G.state == "level" then G.paused = true end
	enterPaused(context or "paused")
end

-- Save, pause, release input and close. Used by the close button, "Not now",
-- the Quit menu item, and /fpdoom toggle.
function UI.Close()
	if phase == "hidden" then return end
	stopCapture()
	if G.state == "level" then G.paused = true end
	if not inCombat then checkpoint(true) end
	if G.state == "level" then G.paused = true end
	hideWindow()
end

-- Resume the paused game, or continue the saved run from the flight card.
function UI.Continue()
	if phase == "paused" then
		beginPlaying()
		return
	end
	if phase ~= "prompt" then return end
	local save = profile and profile.save
	if not save then return end
	local ok, loaded, err = pcall(G.LoadGame, save)
	if not ok then
		loaded, err = false, loaded
	end
	if not loaded then
		setOverlayMessage("Could not load the saved run: " .. tostring(err))
		return
	end
	G.paused = false
	G.keepPaused = false
	UI.ApplyKeys()
	beginPlaying()
end

-- Abandon the card and open the engine's New Game menus (episode, then skill).
function UI.NewGame()
	if phase ~= "prompt" then return end
	G.state = "title"
	G.menuReturn = nil
	G.paused = false
	G.keepPaused = false
	G.OpenMenu()
	UI.ApplyKeys()
	beginPlaying()
end

function UI.Toggle()
	if settingsOpen then
		UI.CloseSettings()
		return
	end
	if phase == "hidden" then
		if inCombat then
			D.Print("you are in combat; the game will not open right now.")
			return
		end
		UI.OpenPrompt("manual")
	else
		UI.Close()
	end
end

-- Manual open (slash command) or automatic flight open.
function UI.OpenPrompt(context)
	if inCombat then return false end
	enterPrompt(context)
	return true
end

-- A flight began. Only the automatic open is gated by the setting; a card or
-- paused overlay that is already visible only needs its status refreshed.
function UI.OnFlightStart()
	if phase == "hidden" then
		if settings.autoOpen and not inCombat then
			enterPrompt("flight")
		end
	elseif phase == "prompt" then
		promptNotice = "flight"
		refreshOverlay()
		refreshHeader()
	elseif phase == "paused" then
		-- A card left open after landing now belongs to a new flight again.
		if pauseContext == "landed" then pauseContext = "paused" end
		refreshOverlay()
		refreshHeader()
	else
		refreshHeader()
	end
end

-- A flight ended. Active play is saved and released immediately. With
-- autoClose on the window disappears; otherwise it stays open on a pause card.
function UI.OnFlightEnd()
	if settingsOpen and settings.autoClose then hideSettingsOnly() end
	if phase == "hidden" then return end
	if phase == "playing" then
		stopCapture()
		if G.state == "level" then G.paused = true end
		checkpoint(true)
		if G.state == "level" then G.paused = true end
	end
	if settings.autoClose then
		hideWindow()
		return
	end
	if phase == "playing" then
		phase = "paused"
		pauseContext = "landed"
		promptNotice = nil
		running = true
		if not frame:IsShown() then frame:Show() end
		refreshOverlay()
		refreshHeader()
	elseif phase == "paused" then
		pauseContext = "landed"
		refreshOverlay()
		refreshHeader()
	elseif phase == "prompt" then
		promptNotice = "landed"
		refreshOverlay()
		refreshHeader()
	end
end

-- Entering combat always closes and releases, regardless of autoClose.
function UI.OnCombat()
	if settingsOpen then hideSettingsOnly() end
	if phase == "hidden" then return end
	stopCapture()
	if G.state == "level" then G.paused = true end
	checkpoint(false)
	hideWindow()
	D.Print("combat started - the game is closed and your keyboard is free. Progress kept where possible.")
end

function UI.OnDead()
	if settingsOpen then hideSettingsOnly() end
	if phase == "hidden" then return end
	stopCapture()
	if G.state == "level" then G.paused = true end
	checkpoint(false)
	hideWindow()
end

function UI.OnWorldLeaving()
	if not initialized then return end
	if settingsOpen then hideSettingsOnly() end
	if phase ~= "hidden" then
		stopCapture()
		if G.state == "level" then G.paused = true end
		checkpoint(false)
		hideWindow()
	end
	-- Stop polling while the player is between worlds; PLAYER_ENTERING_WORLD
	-- turns it back on and re-detects a taxi if the loading screen was part
	-- of a flight.
	worldReady = false
	flight.active = false
	resetFlightTracking()
end

function UI.OnLogout()
	if not initialized then return end
	stopCapture()
	if G.state == "level" or G.state == "finale" then
		checkpoint(false)
	elseif G.state == "intermission" and not inCombat then
		-- Logging out on the level-summary screen: advance to the next level
		-- so its start is checkpointed rather than losing the completed level.
		checkpoint(true)
	end
	if G.state == "level" then G.paused = true end
end

-- Regaining character control means the taxi ride is ending (or UnitOnTaxi is
-- lagging). Release the keyboard first, then let the flight poll close us.
function UI.OnControlGained()
	if phase == "playing" then UI.Pause("paused") end
	pollFlightNow()
end

------------------------------------------------------------------------ frame loop
onFrameUpdate = function(self, elapsed)
	if not running or phase ~= "playing" or not capturing then return end
	elapsed = tonumber(elapsed) or 0
	if elapsed < 0 then elapsed = 0 end
	if elapsed > 0.25 then elapsed = 0.25 end

	-- If the right mouse button was released outside the view frame and OnMouseUp
	-- never arrived, stop looking instead of leaving the view turning forever.
	if looking and type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("RightButton") then
		looking = false
		lastCursorX = nil
	end
	if looking then
		local x = GetCursorPosition()
		if lastCursorX then
			inp.mousex = inp.mousex + (x - lastCursorX) * settings.mouseSens
		end
		lastCursorX = x
	end

	local t0 = nowMs()
	accumulator = accumulator + elapsed
	local tics = floor(accumulator * 35)
	if tics <= 0 then return end

	if tics > 4 then
		tics = 4
		accumulator = 0
	else
		accumulator = accumulator - tics / 35
	end
	for _ = 1, tics do G.Ticker() end

	local st = G.state
	if st == "level" and lastEngineState ~= "level" then
		lastEngineState = st
		checkpoint(false)
	elseif st == "finale" then
		if lastEngineState ~= "finale" and profile then
			markEpisodeCleared(G.gameepisode)
			profile.save = nil
		end
		lastEngineState = st
	else
		lastEngineState = st
	end

	local ok, err = pcall(G.Display)
	if not ok then
		D.Print("render error: " .. tostring(err))
		UI.Pause("paused")
		setOverlayMessage("The game hit a render error and was paused.")
		return
	end

	updateMusic()

	if G.state == "level" then
		autosaveElapsed = autosaveElapsed + elapsed
		if autosaveElapsed >= AUTOSAVE_INTERVAL then
			autosaveElapsed = 0
			checkpoint(false)
		end
	else
		autosaveElapsed = 0
	end

	if t0 then
		local t1 = nowMs()
		if t1 then adaptiveSample(t1 - t0) end
	end

	if settings.showFPS then
		fpsFrames = fpsFrames + 1
		fpsTime = fpsTime + elapsed
		if fpsTime >= 1 then
			fpsValue = floor(fpsFrames / fpsTime + 0.5)
			fpsFrames, fpsTime = 0, 0
			refreshHeader()
		end
	end
end

------------------------------------------------------------------------ flight detection
local function isOnTaxi()
	if flight.sim ~= nil then return flight.sim end
	if type(UnitOnTaxi) == "function" then return UnitOnTaxi("player") and true or false end
	return false
end

local function setFlightActive(active)
	if flight.active == active then return end
	flight.active = active
	if active then
		if UI.OnFlightStart then UI.OnFlightStart() end
	else
		if UI.OnFlightEnd then UI.OnFlightEnd() end
	end
	if frame then refreshHeader() end
end

local function flightSample()
	if not (initialized and worldReady) then return end
	local raw = isOnTaxi()
	if raw ~= flight.pending then
		flight.pending = raw
		flight.count = 0
	end
	flight.count = flight.count + 1
	if raw ~= flight.active then
		if raw then
			-- Starting a flight needs two consecutive samples (~0.4s) so a
			-- transient API glitch cannot pop the card open.
			if flight.count >= 2 then setFlightActive(true) end
		else
			-- Ending is never delayed: release the keyboard on the first false.
			setFlightActive(false)
		end
	end
end

pollFlightNow = function()
	flight.poll = 0
	if initialized and worldReady then flightSample() end
end

resetFlightTracking = function()
	flight.pending = nil
	flight.count = 0
	flight.poll = 0
end

onFlightUpdate = function(self, elapsed)
	if not (initialized and worldReady) then return end
	elapsed = tonumber(elapsed) or 0
	if elapsed < 0 then elapsed = 0 end
	if elapsed > 1 then elapsed = 1 end
	flight.poll = flight.poll + elapsed
	if flight.poll >= POLL_INTERVAL then
		flight.poll = flight.poll % POLL_INTERVAL
		flightSample()
	end
end

local function setSimulatedTaxi(value)
	flight.sim = value
	resetFlightTracking()
	if initialized and worldReady then flightSample() end
end

local function onReenterWorld()
	if not initialized then return end
	worldReady = true
	local locked = false
	if type(InCombatLockdown) == "function" then
		local ok, value = pcall(InCombatLockdown)
		locked = ok and value and true or false
	end
	inCombat = locked
	loadProfile()
	UI.ApplyKeys()
	flight.active = false
	resetFlightTracking()
	if frame then
		if settings.sizeMode == "auto" then applySize() end
		refreshHeader()
		if phase ~= "hidden" then refreshOverlay() end
	end
end

onEvent = function(self, event, name, ...)
	if event == "ADDON_LOADED" then
		if name ~= ADDON_NAME then return end
		initDB()
		applySettingsToEngine()
		initialized = true
	elseif event == "PLAYER_LOGIN" then
		if initialized then onReenterWorld() end
	elseif event == "PLAYER_ENTERING_WORLD" then
		if initialized then onReenterWorld() end
	elseif event == "PLAYER_LEAVING_WORLD" then
		UI.OnWorldLeaving()
	elseif event == "PLAYER_REGEN_DISABLED" then
		inCombat = true
		UI.OnCombat()
	elseif event == "PLAYER_REGEN_ENABLED" then
		inCombat = false
	elseif event == "PLAYER_DEAD" then
		UI.OnDead()
	elseif event == "PLAYER_LOGOUT" then
		UI.OnLogout()
	elseif event == "UPDATE_BINDINGS" then
		if initialized then UI.ApplyKeys() end
	elseif event == "PLAYER_CONTROL_GAINED" then
		if initialized then UI.OnControlGained() end
	elseif event == "PLAYER_CONTROL_LOST" then
		if initialized then pollFlightNow() end
	elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
		if initialized then
			if frame and settings.sizeMode == "auto" then
				applySize()
				refreshHeader()
				if phase ~= "hidden" then refreshOverlay() end
			end
			if settingsOpen then layoutSettingsScale() end
		end
	end
end

------------------------------------------------------------------------ settings panel
-- A modal, self-contained settings window. It pauses active play before it
-- opens (so the keyboard is free and music stops), blocks clicks to WoW/main
-- window while open, and shares the same settings fields as /fpdoom commands.
local function snapSettingValue(v, lo, hi, stepVal)
	local n = floor((v - lo) / stepVal + 0.5)
	local out = lo + n * stepVal
	if out < lo then out = lo elseif out > hi then out = hi end
	return floor(out * 1000 + 0.5) / 1000
end

-- Draggable slider built from a Button plus textures, so it matches the card
-- and needs no Blizzard template. Dragging maps a cursor delta across the
-- track's base width (divided by the panel's UI scale) to the value range;
-- mouse wheel nudges by three steps. Value text sits to the right.
local function makeSettingSlider(parent, trackW, valueW, minVal, maxVal, stepVal, getValue, onChange, formatValue)
	local box = CreateFrame("Frame", nil, parent)
	box:SetSize(trackW + 8 + valueW, 24)
	local track = CreateFrame("Button", nil, box)
	track:SetSize(trackW, 20)
	track:SetPoint("LEFT", box, "LEFT", 0, 0)
	track:EnableMouse(true)
	track:EnableMouseWheel(true)

	local bg = track:CreateTexture(nil, "BACKGROUND")
	bg:SetColorTexture(0.16, 0.145, 0.13, 0.95)
	bg:SetPoint("LEFT", track, "LEFT", 0, 0)
	bg:SetSize(trackW, 8)
	local fill = track:CreateTexture(nil, "BORDER")
	fill:SetColorTexture(0.60, 0.42, 0.17, 0.98)
	fill:SetPoint("LEFT", track, "LEFT", 0, 0)
	fill:SetSize(2, 8)
	local thumb = track:CreateTexture(nil, "ARTWORK")
	thumb:SetColorTexture(0.96, 0.82, 0.56, 1)
	thumb:SetSize(10, 18)
	thumb:SetPoint("LEFT", track, "LEFT", 0, 0)

	local valueText = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	valueText:SetPoint("RIGHT", box, "RIGHT", 0, 0)
	valueText:SetWidth(valueW)
	valueText:SetJustifyH("RIGHT")
	valueText:SetTextColor(0.90, 0.80, 0.60)

	local dragging, dragStartX, dragStartVal, lastVal = false, 0, 0, nil

	local function stopDrag()
		if not dragging then return end
		dragging = false
		if track.SetScript then track:SetScript("OnUpdate", nil) end
	end

	local function onDragUpdate(self, elapsed)
		if not dragging then return end
		if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
			stopDrag()
			return
		end
		local cx = tonumber((GetCursorPosition())) or dragStartX
		local scale = settingsUiScale
		if not scale or scale <= 0 then scale = 1 end
		local raw = dragStartVal + ((cx - dragStartX) / (trackW * scale)) * (maxVal - minVal)
		local v = snapSettingValue(raw, minVal, maxVal, stepVal)
		if v ~= lastVal then
			lastVal = v
			onChange(v)
		end
	end

	track:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		dragging = true
		dragStartX = tonumber((GetCursorPosition())) or 0
		dragStartVal = tonumber(getValue()) or minVal
		lastVal = nil
		self:SetScript("OnUpdate", onDragUpdate)
	end)
	track:SetScript("OnMouseUp", function() stopDrag() end)
	track:SetScript("OnMouseWheel", function(self, delta)
		if dragging or not delta or delta == 0 then return end
		local cur = tonumber(getValue()) or minVal
		local stepCount = delta > 0 and 3 or -3
		onChange(snapSettingValue(cur + stepCount * stepVal, minVal, maxVal, stepVal))
	end)
	track:SetScript("OnEnter", function() bg:SetColorTexture(0.24, 0.21, 0.17, 0.98) end)
	track:SetScript("OnLeave", function() bg:SetColorTexture(0.16, 0.145, 0.13, 0.95) end)

	local slider = { box = box, track = track, valueText = valueText, stopDrag = stopDrag }
	function slider:Refresh()
		local v = tonumber(getValue()) or minVal
		if v < minVal then v = minVal elseif v > maxVal then v = maxVal end
		local frac = (v - minVal) / (maxVal - minVal)
		local tx = trackW * frac
		fill:SetSize(math.max(2, tx), 8)
		thumb:ClearAllPoints()
		thumb:SetPoint("LEFT", track, "LEFT", math.max(0, math.min(trackW - 10, tx - 5)), 0)
		valueText:SetText(formatValue(v))
	end
	return slider
end

local function resetCurrentRun()
	stopCapture()
	if settingsOpen then hideSettingsOnly() end
	if phase ~= "hidden" then hideWindow() end
	if not db then return end
	loadProfile()
	profile.save = nil
	profile.cleared = {}
	if G.state == "level" or G.state == "intermission" or G.state == "finale" or G.state == "menu" then
		G.state = "title"
		G.paused = false
		G.keepPaused = false
		G.menuReturn = nil
	end
	lastEngineState = "title"
	D.Print("saved run cleared for " .. tostring(profile.name) .. ".")
end

local function resetSettingsToDefaults()
	if not settings then return end
	for k, v in pairs(DEFAULTS) do
		settings[k] = v
	end
	-- Responsive size is computed, not a stored default; keep position and saves.
	settings.sizeMode = "auto"
	settings.width = computeAutoWidth()
	applySettingsToEngine()
	autoState.noUpgrade = false
	UI.ApplyKeys()
	if frame then
		applySize()
		applyDetail()
	end
	resetAutoWindow()
	fpsFrames, fpsTime, fpsValue = 0, 0, 0
	updateMusic()
	refreshHeader()
	refreshSettings()
	D.Print("settings reset to defaults (saved runs kept).")
end

createSettingsFrame = function()
	if settingsFrame then return end
	settingsRefreshers = settingsRefreshers or {}
	settingsControls = settingsControls or {}
	settingsSliders = settingsSliders or {}

	settingsBlocker = CreateFrame("Frame", "FlightpathDoomSettingsBlocker", UIParent)
	settingsBlocker:SetFrameStrata("FULLSCREEN_DIALOG")
	settingsBlocker:SetFrameLevel(10)
	settingsBlocker:SetAllPoints(UIParent)
	settingsBlocker:EnableMouse(true)
	settingsBlocker:Hide()
	local dim = settingsBlocker:CreateTexture(nil, "BACKGROUND")
	dim:SetAllPoints(settingsBlocker)
	dim:SetColorTexture(0, 0, 0, 0.38)

	settingsFrame = CreateFrame("Frame", "FlightpathDoomSettingsFrame", UIParent)
	settingsFrame:SetFrameStrata("FULLSCREEN_DIALOG")
	settingsFrame:SetFrameLevel(20)
	settingsFrame:SetToplevel(true)
	settingsFrame:SetMovable(true)
	settingsFrame:SetClampedToScreen(true)
	settingsFrame:EnableMouse(true)
	settingsFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	settingsFrame:Hide()

	local bg = settingsFrame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(settingsFrame)
	bg:SetColorTexture(0.052, 0.048, 0.046, 0.985)

	local header = CreateFrame("Frame", nil, settingsFrame)
	header:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 0, 0)
	header:SetPoint("TOPRIGHT", settingsFrame, "TOPRIGHT", 0, 0)
	header:SetHeight(28)
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function() settingsFrame:StartMoving() end)
	header:SetScript("OnDragStop", function() settingsFrame:StopMovingOrSizing() end)
	local hbg = header:CreateTexture(nil, "BACKGROUND")
	hbg:SetAllPoints(header)
	hbg:SetColorTexture(0.105, 0.090, 0.074, 0.98)
	local accent = header:CreateTexture(nil, "BORDER")
	accent:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
	accent:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
	accent:SetHeight(1)
	accent:SetColorTexture(0.72, 0.48, 0.20, 0.92)

	local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("LEFT", header, "LEFT", 14, 0)
	title:SetText("FLIGHTPATH DOOM SETTINGS")
	title:SetTextColor(0.93, 0.72, 0.36)
	local close = makeButton(header, "X", "header", 22, 20, "GameFontNormalSmall")
	close:SetPoint("RIGHT", header, "RIGHT", -3, 0)
	close:SetScript("OnClick", function() UI.CloseSettings() end)
	settingsControls.close = close

	local function afterSettingsChange()
		if frame then refreshHeader() end
		refreshSettings()
	end

	local y = -34
	local function addSection(text)
		y = y - 4
		local fs = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		fs:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 24, y - 4)
		fs:SetText(text)
		fs:SetTextColor(0.90, 0.68, 0.34)
		y = y - 22
	end

	local function addLabel(text, top)
		local lbl = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		lbl:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 24, top - 5)
		lbl:SetText(text)
		lbl:SetTextColor(0.86, 0.83, 0.77)
	end

	local function rowTop()
		local top = y
		y = y - SETTINGS_ROW
		return top
	end

	local function addNote(text)
		local fs = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 24, y - 2)
		fs:SetText(text)
		fs:SetTextColor(0.56, 0.53, 0.49)
		y = y - 19
	end

	local function addToggle(key, label, getter, setter, onText, offText)
		local top = rowTop()
		addLabel(label, top)
		local b = makeButton(settingsFrame, "", "secondary", 96, 24, "GameFontNormalSmall")
		b:SetPoint("TOPRIGHT", settingsFrame, "TOPRIGHT", -24, top - 1)
		b:SetScript("OnClick", function()
			setter(not getter())
			afterSettingsChange()
		end)
		settingsControls[key] = b
		settingsRefreshers[#settingsRefreshers + 1] = function()
			local on = getter() and true or false
			b:SetLabel(on and (onText or "On") or (offText or "Off"))
			b:SetStyle(on and "primary" or "secondary")
		end
	end

	local function addSegments(key, label, options, getter, setter)
		local top = rowTop()
		addLabel(label, top)
		local x = -24
		local buttons = {}
		for i = #options, 1, -1 do
			local opt = options[i]
			local b = makeButton(settingsFrame, opt[2], "secondary", opt[3] or 62, 24, "GameFontNormalSmall")
			b:SetPoint("TOPRIGHT", settingsFrame, "TOPRIGHT", x, top - 1)
			x = x - (opt[3] or 62) - 4
			b:SetScript("OnClick", function()
				setter(opt[1])
				afterSettingsChange()
			end)
			settingsControls[key .. "_" .. tostring(opt[1])] = b
			buttons[i] = { value = opt[1], button = b }
		end
		settingsRefreshers[#settingsRefreshers + 1] = function()
			local cur = getter()
			for i = 1, #buttons do
				local item = buttons[i]
				item.button:SetStyle(item.value == cur and "primary" or "secondary")
			end
		end
	end

	local function addSliderRow(key, label, getter, setter, minVal, maxVal, stepVal, formatValue)
		local top = rowTop()
		addLabel(label, top)
		local slider = makeSettingSlider(settingsFrame, 180, 108, minVal, maxVal, stepVal, getter, function(v)
			setter(v)
			if frame then refreshHeader() end
			refreshSettings()
		end, formatValue)
		slider.box:SetPoint("TOPRIGHT", settingsFrame, "TOPRIGHT", -24, top - 2)
		settingsControls[key] = slider
		settingsSliders[#settingsSliders + 1] = slider
		settingsRefreshers[#settingsRefreshers + 1] = function() slider:Refresh() end
	end

	local function addButtonRow(key, label, text, width, onClick)
		local top = rowTop()
		addLabel(label, top)
		local b = makeButton(settingsFrame, text, "secondary", width, 24, "GameFontNormalSmall")
		b:SetPoint("TOPRIGHT", settingsFrame, "TOPRIGHT", -24, top - 1)
		b:SetScript("OnClick", function() onClick(b) end)
		settingsControls[key] = b
		return b
	end

	---------------------------------------------------------------- controls
	addSection("CONTROLS")
	addSliderRow("sens", "Mouse look sensitivity",
		function() return settings.mouseSens end,
		function(v) settings.mouseSens = clampNumber(v, 0.1, 10, DEFAULTS.mouseSens) end,
		0.1, 10, 0.1, function(v) return string.format("%.1f", v) end)
	addSegments("keys", "Key layout", {
		{ "fps", "FPS", 58 }, { "azerty", "AZERTY", 68 }, { "wow", "WoW", 58 },
	}, function() return keysMode() end, function(v)
		settings.keys = v
		UI.ApplyKeys()
	end)
	addToggle("alwaysRun", "Always run (hold Shift to walk)",
		function() return settings.alwaysRun end,
		function(v) settings.alwaysRun = v; G.alwaysRun = v end)

	---------------------------------------------------------------- audio
	addSection("AUDIO")
	addToggle("music", "Background music",
		function() return settings.music end,
		function(v) settings.music = v; updateMusic() end)
	addToggle("sound", "Sound effects",
		function() return settings.sound end,
		function(v) settings.sound = v; D.Sound.enabled = v end)
	addNote("Music and SFX volume follow WoW's own Sound volume sliders.")

	---------------------------------------------------------------- window & display
	addSection("WINDOW & DISPLAY")
	addToggle("sizeMode", "Window size",
		function() return settings.sizeMode == "auto" end,
		function(v)
			settings.sizeMode = v and "auto" or "custom"
			if settings.sizeMode == "auto" then
				settings.width = computeAutoWidth()
			else
				settings.width = clampWidth(settings.width)
			end
			if frame then applySize() end
		end, "Auto", "Custom")
	addSliderRow("size", "Game width",
		function() return settings.width end,
		function(v)
			settings.sizeMode = "custom"
			settings.width = clampWidth(v)
			if frame then applySize() end
		end,
		MIN_WIDTH, MAX_WIDTH, 10,
		function(v)
			local w = clampWidth(v)
			return w .. " x " .. floor(w * 0.75 + 0.5)
		end)
	addSegments("detail", "Render detail", {
		{ "auto", "Auto", 58 }, { "high", "High", 58 }, { "low", "Low", 58 },
	}, function() return settings.detail end, function(v)
		settings.detail = v
		if v == "auto" then autoState.noUpgrade = false end
		applyDetail()
		resetAutoWindow()
		fpsFrames, fpsTime = 0, 0
	end)
	addToggle("showFPS", "FPS readout",
		function() return settings.showFPS end,
		function(v)
			settings.showFPS = v
			fpsFrames, fpsTime, fpsValue = 0, 0, 0
		end)
	addButtonRow("resetpos", "Window position", "Reset to centre", 160, function()
		settings.pos = nil
		if frame then applyPosition() end
		afterSettingsChange()
	end)

	---------------------------------------------------------------- flights
	addSection("FLIGHTS & GAMEPLAY")
	addToggle("autoOpen", "Auto-open card on takeoff",
		function() return settings.autoOpen end,
		function(v) settings.autoOpen = v end)
	addToggle("autoClose", "Auto-close on landing",
		function() return settings.autoClose end,
		function(v) settings.autoClose = v end)

	---------------------------------------------------------------- data
	addSection("DATA")
	addButtonRow("resetRun", "Saved run for this character", "Reset run", 180, function(b)
		if not resetRunArmed then
			resetRunArmed = true
			refreshSettings()
			return
		end
		resetRunArmed = false
		resetCurrentRun()
	end)
	addButtonRow("resetSettings", "Account settings", "Reset to defaults", 180, function()
		resetSettingsToDefaults()
	end)

	local height = -y + 12
	settingsFrame:SetSize(SETTINGS_W, height)
	settingsFrame.baseH = height
	settingsRefreshers[#settingsRefreshers + 1] = function()
		local b = settingsControls.resetRun
		if b then b:SetLabel(resetRunArmed and "Click again to confirm" or "Reset run") end
	end
end

layoutSettingsScale = function()
	if not settingsFrame then return end
	local sw, sh = uiScreenSize()
	local baseH = settingsFrame.baseH or 600
	local s = math.min(sh / 1080, sw * 0.92 / SETTINGS_W, sh * 0.92 / baseH)
	if s < 0.8 then s = 0.8 elseif s > SETTINGS_SCALE_MAX then s = SETTINGS_SCALE_MAX end
	settingsUiScale = s
	settingsFrame:SetScale(s)
end

refreshSettings = function()
	if not settingsOpen or not settingsFrame or not settingsRefreshers then return end
	for i = 1, #settingsRefreshers do settingsRefreshers[i]() end
end

hideSettingsOnly = function()
	settingsOpen = false
	resetRunArmed = false
	-- A drag cannot receive OnMouseUp once the panel is hidden; stop it now so
	-- the next opening never resumes a phantom drag.
	if settingsSliders then
		for i = 1, #settingsSliders do settingsSliders[i].stopDrag() end
	end
	if settingsFrame then settingsFrame:Hide() end
	if settingsBlocker then settingsBlocker:Hide() end
end

function UI.OpenSettings()
	if settingsOpen then
		UI.CloseSettings()
		return
	end
	if not initialized then
		D.Print("still loading; try again in a moment.")
		return
	end
	if inCombat then
		D.Print("you are in combat; settings will not open right now.")
		return
	end
	-- Pause first: this saves, stops music and releases the keyboard. If the
	-- card or pause overlay was already visible it stays behind the panel.
	if phase == "playing" then UI.Pause("paused") end
	createSettingsFrame()
	resetRunArmed = false
	settingsOpen = true
	layoutSettingsScale()
	settingsFrame:ClearAllPoints()
	settingsFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	refreshSettings()
	settingsBlocker:Show()
	settingsFrame:Show()
end

function UI.CloseSettings()
	if not settingsOpen then return end
	hideSettingsOnly()
end

------------------------------------------------------------------------ slash commands
local function printHelp()
	D.Print("/fpdoom - open the card, or close the game")
	D.Print("/fpdoom settings - open the settings panel (alias: options)")
	D.Print("/fpdoom autoopen on|off - open paused when a flight starts")
	D.Print("/fpdoom autoclose on|off - save, pause and close on landing")
	D.Print("/fpdoom keys fps|azerty|wow - keyboard layout (fps is WASD + hold RMB look + E use)")
	D.Print("/fpdoom size auto|<" .. MIN_WIDTH .. "-" .. MAX_WIDTH .. "> - responsive or fixed game width")
	D.Print("/fpdoom detail auto|high|low - render detail")
	D.Print("/fpdoom sound - toggle sound effects")
	D.Print("/fpdoom music - toggle the Freedoom soundtrack")
	D.Print("/fpdoom fps - toggle the frame-rate readout")
	D.Print("/fpdoom sens <0.1-10> - mouse-look sensitivity (default 2.5)")
	D.Print("/fpdoom run - toggle always-run")
	D.Print("/fpdoom save - save progress now")
	D.Print("/fpdoom reset [confirm] - clear this character's run and episode marks")
	D.Print("/fpdoom resetpos - put the window back in the centre")
	D.Print("/fpdoom status - show what the addon is doing")
	D.Print("/fpdoom debug taxi on|off|auto - simulate a flight for testing")
	D.Print(UI.KEYS_HELP)
end

local function parseOnOff(arg, current, label)
	if arg == "on" then
		return true
	elseif arg == "off" then
		return false
	elseif arg == "" then
		return not current
	elseif arg == "status" then
		D.Print(label .. ": " .. (current and "on" or "off"))
		return nil, true
	end
	return nil, false
end

local function printStatus()
	local save = profile and profile.save
	local sim = flight.sim == nil and "auto" or (flight.sim and "on" or "off")
	D.Print(string.format("phase=%s engine=%s captured=%s flight=%s (sim=%s) autoOpen=%s autoClose=%s",
		phase, tostring(G.state), tostring(capturing), tostring(flight.active), sim,
		settings.autoOpen and "on" or "off", settings.autoClose and "on" or "off"))
	D.Print("character=" .. (profileKey or "?") .. " save=" .. (saveLine(save) or "none")
		.. (clearedLine() and (" cleared=" .. clearedLine()) or ""))
	D.Print("detail=" .. settings.detail .. " quality=" .. currentDetailLevel() .. " width=" .. settings.width
		.. " (" .. settings.sizeMode .. ") keys=" .. keysMode() .. " sound=" .. (settings.sound and "on" or "off")
		.. " music=" .. (settings.music and "on" or "off") .. " sens=" .. settings.mouseSens)
end

local function handleCommand(msg)
	if not initialized then
		D.Print("still loading; try again in a moment.")
		return
	end
	msg = (msg or ""):lower()
	local cmd, arg = msg:match("^(%S*)%s*(.-)$")
	arg = arg:match("^%s*(.-)%s*$")

	if cmd == "" then
		UI.Toggle()
	elseif cmd == "settings" or cmd == "options" then
		UI.OpenSettings()
	elseif cmd == "help" then
		printHelp()
	elseif cmd == "autoopen" or cmd == "autoclose" then
		local key = cmd == "autoopen" and "autoOpen" or "autoClose"
		local value, shown = parseOnOff(arg, settings[key], cmd)
		if shown then return end
		if value == nil then
			D.Print("usage: /fpdoom " .. cmd .. " on|off")
			return
		end
		settings[key] = value
		D.Print(cmd .. ": " .. (value and "on" or "off"))
	elseif cmd == "keys" then
		local keyArg = normalizeKeys(arg)
		if keyArg then
			settings.keys = keyArg
			UI.ApplyKeys()
		end
		if arg == "" or keyArg then
			D.Print("keys: " .. keysMode() .. " (" .. UI.KEYS[keysMode()] .. ")")
		else
			D.Print(UI.KEYS_HELP)
		end
	elseif cmd == "size" then
		if arg == "" then
			D.Print("window width: " .. settings.width .. " (" .. settings.sizeMode
				.. "); usage: /fpdoom size auto|" .. MIN_WIDTH .. "-" .. MAX_WIDTH)
			return
		end
		if arg == "auto" then
			settings.sizeMode = "auto"
			settings.width = computeAutoWidth()
			if frame then applySize() end
			D.Print("window width: auto (" .. settings.width .. " UI units)")
			return
		end
		local w = tonumber(arg)
		if not w then
			D.Print("usage: /fpdoom size auto|" .. MIN_WIDTH .. "-" .. MAX_WIDTH)
			return
		end
		settings.sizeMode = "custom"
		settings.width = clampWidth(w)
		if frame then applySize() end
		D.Print("window width: " .. settings.width .. " (custom)")
	elseif cmd == "detail" then
		if arg == "" then
			D.Print("detail: " .. settings.detail .. " (render: " .. currentDetailLevel() .. ", " .. (currentDetailLevel() == "low" and 160 or 320) .. " columns)")
		elseif arg == "auto" or arg == "high" or arg == "low" then
			settings.detail = arg
			if arg == "auto" then autoState.noUpgrade = false end
			applyDetail()
			resetAutoWindow()
			fpsFrames, fpsTime = 0, 0
			D.Print("detail: " .. arg)
		else
			D.Print("usage: /fpdoom detail auto|high|low")
		end
	elseif cmd == "sound" then
		settings.sound = not settings.sound
		D.Sound.enabled = settings.sound
		D.Print("sound: " .. (settings.sound and "on" or "off"))
	elseif cmd == "music" then
		settings.music = not settings.music
		updateMusic()
		D.Print("music: " .. (settings.music and "on" or "off"))
	elseif cmd == "fps" then
		settings.showFPS = not settings.showFPS
		fpsFrames, fpsTime, fpsValue = 0, 0, 0
		refreshHeader()
		D.Print("fps readout: " .. (settings.showFPS and "on" or "off"))
	elseif cmd == "sens" then
		local n = tonumber(arg)
		if n then
			settings.mouseSens = clampNumber(n, 0.1, 10, DEFAULTS.mouseSens)
			D.Print("mouse-look sensitivity: " .. settings.mouseSens)
		else
			D.Print("mouse-look sensitivity: " .. settings.mouseSens .. " (usage: /fpdoom sens 0.1-10; default " .. DEFAULTS.mouseSens .. ")")
		end
	elseif cmd == "run" then
		settings.alwaysRun = not settings.alwaysRun
		G.alwaysRun = settings.alwaysRun
		D.Print("always run: " .. (settings.alwaysRun and "on" or "off"))
	elseif cmd == "save" then
		local saved, err = checkpoint(false)
		if saved then
			D.Print("progress saved" .. (profile and profile.save and (" (" .. saveLine(profile.save) .. ")") or "."))
		else
			D.Print("nothing to save right now (" .. tostring(err) .. ").")
		end
	elseif cmd == "reset" then
		if arg ~= "confirm" then
			D.Print("this clears " .. (profile and profile.name or "this character") .. "'s saved run and cleared-episode marks for good.")
			D.Print("type /fpdoom reset confirm to do it.")
			return
		end
		resetCurrentRun()
	elseif cmd == "resetpos" then
		settings.pos = nil
		if frame then applyPosition() end
		D.Print("window position reset.")
	elseif cmd == "status" then
		printStatus()
	elseif cmd == "debug" then
		local what, value = arg:match("^(%S+)%s*(.-)$")
		if what == "taxi" then
			if value == "on" then
				setSimulatedTaxi(true)
				D.Print("simulated flight: on")
			elseif value == "off" then
				setSimulatedTaxi(false)
				D.Print("simulated flight: off")
			elseif value == "auto" or value == "" then
				setSimulatedTaxi(nil)
				D.Print("simulated flight: off (using UnitOnTaxi)")
			else
				D.Print("usage: /fpdoom debug taxi on|off|auto")
			end
		else
			D.Print("usage: /fpdoom debug taxi on|off|auto")
		end
	else
		printHelp()
	end
end

SLASH_FLIGHTPATHDOOM1 = "/fpdoom"
SLASH_FLIGHTPATHDOOM2 = "/fpd"
SlashCmdList.FLIGHTPATHDOOM = function(msg)
	handleCommand(msg)
	-- Slash commands made while the panel is open should be reflected in it.
	if settingsOpen then refreshSettings() end
end

------------------------------------------------------------------------ init
eventFrame = CreateFrame("Frame", "FlightpathDoomEvents", UIParent)
eventFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
eventFrame:SetSize(1, 1)
eventFrame:SetScript("OnEvent", function(self, event, ...) onEvent(self, event, ...) end)
eventFrame:SetScript("OnUpdate", function(self, elapsed) onFlightUpdate(self, elapsed) end)

local function register(event)
	pcall(function() eventFrame:RegisterEvent(event) end)
end
register("ADDON_LOADED")
register("PLAYER_LOGIN")
register("PLAYER_ENTERING_WORLD")
register("PLAYER_LEAVING_WORLD")
register("PLAYER_REGEN_DISABLED")
register("PLAYER_REGEN_ENABLED")
register("PLAYER_DEAD")
register("PLAYER_LOGOUT")
register("UPDATE_BINDINGS")
register("UI_SCALE_CHANGED")
register("DISPLAY_SIZE_CHANGED")
-- These two are newer additions; pcall keeps older clients working without them.
register("PLAYER_CONTROL_GAINED")
register("PLAYER_CONTROL_LOST")

------------------------------------------------------------------------ test hooks
UI._GetState = function() return phase, capturing, flight.active end
UI._GetDB = function() return db, settings, profile end
UI._GetFrame = function() return frame end
UI._GetOverlay = function() return overlay end
UI._GetFlightFrame = function() return eventFrame end
UI._GetControls = function()
	return {
		resume = cardResume, new = cardNew, close = cardClose, settings = cardSettings,
		headerClose = hdrClose, pause = hdrPause, headerSettings = hdrSettings,
		status = statusText, fps = fpsText, overlay = overlay, card = card, grip = grip,
	}
end
UI._GetSettingsFrame = function() return settingsFrame end
UI._GetSettingsBlocker = function() return settingsBlocker end
UI._GetSettingsControls = function() return settingsControls end
UI._IsSettingsOpen = function() return settingsOpen end
UI._GetSettingsScale = function() return settingsUiScale end
UI._GetSettingsRefreshers = function() return settingsRefreshers end
UI._GetOverlayText = function()
	return { kicker = ovKicker, title = ovTitle, desc = ovDesc, msg = ovMsg, controls = ovControls1, controls2 = ovControls2 }
end
UI._ComputeAutoWidth = computeAutoWidth
UI._GetPauseContext = function() return pauseContext, promptNotice end
UI._Flight = flight
UI._SetSimulatedTaxi = setSimulatedTaxi
UI._PollFlightNow = pollFlightNow
UI._OverlayLayout = layoutButtons
