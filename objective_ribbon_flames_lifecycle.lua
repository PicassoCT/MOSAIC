local records, calls = {}, 0
GG={SmokeRibbon={Set=function(unit,slot,piece,options)
    assert(piece and options.directionSpace=='world')
    assert(options.windAffected)
    assert(options.motionAffected==(slot=='objective-slagcrane'))
    assert(options.colorEnd[4]==0 and options.emission[1]>1)
    records[unit..slot]={piece=piece,options=options};calls=calls+1
    return true
end,Remove=function(unit,slot) records[unit..slot]=nil end}}
Spring={Echo=function(message) error(message) end}
local create=dofile('scripts/lib_objective_ribbon_flames.lua')
for i,kind in ipairs({'pump','industrial','launch','slagheap','slagcrane'}) do
    local flame=create(i,kind)
    assert(flame.Start(10+i,99))
    local key=i..'objective-'..kind
    assert(records[key].options.direction[2]==(kind=='launch' and -1 or 1))
    if kind=='launch' then
        local o=records[key].options
        assert(o.mode==nil and o.padPiece==nil and o.strands==3,'airborne launch flame changed')
        assert(o.length==320 and o.width==42 and o.curl==0.3,'original launch flame size/curl changed')
        local fan=assert(records[key..'-pad']).options
        assert(fan.mode=='pad' and fan.padPiece==99 and fan.strands==4,'launch lost separate pad streamers')
        assert(o.distanceCulling==false and o.drawInIcon,'flight exhaust can disappear at distance')
    end
    flame.Start(20+i,99);assert(records[key].piece==20+i,'repeat ignition must replace the same slot')
    flame.Stop();assert(records[key]==nil,'extinction left a flame active')
    assert(records[key..'-pad']==nil,'extinction left pad streamers active')
    assert(flame.Start(10+i,99),'reignition failed')
    flame.Shutdown();assert(records[key]==nil)
    assert(records[key..'-pad']==nil,'death left pad streamers active')
    local before=calls;flame.Start(10+i);assert(calls==before,'dead objective restarted flame')
end
GG.SmokeRibbon=nil;assert(not create(1,'pump').Start(1))
print('PASS: objective flame presets, launch streamers, directions, gradients, wind, replacement, extinction, reignition, death and missing gadget')

local effects = {}
Spring.ValidUnitID=function(id) return id==14 end
Spring.GetUnitIsDead=function() return false end
Spring.GetUnitPieceMap=function() return {Mirror1=7,ArtificialGlacier=8} end
local config=dofile('luarules/gadgets/include/smoke_ribbon_config.lua')
GG.SmokeRibbon={
    Set=function(id,slot,part,options)
        effects[slot]=config.Normalize(id,part,options)
        return true
    end,
    Remove=function(id,slot) effects[slot]=nil end
}
local ray,ice=create(14,'orbital'),create(14,'frost')
assert(ray.Start(7) and ice.Start(8))
local beam=effects['objective-orbital']
assert(beam.piece==7 and beam.mode=='orbital' and beam.direction[2]>.9)
assert(beam.strands==1 and beam.colorStart[4]==.052 and beam.drawInIcon and not beam.distanceCulling and not beam.windAffected and beam.curl==0)
for i=1,4 do
    local r=effects['objective-frost'..i]
    assert(r.piece==8 and r.directionSpace=='piece' and r.windAffected and r.direction[3]<0)
    assert(r.rootOffset[1]*r.direction[1]+r.rootOffset[2]*r.direction[2]>6800)
    assert(r.emission[1]==0 and r.emission[2]==0 and r.colorEnd[4]==0)
end
ray.Shutdown();ice.Shutdown()
assert(not next(effects) and not ray.Start(7) and not ice.Start(8))
print('PASS: collector beam and four cold downdrafts with real registration checks')

-- Scramjets use the same visible VTOL envelope on descent and liftoff.
-- These hull bounds are from the normalized airport export; the old export's
-- 67.082005-unit mesh at 0.491558072 scale gives the same world wingspan.
Spring.GetUnitPieceMap=function() return {Jet=1,Nozzle=2,Pad=3,OtherNozzle=4} end
Spring.GetUnitPieceInfo=function()
    return {min={-16.4412305668,-29.3626728468,-8.69326938},
        max={16.5334714288,44.4781967178,5.70938406}}
end
Spring.GetUnitPieceMatrix=function() return 1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1 end
local scramjet=dofile('scripts/lib_airport_scramjet_flames.lua')(14)
local slot='airport-scramjet-1'
assert(scramjet.Start(1,2,1,false))
local liftoff=effects[slot]
assert(liftoff.length==480 and liftoff.width==60,'established liftoff envelope changed')
assert(scramjet.StartLanding(1,2,1,3,0.0254))
local landing=effects[slot]
assert(landing.length==liftoff.length and landing.width==liftoff.width,
    'landing flame must remain as visible as the liftoff flame')
assert(landing.mode=='landing' and landing.padPiece==3 and landing.strands==4)
assert(landing.padLocal[3]==-260*0.0254 and landing.padLocal[4]==1100*0.0254)
assert(landing.directionSpace=='world' and landing.direction[2]==-1)
assert(landing.drawInIcon and not landing.distanceCulling and landing.curl==0.65)
assert(scramjet.StartLanding(2,4,1,3,1))
scramjet.Stop(1)
assert(not effects[slot] and effects['airport-scramjet-2'],'touchdown stopped another aircraft')
assert(scramjet.StartLanding(1,2,1,3,0.0254))
assert(scramjet.Start(1,2,1,true)) -- An unsafe landing changes into a go-around.
assert(effects[slot].mode=='smoke' and effects[slot].directionPiece==1)
assert(effects[slot].length==900 and effects[slot].width==54)
scramjet.Shutdown()
assert(not next(effects) and not scramjet.StartLanding(1,2,1,3,0.0254))
print('PASS: scramjet landing/liftoff parity, pad contact, independent slots, go-around and cleanup')
