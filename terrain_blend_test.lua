local function loadIn(path,env)
    return setfenv(assert(loadfile(path)),env)()
end
local config=dofile('luarules/configs/terrain_blend.lua')
-- Reproduce gadget file loading before unit_script.lua installs GetScriptEnv.
local boot={gadget={},gadgetHandler={IsSyncedCode=function() return true end},Spring={UnitScript={}}}
assert(loadIn('luarules/gadgets/gfx_terrain_blend.lua',boot)==false,
    'renderer must not access the unit-script API during synced gadget loading')
local newVisibility=dofile('scripts/lib_terrain_blend_visibility.lua')
local selected,calls={}, {show=0,hide=0}
local nativeShow=function(p,extra) calls.show=calls.show+1;return p,extra end
local nativeHide=function(p,extra) calls.hide=calls.hide+1;return p,extra end
local spring={GetUnitTeam=function() return 0 end,UnitScript={Show=nativeShow,Hide=nativeHide},
    SetUnitRulesParam=function(id,key,value,access)
        assert(id==10 and key=='terrain_blend_pieces' and access.inlos)
        selected[#selected+1]=value
    end}
local pieces={base1=1,Building1=2,base03=3,Foyer006=4,Single1=5}
local observe=newVisibility(10,config.units.decobuilding,pieces,spring)
local f=assert(io.open('gamedata/unit_script_header.lua'));local header=f:read('*a');f:close()
local function compileHeader(observer)
    local env=setmetatable({unitID=10,unitDefID=5,UnitDefs={[5]={customParams={}}},
        Spring=spring,terrainBlendVisibility=observer},{__index=_G})
    env._G=env
    -- These are the real local aliases used by both the map and its includes.
    return setfenv(assert(loadstring(header..'\nreturn {show=Show,hide=Hide}')),env)()
end
local map=compileHeader(observe)
assert(selected[1]=='')
map.hide(1);map.hide(4);assert(#selected==1,'initial hidden pieces published repeatedly')
local a,b=map.show(3,'preserved');assert(a==3 and b=='preserved')
map.show(2);map.show(4);map.show(3)
assert(selected[#selected]=='3,4','foyer dune omitted or hidden/building piece published')
assert(#selected==3,'duplicate/foreign Show caused redundant publication')
local included=compileHeader(observe)
included.hide(4);included.show(5)
assert(selected[#selected]=='3,5','included chunk lost shared visibility')
assert(calls.show==5 and calls.hide==3,'native Show/Hide calls changed')
local count=#selected
local ordinary=compileHeader(nil)
assert(ordinary.show==nativeShow and ordinary.hide==nativeHide,'ordinary units wrapped')
ordinary.show(4);assert(#selected==count,'ordinary unit changed dune selection')
assert(spring.UnitScript.Show==nativeShow and spring.UnitScript.Hide==nativeHide,
    'shared engine functions were replaced')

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
print('PASS: real header aliases, startup API order, foyer/single pieces, includes, ordinary units, deduplication, bounded shared cache, reuse, unsupported-map fallback and cleanup')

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
