local offsets = dofile('scripts/lib_truck_close_defense.lua')
local function near(a, b)
    assert(math.abs(a - b) < 0.00001, tostring(a)..' ~= '..tostring(b))
end

-- Independent world-space mesh bounds from the validated truck_western3 DAE.
-- Each row: min X, max X, min Y, max Y, nose Z. Center has scale .0254,
-- parent Y points backwards, parent Z upwards, world Y translation 13.7566719.
local bounds = {
    {-16.678880384, 15.589962368, 3.535411207, 35.204462870, 30.315675913},
    {-13.999260317, 11.310183196, 6.181274531, 48.261479753, 31.355606580},
    {-15.441216006, 14.333233259, 4.781573266, 33.913737684, 64.736461307},
    {-15.441216006, 14.333233259, 4.691429911, 33.823594329, 64.752916112},
    {-16.275921322, 14.257218069, 4.956386582, 26.124255778, 59.090880294},
}
local mount, map = 0, {closeDefense = 0}
local info = {parent = 'center', offset = {-21.435366, -2473.101807, 37.805359}}
local calls, position = 0, {}
local spring = {
    GetUnitPieceMap = function(id) assert(id == 42); return map end,
    GetUnitPieceInfo = function(id, piece) assert(id == 42 and piece == mount); return info end,
}
local function move(piece, axis, destination, speed)
    if piece ~= mount then return end -- Existing wheel moves are independent.
    assert(speed == 0)
    position[axis] = info.offset[axis] + destination -- Engine MoveNow semantics.
    calls = calls + 1
end
local function checkPlacement(variant)
    local b = bounds[variant]
    near(position[1] * .0254, (b[1] + b[2]) / 2)
    near(position[3] * .0254 + 13.7566719, b[3] + (b[4] - b[3]) * .25)
    near(-position[2] * .0254 + .0000003302 + 3.87226053 / 2, b[5])
end

-- Repeated calls and changing variants must never accumulate translations.
-- A re-export can change the original mount position without changing targets.
for _, rest in ipairs({info.offset, {300, -400, 50}}) do
    info.offset = rest
    for pass = 1, 2 do
        for variant = 1, 5 do
            local before = calls
            assert(offsets.positionLongBody(42, variant, spring, move))
            assert(calls == before + 3)
            checkPlacement(variant)
        end
    end
end
local before = calls
assert(not offsets.positionLongBody(42, 6, spring, move))
map = {}
assert(not offsets.positionLongBody(42, 1, spring, move))
map = nil
assert(not offsets.positionLongBody(42, 1, spring, move))
map = {closeDefense = mount}
info.parent = 'PayloadCenter'
assert(not offsets.positionLongBody(42, 1, spring, move))
info.parent = 'center'
local savedInfo = info
info = nil
assert(not offsets.positionLongBody(42, 1, spring, move))
info = savedInfo
assert(calls == before, 'Unsupported models must not move any piece')

-- Exercise real selection, including bus/limo early returns and no dynamics API.
local file = assert(io.open('scripts/LongTruckscript.lua'))
local source = file:read('*a'); file:close()
local selection = assert(source:match('(function showAndTell%([^\n]*\n.-\nend)'))
local pieces = {3, 80, 11, 50, 20}
for _, withDynamics in ipairs({false, true}) do
    for variant = 1, 5 do
        local reported
        local env = {
            unitID = 42, Spring = spring, Move = move, y_axis = 2,
            closeDefenseOffsets = offsets, GG = {}, LimoTruck = pieces[5],
            TablesOfPiecesGroups = {Truck = pieces, Wheel = {101,102,103,104,105}, Cabin = {}},
            Show = function() end, Hide = function() end,
            showT = function() end, hideT = function() end,
            showOne = function(group) return group == pieces and pieces[variant] or nil end,
        }
        if withDynamics then
            env.GG.CivilianVehicles = {SetLongBody = function(id, index)
                assert(id == 42); reported = index
            end}
        end
        setmetatable(env, {__index = _G})
        if setfenv then setfenv(assert(loadstring(selection)), env)()
        else assert(load(selection, 'selection', 't', env))() end
        before = calls
        env.showAndTell()
        assert(calls == before + 3, 'Selection must position the housing exactly once')
        assert(env.myTruck == pieces[variant])
        assert(reported == (withDynamics and variant or nil))
        checkPlacement(variant)
    end
end
print('truck close-defense: all five placements and selection paths passed')

-- Export casing and nested mesh pieces: Hide itself is not recursive.
local hidden={}
local nested={GetUnitPieceMap=function()return {CloseDefense=0,mesh=7,body=8}end,
 GetUnitPieceInfo=function(_,id)return {children=id==0 and {'mesh'} or {}}end}
assert(offsets.hide(42,nested,function(id)hidden[id]=true end)==0)
assert(hidden[0] and hidden[7] and not hidden[8])
print('truck close-defense: locator subtree hidden without hiding the vehicle body')

-- Run the real display setup: showAll must not leave the locator or a mesh
-- child visible, and the vehicle body must still be shown.
for _,path in ipairs({'scripts/Truckscript.lua','scripts/Policetruckscript.lua'}) do
 local f=assert(io.open(path));local text=f:read('*a');f:close()
 local setup=assert(text:match('(function showAndTell%([^\n]*\n.-\nend)'))
 local shown={}
 local env={unitID=42,unitDefID=1,Spring=nested,closeDefenseLocator=offsets,
  UnitDefs={{name='truck_arab0'}},TablesOfPiecesGroups={},map={CloseDefense=0,mesh=7,body=8},
  showAll=function()shown[0]=true;shown[7]=true;shown[8]=true end,
  Hide=function(id)if id then shown[id]=false end end}
 setmetatable(env,{__index=_G})
 if setfenv then setfenv(assert(loadstring(setup)),env)()
 else assert(load(setup,'truck display setup','t',env))() end
 env.showAndTell()
 assert(shown[0]==false and shown[7]==false and shown[8]==true,path..' showed the locator')
end
print('truck close-defense: actual truck/police showAll setup keeps cubes hidden')
