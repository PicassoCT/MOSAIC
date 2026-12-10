function script.Create()
    for _,p in pairs(Spring.GetUnitPieceMap(unitID)) do Hide(p) end
    Spring.SetUnitBlocking(unitID,false)
    Spring.SetUnitNoSelect(unitID,true)
end
function script.Killed() return 0 end
