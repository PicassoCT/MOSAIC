function gadget:GetInfo()
    return {name='Grouped weapon-fire audio',desc='Unit-pushed start/end audio with short and merged recordings',
        author='MOSAIC contributors',license='GPL V2',layer=0,enabled=true}
end
local Audio=VFS.Include('luarules/gadgets/include/weapon_fire_audio.lua')
if gadgetHandler:IsSyncedCode() then
    local active={}
    local api={}
    -- Cache API functions used by callbacks in this scope.
    local spGetUnitPosition = Spring.GetUnitPosition

    function api.Set(unit,slot,family,firing)
        if not firing then
            local slots=active[unit]
            if not slots then return end
            if slot==nil then
                for key in pairs(slots) do SendToUnsynced(Audio.event,unit,key,slots[key],0) end
                active[unit]=nil
            elseif slots[slot] then
                SendToUnsynced(Audio.event,unit,slot,slots[slot],0);slots[slot]=nil
                if not next(slots) then active[unit]=nil end
            end
            return
        end
        if active[unit] and active[unit][slot] then return end
        local x,y,z=spGetUnitPosition(unit)
        if not x then return end
        active[unit]=active[unit] or {};active[unit][slot]=family
        SendToUnsynced(Audio.event,unit,slot,family,1,x,y,z)
    end
    function gadget:Initialize() GG.WeaponFireAudio=api end
    function gadget:UnitDestroyed(unit) api.Set(unit,nil,nil,false) end
    function gadget:Shutdown()
        for unit in pairs(active) do api.Set(unit,nil,nil,false) end
        if GG.WeaponFireAudio==api then GG.WeaponFireAudio=nil end
    end
else
    local profiles=VFS.Include('gamedata/weapon_fire_audio_defs.lua').families
    for _,profile in pairs(profiles) do profile.clips=VFS.Include(profile.clips) end
    local player=Audio.NewPlayer(Spring,profiles)
    local function receive(_,unit,slot,family,firing,x,y,z) player:Push(unit,slot,family,firing==1,x,y,z) end
    function gadget:Initialize() gadgetHandler:AddSyncAction(Audio.event,receive) end
    -- Cache API functions used by callbacks in this scope.
    local spGetLastUpdateSeconds = Spring.GetLastUpdateSeconds

    function gadget:Update() player:Update(spGetLastUpdateSeconds()) end
    function gadget:Shutdown()
        gadgetHandler:RemoveSyncAction(Audio.event)
        player:Clear()
    end
end
