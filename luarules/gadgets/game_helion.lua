function gadget:GetInfo()
    return {name='Helion airspace blockade',desc='Paid citywide ICBM and cruise missile interception',
        author='MOSAIC',license='GPL3',layer=7,enabled=true}
end
local cfg=VFS.Include('luarules/configs/helion.lua')
if not gadgetHandler:IsSyncedCode() then
    local beams={}
    local spGetGameFrame=Spring.GetGameFrame
    local function receive(_,id,x,y,z,tx,ty,tz)
        local _,fullView=Spring.GetSpectatingState()
        local ally=Spring.GetMyAllyTeamID()
        if not fullView and not Spring.IsPosInLos(x,y,z,ally) and not Spring.IsPosInLos(tx,ty,tz,ally) then return end
        beams[#beams+1]={x,y,z,tx,ty,tz,expires=spGetGameFrame()+12}
        Spring.PlaySoundFile('sounds/weapons/laser/helion.ogg',.65,x,y,z)
    end
    function gadget:Initialize() gadgetHandler:AddSyncAction('helion_beam',receive) end
    function gadget:Shutdown() gadgetHandler:RemoveSyncAction('helion_beam') end
    function gadget:DrawWorld()
        if #beams==0 then return end
        local frame=spGetGameFrame()
        gl.DepthTest(true);gl.DepthMask(false);gl.Blending(GL.SRC_ALPHA,GL.ONE)
        for i=#beams,1,-1 do
            local b=beams[i]
            if frame>=b.expires then table.remove(beams,i)
            else
                local alpha=(b.expires-frame)/12
                gl.LineWidth(5);gl.Color(.2,.8,1,alpha)
                gl.BeginEnd(GL.LINES,function() gl.Vertex(b[1],b[2],b[3]);gl.Vertex(b[4],b[5],b[6]) end)
                gl.LineWidth(2);gl.Color(1,1,1,alpha)
                gl.BeginEnd(GL.LINES,function() gl.Vertex(b[1],b[2],b[3]);gl.Vertex(b[4],b[5],b[6]) end)
            end
        end
        gl.LineWidth(1);gl.Color(1,1,1,1);gl.Blending(GL.SRC_ALPHA,GL.ONE_MINUS_SRC_ALPHA)
        gl.DepthMask(true);gl.DepthTest(false)
    end
    return
end
local controller
function gadget:Initialize()
    controller=VFS.Include('luarules/gadgets/include/helion.lua').New(Spring,GG,Game,UnitDefNames,WeaponDefNames,cfg,
        function(...) SendToUnsynced('helion_beam',...) end)
    for def in pairs(controller.projectileTargets) do Script.SetWatchWeapon(def,true) end
    for _,id in ipairs(Spring.GetAllUnits()) do controller.Track(id,Spring.GetUnitDefID(id),Spring.GetUnitTeam(id)) end
    for _,id in ipairs(Spring.GetAllUnits()) do
        local product=Spring.GetUnitIsBuilding(id)
        if product then controller.Track(product,Spring.GetUnitDefID(product),Spring.GetUnitTeam(product),id) end
    end
    for _,id in ipairs(Spring.GetProjectilesInRectangle(0,0,Game.mapSizeX,Game.mapSizeZ,false,true) or {}) do
        controller.ProjectileCreated(id,Spring.GetProjectileOwnerID(id),Spring.GetProjectileDefID(id))
    end
end
function gadget:UnitCreated(id,def,team,builder) controller.Track(id,def,team,builder) end
function gadget:UnitDestroyed(id) controller.Remove(id) end
function gadget:UnitGiven(id,def,team) controller.Capture(id,def,team) end
function gadget:UnitFinished(id,def,team) controller.Finish(id,def,team) end
function gadget:AllowUnitCreation(def,builder,team) return controller.CanCreate(def,builder,team) end
function gadget:AllowUnitBuildStep(builder,team,id,def,part) return controller.BuildStep(builder,team,id,def,part) end
function gadget:AllowUnitCloak(id) return controller.Cloak(id) end
function gadget:ProjectileCreated(id,owner,def) controller.ProjectileCreated(id,owner,def) end
function gadget:ProjectileDestroyed(id) controller.ProjectileDestroyed(id) end
function gadget:GameFrame(frame) controller.Frame(frame) end
