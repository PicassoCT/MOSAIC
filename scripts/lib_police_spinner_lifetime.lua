-- Ordinary 1/2-minute service life, followed by a real rooftop-pad landing.
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitPiecePosDir = Spring.GetUnitPiecePosDir
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spGetGameFrame = Spring.GetGameFrame
local spGiveOrderToUnit = Spring.GiveOrderToUnit
local spValidUnitID, spGetUnitIsDead = Spring.ValidUnitID, Spring.GetUnitIsDead
local moveCtrl = Spring.MoveCtrl
local max = math.max

return function(id)
    local gaia=Spring.GetGaiaTeamID()
    local reservations=GG.VTOLPadReservations or {}
    GG.VTOLPadReservations=reservations
    local reserved,controlled
    local api={}
    local function flying()
        return spValidUnitID(id) and not spGetUnitIsDead(id) and spGetUnitTeam(id)==gaia
            and not spGetUnitRulesParam(id,"aircraft_crash_deadline")
    end
    local function padPosition(pad)
        if not pad or not spValidUnitID(pad.unitID) or spGetUnitIsDead(pad.unitID) then return end
        local x,y,z=spGetUnitPiecePosDir(pad.unitID,pad.plane)
        if x then return {x=x,y=y,z=z} end
    end
    local function release()
        if reserved and reservations[reserved]==id then reservations[reserved]=nil end
        reserved=nil
        if controlled and spValidUnitID(id) and not spGetUnitIsDead(id)
            and not spGetUnitRulesParam(id,"aircraft_crash_deadline") then moveCtrl.Disable(id) end
        controlled=false
    end
    local function choosePad()
        local x,_,z=spGetUnitPosition(id)
        local best,bestKey,bestDistance
        for _,pad in ipairs(GG.VTOLFlightPads or {}) do
            local key=pad.unitID..":"..pad.plane
            local owner=reservations[key]
            if owner and (not spValidUnitID(owner) or spGetUnitIsDead(owner)) then
                reservations[key]=nil;owner=nil
            end
            if not owner then
                local p=padPosition(pad)
                if p then
                    local distance=(x-p.x)^2+(z-p.z)^2
                    if not best or distance<bestDistance then best,bestKey,bestDistance=pad,key,distance end
                end
            end
        end
        if best then reserved=bestKey;reservations[reserved]=id end
        return best
    end
    local function land(pad)
        local deadline=spGetGameFrame()+90*30
        while flying() and spGetGameFrame()<deadline do
            local target=padPosition(pad)
            if not target then return false end
            local x,y,z=spGetUnitPosition(id)
            if (x-target.x)^2+(z-target.z)^2<200^2 then
                spGiveOrderToUnit(id,CMD.STOP,{},{})
                moveCtrl.Enable(id);controlled=true
                moveCtrl.SetVelocity(id,0,0,0)
                local approachY=max(y,target.y+120)
                local function leg(steps,descending)
                    local sx,sy,sz=spGetUnitPosition(id)
                    for step=1,steps do
                        if not flying() then return false end
                        target=padPosition(pad)
                        if not target then return false end
                        local t=step/steps;t=t*t*(3-2*t)
                        local height=descending and target.y or max(approachY,target.y+120)
                        moveCtrl.SetPosition(id,sx+(target.x-sx)*t,sy+(height-sy)*t,sz+(target.z-sz)*t)
                        Sleep(30)
                    end
                    return true
                end
                return leg(60,false) and leg(140,true)
            end
            spGiveOrderToUnit(id,CMD.MOVE,{target.x,target.y+120,target.z},{})
            Sleep(1000)
        end
        return false
    end
    function api.Run()
        local lifetime=math.random(1,2)*60*1000
        spSetUnitRulesParam(id,"police_spinner_until",spGetGameFrame()+lifetime*30/1000,{inlos=true})
        Sleep(lifetime)
        if not flying() then return end
        spSetUnitRulesParam(id,"police_spinner_retiring",1,{inlos=true})
        if GG.PoliceSpinners then GG.PoliceSpinners.Retire(id) end
        spGiveOrderToUnit(id,CMD.FIRE_STATE,{0},{})
        while flying() do
            local pad=choosePad()
            if pad then
                local landed=land(pad)
                if landed and flying() then
                    Sleep(1500)
                    if flying() and padPosition(pad) then
                        release()
                        if GG.PoliceSpinners then GG.PoliceSpinners.Landed(id) end
                        Spring.DestroyUnit(id,false,true)
                        return
                    end
                end
                release()
            end
            -- No invented ground landing: hold until an authored pad is usable.
            if flying() then
                local x,y,z=spGetUnitPosition(id)
                spGiveOrderToUnit(id,CMD.STOP,{},{})
                moveCtrl.Enable(id);controlled=true
                moveCtrl.SetVelocity(id,0,0,0)
                moveCtrl.SetPosition(id,x,max(y,Spring.GetGroundHeight(x,z)+120),z)
                Sleep(1000)
                release()
            end
        end
        release()
    end
    function api.Shutdown() release() end
    return api
end
