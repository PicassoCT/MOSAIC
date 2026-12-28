function gadget:GetInfo()
    return {name="Starsea hotel cards", desc="Mobile holographic street advertising",
        author="MOSAIC contributors", license="GPL3", layer=4, enabled=true}
end
if gadgetHandler:IsSyncedCode() then return false end

local catalog=VFS.Include("scripts/lib_truck_service_payloads.lua")
local sheets={
    {file=":c:unittextures/robotHotelCards1.dds",cols=5,rows=4,aspect=.5},
    {file=":c:unittextures/robotHotelCards2.dds",cols=9,rows=9,aspect=.75},
}
local spGetGameFrame,spGetFrameTimeOffset=Spring.GetGameFrame,Spring.GetFrameTimeOffset
local spGetUnitViewPosition,spGetUnitPosition=Spring.GetUnitViewPosition,Spring.GetUnitPosition
local spGetUnitDefID,spGetUnitTransporter=Spring.GetUnitDefID,Spring.GetUnitTransporter
local spGetUnitPieceMap,spGetUnitPiecePosDir=Spring.GetUnitPieceMap,Spring.GetUnitPiecePosDir
local spGetUnitLosState,spGetMyAllyTeamID=Spring.GetUnitLosState,Spring.GetMyAllyTeamID
local spGetUnitIsCloaked,spGetUnitNoDraw=Spring.GetUnitIsCloaked,Spring.GetUnitNoDraw
local spIsUnitIcon,spGetUnitDirection=Spring.IsUnitIcon,Spring.GetUnitDirection
local spGetSpectatingState,spIsSphereInView=Spring.GetSpectatingState,Spring.IsSphereInView
local spGetCameraPosition,spGetUnitDefDimensions=Spring.GetCameraPosition,Spring.GetUnitDefDimensions
local glUniform,glTexture,glUseShader=gl.Uniform,gl.Texture,gl.UseShader
local glPushMatrix,glPopMatrix,glTranslate=gl.PushMatrix,gl.PopMatrix,gl.Translate
local glBillboard,glScale,glRotate,glCallList=gl.Billboard,gl.Scale,gl.Rotate,gl.CallList
local sin,cos,min,max,sqrt,floor=math.sin,math.cos,math.min,math.max,math.sqrt,math.floor
local shader,quad,cell,style
local heads,cabs={},{}
local function smooth(v)
    v=min(1,max(0,v))
    return v*v*(3-2*v)
end

function gadget:Initialize()
    shader=gl.CreateShader({
        vertex=[[#version 150 compatibility
            void main() {
                gl_Position=gl_ModelViewProjectionMatrix*gl_Vertex;
                gl_TexCoord[0]=gl_MultiTexCoord0;
            }]],
        fragment=VFS.LoadFile("luarules/gadgets/shaders/hotelCard.frag"),
        uniformInt={sheet=0},
    })
    if not shader then
        Spring.Echo("[Hotel cards]",gl.GetShaderLog())
        gadgetHandler:RemoveGadget(self)
        return
    end
    -- Upload the compressed DDS atlases during loading. The first close-up must not
    -- stall rendering. The source PNGs can exhaust the bitmap pool.
    for _,atlas in ipairs(sheets) do gl.TextureInfo(atlas.file) end
    cell=gl.GetUniformLocation(shader,"cell")
    style=gl.GetUniformLocation(shader,"style")
    quad=gl.CreateList(function()
        gl.BeginEnd(GL.QUADS,function()
            for _,p in ipairs({{-1,-1},{1,-1},{1,1},{-1,1}}) do
                gl.TexCoord(p[1]*1.22,p[2]*1.22)
                gl.Vertex(p[1]*1.22,p[2]*1.22,0)
            end
        end)
    end)
end

local function billboard(x,y,z,w,h,roll,alpha,t,hue,beam)
    glUniform(style,alpha,t,hue,beam)
    glPushMatrix()
    glTranslate(x,y,z)
    glBillboard()
    glRotate(roll,0,0,1)
    glScale(w*.5,h*.5,1)
    glCallList(quad)
    glPopMatrix()
end
local function card(atlas,index,x,y,z,height,roll,alpha,t,hue)
    local cols,rows=atlas.cols,atlas.rows
    glUniform(cell,(index%cols)/cols,(floor(index/cols)%rows)/rows,1/cols,1/rows)
    billboard(x,y,z,height*atlas.aspect,height,roll,alpha,t,hue,0)
end

local function visible(id,full,ally)
    if not full then
        local state=spGetUnitLosState(id,ally)
        if not (state and state.los) then return false end
    end
    return not spGetUnitIsCloaked(id) and not spGetUnitNoDraw(id) and not spIsUnitIcon(id)
