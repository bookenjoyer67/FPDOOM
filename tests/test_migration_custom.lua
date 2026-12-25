-- A v0.1 save with a deliberate custom size keeps that width and does not get
-- switched to auto by UI-scale changes; size auto remains available.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq = H.check, H.eq

local env = H.boot({ seed = { settings = { width = 900, keys = "azerty", mouseSens = 4.25 } } })
local M, UI = env.M, env.UI
local db, settings = UI._GetDB()
eq(db.version, 3, "DB version bumped")
eq(settings.sizeMode, "custom", "old non-640 width is preserved as custom")
eq(settings.width, 900, "custom width kept")
eq(settings.keys, "azerty", "azerty layout kept")
eq(settings.mouseSens, 4.25, "custom sensitivity preserved")
eq(settings.music, true, "missing music setting defaults to on")
eq(settings.autoOpen, true, "missing defaults filled")

env.command("")
eq(UI._GetState(), "prompt", "card opens")
local frame = env.refreshFrame()
eq(frame.w, 908, "custom frame width")
M.screenW, M.screenH = 1280, 720
M.SendEvent("UI_SCALE_CHANGED")
eq(settings.width, 900, "custom width survives scale change")
eq(frame.w, 908, "frame unchanged")
M.screenW, M.screenH = 1920, 1080
M.SendEvent("UI_SCALE_CHANGED")

env.command("size auto")
eq(settings.sizeMode, "auto", "size auto switches mode")
eq(settings.width, 1037, "size auto computes responsive width")
eq(frame.w, 1045, "frame resized to responsive width")

H.finish("test_migration_custom")
