local callback,played,seen,full,queries=nil,0,false,false,0
local function exists(path)
    queries=queries+1
    return path=="sounds/army/border/closed.ogg"
end
gadget={}
gadgetHandler={
    IsSyncedCode=function() return false end,
    AddSyncAction=function(_,name,fn) assert(name=='BorderGuardVoice');callback=fn end,
    RemoveSyncAction=function(_,name) assert(name=='BorderGuardVoice');callback=nil end
}
VFS={FileExists=exists,Include=dofile,DirList=function() return {} end}
Spring={
    GetSpectatingState=function() return full,full end,
    GetMyAllyTeamID=function() return 1 end,
    GetUnitLosState=function() return {los=seen} end,
    GetUnitPosition=function(id) if id==10 then return 15,28,400 end end,
    PlaySoundFile=function(path,gain,x,y,z)
        assert(path=="sounds/army/border/closed.ogg" and gain==1 and x==15 and y==28 and z==400)
        played=played+1
    end,
}
dofile('luarules/gadgets/game_refugees.lua')
gadget:Initialize()
callback(nil,10,'closed');assert(played==0)
seen=true
callback(nil,10,'closed');assert(played==1)
callback(nil,10,'final');callback(nil,10,'final');assert(queries==2 and played==1)
seen,full=false,true
callback(nil,10,'closed');callback(nil,99,'closed');assert(played==2)
gadget:Shutdown();assert(not callback)
local items=dofile('gamedata/sounds.lua').SoundItems
local item=assert(items["sounds/army/border/closed.ogg"])
assert(item.in3d==1 and item.pitchmod==0 and item.gainmod==0 and not items["sounds/army/border/final.ogg"])
print('PASS: positional guard calls, hidden sources, spectators, missing takes and cleanup')
