local buildspot=piece('Base')
local netting=piece('netting')
local yaw,pitch,muzzle={},{},{}
local machineGuns={'mg1','mg002','mg003','mg004'}
for n,name in ipairs(machineGuns) do
    local gun=piece(name)
    yaw[n],pitch[n],muzzle[n]=gun,gun,gun
end
yaw[5],pitch[5],muzzle[5]=piece('center'),piece('Turret'),piece('aimpiece')
local pitchOffset={0,0,0,0,math.pi/2} -- authored mortar tube points up at rest
function script.Create()
    -- This export's gun pieces and mortar aimpiece are visible geometry,
    -- not the hidden locators used by the earlier procedural placeholder.
    Spring.SetUnitRulesParam(unitID,'smuggler_camo_count',1,{inlos=true})
    Spring.SetUnitRulesParam(unitID,'smuggler_camo_piece_1',netting,{inlos=true})
    Spring.SetUnitNanoPieces(unitID,{buildspot})
    SetUnitValue(COB.YARD_OPEN,1)
    SetUnitValue(COB.INBUILDSTANCE,1)
end
function script.QueryBuildInfo() return buildspot end
function script.StartBuilding() SetUnitValue(COB.INBUILDSTANCE,1) end
function script.StopBuilding() end
function script.Activate() SetUnitValue(COB.INBUILDSTANCE,1); return 1 end
function script.Deactivate() SetUnitValue(COB.INBUILDSTANCE,0); return 0 end
function script.AimFromWeapon(n) return pitch[n] end
function script.QueryWeapon(n) return muzzle[n] end
function script.AimWeapon(n,heading,elevation)
    if Spring.GetUnitRulesParam(unitID,'smuggler_revealed')~=1 then return false end
    Turn(yaw[n],y_axis,heading,5)
    Turn(pitch[n],x_axis,pitchOffset[n]-elevation,5)
    WaitForTurn(yaw[n],y_axis)
    WaitForTurn(pitch[n],x_axis)
    return true
end
function script.Killed()
    Spring.SetUnitRulesParam(unitID,'smuggler_camo_count',0,{inlos=true})
    return 1
end
