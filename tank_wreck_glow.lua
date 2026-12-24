-- Real tank timer, including its initial sleeps, and the LUPS owner.
local noop=function()end
local frame,params,live,hidden,adds=0,{},nil,false,0
Game={gameSpeed=30};unitID=42
Spring={GetGameFrame=function()return frame end,GetTeamList=function()return {}end,
    GetUnitTeam=function()return 0 end,GetGaiaTeamID=function()return 0 end,
    ValidUnitID=function()return true end,
    GetUnitNoDraw=function()return hidden end,GetUnitTransporter=noop,GetUnitIsCloaked=noop,
    SetUnitRulesParam=function(id,k,v,access)assert(access.inlos and not access.public);params[k]=v end,
    GetUnitRulesParam=function(_,k)return params[k]end,
    GetUnitPieceMap=function()return {Body1=1,Turret1=2,Cannon1=3,TrackR1=4}end}
UnitDefNames={advert_billboard={id=11},advert_signpost={id=12},innercitydeco_inter1={id=13},
    innercitydeco_inter5={id=14},tankcorpse={id=10}}
GG={Lups={HasParticleClass=function()return true end,
    AddParticles=function(c,o)assert(not live and c=="UnitPieceLight");live=o;adds=adds+1;return adds end,
    RemoveParticles=function()live=nil end}}
gadget={};gadgetHandler={IsSyncedCode=function()return false end}
dofile("luarules/gadgets/lups_advertising.lua")
gadget:UnitCreated(42,10);gadget:Update();assert(not live)
script={};include=noop;StartThread=noop;EmitSfx=noop
piece=function(k)return Spring.GetUnitPieceMap()[k]end
Sleep=function(ms)frame=frame+math.ceil(ms*.03)end
dofile("scripts/tankwreckagescript.lua")
onFire(60,61)
local start,jet,finish=params.mosaic_fire_started,params.mosaic_fire_cookoff_until,params.mosaic_fire_until
assert(start==9 and jet==45 and finish==369 and params.mosaic_fire_piece==2)
frame=start;gadget:Update()
assert(live.life==360 and live.repeatEffect==false and not live.pieceSetSource(42))
local function heat(at)
    frame=at
    local pieces=live.pieceSetSource(42)
    if not pieces then return 0 end
    assert(pieces[1] and pieces[2] and pieces[3] and not pieces[4])
    local strength,tint=live.pieceStyle(2,pieces[2],frame)
    assert(tint[1]>tint[2] and tint[2]>tint[3] and strength>live.pieceStyle(1,pieces[1],frame))
    return strength
end
assert(heat(jet)==0)
local peak=heat(jet+9)
local half=heat((finish+jet)/2)
assert(peak>half and half>0)
hidden=true;assert(heat(frame)==0);hidden=false
gadget:UnitLeftLos(42);assert(not live)
gadget:UnitEnteredLos(42,0,0,10);gadget:Update()
assert(live.life==finish-frame and heat(frame)==half)
assert(heat(finish)==0)
gadget:UnitLeftLos(42);gadget:UnitEnteredLos(42,0,0,10);gadget:Update();assert(not live)
gadget:UnitDestroyed(42);params={}
gadget:UnitCreated(42,10);gadget:Update()
frame=frame+40;gadget:Update();assert(not live and adds==2)
gadget:Shutdown()
print("PASS: delayed tank heat, turret intensity, cooling, finite lifetime and LOS re-entry")
