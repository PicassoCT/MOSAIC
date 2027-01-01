--  Proposed Command ID Ranges:
--
--  all negative:  Engine (build commands)
--     0 -   999:  Engine
--  1000 -  9999:  Group AI
-- 10000 - 19999:  LuaUI
-- 20000 - 29999:  LuaCob
-- 30000 - 39999:  LuaRules 
 
CMD_SCATTER = 33658 -- future unit_scatter gadget
CMD_BUILDSPEED = 33455 -- future unit_buildspeed gadget

-- 36000 - 36999:  AI related
-- dynamically injected

CMD_ASSET_ROOFTOP = 33456 -- queued asset roof movement

CMD_STICKY_BUILD = 33457 -- immediate carried bomb production
CMD_STICKY_PLANT = 33458 -- explicit unit target for planting
CMD_INVESTIGATE = 33459 -- operative investigates another unit
CMD_ACTIVATE_NETWORK = 33460 -- handler activates a compromised hub/individual
CMD_HUMAN_SHIELD = 33461 -- Antagon operative takes a civilian hostage
CMD_RELEASE_HUMAN_SHIELD = 33462 -- release the attached hostage
CMD_BUILD_INVESTIGATION = 33464 -- internal routing for the Investigation build-menu item
CMD_BOMBER_ATTACK = 33465 -- queued approach followed by an irreversible bomber sprint
CMD_INSTALL_STANDOFF = 33466 -- transport a warhead to a public doctrine host
CMD_CIVILIAN_BLEND = 34971 -- explicit civilian cover movement and idle activity
CMD_VTOL_IMPACT = 33468 -- captured civilian flight targets a ground unit
CMD_OPERATIVE_ZAPPER = 33469 -- approach and short out one enemy machine
CMD_REPAIR_HOST = 33470 -- repair the civilian building hosting an owned safehouse/upgrade
