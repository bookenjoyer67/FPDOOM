-- Saves are per character; settings are account-wide.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot()
local M, D, UI, G = env.M, env.D, env.UI, env.G
local db, settings = UI._GetDB()

env.openAndPlayFirstLevel()
local frame = env.refreshFrame()
-- Change an account-wide setting and give Tester a distinctive carried value.
env.command("keys azerty")
env.command("size 800")
G.player.armorpoints = 77
env.seconds(0.2)
env.command("save")
local _, _, testerProfile = UI._GetDB()
eq(testerProfile.save.player.armorpoints, 77, "Tester save has armor 77")

-- Land and hide.
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "Tester landed")
-- Log out-ish cleanup, then "switch characters" by changing the player identity
-- and re-entering the world.
M.SendEvent("PLAYER_LEAVING_WORLD")
M.playerName = "Alt"
M.realm = "OtherRealm"
M.SendEvent("PLAYER_ENTERING_WORLD", false, true)
local db2, settings2, altProfile = UI._GetDB()
check(settings2 == settings, "settings table is shared account-wide")
eq(settings2.keys, "azerty", "key layout carried across characters")
eq(settings2.width, 800, "window width carried across characters")
eq(altProfile.name, "Alt", "new profile uses the alt's name")
eq(altProfile.save, nil, "alt does not see Tester's save")
check(altProfile ~= testerProfile, "alt has a separate profile table")
check(db2.profiles["Tester - TestRealm"] ~= nil, "Tester profile kept")
check(db2.profiles["Alt - OtherRealm"] ~= nil, "Alt profile created")

-- Alt opens the card on the ground: no Continue, fresh profile.
env.command("")
eq(UI._GetState(), "prompt", "Alt manual card")
contains(env.texts().desc.text, "No saved run for Alt", "Alt card has no save")
eq(env.controls().resume:IsShown(), false, "no Continue for Alt")
env.click("new")
-- Settings use azerty now, so the menu is still driven by ENTER/arrows.
env.press("ENTER"); env.press("ENTER"); env.press("ENTER")
env.seconds(0.2)
eq(G.state, "level", "Alt started a level")
eq(env.controls().new ~= nil, true, "controls alive")
G.player.armorpoints = 11
env.seconds(2.2)
env.command("save")
eq(altProfile.save.player.armorpoints, 11, "Alt save has armor 11")
env.click("close")
eq(UI._GetState(), "hidden", "Alt closed the game")

-- Switch back to Tester.
M.playerName = "Tester"
M.realm = "TestRealm"
M.SendEvent("PLAYER_ENTERING_WORLD", false, true)
local _, _, backProfile = UI._GetDB()
eq(backProfile, testerProfile, "Tester profile restored")
eq(backProfile.save.player.armorpoints, 77, "Tester save untouched by Alt")
eq(backProfile.name, "Tester", "profile name")

env.command("")
eq(UI._GetState(), "prompt", "Tester manual card")
eq(env.controls().resume.label.text, "Continue - E1M1", "Tester Continue offered")
env.click("resume")
eq(UI._GetState(), "playing", "Tester resumed")
eq(G.player.armorpoints, 77, "Tester's state loaded, not Alt's")
-- Hotkey layout is the account-wide azerty setting (W is not forward here).
eq(settings.keys, "azerty", "azerty still selected")
env.seconds(0.1)
env.click("close")

-- A third identity with the same name on a different realm is a separate save.
M.playerName = "Tester"
M.realm = "ThirdRealm"
M.SendEvent("PLAYER_ENTERING_WORLD", false, true)
local _, _, third = UI._GetDB()
eq(third.save, nil, "name+realm key distinguishes realms")
check(third ~= testerProfile, "different realm gets a different profile")

H.assertSerializable(db, "FlightpathDoomDB with multiple profiles")
local count = 0
for _ in pairs(db.profiles) do count = count + 1 end
eq(count, 3, "three character profiles stored")
H.finish("test_profiles")
