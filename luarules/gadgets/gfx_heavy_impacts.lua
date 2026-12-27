function gadget:GetInfo()
    return {name="Heavy impacts GL4", desc="Standard cruise missile, tank destruction and nuclear fallout",
        author="MOSAIC contributors", license="GNU GPL v2 or later", layer=1, enabled=true}
end
if gadgetHandler:IsSyncedCode() then return false end

-- Adapted from the shockwave event routing in SpringMCLegacy, fx_shockwaves.lua
-- (jK, GPL v2 or later, 6330610f). Share MOSAIC's existing explosion watch.
-- One instance per event, independent of LUPS, unit materials and light sources.
local capacity=32
local atlas=":c:bitmaps/heavy_blast.png"
local tank={radius=43,life=112}
local nuclear={radius=410,life=210,fallout=46*30}
local flakes=512
local warheads={}
local missileProfiles={
    cm_airstrike={radius=108,life=156},
}
for name,profile in pairs(missileProfiles) do
    local def=WeaponDefNames[name]
    if def then warheads[def.id]=profile end
end

local spGetGameFrame=Spring.GetGameFrame
local spGetFrameTimeOffset=Spring.GetFrameTimeOffset
local spGetGroundHeight=Spring.GetGroundHeight
local spGetGroundNormal=Spring.GetGroundNormal
local spGetSpectatingState=Spring.GetSpectatingState
local spIsPosInLos=Spring.IsPosInLos
local spGetMyAllyTeamID=Spring.GetMyAllyTeamID
local spIsSphereInView=Spring.IsSphereInView
local mathMax,mathAbs=math.max,math.abs
local glUniformMatrix,glUniform=gl.UniformMatrix,gl.Uniform
local glUseShader,glTexture=gl.UseShader,gl.Texture
local rows,data={},{}
local count,serial,dirty=0,0,false
local program,mesh,instances,vao,loc
local quads=1+22+10+1+24+1 -- scorch, dust, earth, fire/smoke, embers, flash

local function add(profile,x,y,z)
    local _,fullView=spGetSpectatingState()
    if not fullView and not spIsPosInLos(x,y,z,spGetMyAllyTeamID()) then return end
    local ground=spGetGroundHeight(x,z)
    if y < -3 then return end
    local onGround=ground>=0 and mathAbs(y-ground)<profile.radius*.45
    local nx,ny,nz=0,1,0
    if onGround then nx,ny,nz=spGetGroundNormal(x,z) end
    local frame=spGetGameFrame()
    serial=(serial+1)%4096
    -- Recycle the oldest row only during an exceptional simultaneous salvo.
    local slot=count+1
    if count==capacity then
        slot=1
        for i=2,count do if rows[i].born<rows[slot].born then slot=i end end
    else
        count=slot
    end
    local row=rows[slot] or {}
    rows[slot]=row
    row.x,row.y,row.z=x,mathMax(y,ground),z
    row.born,row.life,row.radius,row.seed=frame,profile.life,profile.radius,serial
    row.fallout=profile.fallout
    row.ground,row.nx,row.nz=ground,onGround and -nx/mathMax(ny,.5) or 0,onGround and -nz/mathMax(ny,.5) or 0
    row.dust=onGround and 1 or 0
    dirty=true
end

local function weaponBlast(_,x,y,z,weapon)
    local profile=warheads[weapon]
    if profile then add(profile,x,y,z) end
    -- Leave this event available to the combat light bridge.
end
local function nuclearBlast(_,x,y,z)
    add(nuclear,x,y,z)
end
local function tankBlast(_,x,y,z)
    add(tank,x,y,z)
end

local function upload()
    for i=1,count do
        local r=rows[i]
        local k=(i-1)*12
        data[k+1],data[k+2],data[k+3],data[k+4]=r.x,r.y,r.z,r.born
        data[k+5],data[k+6],data[k+7],data[k+8]=r.radius,r.life,r.seed,r.dust
        data[k+9],data[k+10],data[k+11],data[k+12]=r.ground,r.nx,r.nz,r.fallout or 0
    end
    instances:Upload(data,-1,0,1,count*12)
    dirty=false
end

