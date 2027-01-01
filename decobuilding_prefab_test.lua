local map = assert(arg[1], 'Pass the Dubai map directory')
local variant = dofile(map..'/scripts/decobuilding_prefab.lua')
local pieces = {PrefabRoot=0}
local function add(name) pieces[name]=name end
for level=1,5 do
    add('PrefabFrame'..level)
    for slot=1,6 do
        add(string.format('PrefabSlab%d%02d',level,slot))
        add(string.format('PrefabPanel%d%02d',level,slot))
    end
end
for level=1,6 do add('PrefabCore'..level) end
for slot=1,4 do add('PrefabStock'..slot) end
for level=3,5 do add('PrefabIron'..level) end
for level=3,5 do add('PrefabCrane'..level) end
for slot=1,3 do add('PrefabFallen'..slot) end
add('PrefabFence')
assert(variant.Available(pieces)) -- Piece zero is valid.
assert(not variant.Available({}))
assert(variant.Select({},function() error('Old model consumed random values') end)==nil)
local outcomes = {}
local craneCount=0
for seed=1,1000 do
    math.randomseed(seed)
    local selected, floors = variant.Select(pieces,math.random)
    local visible={}
    for _,id in ipairs(selected) do assert(not visible[id]);visible[id]=true end
    assert(visible[0] and floors>=3 and floors<=5)
    for level=1,5 do
        assert(not not visible['PrefabFrame'..level] == (level<=floors))
        local slabs=0
        for slot=1,6 do
            local slab=visible[string.format('PrefabSlab%d%02d',level,slot)]
            if slab then slabs=slabs+1 end
            if level>floors then assert(not visible[string.format('PrefabPanel%d%02d',level,slot)]) end
        end
        if level<floors then assert(slabs==6)
        elseif level==floors then assert(slabs>=2 and slabs<=5)
        else assert(slabs==0) end
    end
    for level=1,6 do assert(not not visible['PrefabCore'..level] == (level<=floors+1)) end
    assert(visible.PrefabStock1)
    assert(visible.PrefabFence and visible.PrefabFallen1 and visible.PrefabFallen2)
    for level=3,5 do assert(not not visible['PrefabIron'..level] == (level==floors)) end
    for level=3,5 do
        if visible['PrefabCrane'..level] then assert(level==floors);craneCount=craneCount+1 end
    end
    local key={}
    for _,id in ipairs(selected) do key[#key+1]=tostring(id) end
    outcomes[table.concat(key,',')]=true
end
local distinct=0;for _ in pairs(outcomes) do distinct=distinct+1 end
assert(distinct>900,'Insufficient variation')
assert(craneCount>250 and craneCount<420,'Crane should be optional, roughly one in three')

-- Exercise the real map script initialization: hide everything, then show
-- only supported prefab parts and rotate the complete hierarchy upright.
local shown,hidden,turned={},{},{}
local env=setmetatable({script={},unitID=12,x_axis=1,y_axis=2,z_axis=3},{__index=_G})
env.include=function(file) return dofile(map..'/scripts/'..file) end
env.Sleep=function() end
env.StartThread=function(fn) fn() end
env.Hide=function(id) hidden[id]=true end
env.Show=function(id) shown[id]=true end
env.Turn=function(id,axis,angle,speed) turned={id,axis,angle,speed} end
env.Spring={
    GetUnitPieceMap=function() return pieces end,
    GetUnitPosition=function() return 1,0,1 end,
    SetUnitAlwaysVisible=function() end,
    SetUnitBlocking=function() end,
    SetUnitTooltip=function() end,
    GetUnitPieceList=function() local result={} for name in pairs(pieces) do result[#result+1]=name end return result end,
}
env.math=setmetatable({random=function(a,b) if b==variant.chance then return 1 end return math.random(a,b) end},{__index=math})
local script=assert(loadfile(map..'/scripts/decoBuildingscript.lua','t',env))
if setfenv then setfenv(script,env) end
script()
env.script.Create()
assert(shown[0] and turned[1]==0 and turned[2]==2 and turned[4]==0)
for _,id in pairs(pieces) do assert(hidden[id]) end
assert(shown.PrefabFrame1 and shown.PrefabSlab101)
print('Prefab: 1,000 supported layouts and native map-script initialization passed')
