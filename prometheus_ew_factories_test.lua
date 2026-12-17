-- ./run.sh --game /path/to/MOSAIC -- lua tests/prometheus_ew_factories_test.lua
-- A build menu alone is not enough for Recoil to create and run a factory.
local function lower(t)
    local copy = {}
    for k,v in pairs(t) do
        if type(v) == 'table' then lower(v) end
        copy[type(k) == 'string' and k:lower() or k] = v
    end
    for k in pairs(t) do t[k] = nil end
    for k,v in pairs(copy) do t[k] = v end
    return t
end
Spring = {GetModOptions=function() return {} end}
VFS = {Include=function(path)
    if path == 'gamedata/system.lua' then return {lowerkeys=lower} end
    if path == 'gamedata/sidedata.lua' then return {} end
end}
local pre = assert(io.open('gamedata/unitdefs_pre.lua'))
local source = pre:read('*a')
pre:close()
assert(loadstring(source:sub(1,assert(source:find('local sharedEnv =',1,true))-1)))()
Building = dofile('baseclasses/units/Buildings.lua').Building
local factories = dofile('units/shared/house_expansions/hivemind.lua')
local function noop() end
local function check(name,platform)
    local def = assert(factories[name])
    assert(def.builder and def.workertime>0 and (def.maxvelocity or 0)==0 and not def.canmove, name)
    assert(#def.yardmap:gsub('%s','') == def.footprintx*def.footprintz, name)
    local menu = {}
    for _,opt in ipairs(def.buildoptions) do menu[opt] = true end
    assert(menu.icon_emc and menu.icon_honeypot and not def.activatewhenbuilt and def.onoffable, name)

    local stance, nano, active = 0, nil, false
    local e = setmetatable({
        script={}, GG={}, unitID=5, COB={INBUILDSTANCE=1},
        include=noop, StartThread=noop, generatepiecesTableAndArrayCode=noop, hideT=noop,
        piece=function(n) return n end, getPieceTableByNameGroups=function() return {} end,
        getGameConfig=function() return {espionage={hivemind={maxMembers=300}}} end,
        SetUnitValue=function(key,v) assert(key==1); stance=v end,
        Spring={GetUnitTeam=function() return 1 end, SetUnitBlocking=noop,
            GetUnitIsActive=function() return active end,
            SetUnitNanoPieces=function(id,pieces) assert(id==5); nano=pieces[1] end},
    }, {__index=_G})
    setfenv(assert(loadfile('scripts/'..def.script)),e)()
    local script = e.script
    script.Create()
    local node = assert(e.GG.HiveMind[1][5])
    assert(script.QueryBuildInfo()==platform and nano==platform, name)
    node.rewindMilliSeconds=150
    -- Factory yard callbacks don't change the actual switch. Recoil tests
    -- the stance BEFORE StartBuilding, and can queue two icons in one opening.
    script.Activate()
    assert(not node.boolActive, name..' opened yard triggered slow motion')
    for i=1,2 do
        assert(stance==1, name..' blocked build '..i)
        if script.StartBuilding then script.StartBuilding() end
        if script.StopBuilding then script.StopBuilding() end
    end
    active=true
    script.Activate()
    script.Deactivate()
    assert(node.boolActive, name..' closed yard cancelled manual slow motion')
    node.boolActive=false -- reserve drained, then replenished while switch stayed on
    script.Activate()
    assert(not node.boolActive, name..' reopened yard restarted slow motion')
    active=false
    script.Deactivate()
    active=true
    script.Activate()
    assert(node.boolActive, name..' manual switch did not restart slow motion')
    active=false
    script.Deactivate()
    assert(not node.boolActive, name..' manual switch failed to stop slow motion')
end
check('hivemind','center')
check('aicore','Icon')
print('PASS: both EW factory definitions, software menus, queued build stance and independent temporal switches')
