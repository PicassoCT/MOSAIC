-- The unit-script loader creates this before the header binds local Show/Hide.
-- Every included chunk shares this unit's selection; no script-env polling or
-- dependency on the order in which gadgets install Lua APIs is required.
return function(unitID, profile, pieces, spring)
    local eligible, visible = {}, {}
    local setRulesParam = spring.SetUnitRulesParam
    local sort, concat = table.sort, table.concat
    local visibility = {inlos=true}
    for name,p in pairs(pieces) do
        for _,pattern in ipairs(profile.piecePatterns) do
            if name:match(pattern) then eligible[p]=true; break end
        end
    end
    setRulesParam(unitID, 'terrain_blend_pieces', '', visibility)
    local function observe(p, shown)
        if not eligible[p] or (visible[p]==true)==shown then return end
        visible[p]=shown and true or nil
        local selected={}
        for id in pairs(visible) do selected[#selected+1]=id end
        sort(selected)
        setRulesParam(unitID, 'terrain_blend_pieces', concat(selected,','), visibility)
    end
    return function(show, hide)
        return function(p,...)
            observe(p,true)
            return show(p,...)
        end, function(p,...)
            observe(p,false)
            return hide(p,...)
        end
    end
end
