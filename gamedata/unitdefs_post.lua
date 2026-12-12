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

-- Keep the ECM tooltip explicit about its two roles: destroying hostile
-- software entities and capturing surveillance hardware.
if UnitDefs and UnitDefs["icon_emc"] then
	UnitDefs["icon_emc"].description = "Destroys enemy software, clears false camera feeds and hijacks cameras"
	UnitDefs["icon_emc"].customparams = UnitDefs["icon_emc"].customparams or {}
	UnitDefs["icon_emc"].customparams.helptext = "Electronic warfare unit that removes enemy software entities, clears camera deception within 100 elmos and captures hackable surveillance cameras"
end

-- Assign by internal unit name after inheritance and variant generation.
-- Keep build pictures, model pieces and residential icon types independent.
local minimap = VFS.Include("gamedata/minimap_icons.lua")
if minimap then
    for name, icon in pairs(minimap.byUnit) do
        if UnitDefs[name] then UnitDefs[name].icontype = icon end
    end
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
