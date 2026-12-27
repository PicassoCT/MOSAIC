-- Lua 5.1. Exercise the real unsynced renderer with two concurrent builds.
local function noop() end
local function band(a,b)
    local result,bit=0,1
    while bit<=a and bit<=b do
        if a%(2*bit)>=bit and b%(2*bit)>=bit then result=result+bit end
        bit=bit*2
    end
    return result
end
local maths=setmetatable({bit_and=band,bit_or=function(a,b) return a+b-band(a,b) end},{__index=math})
local owner,spec,shader=0,false,1
local masks,progress,teams,drawn={},{},{},{}
local product,hidden,build,measured=nil,false,nil,0
local function off() return false end
local function yes() return true end
local function rgb() return .1,.2,.3,1 end
local function matrix() return 1,0,0,0,0,0,1,0,0,-.02,0,0,0,10,0,1 end
local env=setmetatable({
    gadgetHandler={IsSyncedCode=off},math=maths,GL={},VFS={LoadFile=function(path)
        local f=assert(io.open(path)); local src=f:read('*a'); f:close(); return src
    end},
    UnitDefNames={ground_turret_mg={id=11},ground_walker_mg={id=12},protagonassembly={id=1},
        antagonassembly={id=2},transportedassembly={id=3},operativeinvestigator={id=4},barricade={id=5}},
    Spring={GetUnitEngineDrawMask=function(id) return masks[id] or 255 end,
        SetUnitEngineDrawMask=function(id,m) masks[id]=m end,
        GetUnitDefID=function(id) return id<=5 and id or 11 end,
        GetUnitIsBeingBuilt=function(id) return progress[id]~=nil,progress[id] end,
        GetUnitTeam=function(id) return teams[id] or 0 end,
        GetTeamColor=rgb,IsUnitInView=yes,IsUnitIcon=off,GetUnitIsCloaked=off,
        GetUnitNoDraw=function() return hidden end, GetUnitRulesParam=noop,
        GetSpectatingState=function() return spec,spec end,GetMyTeamID=function() return owner end,
        GetMyPlayerID=function() return 0 end,
        GetUnitPieceList=function() measured=measured+1; return {'Base','AimPiece','firepiece2'} end,
        GetUnitPieceInfo=function(id,i) assert(i==1);return {min={0,0,-100},max={10,200,500}} end,
        GetUnitPieceMatrix=matrix,GetTeamUnitsByDefs=function(team,def) return def==3 and {3} or {} end,
        GetUnitIsBuilding=function() return product end,Echo=noop},
    gl=setmetatable({CreateShader=function() return shader end,
        GetUniformLocation=function(_,n) return n end,GetSun=rgb,GetMatrixData=matrix,
        Uniform=function(n,...)
            if n=='build' then
                local low,scale,value,layers=...
                assert(low==0 and scale==1.25 and layers==15)
                build=value
            elseif n=='teamColor' then assert(select('#',...)==3) end
        end,UnitRaw=function(id,raw) assert(raw);drawn[id]=build end},{__index=function() return noop end})
},{__index=_G})
local function loadRenderer()
    env.gadget={}
    setfenv(assert(loadfile('luarules/gadgets/gfx_assembly_cells.lua')),env)()
    env.gadget:Initialize()
    return env.gadget
end
local g=loadRenderer()
for i=10,22 do progress[i]=.25 end
teams[14]=1
g:UnitCreated(10,11,0,1)
progress[11]=.75
g:UnitCreated(11,12,0,3)
g:UnitCreated(12,4,0,1)
g:UnitCreated(13,11,0,4)
g:UnitCreated(14,11,1,2)
g:UnitCreated(15,5,0,3)
g:UnitCreated(16,11,0,nil)
for id=12,16 do assert(not masks[id]) end
assert(masks[10]==192 and masks[11]==192)
g:DrawWorld()
assert(drawn[10]==.25 and drawn[11]==.75)
drawn={};hidden=true;g:DrawWorld();assert(not next(drawn));hidden=false
progress[10]=.5;g:DrawWorld();assert(drawn[10]==.5 and drawn[11]==.75)
masks[10]=128
g:UnitFinished(10);assert(masks[10]==191)
g:UnitTaken(11);assert(masks[11]==255)
g:UnitCreated(17,11,0,2);g:UnitDestroyed(17);drawn={};g:DrawWorld();assert(not next(drawn))
assert(measured==2)
product=18
g:Shutdown()
g=loadRenderer();assert(masks[18]==192)
spec=true;g:PlayerChanged(0);assert(masks[18]==255)
g:UnitCreated(19,11,0,1);assert(not masks[19])
spec=false;g:PlayerChanged(0);assert(masks[18]==192)
g:Shutdown();assert(masks[18]==255)
shader=nil;g=loadRenderer();g:UnitCreated(20,11,0,1);assert(not masks[20])
print("Assembly cells ownership, masks, progress, bounds and fallback passed")

-- The general team-colour overlay must leave masked models alone.
env.widget={}
env.Spring.GetMyAllyTeamID=function() return 0 end
env.Spring.GetUnitHealth=function() return 100,200,0,0,.5 end
local overlays={}
env.gl.Unit=function(id) overlays[id]=true end
setfenv(assert(loadfile('luaui/widgets_mosaic/gfx_undercontruction.lua')),env)()
masks[20]=192
env.widget:UnitCreated(20,11,0)
env.widget:UnitCreated(21,4,0)
env.widget:DrawWorld()
assert(not overlays[20] and overlays[21])
print('Construction overlay respects draw mask')
