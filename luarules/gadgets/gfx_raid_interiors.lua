function gadget:GetInfo()
    return {
        name = 'Raid interior visibility',
        desc = 'Keep host geometry, occupants and production models off the raid board',
        author = 'MOSAIC contributors', license = 'GPL3', layer = 1, enabled = true,
    }
end

local rule = 'raid_interior_hidden'
if gadgetHandler:IsSyncedCode() then
    local hidden = {}
    -- Cache API functions used by callbacks in this scope.
    local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
    local spGetUnitIsDead = Spring.GetUnitIsDead
    local spSetUnitRulesParam = Spring.SetUnitRulesParam
    local spValidUnitID = Spring.ValidUnitID

    local function alive(id)
        return id and spValidUnitID(id) and not spGetUnitIsDead(id)
    end
    local function update()
        local wanted = {}
        for house, icon in pairs(GG.HouseRaidIconMap or {}) do
            if alive(house) and alive(icon) then
                -- Structural remnants deliberately resist script Hide calls.
                -- Suppress the whole host render without changing its damage.
                wanted[house] = true
                local interior = (GG.houseHasSafeHouseTable or {})[house]
                if alive(interior) then
                    wanted[interior] = true
                    local product = spGetUnitIsBuilding(interior)
                    if alive(product) then wanted[product] = true end
                end
            end
        end
        for id in pairs(hidden) do
            if not wanted[id] then
                if alive(id) then spSetUnitRulesParam(id, rule, 0, {inlos=true}) end
                hidden[id] = nil
            end
        end
        for id in pairs(wanted) do
            if not hidden[id] then
                -- Do not expose a hidden enemy occupant's ID through a public map.
                spSetUnitRulesParam(id, rule, 1, {inlos=true})
                hidden[id] = true
            end
        end
    end
    function gadget:GameFrame(frame) if frame % 5 == 0 then update() end end
    function gadget:UnitDestroyed(id) hidden[id] = nil; update() end
    function gadget:Initialize() update() end
    function gadget:Shutdown()
        for id in pairs(hidden) do
            if alive(id) then spSetUnitRulesParam(id, rule, 0, {inlos=true}) end
        end
    end
else
    local hidden = {}
    -- Cache API functions used by callbacks in this scope.
    local spGetAllUnits = Spring.GetAllUnits
    local spGetGameFrame = Spring.GetGameFrame
    local spGetUnitNoDraw = Spring.GetUnitNoDraw
    local spGetUnitNoSelect = Spring.GetUnitNoSelect
    local spGetUnitRulesParam = Spring.GetUnitRulesParam
    local spSetUnitNoDraw = Spring.SetUnitNoDraw
    local spSetUnitNoSelect = Spring.SetUnitNoSelect
    local spUnitIconGetDraw = Spring.UnitIconGetDraw
    local spUnitIconSetDraw = Spring.UnitIconSetDraw
    local spValidUnitIDCached = Spring.ValidUnitID

    local function restore(id)
        local previous = hidden[id]
        if previous and spValidUnitIDCached(id) then
            spSetUnitNoDraw(id, previous.noDraw)
            spUnitIconSetDraw(id, previous.iconDraw)
            spSetUnitNoSelect(id, previous.noSelect)
        end
        hidden[id] = nil
    end
    local function update()
        for _, id in ipairs(spGetAllUnits()) do
            if spGetUnitRulesParam(id, rule) == 1 then
                if not hidden[id] then
                    -- A house renderer may temporarily suppress its icon. Save
                    -- the underlying state so ending a raid cannot strand it off.
                    local iconDraw = spUnitIconGetDraw(id)
                    if GG.GetHouseIconUnderlyingDraw then iconDraw = GG.GetHouseIconUnderlyingDraw(id) end
                    hidden[id] = {noDraw=spGetUnitNoDraw(id), iconDraw=iconDraw,
                        noSelect=spGetUnitNoSelect(id)}
                end
                spSetUnitNoDraw(id, true)
                spUnitIconSetDraw(id, false)
                -- noDraw alone does not remove the unit from screen-ray picking.
                spSetUnitNoSelect(id, true)
            end
        end
        for id in pairs(hidden) do
            if not spValidUnitIDCached(id) or spGetUnitRulesParam(id, rule) ~= 1 then restore(id) end
        end
    end
    local lastFrame
    function gadget:Update()
        local frame = spGetGameFrame()
        if lastFrame and frame >= lastFrame and frame - lastFrame < 5 then return end
        lastFrame = frame
        update()
    end
    function gadget:PlayerChanged() lastFrame = nil end
    function gadget:Shutdown() for id in pairs(hidden) do restore(id) end end
end
