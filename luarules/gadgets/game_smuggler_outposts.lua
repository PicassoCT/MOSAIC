function gadget:GetInfo()
    return {name='Smuggler outposts',desc='Concealed border arms production and inbound refugee traffic',
        author='MOSAIC contributors',license='GPL3',layer=7,enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return end
VFS.Include('scripts/lib_UnitScript.lua')
VFS.Include('scripts/lib_mosaic.lua')
local policy=VFS.Include('luarules/configs/material_economy.lua')
local smuggling
function gadget:Initialize()
    smuggling=VFS.Include('luarules/gadgets/include/smuggler_outposts.lua').New(
        Spring,GG,Game,UnitDefs,UnitDefNames,CMD,policy,getHouseTypeTable(UnitDefs,getGameConfig().game.culture))
    for _,id in ipairs(Spring.GetAllUnits()) do
        smuggling.Track(id,Spring.GetUnitDefID(id),Spring.GetUnitTeam(id))
    end
    -- Recover active queues on LuaRules reload, but never credit orphan products.
    for _,id in ipairs(Spring.GetAllUnits()) do
        local product=Spring.GetUnitIsBuilding(id)
        if product then smuggling.Track(product,Spring.GetUnitDefID(product),Spring.GetUnitTeam(product),id) end
    end
end
function gadget:UnitCreated(id,def,team,builder) smuggling.Track(id,def,team,builder) end
function gadget:UnitFinished(id,def,team) smuggling.Finish(id,def,team) end
function gadget:UnitDestroyed(id) smuggling.Remove(id) end
function gadget:UnitGiven(id) smuggling.Capture(id) end
function gadget:UnitDamaged(id,def,team,damage) if damage>0 then smuggling.Reveal(id) end end
function gadget:AllowUnitCloak(id) return smuggling.Cloak(id) end
function gadget:AllowUnitCreation(def,builder,team,x,y,z) return smuggling.CanCreate(def,builder,team,x,z) end
function gadget:AllowUnitBuildStep(builder,team,id,def,part) return smuggling.BuildStep(builder,team,id,def,part) end
function gadget:GameFrame(frame) smuggling.Frame(frame) end
