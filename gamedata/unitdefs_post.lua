-- USEFUL FUNCTIONS & INCLUDES
VFS.Include("luarules/includes/utilities.lua", nil, VFS.ZIP)



local modOptions = Spring.GetModOptions()
if not modOptions.startmetal then -- load via file
	local raw = VFS.Include("ModOptions.lua", nil, VFS.ZIP)
	for i, v in ipairs(raw) do
		if v.type ~= "section" then
			modOptions[v.key] = v.def
		end
	end
	raw = VFS.Include("EngineOptions.lua", nil, VFS.ZIP)
	for i, v in ipairs(raw) do
		if v.type ~= "section" then
			modOptions[v.key:lower()] = v.def
		end
	end
end

-- Auto-generate sortie, squad & queuable-morph units
VFS.Include("gamedata/unitdefs_autogen.lua")


-- TODO: I still don't quite follow why the SIDES table from _pre (available to all defs) isn't available here
local sideData = VFS.Include("gamedata/sidedata.lua", VFS.ZIP)
local SIDES = {}
local VALID_SIDES = {}
for sideNum, data in pairs(sideData) do
	SIDES[sideNum] = data.shortName:lower()
	VALID_SIDES[data.shortName:lower()] = true
end





VFS.Include("gamedata/unitdefs_post_dependency.lua")

-- Describe the ECM roles after variant generation, including
-- its new explicit short-range flight command.
if UnitDefs and UnitDefs["icon_emc"] then
	UnitDefs["icon_emc"].description = "Counters software and false feeds, captures cameras and hacks civilian air taxis"
	UnitDefs["icon_emc"].customparams = UnitDefs["icon_emc"].customparams or {}
	UnitDefs["icon_emc"].customparams.helptext = "Removes enemy software, clears false feeds within 100 elmos and captures cameras. Use Manual Fire on a neutral civilian air taxi within 180 elmos. Hold sight and range for 1 second. Success consumes the ECM and gives you permanent control of the taxi. Avoid hostile Honeypots."
end

-- Assign by internal unit name after inheritance and variant generation.
-- Keep build pictures, model pieces and residential icon types independent.
local minimap = VFS.Include("gamedata/minimap_icons.lua")
if minimap then
    for name, icon in pairs(minimap.byUnit) do
        if UnitDefs[name] then UnitDefs[name].icontype = icon end
    end
end

-- Route only server money through the existing per-unit income controller
-- so a surveillance pause does not change cloak, activation or ownership.
local server=UnitDefs.propagandaserver
if server and (tonumber(server.metalmake) or 0)>0 then
    server.customparams=server.customparams or {}
    server.customparams.mosaic_server_money=server.metalmake
    server.metalmake=0
end

-- Native energyMake bypasses Lua resource modifiers. Move the same base
-- production into controlled per-unit resourcing so blockade income is zero.
for _, def in pairs(UnitDefs) do
    local income = tonumber(def.energymake) or 0
    if income > 0 then
        def.customparams = def.customparams or {}
        def.customparams.mosaic_material_income = income
        def.energymake = 0
    end
end
