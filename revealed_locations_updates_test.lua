-- Exercise both sides of the production gadget: deltas, lifecycle and reloads.
local frame, serialized, sends, delivered = 0, 0, {}, {}
local positions, dead, actions = {}, {}, {}
local teams,defs = {[42]=1,[43]=1}, {[42]=7,[43]=8}
local consumer = false
local GG = {}
local synced, unsynced
local function encode(value)
    if type(value)=='table' then
        local fields={}
        for k,v in pairs(value) do fields[#fields+1]='['..encode(k)..']='..encode(v) end
        table.sort(fields)
        return '{'..table.concat(fields,',')..'}'
    elseif type(value)=='string' then return string.format('%q',value)
    else return tostring(value) end
end
local function decode(payload) return assert(loadstring(payload))() end
local luaUI=setmetatable({RevealedGraphChanged=function(payload)
    assert(consumer);delivered[#delivered+1]=decode(payload)
end},{__call=function(_,name) assert(name=='RevealedGraphChanged');return consumer end})
local function loadGadget(isSynced)
    local env=setmetatable({gadget={},GG=GG,Script={LuaUI=luaUI},
        VFS={Include=function() end},
        Spring={
            GetGameFrame=function() return frame end,
            GetUnitTeam=function(id)return teams[id]end,
            GetUnitDefID=function(id)return defs[id]end,
            GetUnitPosition=function(id)
                local p=positions[id];if p then return p[1],p[2],p[3] end
            end,
            SendLuaRulesMsg=function(msg) assert(synced:RecvLuaMsg(msg)) end,
        },
        gadgetHandler={
            IsSyncedCode=function() return isSynced end,
            AddSyncAction=function(_,name,fn) actions[name]=fn end,
            RemoveSyncAction=function(_,name) actions[name]=nil end,
        },
        doesUnitExistAlive=function(id) return not dead[id] and positions[id]~=nil end,
        serializeTableToString=function(value)
            serialized=serialized+1;return 'return '..encode(value)
        end,
        SendToUnsynced=function(name,payload)
            sends[#sends+1]={frame=frame,data=decode(payload)}
            if actions[name] then actions[name](name,payload) end
        end,
    },{__index=_G})
    setfenv(assert(loadfile('luarules/gadgets/send_RevealedUnitsData.lua')),env)()
    return env.gadget
end
local function step()
    frame=frame+3;synced:GameFrame(frame)
end
synced=loadGadget(true);synced:Initialize()
unsynced=loadGadget(false);unsynced:Initialize()
step();assert(serialized==1 and #sends==1 and #delivered==0)
for i=1,10 do step() end
assert(serialized==1 and #sends==1,'empty graph repeated serialization or delivery')
GG.RevealedLocations=nil;step()
assert(type(GG.RevealedLocations)=='table' and serialized==1 and #sends==1)
consumer=true
assert(synced:RecvLuaMsg('unrelated')==nil)
synced:RecvLuaMsg('request_revealed_locations')
synced:RecvLuaMsg('request_revealed_locations')
step();assert(serialized==1 and #sends==2 and #delivered==1,'initial UI refresh was not coalesced/cached')
assert(next(delivered[1])==nil)

positions[42]={100,20,300}
local loc={x=10,y=0,z=20,radius=50,teamID=1,endFrame=10000,
    revealedUnits={[42]={defID=7,name='Agent',boolIsParent=true,pos={x=0,y=0,z=0}}},
    metadata={status='known',flags={visible=true}}}
GG.RevealedLocations={[7]=loc}
step();assert(serialized==2 and #sends==3)
assert(delivered[#delivered][1].revealedUnits[42].pos.x==100)
assert(GG.RevealedGraphSnapshot[1].revealedUnits[42].teamID==1)
assert(GG.RevealedGraphSnapshot~=GG.RevealedLocations,'AI must consume the serialized public snapshot')
for i=1,10 do step() end
assert(serialized==2 and #sends==3,'stationary graph was serialized or delivered again')
-- In-place changes, nested deletions, false values and replacement tables matter.
loc.metadata.flags.visible=false;loc.revealedUnits[42].name='Renamed'
step();assert(serialized==3 and delivered[#delivered][1].metadata.flags.visible==false)
loc.metadata.status=nil;step();assert(serialized==4)
assert(delivered[#delivered][1].metadata.status==nil)
loc.metadata={flags={visible=false}};step()
assert(serialized==4,'equal replacement table generated a false update')
positions[42][1]=125;step();assert(serialized==5)
assert(delivered[#delivered][1].revealedUnits[42].pos.x==125)
-- A consumer can disappear and return while the graph itself stays unchanged.
consumer=false;local deliveries=#delivered;step();assert(#delivered==deliveries)
consumer=true;synced:RecvLuaMsg('request_revealed_locations');step()
assert(serialized==5 and #delivered==deliveries+1)
assert(delivered[#delivered][1].revealedUnits[42].name=='Renamed')
-- An unsynced-gadget reload also requests the current cached snapshot.
unsynced:Shutdown();assert(next(actions)==nil and GG.RevealedGraphSnapshot==nil)
unsynced=loadGadget(false);unsynced:Initialize();step()
assert(serialized==5 and #delivered==deliveries+2)

positions[43]={200,0,400};loc.revealedUnits[43]={name='Second',defID=8}
step();assert(serialized==6)
synced:UnitDestroyed(42)
assert(not loc.revealedUnits[42] and loc.revealedUnits[43])
positions[42]={123,0,456} -- live replacement appears before the next refresh
step();assert(serialized==7)
assert(delivered[#delivered][1].revealedUnits[42]==nil)
assert(delivered[#delivered][1].revealedUnits[43])
loc.endFrame=frame+3;step();assert(serialized==8)
assert(next(delivered[#delivered])==nil,'last expiry did not clear the UI')
step();assert(serialized==8)
-- Losing the last unit also clears the UI, even if the reveal has time left.
loc.endFrame=frame+100;GG.RevealedLocations={loc};step();assert(serialized==9)
positions[43]=nil;step();assert(serialized==10 and next(delivered[#delivered])==nil)
-- Explicit deletion by a producer cannot leave a stationary graph on screen.
positions[43]={1,2,3};loc.revealedUnits[43]={name='Back'}
GG.RevealedLocations={loc};step();assert(serialized==11)
GG.RevealedLocations={};step();assert(serialized==12 and next(delivered[#delivered])==nil)
assert(next(GG.RevealedGraphSnapshot)==nil,'AI must discard deleted reveals')
consumer=false;loc.revealedUnits[43]={name='Captured'};GG.RevealedLocations={loc}
step();assert(GG.RevealedGraphSnapshot[1].revealedUnits[43].teamID==1,'AI needs reveals with the UI disabled')
teams[43]=2;defs[43]=9;step()
local captured=GG.RevealedGraphSnapshot[1].revealedUnits[43]
assert(captured.teamID==2 and captured.defID==9,'graph must refresh ownership and morph identity')
loc.endFrame=frame+3;step()
assert(next(GG.RevealedGraphSnapshot)==nil,'AI must discard expired reveals without a UI consumer')
print('PASS: unchanged reveals skip serialization/sends; mutation, movement, death, expiry, clearing and UI/gadget reload refreshes remain live')
