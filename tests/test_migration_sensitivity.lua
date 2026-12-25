-- The old 1.0 mouse-look default is raised to the new 2.5 default, while
-- already-custom sensitivity values survive unchanged. DBs at v2 (0.2.0) are
-- migrated too.
package.path = "./FlightpathDoom/tests/?.lua;" .. package.path
local H = require("harness")
local check, eq = H.check, H.eq

local env = H.boot({ seed = { version = 2, settings = { mouseSens = 1.0, width = 640 } } })
local db, settings = env.UI._GetDB()
eq(db.version, 3, "v2 DB migrated to version 3")
eq(settings.mouseSens, 2.5, "old 1.0 default raised to 2.5")
eq(settings.sizeMode, "auto", "old 640 default also migrated")

H.finish("test_migration_sensitivity")
