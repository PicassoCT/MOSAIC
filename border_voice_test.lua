local callback,played,seen,full,queries=nil,0,false,false,0
local base="sounds/army/border/"
local function list(dir)
    if dir~=base then return {} end
    queries=queries+1
    return {base.."closed2.ogg",base.."closed1.ogg",base.."hold.ogg",base.."closedMix.ogg"}
end
gadget={}
Game={gameSpeed=30}
UnitDefNames={}
local registered={}
gadgetHandler={
    IsSyncedCode=function() return false end,
    AddSyncAction=function(_,name,fn) registered[name]=fn;if name=='BorderGuardVoice' then callback=fn end end,
    RemoveSyncAction=function(_,name) registered[name]=nil;if name=='BorderGuardVoice' then callback=nil end end
}
VFS={Include=dofile,DirList=list}
Spring={
    GetGaiaTeamID=function()return 0 end,
    GetSpectatingState=function() return full,full end,
    GetMyAllyTeamID=function() return 1 end,
    GetUnitLosState=function() return {los=seen} end,
    GetUnitPosition=function(id) if id==10 then return 15,28,400 end end,
    PlaySoundFile=function(path,gain,x,y,z)
        assert(path==base.."closed"..(played+1)..".ogg" and gain==1 and x==15 and y==28 and z==400)
        played=played+1
    end,
}
dofile('luarules/gadgets/game_refugees.lua')
gadget:Initialize()
callback(nil,10,'closed');assert(played==0)
seen=true
callback(nil,10,'closed');assert(played==1)
callback(nil,10,'final');callback(nil,10,'final');assert(queries==1 and played==1)
seen,full=false,true
callback(nil,10,'closed');callback(nil,99,'closed');assert(played==2)
assert(registered.BorderContact and registered.BorderSurrender)
gadget:Shutdown();assert(not callback and not next(registered))
local items=dofile('gamedata/sounds.lua').SoundItems
local item=assert(items[base.."closed1.ogg"])
assert(items[base.."closed2.ogg"] and items[base.."hold.ogg"] and not items[base.."closedMix.ogg"])
assert(item.in3d==1 and item.pitchmod==0 and item.gainmod==0 and not items["sounds/army/border/final.ogg"])
print('PASS: positional guard calls, hidden sources, spectators, missing takes and cleanup')
