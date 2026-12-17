local growth=dofile('luarules/gadgets/prometheus/production_capacity.lua')
local function context()
    return {metal=39500,energy=18500,servers=3,assemblies=1,capped=true,debt=0}
end
local c=context()
local capacity=growth()
capacity.Update(0,c);capacity.Update(899,c);assert(capacity.tier==0,'one rich tick must not grow capacity')
capacity.Update(900,c);assert(capacity.tier==3 and capacity.reason=='funded production demand')
capacity.Update(990,c);capacity.Update(1890,c);assert(capacity.tier==6,'sustained additional surplus can fund a third assembly')
capacity.Update(100000,c);assert(capacity.tier==6,'growth stays within existing maximum force sizes')
c.metal=0;c.energy=0;capacity.Update(100090,c);assert(capacity.tier==6,'spending the surplus must not collapse capacity')
capacity=growth();c=context();capacity.Update(0,c);c.energy=100;capacity.Update(899,c)
c.energy=18500;capacity.Update(900,c);capacity.Update(1799,c);assert(capacity.tier==0,'surplus must be continuous')
capacity.Update(1800,c);assert(capacity.tier==3)
for _,scenario in ipairs({'debt','money','materials','reserves','startup'}) do
    c=context();capacity=growth()
    if scenario=='debt' then c.debt=1
    elseif scenario=='money' then c.metal=9999
    elseif scenario=='materials' then c.energy=7999
    elseif scenario=='reserves' then c.reserveEnergy=11000
    else c.assemblies=0 end
    capacity.Update(0,c);capacity.Update(10000,c);assert(capacity.tier==0,scenario..' must prevent unfunded growth')
end
capacity=growth();c=context();c.capped=false
capacity.Update(0,c);capacity.Update(1799,c);assert(capacity.tier==0)
capacity.Update(1800,c);assert(capacity.tier==3 and capacity.reason=='sustained surplus','idle wealth also grows after a longer observation')
capacity=growth();c=context();c.capped=false;c.busy=true
capacity.Update(0,c);capacity.Update(900,c);assert(capacity.tier==3,'busy production must not need a lost battle')
capacity=growth();c=context();c.strategicThreat=true;c.metal=7500;c.energy=6000
capacity.Update(0,c);capacity.Update(449,c);assert(capacity.tier==0)
capacity.Update(450,c);assert(capacity.tier==3 and capacity.reason=='funded strategic threat')
Spring={}
local base={servers=3,operatives=3,assets=2,scouts=2,combat=8,agents=2}
local adaptation=dofile('luarules/gadgets/prometheus/adaptation.lua')(1,0,base)
local caps=adaptation.Caps(capacity.tier)
assert(adaptation.tier==0 and adaptation.opponentVictories==0,'economic growth must not fabricate combat defeats')
assert(caps.assemblies==2 and caps.combat==17 and caps.counterPerType==3 and caps.rosterPerType==4)
assert(caps.servers==6 and caps.scouts==3 and base.servers==3,'all relevant production ceilings grow without mutating the profile')
adaptation.tier=6;caps=adaptation.Caps(0)
assert(caps.assemblies==3 and caps.combat==26,'existing combat-loss adaptation remains available')
print('PASS: wealthy undefeated growth, busy production, strategic urgency, sustained funding, reserves/debt, stable bounded capacity and all production ceilings')
