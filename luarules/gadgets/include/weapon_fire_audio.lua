-- Push-driven audio only: no projectile watching, spawning or simulation work.
-- Add weapon -> family and family -> clip-profile entries in
-- gamedata/weapon_fire_audio_defs.lua. Normal Lua weapons are wrapped centrally.
-- Scripted fire calls GG.WeaponFireAudio.Set(unitID,slot,family,true), then MUST
-- call the same function with false on every completion/cancellation path.
-- Slots identify guns, so two guns on one unit can contribute independently.
local M={event='mosaic_weapon_fire_audio',maxGroups=8,maxMembers=64}

function M.WeaponSlots(unitDefs,weaponDefs)
    local result={}
    for id,def in pairs(unitDefs) do
        local slots={}
        for slot,weapon in ipairs(def.weapons or {}) do
            local wd=weaponDefs[weapon.weaponDef]
            local family=wd and (wd.customParams or {}).fire_audio_family
            if family then slots[slot]=family end
        end
        if next(slots) then result[id]=slots end
    end
    return result
end

-- Attach after numbered weapon callbacks have been dispatched, before the
-- unit-script scheduler wraps FireWeapon. Preserve original arguments/returns.
function M.Wrap(callins,slots,push)
    local fire,finish,killed=callins.FireWeapon,callins.EndBurst,callins.Killed
    callins.FireWeapon=function(slot,...)
        if slots[slot] then push(slot,slots[slot],true) end
        if fire then return fire(slot,...) end
    end
    callins.EndBurst=function(slot,...)
        if slots[slot] then push(slot,slots[slot],false) end
        if finish then return finish(slot,...) end
    end
    if killed then
        callins.Killed=function(...)
            push(nil,nil,false)
            return killed(...)
        end
    end
end

function M.NewPlayer(S,profiles)
    local api={}
    local groups,index={},{}
    local now,nextCheck,serial=0,0,0
    local function audible(profile,x,y,z)
        local cx,cy,cz=S.GetCameraPosition()
        if not cx or (cx-x)^2+(cy-y)^2+(cz-z)^2>profile.maxDistance^2 then return false end
        local _,fullView=S.GetSpectatingState()
        return fullView or S.IsPosInLos(x,y,z,S.GetMyAllyTeamID())
    end
    function api:Push(unit,slot,family,firing,x,y,z)
        local key=unit..':'..slot
        local g=index[key]
        if not firing then
            if g then g.members[key]=nil;g.count=g.count-1;index[key]=nil end
            return
        end
        local profile=profiles[family]
        if g or not profile or not x or not audible(profile,x,y,z) then return end
        local _,_,paused=S.GetGameSpeed()
        if paused then return end
        for _,candidate in ipairs(groups) do
            if candidate.family==family and (candidate.x-x)^2+(candidate.z-z)^2<=profile.radius^2 then g=candidate;break end
        end
        if not g then
            if #groups>=M.maxGroups then return end
            serial=serial+1
            g={x=x,y=y,z=z,family=family,profile=profile,members={},count=0,peak=0,nextAt=now,
                variant=(serial-1)%#profile.clips.merged+1,part=1,played=false}
            groups[#groups+1]=g
        end
        if g.count>=M.maxMembers then return end
        g.members[key]={unit=unit,x=x,y=y,z=z};g.count=g.count+1;g.peak=math.max(g.peak,g.count);index[key]=g
    end
    function api:Update(dt)
        now=now+math.max(0,dt)
        if #groups==0 or now<nextCheck then return end
        nextCheck=now+.025 -- small, bounded local list; no world/unit scans
        local _,_,paused=S.GetGameSpeed()
        for i=#groups,1,-1 do
            local g=groups[i]
            if now>=g.nextAt then
                if g.count==0 and g.played then
                    table.remove(groups,i)
                elseif not paused then
                    local x,y,z
                    local clips=g.profile.clips
                    for _,member in pairs(g.members) do
                        local mx,my,mz=S.GetUnitPosition(member.unit)
                        if mx and audible(g.profile,mx,my,mz) then x,y,z=mx,my,mz;break end
                    end
                    -- A one-shot weapon can push both edges in one game frame.
                    -- Still play its initial report once, without starting a loop.
                    if not x and g.count==0 and not g.played and audible(g.profile,g.x,g.y,g.z) then
                        x,y,z=g.x,g.y,g.z
                    end
                    if x then
                        local clip
                        if not g.played and g.peak==1 then
                            clip=clips.short
                        else
                            local sequence=clips.merged[g.variant]
                            clip=sequence[g.part]
                            g.part=g.part+1
                            if g.part>#sequence then
                                g.part=1;g.variant=g.variant%#clips.merged+1
                            end
                        end
                        S.PlaySoundFile(clip.name,g.profile.volume,x,y,z,'battle')
                        g.played=true;g.nextAt=now+clip.duration
                    elseif g.count==0 then
                        table.remove(groups,i)
                    else
                        g.nextAt=now+.25
                    end
                end
            end
        end
    end
    function api:Clear() groups={};index={} end
    return api
end
return M
