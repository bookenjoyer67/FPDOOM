-- Slash commands, settings persistence and rendering-detail changes mid-game.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot()
local M, D, UI, G = env.M, env.D, env.UI, env.G
local _, settings, profile = UI._GetDB()
local function msg() return H.lastMessage() or "" end
local function recentContains(needle)
	for i = math.max(1, #M.messages - 20), #M.messages do
		if M.messages[i]:find(needle, 1, true) then return true end
	end
	return false
end

-- Unknown commands print help; /fpd is an alias.
env.command("bogus")
check(recentContains("autoopen on|off"), "help lists commands")
check(recentContains("debug taxi"), "help lists debug taxi")
check(SLASH_FLIGHTPATHDOOM1 == "/fpdoom" and SLASH_FLIGHTPATHDOOM2 == "/fpd", "slash aliases registered")

-- Open the card manually to create the window.
env.command("")
eq(UI._GetState(), "prompt", "manual open")
local frame = env.refreshFrame()
local c = env.controls()

-- autoopen / autoclose
env.command("autoopen")
eq(settings.autoOpen, false, "autoopen toggles")
contains(msg(), "autoopen: off", "autoopen feedback")
env.command("autoopen off")
eq(settings.autoOpen, false, "autoopen off idempotent")
env.command("autoopen status")
contains(msg(), "autoopen: off", "autoopen status")
env.command("autoopen on")
eq(settings.autoOpen, true, "autoopen on")
env.command("autoopen banana")
contains(msg(), "usage", "autoopen rejects junk")
eq(settings.autoOpen, true, "autoopen unchanged after junk")
env.command("autoclose off")
eq(settings.autoClose, false, "autoclose off")
env.command("autoclose on")
eq(settings.autoClose, true, "autoclose on")

-- window size: responsive default, custom sizes, clamps, card scale
eq(settings.sizeMode, "auto", "size mode is responsive by default")
eq(settings.width, 1037, "auto width from 1920x1080 UI units")
eq(frame.w, 1045, "auto frame width includes 8px border")
eq(frame.h, 778 + 32, "auto frame height is 4:3 plus header")
check(c.card:GetScale() > 1.5, "card scales up with the large default window")
local tx = env.texts()
contains(tx.controls.text, "Hold RMB look", "card teaches right-mouse look")
contains(tx.controls.text, "E/Space use", "card teaches E/Space use")
contains(tx.controls2.text, "Wheel / 1-7 weapons", "card mentions wheel and number weapons")
contains(tx.controls2.text, "Esc releases the keyboard", "card explains releasing the keyboard")
contains(c.grip.label.text, "//", "resize grip has its marker")
check(c.grip:IsShown(), "resize grip is shown")
env.command("size 900")
eq(settings.sizeMode, "custom", "explicit size switches to custom")
eq(settings.width, 900, "width accepted")
eq(frame.w, 908, "frame width includes 8px border")
eq(frame.h, 675 + 32, "frame height is 4:3 plus header")
check(c.card:GetScale() > 1.3 and c.card:GetScale() < 1.4, "card scales with a medium custom window")
env.command("size 10")
eq(settings.width, 400, "width clamps low")
eq(frame.w, 408, "frame resized to minimum")
eq(c.card:GetScale(), 1, "card does not shrink below its design size")
env.command("size 5000")
eq(settings.width, 1600, "width clamps high at 1600")
eq(frame.w, 1608, "frame resized to maximum")
eq(frame.h, 1200 + 32, "maximum frame height")
eq(c.card:GetScale(), 1.6, "card scale is capped")
env.command("size nope")
contains(msg(), "usage", "size rejects junk")
eq(settings.width, 1600, "width unchanged after junk")
env.command("size auto")
eq(settings.sizeMode, "auto", "size auto returns to responsive")
eq(settings.width, 1037, "auto width recomputed")
eq(frame.w, 1045, "auto frame resized")
contains(msg(), "auto", "auto size feedback")

-- detail controls the renderer while on the card
env.command("detail low")
eq(settings.detail, "low", "detail low")
eq(D.R.viewwidth, 160, "renderer width 160")
env.command("detail high")
eq(settings.detail, "high", "detail high")
eq(D.R.viewwidth, 320, "renderer width 320")
env.command("detail auto")
eq(settings.detail, "auto", "detail auto")
eq(D.R.viewwidth, 320, "auto resolves to high with default quality")
env.command("detail")
contains(msg(), "detail: auto", "detail query")
env.command("detail ultra")
contains(msg(), "usage", "detail rejects junk")
eq(settings.detail, "auto", "detail unchanged after junk")

-- sound, run, sens, fps
local sound0 = D.Sound.enabled
env.command("sound")
eq(D.Sound.enabled, not sound0, "sound toggled on engine")
eq(settings.sound, not sound0, "sound setting toggled")
env.command("sound")
eq(D.Sound.enabled, sound0, "sound toggled back")
local run0 = G.alwaysRun
env.command("run")
eq(settings.alwaysRun, not run0, "alwaysRun toggled")
eq(G.alwaysRun, settings.alwaysRun, "engine alwaysRun follows")
env.command("run")
eq(G.alwaysRun, run0, "alwaysRun restored")
env.command("sens 2.5")
eq(settings.mouseSens, 2.5, "sensitivity set")
env.command("sens 99")
eq(settings.mouseSens, 10, "sensitivity clamps high at 10")
env.command("sens 0")
eq(settings.mouseSens, 0.1, "sensitivity clamps low")
env.command("sens nope")
contains(msg(), "usage", "sens rejects junk")
eq(settings.mouseSens, 0.1, "sens unchanged after junk")
env.command("fps")
eq(settings.showFPS, true, "fps on")
env.command("fps")
eq(settings.showFPS, false, "fps off")

-- keys modes
env.command("keys azerty")
eq(settings.keys, "azerty", "azerty selected")
contains(msg(), "ZQSD", "azerty description")
env.command("keys")
contains(msg(), "azerty", "keys query")
env.command("keys wow")
eq(settings.keys, "wow", "wow selected")
env.command("keys banana")
contains(msg(), "keys fps|azerty|wow", "keys rejects junk")
eq(settings.keys, "wow", "keys unchanged after junk")
env.command("keys qwerty")
eq(settings.keys, "fps", "legacy qwerty alias selects the FPS layout")
contains(msg(), "keys: fps", "alias reports fps")

-- save/status when nothing is in progress
env.command("save")
contains(msg(), "nothing to save", "save reports nothing on the card")
M.messages = {}
env.command("status")
check(recentContains("phase=prompt"), "status prints phase")
check(recentContains("engine=title"), "status prints engine state")
check(recentContains("save=none"), "status prints save state")
env.command("resetpos")
contains(msg(), "position reset", "resetpos feedback")
eq(settings.pos, nil, "position cleared")

-- debug command validation
env.command("debug")
contains(msg(), "debug taxi", "debug usage")
env.command("debug taxi banana")
contains(msg(), "usage", "debug rejects junk")

-- Switch to azerty and verify a key moves the player in an actual level.
env.command("keys azerty")
env.click("close")
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "card reopened for gameplay")
env.startLevel()
eq(G.state, "level", "azerty level running")
eq(frame.keyboardEnabled, true, "keyboard captured")
M.cpuTick = 0
local x0, y0 = G.player.mo.x, G.player.mo.y
env.key("Z", true) -- AZERTY forward
env.seconds(0.3)
env.key("Z", false)
local moved = math.sqrt((G.player.mo.x - x0) ^ 2 + (G.player.mo.y - y0) ^ 2)
check(moved > 30, "AZERTY Z moves forward (" .. moved .. ")")
-- W is not mapped to forward in azerty mode.
local wMoved = false
env.key("W", true)
if G.input.forward then wMoved = true end
env.seconds(0.1)
if G.input.forward then wMoved = true end
env.key("W", false)
check(not wMoved, "W is not forward in azerty mode")
env.key("Z", true)
eq(G.input.forward, true, "AZERTY Z is forward while held")
env.key("Z", false)
eq(G.input.forward, false, "releasing Z clears forward")

