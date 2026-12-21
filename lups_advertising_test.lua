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
local defs={[44]=10,[45]=11,[46]=12}
local env={gadget={}, GG=gg, gadgetHandler={IsSyncedCode=function()return false end},
    UnitDefNames={innercitydeco_inter1={id=10},innercitydeco_inter5={id=11}},
    Spring={GetUnitDefID=function(id)return defs[id]end,
        GetTeamList=function()return {0} end,
        GetTeamUnitsByDefs=function(team,def) return {def+34} end,
        GetUnitPieceMap=function(id) assert(id==44);return {Pole=1,Add1=2,Add2=3} end,
        ValidUnitID=function(id)return defs[id]~=nil end,
        GetUnitRulesParam=function(id,k)assert(id==45 and k=="skytree_ad_panels");return rules end}}
local function api()
    return {
        HasParticleClass=function(name)return name=="UnitPieceLight" end,
        AddParticles=function(class,opts)
            assert(class=="UnitPieceLight" and opts.artwork=="%"..defs[opts.unit]..":0")
            assert(opts.piecenum~=1 and opts.colormap[1][4]>0)
            if opts.unit==45 then assert(visible[opts.piecenum]) else assert(opts.unit==44) end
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
rules=selected;g:Update();assert(nextID==11)
g:UnitEnteredLos(45,0,0,11);g:Update();assert(nextID==11)
g:UnitLeftLos(45)
for _,fx in pairs(live) do assert(fx.unit==44) end
g:UnitEnteredLos(45,0,0,11);g:Update();assert(nextID==20)
g:UnitDestroyed(45);g:UnitDestroyed(44);assert(not next(live))
gg.Lups=api();g:Update();assert(nextID==31)
g:Shutdown();assert(not next(live))
print("PASS: pole exclusion, Skytree choices, late LUPS initialization, LOS, destruction and reload")
