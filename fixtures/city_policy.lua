-- Use the real pure policy while existing adapter fixtures mock engine APIs.
return function(env)
    local policyEnv = setmetatable({MOSAIC_CONFIG_ONLY=true,
        VFS={Include=dofile}}, {__index=_G})
    local chunk
    if setfenv then chunk=assert(loadfile('scripts/lib_mosaic.lua'));setfenv(chunk,policyEnv)
    else chunk=assert(loadfile('scripts/lib_mosaic.lua','t',policyEnv)) end
    local policy = chunk()
    for _, name in ipairs({'getCityRuinConfig','getCityGeography',
        'getCityRuinCandidateTypeTable','getCityHouseSpawnTypeTable'}) do
        env[name] = policy[name]
    end
    -- Supplemental countryside uses its real planner in adapter fixtures too.
    local originalInclude=env.VFS.Include
    env.VFS.Include=function(path,...)
        if path=='luarules/configs/city_rural_outskirts.lua'
            or path=='luarules/gadgets/include/city_rural_outskirts.lua' then return dofile(path) end
        return originalInclude(path,...)
    end
    env.getObjectiveTypes=env.getObjectiveTypes or function() return {} end
    return env
end