-- Mid-game detail switches in both directions must not break rendering.
env.command("keys qwerty")
env.command("detail low")
env.seconds(0.3)
env.command("detail high")
env.seconds(0.4)
env.command("detail auto")
env.seconds(0.3)
eq(UI._GetState(), "playing", "still playing after manual detail switches")
contains(msg(), "detail: auto", "auto detail after switches")
env.command("detail low")
env.seconds(0.2)
env.command("detail auto") -- autoQuality is still high after manual switches
eq(D.R.viewwidth, 320, "auto returns to high after manual low")
env.seconds(0.3)
eq(UI._GetState(), "playing", "still playing after low->high again")

-- Save command while playing checkpoints; status reports the level.
env.seconds(0.2)
env.command("save")
contains(msg(), "progress saved", "save works while playing")
profile = select(3, UI._GetDB())
check(profile.save and profile.save.map == 1, "save command wrote the level checkpoint")
M.messages = {}
env.command("status")
check(recentContains("phase=playing"), "status reports playing")
check(recentContains("E1M1"), "status reports the saved map")
check(recentContains("detail=auto"), "status reports detail mode")

-- Toggling fps while playing updates the header when frames tick.
env.command("fps")
env.seconds(1.1)
c = env.controls()
contains(c.fps.text, "fps", "fps readout appears")
contains(c.fps.text, "320 cols", "fps readout names current columns")
env.command("fps")
check(c.fps.text == "", "fps readout cleared when off")

-- Landing closes cleanly after all of this.
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing closes after command tests")
eq(frame.keyboardEnabled, false, "keyboard released")
H.assertSerializable(UI._GetDB(), "FlightpathDoomDB after commands")

H.finish("test_commands")
