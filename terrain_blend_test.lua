local function loadIn(path,env)
    return setfenv(assert(loadfile(path)),env)()
end
local config=dofile('luarules/configs/terrain_blend.lua')
local selected,frame={},0
local env=setmetatable({gadget={},UnitDefNames={decobuilding={id=5}},
    VFS={Include=function(path) return dofile(path) end},
    gadgetHandler={IsSyncedCode=function() return true end},
    Spring={GetAllUnits=function() return {10,11} end,GetGameFrame=function() return frame end,
        GetUnitDefID=function(id) return id==10 and 5 or 8 end,
        GetUnitPieceList=function() return {'base1','Building1','base03'} end,
        SetUnitRulesParam=function(id,key,value,access)
            assert(id==10 and key=='terrain_blend_pieces' and access.inlos)
            selected[#selected+1]=value
        end,UnitScript={GetScriptEnv=function() return frame>20 and {dunes={3,2,3}} or {} end}},
}, {__index=_G})
loadIn('luarules/gadgets/gfx_terrain_blend.lua',env)
env.gadget:Initialize()
frame=15;env.gadget:GameFrame(frame);assert(#selected==0)
frame=30;env.gadget:GameFrame(frame);assert(selected[1]=='3','hidden variants or buildings published')
frame=45;env.gadget:GameFrame(frame);assert(#selected==1,'selection published repeatedly')

local create=dofile('luarules/gadgets/include/terrain_blend_atlas.lua')
local allocations,copies,deletes=0,0,{}
local nextID=0
local gl=setmetatable({
    CreateTexture=function(w,h,options)
        nextID=nextID+1;allocations=allocations+1;return nextID
    end,
    DeleteTexture=function(id) assert(not deletes[id]);deletes[id]=true end,
    CreateFBO=function() return 7 end,IsValidFBO=function() return true end,
    ActiveFBO=function(id,fn,...) assert(id==7);fn(...) end,
},{__index=function() return function() end end})
local spring={GetMapSquareTexture=function(x,z,lod,texture)
    assert(lod==3 and x==copies%2 and z==math.floor(copies/2))
    copies=copies+1;return true
end}
local cache=create(config,2048,2048,gl,spring,{})
assert(allocations==0,'cache allocated before a consumer')
assert(not cache.Update() and copies==2)
local texture=cache.Update();assert(texture and copies==4 and allocations==2)
for i=1,20 do assert(cache.Update()==texture) end
assert(copies==4 and allocations==2,'static terrain copied every frame')
cache.Release();assert(deletes[1] and deletes[2])
spring.GetMapSquareTexture=function() return false end
cache=create(config,1024,1024,gl,spring,{})
local result,reason=cache.Update();assert(not result and reason)
assert(deletes[3] and deletes[4],'failed cache leaked resources')
assert(not cache.Update(),'failed map retried continuously')
local before=allocations
cache=create(config,65536,65536,gl,spring,{})
result,reason=cache.Update()
assert(not result and reason and allocations==before,'oversized map allocated an unbounded atlas')
print('PASS: selected dune only, delayed map setup, deduplication, bounded shared cache, reuse, unsupported-map fallback and cleanup')

local drawn,updates,textureDeletes,shaderDeletes=0,0,0,0
local cloaked,fullView,visibleIDs=false,false,{10,11,12,13,14,15,16}
local function protected(id) assert(id~=11,'expensive query before type filter') end
local fakeGL=setmetatable({
    CreateShader=function() return 1 end,GetUniformLocation=function(_,name) return name end,
    Texture=function() return true end,GetSun=function() return .2,.2,.2 end,
    UnitPiece=function(id,p) assert(id==10 and p==3);drawn=drawn+1 end,
    DeleteShader=function() shaderDeletes=shaderDeletes+1 end,
}, {__index=function() return function() end end})
local view=setmetatable({gadget={},gl=fakeGL,GL={},Game={mapSizeX=2048,mapSizeZ=2048},
    UnitDefNames={decobuilding={id=5}},
    VFS={LoadFile=function() return 'shader' end,Include=function(path)
        if path:find('configs',1,true) then return config end
        return function() return {
            Update=function() updates=updates+1;return 7 end,
            Release=function() textureDeletes=textureDeletes+1 end,
            Status=function() return 4,4,256,256 end,
        } end
    end},
    gadgetHandler={IsSyncedCode=function() return false end,RemoveGadget=function() error('removed') end},
    Spring={GetConfigInt=function(_,default) return default end,SetConfigInt=function() end,Echo=function() end,
        GetMapSquareTexture=function() end,
        GetSpectatingState=function() return true,fullView end,GetMyAllyTeamID=function() return 0 end,
        GetVisibleUnits=function(_,_,icons) assert(icons==false);return visibleIDs end,
        GetUnitDefID=function(id) return id==11 and 9 or 5 end,
        GetUnitIsDead=function(id) protected(id);return id==15 end,
        GetUnitNoDraw=function(id) protected(id);return id==13 end,
        GetUnitIsCloaked=function(id) protected(id);return id==12 or (id==10 and cloaked) end,
        GetUnitLosState=function(id) protected(id);return {los=id~=14} end,
        GetUnitHealth=function(id) protected(id);return 100,100,0,0,id==16 and .5 or 1 end,
        GetUnitRulesParam=function(id) assert(id==10);return '3' end,
    },
}, {__index=_G})
loadIn('luarules/gadgets/gfx_terrain_blend.lua',view)
view.gadget:Initialize()
view.gadget:DrawWorldPreUnit();view.gadget:DrawWorld()
assert(drawn==1 and updates==1,'visibility filters failed')
view.gadget:DrawWorldPreUnit();cloaked=true;view.gadget:DrawWorld()
assert(drawn==1,'stale candidate exposed a newly cloaked unit')
cloaked=false
assert(view.gadget:TextCommand('terrainblend off'))
view.gadget:DrawWorldPreUnit();view.gadget:DrawWorld()
assert(drawn==1 and updates==2,'off switch still performs work')
assert(view.gadget:TextCommand('terrainblend on'))
visibleIDs={11};view.gadget:DrawWorldPreUnit();view.gadget:DrawWorld()
assert(updates==2,'cache updated without any visible dune')
view.gadget:Shutdown()
assert(textureDeletes==1 and shaderDeletes==1)
print('PASS: type-first filtering, LOS, cloak, noDraw, dead/building guards, draw-time recheck, off switch and resource shutdown')
