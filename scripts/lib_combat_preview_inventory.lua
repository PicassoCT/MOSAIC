-- Encounter-scoped prop ownership. Animation changes never replenish losses;
-- an explicit winning/surviving resolution restores access to the loadout.
local M={}
local firearmChoices={'Gun','ak47','Pistol'}
local knifeChoices={'Knife','knife','Knife1','CombatKnife','Dagger','dagger'}
local function firstPresent(map,names)
    for _,name in ipairs(names) do if map[name] then return name end end
end
function M.new(id,map)
    local held,kind,knife,started,active,initialWeapon,resolvedWinner
    local lost={}
    local function publish()
        Spring.SetUnitRulesParam(id,'combat_motion_weapon',kind or 'unarmed',{public=true})
        Spring.SetUnitRulesParam(id,'combat_motion_weapon_piece',held or '',{public=true})
        Spring.SetUnitRulesParam(id,'combat_motion_has_knife',knife and not lost[knife] and 1 or 0,{public=true})
        Spring.SetUnitRulesParam(id,'combat_motion_encounter_active',active and 1 or 0,{public=true})
    end
    local function showHeld()
        for _,name in ipairs(firearmChoices) do if map[name] then Hide(map[name]) end end
        for _,name in ipairs(knifeChoices) do if map[name] then Hide(map[name]) end end
        if held then Show(map[held]) end
    end
    return {
        equip=function(slot)
            if active then return end
            started,active=true,true
            resolvedWinner=false
            for name in pairs(lost)do Spring.SetUnitRulesParam(id,'combat_motion_lost_'..name,0,{public=true}) end
            lost={}
            knife=firstPresent(map,knifeChoices)
            held=slot==2 and map.Pistol and 'Pistol' or firstPresent(map,firearmChoices)
            initialWeapon=held
            kind=held and 'firearm' or nil
            showHeld();publish()
        end,
        drawKnife=function()
            if not active or held or not knife or lost[knife] then return false end
            held,kind=knife,'knife';showHeld();publish();return true
        end,
        drop=function()
            if not active or not held then return false end
            local name=held
            -- Native falling model piece: the actual held prop leaves the
            -- hand without a weapon explosion or a replacement mesh.
            Explode(map[name],SFX.FALL+SFX.NO_HEATCLOUD)
            Hide(map[name]);lost[name]=true;held,kind=nil,nil
            Spring.SetUnitRulesParam(id,'combat_motion_lost_'..name,1,{public=true})
            publish();return true
        end,
        kind=function()return kind or 'unarmed' end,
        hasKnife=function()return knife and not lost[knife] end,
        restoreVisibility=function()if started then showHeld() end end,
        recoverFirearm=function()
            if active or not resolvedWinner or not initialWeapon then return false end
            held,kind=initialWeapon,'firearm'
            showHeld();publish();return true
        end,
        finish=function(won)
            if not active then return false end
            active=false
            resolvedWinner=won
            if won then
                for name in pairs(lost)do Spring.SetUnitRulesParam(id,'combat_motion_lost_'..name,0,{public=true}) end
                lost={}
                held=held or initialWeapon
                kind=held and (held==knife and 'knife' or 'firearm') or nil
            end
            showHeld();publish();return true
        end,
    }
end
return M
