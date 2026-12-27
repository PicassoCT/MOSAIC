function gadget:GetInfo()
    return {name='Helion airspace blockade',desc='Paid citywide ICBM and cruise missile interception',
        author='MOSAIC',license='GPL3',layer=7,enabled=true}
end
local cfg=VFS.Include('luarules/configs/helion.lua')
if not gadgetHandler:IsSyncedCode() then
    local beams={}
    local spGetGameFrame=Spring.GetGameFrame
    local lifetime=30*Game.gameSpeed
    local flashTime=1.5*Game.gameSpeed
    local function receive(_,id,x,y,z,tx,ty,tz,team)
        local _,fullView=Spring.GetSpectatingState()
        local ally=Spring.GetMyAllyTeamID()
        if not fullView and not Spring.IsPosInLos(x,y,z,ally) and not Spring.IsPosInLos(tx,ty,tz,ally) then return end
        -- Freeze both ends and the local team colour at firing time. Neither
        -- the missile nor the battery needs to survive for the trail to fade.
        local r,g,b=Spring.GetTeamColor(team)
        beams[#beams+1]={x=x,y=y,z=z,tx=tx,ty=ty,tz=tz,r=r,g=g,b=b,start=spGetGameFrame()}
        Spring.PlaySoundFile('sounds/weapons/laser/helion.ogg',.65,x,y,z)
    end
    function gadget:Initialize() gadgetHandler:AddSyncAction('helion_beam',receive) end
    function gadget:Shutdown() gadgetHandler:RemoveSyncAction('helion_beam') end

    -- One camera-facing strip per shot. A hot centre cools quickly into a
    -- wider, translucent team-coloured trail. No screen texture or blur pass.
    local function band(b,nx,ny,nz,w,alpha,heat)
        -- Premultiplied light with a partly additive halo. Preserve hue over
        -- bright sand while letting the same beam illuminate a dark sky.
        local light=alpha*1.35
        gl.Color((b.r+(1-b.r)*heat)*light,(b.g+(1-b.g)*heat)*light,(b.b+(1-b.b)*heat)*light,alpha)
        gl.Vertex(b.x+w*nx,b.y+w*ny,b.z+w*nz)
        gl.Vertex(b.tx+w*nx,b.ty+w*ny,b.tz+w*nz)
    end
    local function ribbon(b,nx,ny,nz,age)
        local flash=math.max(0,1-age/flashTime)
        local fade=1-age/lifetime
        local core=(.46+.54*flash)*fade
        local halo=(.18+.48*flash)*fade
        local width=14+12*(1-fade)
        band(b,nx,ny,nz,-width,0,0)
        band(b,nx,ny,nz,-width*.36,halo,0)
        band(b,nx,ny,nz,-2,core,0)
        band(b,nx,ny,nz,0,core,.85*flash)
        band(b,nx,ny,nz,2,core,0)
        band(b,nx,ny,nz,width*.36,halo,0)
        band(b,nx,ny,nz,width,0,0)
    end
    function gadget:DrawWorld()
        if #beams==0 then return end
        local frame=spGetGameFrame()
        local cx,cy,cz=Spring.GetCameraPosition()
        gl.DepthTest(true);gl.DepthMask(false);gl.Blending(GL.ONE,GL.ONE_MINUS_SRC_ALPHA)
        for i=#beams,1,-1 do
            local b=beams[i]
            local age=frame-b.start
            if age>=lifetime then table.remove(beams,i)
            else
                local dx,dy,dz=b.tx-b.x,b.ty-b.y,b.tz-b.z
                local vx,vy,vz=cx-b.x,cy-b.y,cz-b.z
                local nx,ny,nz=dy*vz-dz*vy,dz*vx-dx*vz,dx*vy-dy*vx
                local length=math.sqrt(nx*nx+ny*ny+nz*nz)
                if length>0 then
                    gl.BeginEnd(GL.TRIANGLE_STRIP,ribbon,b,nx/length,ny/length,nz/length,age)
                end
            end
        end
        gl.Color(1,1,1,1);gl.Blending(GL.SRC_ALPHA,GL.ONE_MINUS_SRC_ALPHA)
        gl.DepthMask(true);gl.DepthTest(false)
    end
    return
end
local controller
function gadget:Initialize()
    controller=VFS.Include('luarules/gadgets/include/helion.lua').New(Spring,GG,Game,UnitDefNames,WeaponDefNames,cfg,
        function(id,x,y,z,tx,ty,tz)
            SendToUnsynced('helion_beam',id,x,y,z,tx,ty,tz,Spring.GetUnitTeam(id))
        end)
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
