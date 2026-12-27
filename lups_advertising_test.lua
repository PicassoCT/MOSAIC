-- Load the production Skytree roller, then the unsynced LUPS owner.
local function loadIn(path, env)
    setmetatable(env, {__index=_G})
    if setfenv then return setfenv(assert(loadfile(path)),env)() end
    return assert(loadfile(path,"t",env))()
end
local function noop() end
local selected, visible, rolls = nil, {}, 0
local tree = {unitID=45, script={}, include=noop, piece=function() return 1 end,
    hideAll=function(id) assert(id==45) end,
    Spring={GetUnitPosition=noop, SetUnitAlwaysVisible=noop,
        SetUnitRulesParam=function(id,name,list,access)
            assert(id==45 and name=="skytree_ad_panels" and access.inlos)
            selected=list
        end}}
local plates={Add={11,12},ForrestPlate={},ErrorPlate={}}
for i=1,10 do
    if i~=10 then plates.ForrestPlate[i]=20+i end
    plates.ErrorPlate[i]=30+i
end
tree.Show=function(piece) visible[piece]=true end
tree.showOnePiece=function(t) tree.Show(t[2]);return t[2],2 end
tree.getPieceTableByNameGroups=function() return plates end
tree.randChance=function(chance)
    if chance==99 then rolls=rolls+1;return rolls~=5 end
    return rolls~=4
end
loadIn('scripts/feature_skytree_script.lua',tree)
tree.script.Create()
assert(visible[1] and visible[12] and visible[34] and not visible[24])
assert(selected=="12,21,22,23,34,26,27,28,29",selected)

local gg, rules, live, nextID = {},nil,{},0
local defs={[44]=10,[45]=11,[46]=12,[47]=13,[48]=14,[49]=14}
local maps={[44]={Pole=1,Add1=2,Add2=3},[47]={Pole=1,Panel=2}}
local layouts,hidden={},{}
for id=47,49 do
    maps[id]=maps[id] or {Pole=1,Backboard=2,Stack=3,Vertical=4}
    local post={unitID=id,script={},Hide=function(piece) hidden[id]=piece end,
        Spring={SetUnitNeutral=noop,SetUnitAlwaysVisible=noop,SetUnitNoSelect=noop,
            SetUnitBlocking=function(unit,value) assert(unit==id and value==false) end,
            GetUnitPieceMap=function(unit) return maps[unit] end,
            SetUnitRulesParam=function(unit,key,v,access)
                assert(unit==id and key=="advert_vertical" and access.inlos)
                layouts[id]=v
            end}}
    loadIn('scripts/advert_post_script.lua',post)
    post.script.Create()
end
assert(not hidden[47] and hidden[48]==3 and hidden[49]==4)
local blimp={blimp_signal_lit=0,blimp_screen_a=103,blimp_screen_b=104}
maps[50]={LightOn1=101,LightOn2=102,LightOff1=99}
defs[50]=15
local env={gadget={}, GG=gg, gadgetHandler={IsSyncedCode=function()return false end},
    UnitDefNames={innercitydeco_inter1={id=10},innercitydeco_inter5={id=11},
        advert_billboard={id=13},advert_signpost={id=14},advertising_blimp={id=15}},
    Spring={GetUnitDefID=function(id)return defs[id]end,
        GetTeamList=function()return {0} end,
        GetTeamUnitsByDefs=function(team,def) if def<12 then return {def+34} end return {} end,
        GetUnitPieceMap=function(id) return maps[id] end,
        ValidUnitID=function(id)return defs[id]~=nil end,
        GetUnitRulesParam=function(id,k)
            if id==50 then return blimp[k] end
            if k=="advert_vertical" then return layouts[id] end
            assert(id==45 and k=="skytree_ad_panels");return rules end}}
local function api()
    return {
        HasParticleClass=function(name)return name=="UnitPieceLight" end,
        AddParticles=function(class,opts)
            assert(class=="UnitPieceLight" and opts.artwork=="%"..defs[opts.unit]..":0")
            assert(opts.piecenum~=1 and opts.colormap[1][4]>0)
            if opts.unit==45 then
                local lit=opts.pieceSetSource(45)
                assert(not lit[1] and opts.colormap[1][4]==0.52)
                for piece in pairs(visible) do if piece~=1 then assert(lit[piece]) end end
                for piece,value in pairs(lit) do
                    assert(visible[piece] and opts.pieceStyle(piece,value)==1)
                end
            elseif opts.unit~=50 then
                assert(maps[opts.unit] and hidden[opts.unit]~=opts.piecenum)
            end
            nextID=nextID+1
            live[nextID]=opts
            return nextID
        end,
        RemoveParticles=function(id)assert(live[id]);live[id]=nil end,
    }
end
loadIn('luarules/gadgets/lups_advertising.lua',env)
local g=env.gadget
g:UnitCreated(46,12);g:Update();assert(not next(live))
gg.Lups=api();g:Update();assert(nextID==2)
rules=selected;g:Update();assert(nextID==3)
g:UnitEnteredLos(45,0,0,11);g:Update();assert(nextID==3)
g:UnitLeftLos(45)
for _,fx in pairs(live) do assert(fx.unit==44) end
g:UnitEnteredLos(45,0,0,11);g:Update();assert(nextID==4)
g:UnitDestroyed(45);g:UnitDestroyed(44);assert(not next(live))
gg.Lups=api();g:Update();assert(nextID==7)
for id=47,49 do g:UnitCreated(id,defs[id]) end
local layout=layouts[49]
layouts[49]=nil
g:Update();assert(nextID==10)
layouts[49]=layout
g:Update();assert(nextID==12)
local seen={}
for _,fx in pairs(live) do
    if fx.unit>=47 then
        local key=fx.unit*10+fx.piecenum
        assert(not seen[key])
        seen[key]=true
    end
end
assert(seen[472] and seen[482] and seen[484] and seen[492] and seen[493])
g:UnitCreated(50,15);g:Update();assert(nextID==15)
local signals=live[13].pieceSetSource
assert(not signals(50) and live[14].pieceSource(50)==103 and live[15].pieceSource(50)==104)
blimp.blimp_signal_lit=1
local beacons=signals(50)
assert(beacons[101]==1 and beacons[102]==1 and not beacons[99])
blimp.blimp_signal_lit=0
blimp.blimp_screen_b=120
assert(not signals(50) and live[14].pieceSource(50)==103 and live[15].pieceSource(50)==120)
g:Shutdown();assert(not next(live))
print("PASS: billboard and both signpost layouts, pole exclusion, Skytree choices, late LUPS initialization, LOS, destruction and reload")

local posts=loadIn("units/neutral/advert_posts.lua",{lowerkeys=function(t) return t end})
for name,def in pairs(posts) do
    assert(env.UnitDefNames[name] and def.blocking==false and def.sightDistance==0)
    local model="objects3d/"..def.objectName
    local textures=loadIn(model..".lua",{})
    assert(textures.tex1=="house_asian_diffuse.dds" and textures.tex2=="house_asian_selfilu_reflection.png")
    local f=assert(io.open(model))
    local dae=f:read("*a")
    f:close()
    local pieces=maps[name=="advert_billboard" and 47 or 48]
    for piece in pairs(pieces) do assert(dae:find('name="'..piece..'"',1,true),piece) end
end
assert(posts.advert_billboard and posts.advert_signpost)
print("PASS: standalone advertisement models, shared atlas, nonblocking scenery and named panel meshes")