end
local function destination(id,vehicle)
    local x,y,z=spGetUnitViewPosition(id)
    local def=spGetUnitDefID(id)
    if not x or not def then return end
    local dx,_,dz=spGetUnitDirection(id)
    if not dx then return end
    if vehicle then
        local cab=cabs[def]
        if not cab then
            local d=spGetUnitDefDimensions(def)
            cab={forward=min(15,max(3,(d.maxz-d.minz)*.14)),height=min(23,max(10,d.maxy*.78))}
            cabs[def]=cab
        end
        return x+dx*cab.forward,y+cab.height,z+dz*cab.forward,dx,dz
    end
    local head=heads[def]
    if head==nil then
        head=(spGetUnitPieceMap(id) or {}).Head1 or false
        heads[def]=head
    end
    if head then
        local hx,hy,hz=spGetUnitPiecePosDir(id,head)
        local ux,uy,uz=spGetUnitPosition(id)
        if hx and ux then return hx+x-ux,hy+y-uy,hz+z-uz,dx,dz end
    end
    return x,y+22,z,dx,dz
end

function gadget:DrawWorld()
    local f=SYNCED.HotelCardFlight
    if not f or not quad then return end
    local id,truck=f.source,f.carrier
    local _,full=spGetSpectatingState()
    local ally=spGetMyAllyTeamID()
    if spGetUnitTransporter(id)~=truck or not visible(truck,full,ally) then return end
    local x,y,z=spGetUnitViewPosition(id)
    if not x or not spIsSphereInView(x,y,z,240) then return end
    local cx,cy,cz=spGetCameraPosition()
    local distance=sqrt((cx-x)^2+(cy-y)^2+(cz-z)^2)
    if distance>=1800 then return end
    local def=UnitDefs[spGetUnitDefID(truck)]
    if not def then return end
    local fit=catalog.carrierOffsets[def.name]
    y=y+22+(fit and fit.y or 0)
    local frame=spGetGameFrame()+spGetFrameTimeOffset()
    local t=frame/Game.gameSpeed
    local fade=1-smooth((distance-1200)/600)
    local close=1-smooth((distance-700)/400)
    local tx,ty,tz,dx,dz
    if close>0 and f.target and visible(f.target,full,ally) then
        tx,ty,tz,dx,dz=destination(f.target,f.vehicle)
    end
    local age=tx and frame-f.start or 0
    local burst=f.swat and smooth((frame-f.swat-8)/6)*(1-smooth((frame-f.swat-14)/15)) or 0
    local cycle=floor((frame+id)/90)
    local flip=(frame+id)%90
    flip=min(flip,90-flip)
    local first=1+cycle%2
    gl.PushAttrib(GL.ALL_ATTRIB_BITS)
    gl.DepthTest(true);gl.DepthMask(false);gl.Culling(false)
    gl.Blending(GL.ONE,GL.ONE_MINUS_SRC_ALPHA)
    glUseShader(shader)
    -- Fan three little cards off the roof. Each flies a separate figure
    -- around the moving head or windscreen, diving in from the front.
    for pass=0,1 do
        local sheet=pass==0 and first or 3-first
        local atlas=sheets[sheet]
        if (pass==0 or close>0) and glTexture(0,atlas.file) then
            if pass==0 then
                billboard(x,y+9,z,22,18,0,fade,t,first-1,1)
                card(atlas,id+floor(cycle/2)*7,x,y+29+sin(t*3),z,34,4*sin(t*2),
                    fade*smooth(flip/5),t,first-1)
            end
            if close>0 then
                for i=sheet-1,2,2 do
                    -- Stagger the three flies so they cannot all hide behind a cab.
                    local phase=t*4.4+i*2.094+.48*sin(t*2.6+i*2)
                    local vx,vy,vz=x+sin(phase)*21,y+12+sin(phase*1.7)*5,z+cos(phase)*21
                    local dive=0
                    if tx then
                        local fly=smooth((age-2*i)/14)*smooth((96-age-2*i)/15)
                        local reach=f.vehicle and 13 or 10
                        local a,b=sin(phase),cos(phase)
                        dive=smooth((b-.50)*2)*(1-burst)
                        local radius=reach*(1+.18*sin(phase*2.4)+1.4*burst-(f.vehicle and .73 or .43)*dive)
                        local px=tx+radius*(a*dz+b*dx)
                        local pz=tz+radius*(b*dz-a*dx)
                        local lift=f.vehicle and 6 or 0
                        local py=ty+(lift+sin(phase*1.52)*5)*(1-dive)+burst*12
                        vx=vx+(px-vx)*fly
                        vz=vz+(pz-vz)*fly
                        vy=vy+(py-vy)*fly+sin(fly*math.pi)*15
                    end
                    local change=(frame+id+i*30+15)/90
                    local opacity=smooth(min(change%1,1-change%1)*22)
                    card(atlas,id+floor(change)*11+i*7,vx,vy,vz,(f.vehicle and 15 or 11)+4*dive,
                        17*sin(phase)+burst*39,close*.91*opacity,t+i,sheet-1)
                end
            end
        end
    end
    glTexture(0,false);glUseShader(0);gl.PopAttrib()
end
function gadget:Shutdown()
    if quad then gl.DeleteList(quad) end
    if shader then gl.DeleteShader(shader) end
end
