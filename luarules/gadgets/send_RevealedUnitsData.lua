function gadget:GetInfo()
    return {
        name = "SendRevealedUnitsData",
        desc = "Updates tables for revealed Unit Display widget",
        author = "Picasso",
        date = "3rd of May 2021",
        license = "GPL3",
        layer = 0,
        version = 1,
        enabled = true
    }
end

if ( gadgetHandler:IsSyncedCode()) then 

VFS.Include("scripts/lib_OS.lua")
VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_mosaic.lua")

local  boolTestGraph = false

function gadget:Initialize()
    if not GG.RevealedLocations then GG.RevealedLocations = {} end
end

-- Cache API functions used by callbacks in this scope.
local mathRandom = math.random
local spGetAllUnits = Spring.GetAllUnits
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitBasePosition = Spring.GetUnitBasePosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam

local function addTestLocation()
  local locations = GG.RevealedLocations
  local allUnits = spGetAllUnits()
  if #allUnits < 1 then return {} end

  local choiceIndex = mathRandom(1,#allUnits)
  local locationID = allUnits[choiceIndex]
  local coordinates = {}
  coordinates.x,coordinates.y, coordinates.z = spGetUnitBasePosition(locationID)
  local revealedUnits = {}
  local upperBound = mathRandom(3,6)

  local i = 1
  local boolOneParentOnly= true
  for i=1,  upperBound do
    local rIndex = mathRandom(1,#allUnits)
    local dependent = allUnits[rIndex]

    if dependent then
        revealedUnits[dependent]={}
        revealedUnits[dependent].defID = spGetUnitDefID(dependent)
        revealedUnits[dependent].name = extractNameFromDescription(dependent)
        x,y,z = spGetUnitPosition(dependent)
        revealedUnits[dependent].pos = {x=x,y=y,z=z}
        if boolOneParentOnly == false then   
          revealedUnits[dependent].boolIsParent = false
        else
           boolOneParentOnly= false
          revealedUnits[dependent].boolIsParent = true
        end      
    end
  end

  local n = #locations +1
  locations[n]  = {}
  locations[n].radius = 50 --coordinates.x
  locations[n].x = mathRandom(2000, 4000) --coordinates.x
  locations[n].y = 0 --coordinates.y + 10
  locations[n].z = mathRandom(2000, 4000) --coordinates.z
  locations[n].teamID = spGetUnitTeam(locationID)
  locations[n].revealedUnits = revealedUnits
  locations[n].endFrame = spGetGameFrame() + GG.GameConfig.espionage.raids.revealedGraphLifetimeFrames

  GG.RevealedLocations = locations
end
-- Compare values, not table identities: producers may mutate existing reveals.
-- Keep a reusable snapshot so stationary graphs need no serialization.
local snapshot = {}
local lastPayload
local resendRequested = false
local function updateSnapshot(current, previous)
    local changed = false
    for key, value in pairs(current) do
        if type(value) == "table" then
            if type(previous[key]) ~= "table" then
                previous[key] = {}
                changed = true
            end
            if updateSnapshot(value, previous[key]) then changed = true end
        elseif previous[key] ~= value then
            previous[key] = value
            changed = true
        end
    end
    for key in pairs(previous) do
        if current[key] == nil then
            previous[key] = nil
            changed = true
        end
    end
    return changed
end

local function publishLocations(locations)
    local changed = updateSnapshot(locations, snapshot)
    if changed or not lastPayload then
        lastPayload = serializeTableToString(locations)
        changed = true
    end
    if changed or resendRequested then
        SendToUnsynced("HandleRevealedLocationUpdates", lastPayload)
        resendRequested = false
    end
end

function gadget:RecvLuaMsg(msg)
    if msg == "request_revealed_locations" then
        -- Coalesce requests; the next normal update refreshes positions first.
        resendRequested = true
        return true
    end
end

-- A unit number can be recycled before the next three-frame position refresh.
function gadget:UnitDestroyed(id)
    local locations = GG.RevealedLocations
    if not locations then return end
    for _, location in pairs(locations) do
        if type(location) == "table" and location.revealedUnits then
            location.revealedUnits[id] = nil
        end
    end
end

local function updateLocationData(frame)
    local locations = GG.RevealedLocations
    if not locations then
        locations = {}
        GG.RevealedLocations = locations
    end
    if next(locations) == nil then
        publishLocations(locations)
        return
    end
    local active = {}
    for _, location in pairs(locations) do
        if type(location) == "table" and location.revealedUnits and
            location.endFrame and location.endFrame > frame then
            local anyAlive = false
            for id, data in pairs(location.revealedUnits) do
                local x,y,z = spGetUnitPosition(id)
                if not data or not x or not doesUnitExistAlive(id) then
                    location.revealedUnits[id] = nil
                else
                    data.pos = {x=x,y=y,z=z}
                    data.teamID = spGetUnitTeam(id)
                    data.defID = spGetUnitDefID(id)
                    if GG.MaterialEconomy then GG.MaterialEconomy.RevealUnit(data.defID,data.teamID) end
                    anyAlive = true
                end
            end
            if anyAlive then active[#active+1] = location end
        end
    end
    GG.RevealedLocations = active
    publishLocations(active)
end

startFrame = Spring.GetGameFrame()

function gadget:GameFrame(frame)
    if frame % 3 == 0 then updateLocationData(frame) end

    if boolTestGraph == true and frame > 0 and frame % (60*30) == 0  then
        --Spring.Echo("Debugmode: adding TestLocation")
        addTestLocation()
    end
end

else --unsynced
   local function HandleRevealedLocationUpdates(_, NewRevealedLocations)
        -- Share the same published intelligence with client-side AI, even
        -- when the graph widget is disabled. Never expose the synced GG table.
        local chunk = type(NewRevealedLocations) == "string" and loadstring(NewRevealedLocations)
        if chunk then
            setfenv(chunk, {})
            local ok, locations = pcall(chunk)
            if ok and type(locations) == "table" then GG.RevealedGraphSnapshot = locations end
        end
        if Script.LuaUI('RevealedGraphChanged') then
            Script.LuaUI.RevealedGraphChanged(NewRevealedLocations)
        end
    end

    -- Cache API functions used by callbacks in this scope.
    local spSendLuaRulesMsg = Spring.SendLuaRulesMsg

    function gadget:Initialize()
        GG.RevealedGraphSnapshot = {}
        gadgetHandler:AddSyncAction('HandleRevealedLocationUpdates', HandleRevealedLocationUpdates)
        spSendLuaRulesMsg("request_revealed_locations")
    end

    function gadget:Shutdown()
        GG.RevealedGraphSnapshot = nil
        gadgetHandler:RemoveSyncAction('HandleRevealedLocationUpdates', HandleRevealedLocationUpdates)
    end
end
