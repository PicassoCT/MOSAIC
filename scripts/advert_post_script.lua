function script.Create()
    Spring.SetUnitNeutral(unitID, true)
    Spring.SetUnitBlocking(unitID, false)
    Spring.SetUnitNoSelect(unitID, true)
    Spring.SetUnitAlwaysVisible(unitID, true)

    local map = Spring.GetUnitPieceMap(unitID)
    if map.Stack then
        -- The two layouts use the same crossbar. Keep the chosen faces on reload.
        local vertical = unitID % 3 == 0
        Hide(vertical and map.Stack or map.Vertical)
        Spring.SetUnitRulesParam(unitID, "advert_vertical", vertical and 1 or 0, {inlos=true})
    end
end

function script.Killed() return 0 end
