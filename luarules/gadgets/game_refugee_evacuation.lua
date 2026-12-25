function gadget:GetInfo()
    return {name='Protagon evacuation exits',desc='Protected border checkpoints reward civilian evacuation during anarchy',
        author='MOSAIC contributors',license='GPL3',layer=5,enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return end
VFS.Include('scripts/lib_UnitScript.lua')
VFS.Include('scripts/lib_mosaic.lua')
local evacuation
function gadget:Initialize()
    local config=getGameConfig()
    evacuation=VFS.Include('luarules/gadgets/include/refugee_evacuation.lua').New(
        Spring,GG,Game,UnitDefs,UnitDefNames,CMD,config.civilians.anarchy.evacuation,
        getCultureUnitModelTypes('international','civilian',UnitDefs),
        getCultureUnitModelTypes('international','truck',UnitDefs))
    GG.RefugeeEvacuation=evacuation
    for _,id in ipairs(Spring.GetAllUnits()) do evacuation.Track(id,Spring.GetUnitDefID(id)) end
end
function gadget:GameFrame(frame) evacuation.Frame(frame) end
function gadget:UnitCreated(id,defID) evacuation.Track(id,defID) end
function gadget:UnitGiven(id,defID) evacuation.Track(id,defID) end
function gadget:UnitTaken(id) evacuation.Remove(id) end
function gadget:UnitDestroyed(id) evacuation.Remove(id) end
function gadget:UnitPreDamaged(id,defID,team,damage,paralyzer,weapon,projectile,attacker)
    local guards=GG.RefugeeExitGuards
    if guards and guards.IsGuard(attacker) and (evacuation.IsProtected(id)
        or (guards.CanEngage and not guards.CanEngage(id,attacker))) then return 0,0 end
    return damage,1
end
function gadget:Shutdown()
    if evacuation then evacuation.Shutdown() end
    if GG.RefugeeEvacuation==evacuation then GG.RefugeeEvacuation=nil end
end
