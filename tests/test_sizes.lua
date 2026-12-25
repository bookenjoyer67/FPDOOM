-- Responsive default window sizing, UI-scale changes, custom sizes and the
-- bottom-right drag-to-resize grip.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq, contains = H.check, H.eq, H.contains

local env = H.boot()
local M, UI = env.M, env.UI
local _, settings = UI._GetDB()

-- Without a frame yet: responsive width is already computed for status output.
eq(settings.sizeMode, "auto", "auto size mode by default")
eq(settings.width, 1037, "1037 width from 1920x1080 UI units")
eq(UI._ComputeAutoWidth(), 1037, "auto width helper")

env.command("")
eq(UI._GetState(), "prompt", "card open")
local frame = env.refreshFrame()
local c = env.controls()
eq(frame.w, 1045, "frame width = game width + 8px border")
eq(frame.h, 778 + 32, "frame height = 4:3 view + header/border")
check(c.card:GetScale() > 1.5 and c.card:GetScale() <= 1.6, "card scaled up for the large default window")
eq(c.grip:IsShown(), true, "resize grip is visible")
contains(c.grip.label.text, "//", "grip label")

-- UI scale / resolution changes recompute the auto width.
M.screenW, M.screenH = 2560, 1440
M.SendEvent("UI_SCALE_CHANGED")
eq(settings.width, 1382, "1440p auto width")
eq(frame.w, 1390, "1440p frame width")
eq(frame.h, 1037 + 32, "1440p frame height")
eq(c.card:GetScale(), 1.6, "card scale caps at 1.6")

M.screenW, M.screenH = 3840, 2160
M.SendEvent("DISPLAY_SIZE_CHANGED")
eq(settings.width, 1600, "4K auto width caps at 1600")
eq(frame.w, 1608, "4K frame width")
eq(frame.h, 1200 + 32, "4K frame height")

M.screenW, M.screenH = 1280, 720 -- e.g. a high UI scale on a small display
M.SendEvent("UI_SCALE_CHANGED")
eq(settings.width, 691, "720 UI-unit height gives 691 width")
eq(frame.w, 699, "720p-style frame width")
eq(frame.h, 518 + 32, "720p-style frame height")
check(math.abs(c.card:GetScale() - 691 / 680) < 0.002, "card scales slightly above 1 on small auto windows")

M.screenW, M.screenH = 3440, 1440
M.SendEvent("UI_SCALE_CHANGED")
eq(settings.width, 1382, "ultrawide still sized by height, not width")

M.screenW, M.screenH = 1920, 1080
M.SendEvent("UI_SCALE_CHANGED")
eq(settings.width, 1037, "back to 1920x1080 auto width")

-- Custom sizes ignore UI-scale changes.
env.command("size 900")
eq(settings.sizeMode, "custom", "explicit size is custom")
M.screenW, M.screenH = 1280, 720
M.SendEvent("UI_SCALE_CHANGED")
eq(settings.width, 900, "custom size unaffected by scale change")
eq(frame.w, 908, "custom frame width unchanged")
M.screenW, M.screenH = 1920, 1080
M.SendEvent("DISPLAY_SIZE_CHANGED")
eq(settings.width, 900, "custom size unaffected by display change")

-- Drag the grip: dragging switches to custom and resizes live.
env.command("size auto")
eq(settings.width, 1037, "auto restored before grip test")
M.cursorX = 500
c.grip.scripts.OnMouseDown(c.grip)
check(c.grip.scripts.OnUpdate ~= nil, "grip installs its drag update")
M.UpdateFrames(0.1) -- no cursor movement yet
eq(settings.sizeMode, "auto", "clicking without dragging does not switch to custom")
eq(settings.width, 1037, "no size change without movement")
c.grip.scripts.OnMouseUp(c.grip)
check(c.grip.scripts.OnUpdate == nil, "grip removes its update on release")
eq(settings.sizeMode, "auto", "click without drag leaves mode alone")

M.cursorX = 500
c.grip.scripts.OnMouseDown(c.grip)
M.cursorX = 560
M.UpdateFrames(0.1)
eq(settings.sizeMode, "custom", "dragging switches to custom")
eq(settings.width, 1097, "drag +60 UI units resizes to 1097")
eq(frame.w, 1105, "frame resized live")
eq(c.card:GetScale(), 1.6, "card scales up during live resize")
c.grip.scripts.OnMouseUp(c.grip)
eq(settings.width, 1097, "width kept on release")
check(c.grip.scripts.OnUpdate == nil, "update removed after drag")

-- Drag far left and far right to hit the clamps.
M.cursorX = 1000
c.grip.scripts.OnMouseDown(c.grip)
M.cursorX = -1000
M.UpdateFrames(0.05)
eq(settings.width, 400, "drag clamps at 400")
eq(frame.w, 408, "minimum frame width")
eq(c.card:GetScale(), 1, "card unscaled at minimum width")
c.grip.scripts.OnMouseUp(c.grip)

M.cursorX = 0
c.grip.scripts.OnMouseDown(c.grip)
M.cursorX = 5000
M.UpdateFrames(0.05)
eq(settings.width, 1600, "drag clamps at 1600")
eq(frame.w, 1608, "maximum frame width")
c.grip.scripts.OnMouseUp(c.grip)

-- Hiding the frame while dragging stops the drag cleanly.
c.grip.scripts.OnMouseDown(c.grip)
env.click("close")
eq(UI._GetState(), "hidden", "close during drag hides")
check(c.grip.scripts.OnUpdate == nil, "hide cancels grip OnUpdate")
eq(settings.width, 1600, "width from before hide kept")

-- /fpdoom size auto restores responsive sizing; query and status explain it.
env.command("")
eq(UI._GetState(), "prompt", "card reopened")
env.command("size auto")
eq(settings.sizeMode, "auto", "command size auto")
eq(settings.width, 1037, "command recomputes auto width")
eq(frame.w, 1045, "frame returned to auto width")
env.command("size")
contains(H.lastMessage(), "1037 (auto)", "size query reports auto width")
M.messages = {}
env.command("status")
local found = false
for _, m in ipairs(M.messages) do
	if m:find("width=1037 (auto)", 1, true) then found = true end
end
check(found, "status reports width and auto mode")
env.command("size bogus")
contains(H.lastMessage(), "size auto|400-1600", "size usage mentions auto")

H.assertSerializable(UI._GetDB(), "FlightpathDoomDB after size tests")
H.finish("test_sizes")
