function gadget:GetInfo()
    return {
        name = "EventStream",
        desc = "This gadget streams eventsfunctions until they get deactivated or remove themselves",
        author = "This one, no, this one shall not pass. He shall remain outside, for he is evil, mending riddles to problems that need no solving. Answering questions we did not have.",
        date = "Sep. 2014",
        license = "GNU GPL, v2 or later",
        layer = 0,
        enabled = true
    }
end

-- CreateEvent(action, pack, frame [, unitID or list of unit IDs, onUnitLost]).
-- A callback returns the next frame and pack, or nil to finish. Unit bindings
-- are explicit: projectile IDs, team IDs and coordinates can be unit numbers too.
-- A later-created participant can be registered with BindUnit(eventID, unitID).
-- The late cleanup gadget dispatches ownership loss after gameplay death handlers.
if (gadgetHandler:IsSyncedCode()) then
    local Events = {}
    local EventStreamID = 0
    local eventsByUnit = {}
    local tableSort = table.sort
    local spGetUnitIsDead = Spring.GetUnitIsDead
    local function BindUnit(self, evtID, unitID)
        local event = self[evtID]
        if not event or type(unitID) ~= "number" then return false end
        if spGetUnitIsDead and spGetUnitIsDead(unitID) ~= false then return false end
        local owned = eventsByUnit[unitID]
        if not owned then
            owned = {}
            eventsByUnit[unitID] = owned
        end
        owned[evtID] = true
        event.units = event.units or {}
        event.units[unitID] = true
        return true
    end

    local function DeactivateEvent(self, evtID)
        local event = type(evtID) == "number" and self[evtID]
        if not event then return false end
        -- Only a number remains in the due bucket, never the closure or pack.
        self[evtID] = nil
        if event.units then
            for unitID in pairs(event.units) do
                local owned = eventsByUnit[unitID]
                owned[evtID] = nil
                if not next(owned) then eventsByUnit[unitID] = nil end
            end
        end
        return true
    end

    local function notifyLoss(event, unitID)
        if not event.onUnitLost then return end
        local ok, err = pcall(event.onUnitLost, event.persPack, unitID)
        if not ok then
            Spring.Echo('[EventStream] cleanup '..event.id..' failed: '..tostring(err))
        end
    end

    local function UnitDestroyed(self, unitID)
        local owned = eventsByUnit[unitID]
        if not owned then return end
        -- Cleanup can destroy another participant or cancel another event.
        local ids = {}
        for id in pairs(owned) do ids[#ids+1] = id end
        tableSort(ids)
        for i = 1, #ids do
            local event = self[ids[i]]
            if event then
                DeactivateEvent(self, event.id)
                -- A raid may itself destroy the target as part of a win.
                -- Let its callback finish cleanup before considering an abort.
                if event.running then event.lostUnit = unitID
                else notifyLoss(event, unitID) end
            end
        end
    end

    -- Cache API functions used by callbacks in this scope.
    local mathCeil = math.ceil
    local mathMax = math.max
    local spGetGameFrame = Spring.GetGameFrame

    local function ScheduleFrame(requested, current)
        assert(type(requested) == "number" and requested == requested
            and requested > -math.huge and requested < math.huge,
            "EventStream requires a finite frame number")
        -- The current frame may already be dispatching or have finished.
        return mathMax(current + 1, mathCeil(requested))
    end

    local function QueueEvent(id, frame)
        if not Events[frame] then Events[frame] = {} end
        Events[frame][#Events[frame] + 1] = id
    end

    local function CreateEvent(self, action, persPack, startFrame, owners, onUnitLost)
        assert(type(action) == "function", "EventStream requires a callback")
        startFrame = ScheduleFrame(startFrame, spGetGameFrame())
        local myID = EventStreamID
        EventStreamID = EventStreamID + 1
        self[myID] = {
            id = myID,
            action = action,
            persPack = persPack,
            startFrame = startFrame,
            onUnitLost = onUnitLost
        }
        local missing
        if type(owners) == "number" then
            if not BindUnit(self, myID, owners) then missing = owners end
        elseif owners then
            for i = 1, #owners do
                if not BindUnit(self, myID, owners[i]) then missing = owners[i]; break end
            end
        end
        if missing then
            local event = self[myID]
            DeactivateEvent(self, myID)
            notifyLoss(event, missing)
            return nil
        end
        QueueEvent(myID, startFrame)
        return myID
    end

    if GG.EventStream == nil then
        GG.EventStream = {
            CreateEvent = CreateEvent,
            BindUnit = BindUnit,
            UnitDestroyed = UnitDestroyed,
            DeactivateEvent = DeactivateEvent
        }
    end
    if GG.EventStreamDeactivate == nil then GG.EventStreamDeactivate = {} end


    function gadget:GameFrame(frame)
        local due = Events[frame]
        Events[frame] = nil
        if not due then return end
        for i = 1, #due do
            local evtID = due[i]
            local event = GG.EventStream[evtID]
            if event then
                event.running = true
                local ok, nextFrame, persPack = pcall(event.action, evtID, frame,
                    event.persPack, event.startFrame)
                event.running = nil
                if event.lostUnit and (not ok or nextFrame) then
                    notifyLoss(event, event.lostUnit)
                end
                if not ok then
                    -- The due bucket has already been removed. One broken
                    -- callback must not strand every later event in it.
                    DeactivateEvent(GG.EventStream, evtID)
                    Spring.Echo('[EventStream] callback '..evtID..' failed: '..tostring(nextFrame))
                end
                -- A callback may cancel itself or another queued event.
                if ok and GG.EventStream[evtID] == event then
                    if nextFrame then
                        nextFrame = ScheduleFrame(nextFrame, frame)
                        event.persPack = persPack
                        QueueEvent(evtID, nextFrame)
                    else
                        DeactivateEvent(GG.EventStream, evtID)
                    end
                end
            end
        end
    end
end
