-- autoOpen = off: takeoff never opens the card by itself, including login on a taxi.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq = H.check, H.eq

local env = H.boot({ taxi = true, seed = { settings = { autoOpen = false } } })
local M, UI = env.M, env.UI
local _, settings = UI._GetDB()
eq(settings.autoOpen, false, "seeded autoOpen false")
eq(settings.autoClose, true, "other defaults filled")

-- Already on a taxi at login: samples settle, but nothing opens.
env.steps(5, 0.2)
eq(UI._GetState(), "hidden", "autoOpen off suppresses the card at login")
check(UI._GetFrame() == nil, "window frame not even created")
local flight = UI._Flight
eq(flight.active, true, "flight still tracked internally")

-- The player can still open the card by hand while in flight.
env.command("")
eq(UI._GetState(), "prompt", "manual open during a flight")
eq(env.texts().kicker.text, "IN FLIGHT", "manual card knows it is in flight")
env.click("close")
eq(UI._GetState(), "hidden", "manual card closed")

-- Turn autoOpen on; the next takeoff opens normally.
env.command("autoopen on")
eq(settings.autoOpen, true, "autoOpen enabled")
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing after autoOpen off")
M.taxi = true
env.steps(2, 0.2)
eq(UI._GetState(), "prompt", "with autoOpen on the next flight opens the card")

-- Command can also switch it back off mid-flight; landing closes the card.
env.command("autoopen off")
eq(settings.autoOpen, false, "autoOpen disabled again")
M.taxi = false
env.step(0.2)
eq(UI._GetState(), "hidden", "landing closes the card")

-- No card, and thus no capture, is ever created while autoOpen is off.
M.taxi = true
env.steps(4, 0.2)
eq(UI._GetState(), "hidden", "autoOpen off suppresses later flights too")

H.finish("test_autoopen")
