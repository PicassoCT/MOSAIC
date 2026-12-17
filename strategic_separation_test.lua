-- Real UnitMorph admission/queue lifecycle with native APIs substituted.
local function world(side)
    side=side or "antagon"
    local e=setmetatable({}, {__index=_G});e._G=e
    e.VFS={Include=function(path) return setfenv(assert(loadfile(path)),e)() end}
    local specs=e.VFS.Include('luarules/configs/side_morph_defs/'..(side=='protagon' and 'Protagon' or 'Antagon')..'.lua')
    local defs,names={},{}
    local function def(name,factory,upgrade)
        local d={id=#defs+1,name=name,humanName=name,speed=0,isFactory=factory,
            buildOptions={},customParams={isupgrade=upgrade},buildTime=60,metalCost=1000,energyCost=1000}
        defs[d.id]=d;names[name]=d;return d
    end
    for source,options in pairs(specs) do
        if not names[source] then def(source,true) end
        for _,spec in ipairs(options) do if not names[spec.into] then def(spec.into,true) end end
    end
    -- Run the real definition generator, including the shared faction lookup.
    local raw={}
    for name,d in pairs(names) do
        raw[name]={name=name,yardmap='yyyy',maxvelocity=0,workertime=1,buildoptions={},buildpic=name..'.png'}
    end
    e.UnitDefs=raw;e.Spring={Log=function() end,Echo=function() end}
    e.VFS.Include=function(path)
        if path=='luarules/configs/morph_defs.lua' then return specs end
        return setfenv(assert(loadfile(path)),e)()
    end
    e.VFS.Include('gamedata/unitdefs_autogen.lua')
    for name,r in pairs(raw) do
        if r.customparams and r.customparams.isupgrade then def(name,false,true) end
    end
    for source in pairs(specs) do
        for _,name in ipairs(raw[source].buildoptions) do
            names[source].buildOptions[#names[source].buildOptions+1]=names[name].id
        end
    end
    def('physicspayload');def('truck_western0')
    local w={units={},messages={},orders={},frame=0}
    function w.add(id,name,x,z,team)
        w.units[id]={def=names[name].id,x=x,z=z,team=team or 1,queue={}}
    end
    w.add(10,side..'safehouse',1000,1000);w.add(11,side..'safehouse',1100,1000)
    local cmdIDs,nextID={},1000
    local function cmd(name)
        if not cmdIDs[name] then nextID=nextID+1;cmdIDs[name]=nextID end
        return cmdIDs[name]
    end
    local function ids(team)
        local r={};for id,u in pairs(w.units) do if not team or u.team==team then r[#r+1]=id end end
        table.sort(r);return r
    end
    local function nop() end
    e.UnitDefs,e.UnitDefNames=defs,names;e.Game={mapSizeX=8192,mapSizeZ=4096}
    e.CMD={INSERT=1,REMOVE=2,STOP=0,ONOFF=85,SELFD=65};e.CMDTYPE={ICON=0,ICON_MAP=5}
    e.GG={CustomCommands={GetCmdID=cmd}}
    e.getGameConfig=function() return {game={culture='arabic'}} end
    e.getCultureUnitModelTypes=function() return {} end
    e.getAllSafeHouseUpgradeTypeTable=function() return {} end
    e.SendToUnsynced=nop;e.gadget={};e.gadgetHandler={IsSyncedCode=function() return true end}
    e.Spring={
        GetTeamList=function() return {1,2,3} end,
        AreTeamsAllied=function(a,b) return a==b or (a<3 and b<3) end,
        GetTeamUnits=ids,GetAllUnits=function() return ids() end,
        GetUnitDefID=function(id) return w.units[id] and w.units[id].def end,
        GetUnitTeam=function(id) return w.units[id] and w.units[id].team end,
        GetUnitPosition=function(id) local u=w.units[id];if u then return u.x,0,u.z end end,
        GetFactoryCommands=function(id) return w.units[id] and w.units[id].queue or {} end,
        GetUnitHealth=function(id) if w.units[id] then return 100,100,0,0,1 end end,
        GetUnitExperience=function() return 0 end,GetUnitTransporter=nop,
        ValidUnitID=function(id) return w.units[id]~=nil end,
        GetUnitIsDead=function(id) return not w.units[id] end,
        SendMessageToTeam=function(_,text) w.messages[#w.messages+1]=text end,
        FindUnitCmdDesc=function() return 1 end,EditUnitCmdDesc=nop,InsertUnitCmdDesc=nop,
        SetUnitHealth=nop,SetUnitRulesParam=nop,SetUnitNoSelect=nop,
        MoveCtrl={Enable=nop,Disable=nop},UseUnitResource=function() return false end,
        Echo=nop,Log=nop,
    }
    function e.Spring.GiveOrderToUnit(id,c,p,o)
        if w.failInsert and c==e.CMD.INSERT then w.failInsert=false;error('recursive command deferred') end
        local u=w.units[id]
        if not e.gadget:AllowCommand(id,u.def,u.team,c,p,o) then return end
        w.orders[#w.orders+1]={id=id,cmd=c,params=p}
        if c==e.CMD.INSERT then u.queue[#u.queue+1]={id=p[2]}
        elseif c==e.CMD.REMOVE then
            for i=#u.queue,1,-1 do if u.queue[i].id==p[1] then table.remove(u.queue,i) end end
        elseif c==e.CMD.STOP then u.queue={}
        elseif c<0 then u.queue[#u.queue+1]={id=c} end
    end
    function w.destroy(id)
        local u=w.units[id];e.gadget:UnitDestroyed(id,u.def,u.team);w.units[id]=nil
    end
    local function include(path)
        if path=='scripts/lib_UnitScript.lua' or path=='scripts/lib_mosaic.lua' then return end
        if path=='LuaRules/colors.h.lua' then
            for _,name in ipairs({'WhiteStr','GreenStr','CyanStr','YellowStr','LightRedStr'}) do e[name]='' end
            return
        end
        if path=='luarules/configs/morph_defs.lua' then return specs end
        return setfenv(assert(loadfile(path)),e)()
    end
    e.include=include;e.VFS={Include=include}
    include('luarules/gadgets/unit_morph.lua');e.gadget:Initialize()
    function w.button(id,name,stop)
        return e.gadget:AllowCommand(id,w.units[id].def,w.units[id].team,
            cmd((stop and 'CMD_MORPH_STOP_' or 'CMD_MORPH_')..names[name].id),{}, {})
    end
    function w.raw(id,name,insert)
        local c=-names['antagon_morph_antagonsafehouse_'..name].id
        return e.gadget:AllowCommand(id,w.units[id].def,w.units[id].team,
            insert and e.CMD.INSERT or c,insert and {-1,c,0} or {},{})
    end
    function w.tick() w.frame=w.frame+1;e.gadget:GameFrame(w.frame) end
    w.e=e;w.names=names;w.include=include
    return w
end
-- Symmetric placement; exact boundary accepted, vertical position irrelevant.
for _,pair in ipairs({{'warheadfactory','launcher'},{'launcher','warheadfactory'}}) do
    local w=world();w.add(20,pair[1],1100,1000)
    w.button(10,pair[2]);assert(#w.units[10].queue==0 and #w.messages>0)
    assert(w.messages[1]:find('2048') and w.messages[1]:find('shorter side'))
    w.units[10].x=1100+2048;w.button(10,pair[2]);assert(#w.units[10].queue==1)
end
-- Distance is Euclidean, not Manhattan; all allied facilities count, enemies don't.
do
    local w=world();w.add(20,'warheadfactory',2400,2400,2)
    w.button(10,'launcher');assert(#w.units[10].queue==0)
    w.units[20].team=3;w.button(10,'launcher');assert(#w.units[10].queue==1)
end
-- Same-frame build commands are reserved before the engine exposes a queue.
for _,insert in ipairs({false,true}) do
    local w=world()
    assert(w.raw(10,'warheadfactory',insert))
    assert(not w.raw(11,'launcher',insert))
    assert(not w.raw(10,'launcher',insert),'cannot queue opposite morphs on one safehouse')
end
-- Visible buttons, queued conversions and deferred native inserts cannot race.
do
    local w=world();w.failInsert=true
    w.button(10,'warheadfactory');assert(#w.units[10].queue==0)
    w.button(11,'launcher');assert(#w.units[11].queue==0)
    w.tick();assert(#w.units[10].queue==1)
    w.tick();assert(#w.units[10].queue==1,'successful retry must not repeat forever')
    w.button(11,'launcher');assert(#w.units[11].queue==0)
    -- Cancel, then the blocked location becomes legal.
    w.button(10,'warheadfactory',true);w.tick()
    w.button(11,'launcher');assert(#w.units[11].queue==1)
end
-- A queue survives gadget reinitialization, and unfinished upgrade units count.
do
    local w=world();w.button(10,'warheadfactory')
    w.e.gadget={};w.include('luarules/gadgets/unit_morph.lua');w.e.gadget:Initialize()
    w.button(11,'launcher');assert(#w.units[11].queue==0)
    w.units[10].queue={}
    w.add(30,'antagon_morph_antagonsafehouse_warheadfactory',1000,1000)
    w.e.gadget:UnitCreated(30,w.units[30].def,1,10)
    w.button(11,'launcher');assert(#w.units[11].queue==0)
end
-- Explicit design exception: destroying production removes its spatial claim,
-- even while the finished warhead remains in a nearby car with recorded provenance.
do
    local w=world();w.add(20,'warheadfactory',1100,1000)
    w.add(30,'physicspayload',1100,1000);w.add(31,'truck_western0',1100,1000)
    w.e.GG.PayloadParents={[30]=20}
    w.button(10,'launcher');assert(#w.units[10].queue==0)
    w.destroy(20);w.button(10,'launcher');assert(#w.units[10].queue==1)
end
-- Non-factory morph fallback uses the same check, including the next-frame gap.
do
    local w=world();w.names.antagonsafehouse.isFactory=false
    local c=w.e.GG.CustomCommands.GetCmdID('CMD_MORPH_'..w.names.warheadfactory.id)
    assert(w.button(10,'warheadfactory'))
    w.e.gadget:CommandFallback(10,w.units[10].def,1,c,{}, {})
    assert(not w.button(11,'launcher'))
    w.tick();assert(w.e.GG.morphHandler.GetMorphingUnits()[10])
end
print('PASS: real UnitMorph bilateral distance, rectangular map, allies/enemies, exact boundary, queued/direct/deferred morphs, cancellation/reload and factory demolition exception')

-- A faction-neutral factory name must match its generated upgrade product.
do
    local w=world('protagon')
    local base=w.names.armybase
    local morphs=w.e.GG.morphHandler.GetMorphDefs()[base.id]
    local found
    for _,m in pairs(morphs) do if m.into==w.names.helion.id then found=m end end
    assert(found and found.upgradeUnit==w.names.protagon_morph_armybase_helion.id)
    -- Base material price; the team's live military multiplier is applied by
    -- MaterialEconomy when the generated upgrade product is built.
    assert(found.time==90 and found.metal==3000 and found.energy==3000)
    w.add(20,'armybase',2000,2000)
    w.button(20,'helion')
    assert(#w.units[20].queue==1 and w.units[20].queue[1].id==-found.upgradeUnit)
    -- Broken definitions disable only that morph rather than aborting LuaRules.
    w.names.protagon_morph_armybase_helion=nil
    w.e.gadget={};w.include('luarules/gadgets/unit_morph.lua');w.e.gadget:Initialize()
    assert(next(w.e.GG.morphHandler.GetMorphDefs()[base.id])==nil)
    assert(next(w.e.GG.morphHandler.GetMorphDefs()[w.names.protagonsafehouse.id]))
end
print('PASS: actual factory morph generation/runtime agree on Armybase -> Helion; missing products do not abort LuaRules')
