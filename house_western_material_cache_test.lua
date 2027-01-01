-- Simulate two unit-script environments with the same model and shared results.
local function read(path)
    local f = assert(io.open(path))
    local source = f:read('*a')
    f:close()
    return source
end
local house = read('scripts/house_western_script.lua')
local lib = read('scripts/lib_UnitScript.lua')
local function section(source, first, last)
    local a = assert(source:find(first, 1, true))
    return source:sub(a, assert(source:find(last, a+#first, true))-1)
end
local code = section(lib, 'function elementWise(', 'function recElementWise(')
    .. section(lib, 'function foreach(Table', 'function mapIndexToIndex(')
    .. section(house, 'materialChoiceTable =', 'vtolDeco=')
    .. section(house, 'function removeElementFromBuildMaterial(', 'function selectGroundBuildMaterial(')
    .. section(house, 'local stringLower,', 'function buildDecorateGroundLvl()')
local groups = {
    ClassicWhite_Door={404,19}, Door={27,42}, Office_Door={57},
    Classic_DoorDeco={14}, DoorSub={28}, DoorSpin={29},
    GhettoOffice_Yard_Wall={400}, Yard_Wall={4000}, Street_Wall=201,
}
local scans, pools = 0, {}
local function instance()
    local env = setmetatable({
        TablesOfPiecesGroups=groups, materialPools=pools,
        pairs=function(t)
            if t==groups then scans=scans+1 end
            return pairs(t)
        end
    }, {__index=_G})
    if setfenv then
        local fn = assert(loadstring(code))
        setfenv(fn,env)
        fn()
    else
        assert(load(code,'material pools','t',env))()
    end
    return env
end
local a,b = instance(),instance()
local first, second = a.getMaterialElementsContaingNotContaining,b.getMaterialElementsContaingNotContaining
local doors = first('Classic',{'Door'},{'Deco'})
local expected = {}
for k,v in pairs(groups) do
    if k=='ClassicWhite_Door' or k=='Door' then
        for _,id in ipairs(v) do expected[#expected+1]=id end
    end
end
assert(#doors==4)
local used = a.removeElementFromBuildMaterial(doors[1],doors)
assert(not used[1] and used[2]==doors[2])
local again = second('Classic',{'Door'},{'Deco'})
assert(scans==1 and again==doors)
for i,id in ipairs(expected) do assert(again[i]==id) end
assert(#first('Office',{'Door'},{'Deco'})==3)
assert(#first('Office',{'Yard','Wall'},{})==2)
assert(second('Office',{'Yard','Wall'},{'Ghetto'})[1]==4000)
assert(#second('Office',{'Yard','Wall'},{'Ghetto'})==1)
assert(first('Ghetto',{'Street','Wall'},{})[1]==201)
local none = first('Classic',{'Roof'},{})
assert(#none==0 and second('Classic',{'Roof'},{})==none and scans==6)
print('PASS Western materials: shared lookup, independent removal, order, exclusions, singleton and empty pools')
