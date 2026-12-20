-- Exercise LuaRules' native unit events with delayed and non-persistent LUPS IDs.
local path="luarules/gadgets/lups_cloak_fx.lua"
local g,gg={},{}
local calls,live={},{}
local frame,fullView,ally,cloaked=0,false,3,true
local active,scans=true,0
local handler={
    IsSyncedCode=function() return false end,
    UpdateCallIn=function(_,name) assert(name=="Update"); active=true end,
    RemoveCallIn=function(_,name) assert(name=="Update"); active=false end,
}
local spring={
    GetGameFrame=function() return frame end,
    GetSpectatingState=function() return fullView,fullView end,
    GetLocalAllyTeamID=function() return 3 end,
    GetMyPlayerID=function() return 6 end,
    GetAllUnits=function() scans=scans+1;return {41,42} end,
    GetUnitDefID=function(id) return id==41 and 1 or 2 end,
    GetUnitTeam=function() return 5 end,
    GetUnitAllyTeam=function() return ally end,
    GetUnitIsCloaked=function() return cloaked end,
}
local env=setmetatable({gadget=g,gadgetHandler=handler,GG=gg,Spring=spring,
    VFS={Include=function() end},UnitDefNames={antagonsafehouse={id=2}},
    getCloakIconTypes=function() return {[2]=true} end},{__index=_G})
setfenv(assert(loadfile(path)),env)()
assert(not g.UnitCreated and not io.open("luarules/gadgets/lups_manager.lua"))
local synced=setmetatable({gadget={},gadgetHandler={IsSyncedCode=function()return true end}}, {__index=_G})
assert(setfenv(assert(loadfile(path)),synced)()==false and not synced.gadget.UnitCloaked and not synced.gadget.UnitCreated)
g:Update()
frame=1
g:UnitDamaged(41,1,5)
g:Update()
assert(scans==0 and active)
gg.Lups={
    AddParticles=function(class,opts)
        assert(opts.unit==41 and opts.unitDefID==1 and opts.team==5 and opts.allyTeam==ally)
        local record={class=class}
        for k,v in pairs(opts) do record[k]=v end
        local id=#calls+1
        calls[id]=record
        if class=="Sound" then assert(opts.volume==0.9); return -1 end
        live[id]=true
        return id
    end,
    RemoveParticles=function(id) assert(live[id],"invalid or repeated cleanup");live[id]=nil end,
}
g:Update()
assert(not active and scans==1 and #calls==3)
assert(calls[1].class=="UnitCloaker" and calls[2].delay==24 and calls[3].class=="Sound")
g:UnitDamaged(41,1,5)
g:UnitDecloaked(42,2,5)
assert(#calls==3)
g:UnitDecloaked(41,1,5)
assert(not live[1] and not live[2] and #calls==6 and calls[4].inverse and calls[6].class=="Sound")
g:UnitDestroyed(41)
assert(not next(live))
ally=4
g:UnitCloaked(41,1,5)
assert(#calls==8 and calls[7].life==20 and calls[8].class=="Sound")
g:UnitDamaged(41,1,5)
assert(not live[7] and #calls==9 and calls[9].enemyHit)
g:UnitDecloaked(41,1,5)
assert(not live[9] and #calls==11 and calls[10].inverse and calls[11].class=="Sound")
fullView=true
g:PlayerChanged(7)
assert(not active)
g:PlayerChanged(6)
assert(active)
g:Update()
assert(scans==2 and #calls==14 and not live[10] and calls[13].class=="UnitJitter")
g:UnitGiven(41,1,5)
assert(#calls==17 and not live[13])
cloaked=false
g:UnitDamaged(41,1,5)
g:UnitGiven(41,1,5)
assert(#calls==17)
g:Shutdown()
assert(not next(live))
print("PASS: one cloak owner, allied/enemy visibility, icons, hits, delayed cleanup, spectator changes and shutdown")
