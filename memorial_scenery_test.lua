-- Both civilian memorials are neutral scenery from the moment they appear.
local function loadIn(path, env)
    if setfenv then return setfenv(assert(loadfile(path)), env)() end
    return assert(loadfile(path, 't', env))()
end
for _,name in ipairs({'memorial','biohazardMemorial'}) do
    local def = loadIn('units/neutral/'..name..'.lua', {lowerkeys=function(t) return t end})[name:lower()]
    assert(def.Category=='NOTARGET')
    local neutral, started = false, false
    local function noop() end
    local env = {unitID=45, script={}, include=noop, piece=noop, makeTable=noop,
        getPieceTableByNameGroups=noop, StartThread=function() assert(neutral); started=true end,
        Spring={SetUnitAlwaysVisible=noop, SetUnitNoSelect=noop, SetUnitBlocking=noop,
            GetUnitPosition=noop, SetUnitNeutral=function(id, value) assert(id==45); neutral=value end}}
    loadIn('scripts/'..def.script,env)
    env.script.Create()
    assert(neutral and started)
end
print('PASS: both memorial variants start as neutral scenery')
