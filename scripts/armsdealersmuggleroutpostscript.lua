local center=piece('buildspot')
local netting=piece('netting')
local yaw,pitch,muzzle={},{},{}
for n=1,4 do
    yaw[n],pitch[n],muzzle[n]=piece('mg_yaw'..n),piece('mg_pitch'..n),piece('mg_muzzle'..n)
end
yaw[5],pitch[5],muzzle[5]=piece('rpg_yaw'),piece('rpg_pitch'),piece('rpg_muzzle')
function script.Create()
    Hide(center)
    for n=1,5 do Hide(yaw[n]);Hide(muzzle[n]) end
    Spring.SetUnitRulesParam(unitID,'smuggler_camo_count',1,{inlos=true})
    Spring.SetUnitRulesParam(unitID,'smuggler_camo_piece_1',netting,{inlos=true})
    Spring.SetUnitNanoPieces(unitID,{center})
    SetUnitValue(COB.YARD_OPEN,1)
    SetUnitValue(COB.INBUILDSTANCE,1)
end
function script.QueryBuildInfo() return center end
function script.StartBuilding() SetUnitValue(COB.INBUILDSTANCE,1) end
function script.StopBuilding() end
function script.Activate() SetUnitValue(COB.INBUILDSTANCE,1); return 1 end
function script.Deactivate() SetUnitValue(COB.INBUILDSTANCE,0); return 0 end
function script.AimFromWeapon(n) return pitch[n] end
function script.QueryWeapon(n) return muzzle[n] end
function script.AimWeapon(n,heading,elevation)
    if Spring.GetUnitRulesParam(unitID,'smuggler_revealed')~=1 then return false end
    Turn(yaw[n],y_axis,heading,5)
    Turn(pitch[n],x_axis,-elevation,5)
    WaitForTurn(yaw[n],y_axis)
    WaitForTurn(pitch[n],x_axis)
    return true
end
function script.Killed()
    Spring.SetUnitRulesParam(unitID,'smuggler_camo_count',0,{inlos=true})
    return 1
end
