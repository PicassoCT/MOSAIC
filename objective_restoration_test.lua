local Restoration=dofile('luarules/gadgets/include/objective_restoration.lua')
local function eq(a,b) assert(a==b,tostring(a)..' ~= '..tostring(b)) end
local function world()
    local w={units={},funds={[1]=3000,[2]=3000,[3]=3000},debits={},completed=0,params={},fail=false}
    local defs={{speed=90},{speed=0,isBuilding=true},{speed=1,customParams={isupgrade=true}}}
    w.records={[100]={uid=100,x=0,z=0,boolProProtagon=false}}
    function w.add(id,team,def)
        w.units[id]={team=team or 1,def=def or 1,hp=100,stun=0,built=1,rules={}}
    end
    local S={
        GetUnitsInCylinder=function(x,z,r) eq(r,220);local ids={};for id,u in pairs(w.units) do if not u.away then ids[#ids+1]=id end end;return ids end,
        GetUnitDefID=function(id)return w.units[id].def end,
        GetUnitTeam=function(id)return w.units[id].team end,
        GetUnitIsDead=function(id)return w.units[id].dead end,
        GetUnitTransporter=function(id)return w.units[id].carrier end,
        GetUnitRulesParam=function(id,k)return w.units[id].rules[k] end,
        GetUnitHealth=function(id)local u=w.units[id];return u.hp,100,u.stun,0,u.built end,
        AreTeamsAllied=function(a,b)return a==b or w.allied end,
        GetTeamResources=function(t,k)eq(k,'metal');return w.funds[t] end,
        UseTeamResource=function(t,k,v)
            eq(k,'metal');assert(v>0 and v<=w.funds[t],'no debt or overspending')
            if w.fail then return false end
            w.funds[t]=w.funds[t]-v;w.debits[t]=(w.debits[t] or 0)+v;return true
        end,
        SetUnitRulesParam=function(id,k,v) w.params[k]=v end,
    }
    function w.reload()
        w.api=Restoration.New(S,defs,{radius=220,metalCost=3000,metalPerUnitSecond=20},
            {protagon={[1]=true,[3]=true},antagon={[2]=true}},function(id)
                w.completed=w.completed+1;w.records[id]=nil
            end)
    end
    w.reload();return w
end
-- Fixed total cost: three units pay three times faster, never three full costs.
for _,workers in ipairs({1,3}) do
    local w=world();for id=1,workers do w.add(id) end
    for i=1,150/workers-1 do w.api.Update(w.records) end
    eq(w.completed,0);w.api.Update(w.records);eq(w.completed,1);eq(w.debits[1],3000)
    w.api.Update(w.records);eq(w.completed,1);eq(w.debits[1],3000)
end
-- Funds are authoritative: partial balances buy partial progress, zero funds
-- and a failed atomic debit cannot advance it. Reload retains paid work.
do
    local w=world();w.add(1);w.funds[1]=7
    w.api.Update(w.records);eq(w.records[100].restorationPaid,7);eq(w.funds[1],0)
    w.api.Update(w.records);eq(w.records[100].restorationPaid,7)
    w.funds[1]=100;w.fail=true;w.api.Update(w.records);eq(w.records[100].restorationPaid,7)
    w.fail=false;w.reload();w.api.Update(w.records);eq(w.records[100].restorationPaid,27)
    w.records[100].restorationPaid=2995;w.api.Update(w.records);eq(w.completed,1);eq(w.debits[1],32)
end
-- Only present, complete, active restoring-side units contribute. Their team
-- pays, never another nearby player or the current beneficiary of the rubble.
do
    local w=world()
    for id=1,10 do w.add(id) end
    w.units[1].team=2;w.units[2].team=0;w.units[3].built=.5;w.units[4].carrier=88
    w.units[5].dead=true;w.units[6].def=2;w.units[7].def=3;w.units[8].stun=101
    w.units[9].rules.standoff_withdrawing=1;w.units[10].away=true
    w.api.Update(w.records);eq(w.records[100].restorationPaid,0)
    w.add(11,3);w.api.Update(w.records);eq(w.debits[3],20);eq(w.debits[1],nil);eq(w.debits[2],nil)
    w.allied=true;w.api.Update(w.records);eq(w.records[100].restorationPaid,20)
end
print('PASS objective restoration: fixed cost, unit-scaled speed, atomic payment, no debt, ownership, exclusions, reload, exact completion')
