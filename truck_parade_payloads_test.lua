-- Lua 5.1+: exercise the complete payload unitscript with transport lifecycles.
local catalog = dofile("scripts/lib_truck_parade_payloads.lua")
-- Read the real export: a catalog-derived mock hid the old naming mismatch.
local modelFile = assert(io.open("objects3d/" .. catalog.modelName, "r"))
local modelText = modelFile:read("*a"); modelFile:close()
local exportedPieces, pieceCount = {}, 0
for tag in modelText:gmatch("<node%s+([^>]+)>") do
    local name = assert(tag:match('name="([^"]+)"'))
    assert(not exportedPieces[name], "duplicate exported piece " .. name)
    pieceCount = pieceCount + 1; exportedPieces[name] = pieceCount
end
assert(pieceCount >= 41 and exportedPieces.center)
assert(#catalog.variants == 24)
local function loadEnv(path, env)
    setmetatable(env, {__index = _G})
    if setfenv then
        local chunk = assert(loadfile(path)); setfenv(chunk, env); return chunk()
    end
    return assert(loadfile(path, "t", env))()
end
local function check(name, test)
    test(); print("PASS: " .. name)
end
local function fixture()
    local f = {alive = {[5] = true, [20] = true, [21] = true}, parent = nil,
        visible = {}, moves = {}, turns = {}, spins = {}, stops = {}, threads = {},
        tooltips = {[20] = "Plate 20", [21] = "Plate 21"}, destroyed = {},
        map = {center = 1}, blocks = {}, selects = {}, rules = {}}
    for name, id in pairs(exportedPieces) do f.map[name] = id end
    local function noop() end
    local env = {unitID = 5, script = {}, GG = {CivilianVehicles={SetPayload=function(id,family,index)
        assert(id==5 and family=='parade');f.drivingVariant=index
    end}}, Spring = {},
        x_axis = 1, y_axis = 2, z_axis = 3,
        UnitDefs = {[1] = {name = "truck_arab6"}, [2] = {name = "truck_arab8"}},
        VFS = {Include = function(path) return dofile(path) end}, include = noop,
        piece = function(name) return f.map[name] end,
        hideAll = function() f.visible = {} end,
        Show = function(id) assert(id); f.visible[id] = true end,
        Move = function(id, axis, value, speed) f.moves[axis] = value end,
        Turn = function(id, axis, value, speed) f.turns[#f.turns + 1] = {id, axis, value, speed} end,
        Spin = function(id, axis, value) f.spins[#f.spins + 1] = {id, axis, value} end,
        StopSpin = function(id, axis, value) f.stops[#f.stops + 1] = {id, axis, value} end}
    local running
    env.Signal = function(mask)
        for _, thread in ipairs(f.threads) do if thread.mask == mask then thread.cancelled = true end end
    end
    env.SetSignalMask = function(mask) assert(running); running.mask = mask end
    env.Sleep = function(ms) return coroutine.yield(ms) end
    local function resume(thread, ...)
        if thread.cancelled or coroutine.status(thread.co) == "dead" then return end
        running = thread
        local ok, result = coroutine.resume(thread.co, ...)
        running = nil
        assert(ok, result); thread.delay = result
    end
    env.StartThread = function(fn, ...)
        local thread = {co = coroutine.create(fn)}
        f.threads[#f.threads + 1] = thread
        resume(thread, ...)
    end
    f.step = function()
        local copy = {}; for i, thread in ipairs(f.threads) do copy[i] = thread end
        for _, thread in ipairs(copy) do resume(thread) end
    end
    env.Spring.ValidUnitID = function(id) return f.alive[id] ~= nil end
    env.Spring.GetUnitIsDead = function(id) return not f.alive[id] end
    env.Spring.GetUnitTransporter = function(id) assert(id == 5); return f.parent end
    env.Spring.GetUnitDefID = function(id) return id == 21 and 2 or 1 end
    env.Spring.GetUnitPieceMap = function() return f.map end
    env.Spring.GetUnitTooltip = function(id) return f.tooltips[id] end
    env.Spring.SetUnitTooltip = function(id, text) f.tooltips[id] = text end
    env.Spring.SetUnitNoSelect = function(id, value) f.selects[id] = value end
    env.Spring.SetUnitBlocking = function(id, value) f.blocks[id] = value end
    env.Spring.SetUnitRulesParam = function(id, key, value, visibility)
        assert(id == 5 and visibility.inlos == true)
        f.rules[key] = value
    end
    env.Spring.SetUnitAlwaysVisible, env.Spring.SetUnitNeutral, env.Spring.Echo = noop, noop, noop
    env.Spring.DestroyUnit = function(id, selfDestruct, reclaimed)
        assert(id == 5 and selfDestruct == false and reclaimed == true)
        f.destroyed[#f.destroyed + 1] = id; f.alive[id] = false
    end
    loadEnv("scripts/truckParadePayloadScript.lua", env)
    f.env = env
    return f
end

check("variant selection before Create retains all and only the selected float pieces", function()
    local f = fixture()
    assert(f.env.SetParadeVariant(3))
    assert(f.rules.city_parade_variant == nil, "pending selection must not publish before Create")
    f.env.script.Create()
    assert(f.rules.city_parade_variant == 3)
    for index, v in ipairs(catalog.variants) do
        for _, name in ipairs(v.pieces) do assert((f.visible[f.map[name]] == true) == (index == 3)) end
    end
    assert(not f.visible[f.map.center])
    assert(not f.env.SetParadeVariant(0) and not f.env.SetParadeVariant(1.5)
        and not f.env.SetParadeVariant("2") and not f.env.SetParadeVariant(25))
    assert(f.rules.city_parade_variant == 3, "invalid selection must retain decoration identity")
    assert(f.env.SetParadeVariant(24))
    assert(f.rules.city_parade_variant == 24, "decoration identity must follow variant changes")
    for index, v in ipairs(catalog.variants) do
        for _, name in ipairs(v.pieces) do assert((f.visible[f.map[name]] == true) == (index == 24)) end
    end
    f.step()
    assert(#f.spins == 1)
    local spin = f.spins[1]
    assert(spin[1] == f.map.Float24Sub1 and spin[2] == 1,
        "exported rotor must rotate around its local X axle")
    f.step()
    assert(f.stops[#f.stops][1] == spin[1] and f.stops[#f.stops][3] == 0)
end)

check("delayed attachment fits carriers and detachment removes orphaned float", function()
    local f = fixture(); f.env.SetParadeVariant(1); f.env.script.Create()
    for _ = 1, 10 do f.step() end
    assert(#f.destroyed == 0)
    f.parent = 20; f.step()
    assert(f.moves[2] == 0 and f.moves[3] == -3.5 * catalog.centerMoveScale)
    for _ = 1, 5 do f.step() end
    assert(f.tooltips[20] == "Plate 20 carrying The Forest Dreamer - " .. catalog.variants[1].description)
    f.parent = 21; f.step()
    assert(f.tooltips[20] == "Plate 20" and f.moves[2] == -1.8 * catalog.centerMoveScale and f.moves[3] == 0)
    for _ = 1, 5 do f.step() end
    f.tooltips[21] = "External ownership description"
    f.parent = nil; f.step()
    assert(f.tooltips[21] == "External ownership description")
    assert(f.moves[2] == 0 and f.moves[3] == 0)
    for _ = 1, 8 do f.step() end
    assert(#f.destroyed == 1 and f.selects[5] and f.blocks[5] == false)
end)

check("never-attached and dead-carrier payloads retire without leaving hover models", function()
    local f = fixture(); f.env.SetParadeVariant(1); f.env.script.Create()
    for _ = 1, 20 do f.step() end
    assert(#f.destroyed == 1)
    f = fixture(); f.parent = 20; f.env.SetParadeVariant(1); f.env.script.Create()
    f.alive[20] = false
    for _ = 1, 8 do f.step() end
    assert(#f.destroyed == 1)
end)

check("missing model piece fails explicitly and never selects generic cargo", function()
    local f = fixture(); f.map.Float01 = nil
    assert(f.env.SetParadeVariant(1)); f.env.script.Create()
    assert(#f.destroyed == 1 and next(f.visible) == nil)
    assert(f.rules.city_parade_variant == nil, "failed model validation must not publish a theme")
end)

check("all 24 exported floats select with their exact children and only Float24 spins", function()
    local seen, animated = {}, 0
    for index, entry in ipairs(catalog.variants) do
        local f = fixture(); f.parent = 20
        assert(f.env.SetParadeVariant(index)); f.env.script.Create()
        assert(f.drivingVariant==index)
        assert(#f.destroyed == 0 and f.rules.city_parade_variant == index)
        assert(entry.description and #entry.description > 30)
        assert(not entry.title:match("^Lantern Float"))
        assert(f.tooltips[5] == entry.title .. " - " .. entry.description)
        local expected = {}
        for _, name in ipairs(entry.pieces) do
            assert(exportedPieces[name] and not seen[name], name)
            seen[name] = true; expected[f.map[name]] = true
        end
        for name, id in pairs(f.map) do
            assert((f.visible[id] == true) == (expected[id] == true), name)
        end
        local turnsBefore = #f.turns
        for _ = 1, 4 do f.step() end
        assert((#f.spins > 0) == (index == 24), "unexpected spinner on Float" .. index)
        for _, motion in ipairs(entry.motion or {}) do
            animated = animated + 1
            assert(motion.pieceName ~= entry.pieceName)
            if not motion.spin then
                local positive, negative = false, false
                for i = turnsBefore + 1, #f.turns do
                    local turn = f.turns[i]
                    if turn[1] == f.map[motion.pieceName] then
                        positive = positive or turn[3] > 0
                        negative = negative or turn[3] < 0
                    end
                end
                assert(positive and negative, motion.pieceName .. " must sway both ways")
            end
        end
        assert(f.env.SetParadeVariant(4)) -- static float cancels all old motions
        local turns, spins = #f.turns, #f.spins
        for _ = 1, 4 do f.step() end
        assert(#f.turns == turns and #f.spins == spins, "unselected animation kept running")
    end
    assert(animated == 16)
    for name in pairs(exportedPieces) do assert(name == "center" or seen[name] or name:match("^parade"), name) end
end)

check("missing center or articulated child fails before starting animations", function()
    for _, missing in ipairs({"center", "Float2Sub9", "Float24Sub1"}) do
        local f = fixture(); f.map[missing] = nil
        local index = missing == "Float24Sub1" and 24 or 2
        assert(f.env.SetParadeVariant(index)); f.env.script.Create()
        assert(f.drivingVariant==nil)
        assert(#f.destroyed == 1 and next(f.visible) == nil)
    end
end)

check("rigid parade carriers stay civilian in every culture without changing military loadouts", function()
    local definitions = {
        [1] = {name="truck_arab6"}, [2] = {name="truck_arab7"}, [3] = {name="truck_arab8"},
        [4] = {name="truck_western0"}, [5] = {name="ground_truck_mg"},
    }
    for _, culture in ipairs({"arabic", "western", "asian", "international"}) do
        local cases = {1,2,3,4,5}
        for _, defID in ipairs(cases) do
            local registration, threads = 0, {}
            local function noop() end
            local env = {unitID=10, unitDefID=defID, script={}, Game={}, Cultures={international="international"},
                UnitDefs=definitions, UnitDefNames={policetruck={id=99}},
                include=function(path)
                    if path=="lib_truck_close_defense.lua" then return {hide=noop} end
                    return noop
                end, VFS={Include=dofile},
                getTruckLoadOutTypeTable=function() return {[5]=51} end,
                getNotTruckLoadableTypeTable=function() return {} end,
                getGameConfig=function() return {game={culture=culture}} end,
                getCultureUnitModelTypes=function(requested)
                    assert(requested=="international");return {[1]=1,[2]=2,[3]=3,[4]=4}
                end,
                getDeadGuyInTowTypeTable=function() return {} end,
                getPieceTableByNameGroups=function() return {} end,
                piece=function(name) return name == "center" and 1 or 2 end,
                assingCivilianTruckRegistration=function() registration=registration+1 end,
                Hide=noop, showAll=noop, showRandomPieceSubset=noop,
                StartThread=function(fn) assert(type(fn)=="function"); threads[#threads+1]=fn end,
                Spring={GetUnitTeam=function() return 0 end, GetGaiaTeamID=function() return 0 end,
                    GetUnitPieceMap=function() return {center=1,attachPoint=2} end, SetUnitNanoPieces=noop}}
            loadEnv("scripts/Truckscript.lua",env)
            env.script.Create()
            local loadoutThreads=0
            for _, fn in ipairs(threads) do if fn == env.loadLoadOutLoop then loadoutThreads=loadoutThreads+1 end end
            if defID == 5 then
                assert(loadoutThreads == 1 and registration == 0, culture .. ": military loadout changed")
            else
                assert(loadoutThreads == 0 and registration == 1, culture .. ": civilian carrier became military")
            end
        end
    end
end)

check("new payload definition inherits native transport properties and emissive atlas", function()
    local function lowerkeys(t)
        local result = {}; for k, v in pairs(t) do result[type(k) == "string" and k:lower() or k] = v end
        return result
    end
    local env = {lowerkeys = lowerkeys, VFS = {}}
    env.VFS.Include = function(path) return loadEnv(path, env) end
    local d = loadEnv("units/neutral/truckPayloadParade.lua", env).truckpayloadparade
    assert(d and d.objectname == catalog.modelName and d.script == "truckParadePayloadScript.lua")
    assert(d.cantbetransported == false and d.blocking == false and d.mass == 2020)
    assert(d.customparams.civilian_parade_payload and d.customparams.normaltex == "unittextures/house_asian_normal.dds")
    local material = dofile("objects3d/truckPayloadParade.dae.lua")
    assert(material.tex1 == "house_asian_diffuse.dds" and material.tex2 == "house_asian_selfilu_reflection.png")
end)

print("PASS: parade payload regression suite")

check('only the selected float emits, with one attached warm procession lamp',function()
    local f,emit=fixture(),{}
    f.env.GG.SetObjectiveRadiancePieceVisible=function(id,piece,visible,mode,preset)
        assert(id==5);emit[piece]=visible and {mode=mode,preset=preset} or nil
    end
    f.env.SetParadeVariant(1);f.env.script.Create()
    assert(emit[f.map.center].mode=='lamp' and emit[f.map.center].preset=='parade_procession')
    for _,name in ipairs(catalog.variants[1].pieces) do
        assert(emit[f.map[name]].mode=='material' and emit[f.map[name]].preset=='parade_float')
    end
    f.env.SetParadeVariant(24)
    for _,name in ipairs(catalog.variants[1].pieces) do assert(not emit[f.map[name]]) end
    for _,name in ipairs(catalog.variants[24].pieces) do assert(emit[f.map[name]].mode=='material') end
end)
