function gadget:GetInfo()
    return {name='Material economy',desc='Faction costs, crisis supply and safehouse exchange',
        author='MOSAIC contributors',license='GPL3',layer=6,enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return end
local policy=VFS.Include('luarules/configs/material_economy.lua')
local economy
function gadget:UnitCreated(id,defID,team,builder)
    economy.Track(id,defID,team,builder)
end
function gadget:UnitEnteredLos(id,team,allyTeam,defID)
    if economy and allyTeam then economy.RevealUnit(defID,team,allyTeam) end
end
function gadget:Initialize()
    GG.Propgandaservers={}
    economy=VFS.Include('luarules/gadgets/include/material_economy.lua').New(Spring,GG,UnitDefs,UnitDefNames,policy)
    GG.MaterialEconomy=economy
    for _,team in ipairs(Spring.GetTeamList()) do
        local money=Spring.GetTeamRulesParam(team,'overbuild_money_due') or 0
        local material=Spring.GetTeamRulesParam(team,'overbuild_material_due') or 0
        if money>0 or material>0 then economy.RefundOverbuild(team,money,material) end
    end
    for _,id in ipairs(Spring.GetAllUnits()) do self:UnitCreated(id,Spring.GetUnitDefID(id),Spring.GetUnitTeam(id)) end
    for _,id in ipairs(Spring.GetAllUnits()) do
        local product=Spring.GetUnitIsBuilding(id)
        if product then economy.Track(product,Spring.GetUnitDefID(product),Spring.GetUnitTeam(product),id) end
    end
    economy.Frame(Spring.GetGameFrame())
end
function gadget:GameFrame(frame) economy.Frame(frame) end
function gadget:UnitDestroyed(id) economy.Remove(id) end
function gadget:UnitGiven(id,defID,team) economy.Capture(id,defID,team) end
function gadget:UnitFinished(id,def,team) economy.Finish(id,def,team) end
function gadget:AllowUnitCreation(def,builder,team) return economy.CanCreate(def,builder,team) end
function gadget:AllowUnitBuildStep(builder,team,id,def,part) return economy.BuildStep(builder,team,id,def,part) end
function gadget:Shutdown() if GG.MaterialEconomy==economy then GG.MaterialEconomy=nil end end
