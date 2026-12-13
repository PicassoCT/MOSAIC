include "lib_UnitScript.lua"

function script.Create()
    hideAll(unitID)

    local defID = Spring.GetUnitDefID(unitID)
    GG.StatueSelectorTable = GG.StatueSelectorTable or {}
    local variants = GG.StatueSelectorTable[defID]
    if not variants then
        variants = {}
        local getPieceInfo = Spring.GetUnitPieceInfo
        for index in ipairs(Spring.GetUnitPieceList(unitID)) do
            -- The Collada scene root is a transform without a sculpture.
            local info = getPieceInfo(unitID, index)
            if info and not info.isEmpty then variants[index] = 0 end
        end
        GG.StatueSelectorTable[defID] = variants
    end

    local variantCount = count(variants)
    if variantCount > 0 then
        local hash = getDeterministicStationaryUnitHash(unitID)
        local chosen = getNthDictElement(variants, hash % variantCount + 1)
        Show(chosen)
        variants[chosen] = variants[chosen] + 1
    end

    Spring.SetUnitAlwaysVisible(unitID, true)
    Spring.SetUnitNoSelect(unitID, true)
end

function script.Killed(recentDamage, _)
    return 1
end