local function setup()
    if not (gl.GetVBO and gl.GetVAO and gl.CreateShader and gl.TextureInfo(atlas)) then return false end
    program=gl.CreateShader({
        vertex=VFS.LoadFile("luarules/gadgets/shaders/heavyBlast.vert"),
        fragment=VFS.LoadFile("luarules/gadgets/shaders/heavyBlast.frag"),
        uniformInt={plume=0},
    })
    if not program then error(gl.GetShaderLog() or "shader failed") end
    loc={}
    for _,name in ipairs({"vp","viewInv","frame","sun"}) do
        loc[name]=gl.GetUniformLocation(program,name)
    end
    mesh=gl.GetVBO(GL.ARRAY_BUFFER,false)
    instances=gl.GetVBO(GL.ARRAY_BUFFER,true)
    vao=gl.GetVAO()
    if not (mesh and instances and vao) then return false end
    mesh:Define(6*(quads+flakes),{{id=0,name="corner",size=2}})
    local vertices={}
    local quad={-1,-1, 1,-1, 1,1, -1,-1, 1,1, -1,1}
    for i=1,quads+flakes do for j=1,12 do vertices[#vertices+1]=quad[j] end end
    mesh:Upload(vertices)
    instances:Define(capacity,{{id=1,name="site",size=4},{id=2,name="params",size=4},{id=3,name="terrain",size=4}})
    vao:AttachVertexBuffer(mesh)
    vao:AttachInstanceBuffer(instances)
    return true
end

local function release()
    if vao then vao:Delete();vao=nil end
    if mesh then mesh:Delete();mesh=nil end
    if instances then instances:Delete();instances=nil end
    if program then gl.DeleteShader(program);program=nil end
end
function gadget:Initialize()
    local ok,ready=pcall(setup)
    if not ok or not ready then
        Spring.Echo("[Heavy impacts] keeping existing effects",ready)
        release()
        gadgetHandler:RemoveGadget(self)
        return
    end
    gadgetHandler:AddSyncAction("explosion_light",weaponBlast)
    gadgetHandler:AddSyncAction("tank_blast",tankBlast)
    gadgetHandler:AddSyncAction("nuclear_blast",nuclearBlast)
end

function gadget:DrawWorld()
    if count==0 then return end
    local frame=spGetGameFrame()+spGetFrameTimeOffset()
    local visible,fallout=false,false
    for i=count,1,-1 do
        local r=rows[i]
        r.snow=false
        if frame>=r.born+(r.fallout or r.life) or frame<r.born-1 then
            rows[i],rows[count]=rows[count],r
            count=count-1
            dirty=true
        elseif (not visible or r.fallout) and spIsSphereInView(r.x,r.y,r.z,r.radius*2.7) then
            if frame<r.born+r.life then visible=true end
            if r.fallout and frame>=r.born+120 then r.snow=true;fallout=true end
        end
    end
    if not visible and not fallout then return end
    if dirty then upload() end
    gl.PushAttrib(GL.ALL_ATTRIB_BITS)
    gl.DepthTest(true)
    gl.DepthMask(false)
    gl.Culling(false)
    gl.Blending(GL.ONE,GL.ONE_MINUS_SRC_ALPHA)
    glUseShader(program)
    glTexture(0,atlas)
    glUniformMatrix(loc.vp,"viewprojection")
    glUniformMatrix(loc.viewInv,"viewinverse")
    glUniform(loc.frame,frame)
    glUniform(loc.sun,gl.GetSun("pos"))
    if visible then vao:DrawArrays(GL.TRIANGLES,quads*6,0,count,0) end
    -- Same instance buffer, separate mesh range. No particle update loop or
    -- extra vertices submitted for ordinary blasts.
    if fallout then
        for i=1,count do
            if rows[i].snow then vao:DrawArrays(GL.TRIANGLES,flakes*6,quads*6,1,i-1) end
        end
    end
    glTexture(0,false)
    glUseShader(0)
    gl.PopAttrib()
end
function gadget:Shutdown()
    gadgetHandler:RemoveSyncAction("explosion_light")
    gadgetHandler:RemoveSyncAction("tank_blast")
    gadgetHandler:RemoveSyncAction("nuclear_blast")
    release()
end
