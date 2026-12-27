function gadget:GetInfo()
    return {name="Assembly cells", desc="Assemble military hardware from the platform up",
        author="MOSAIC contributors", license="GPL3", layer=0, enabled=true}
end
if gadgetHandler:IsSyncedCode() then return false end

-- Restrict by both producer and product. For example, a safehouse can make
-- turrets too, and the transported factory can also build walls and barricades.
local assemblyNames = {protagonassembly=true, antagonassembly=true, transportedassembly=true}
local machineNames = {
    air_copter_scoutlett=true, air_copter_antiarmor=true, air_copter_mg=true, air_copter_ssied=true,
    ground_walker_mg=true, ground_walker_drone=true, ground_walker_flame=true,
    ground_turret_mg=true, ground_turret_antiarmor=true, ground_turret_rocket=true,
    ground_turret_sniper=true, ground_turret_ssied=true, ground_turret_dronegrenade=true,
    ground_turret_mortar=true, ground_turret_cm_transport=true,
    ground_truck_assembly=true, ground_truck_mg=true, ground_truck_rocket=true,
    civilian_truck_mg=true, civilian_truck_mortar=true, civilian_truck_ssied=true,
}
local assemblies, machines = {}, {}
for name in pairs(assemblyNames) do
    local def = UnitDefNames[name]
    if def then assemblies[def.id] = true end
end
for name in pairs(machineNames) do
    local def = UnitDefNames[name]
    if def then machines[def.id] = true end
end

local spGetMask, spSetMask = Spring.GetUnitEngineDrawMask, Spring.SetUnitEngineDrawMask
local spGetDef, spBuilding = Spring.GetUnitDefID, Spring.GetUnitIsBeingBuilt
local spGetTeam, spTeamColor = Spring.GetUnitTeam, Spring.GetTeamColor
local spInView, spIcon = Spring.IsUnitInView, Spring.IsUnitIcon
local spCloaked, spNoDraw = Spring.GetUnitIsCloaked, Spring.GetUnitNoDraw
local spGetRules = Spring.GetUnitRulesParam
local spSpectating, spMyTeam = Spring.GetSpectatingState, Spring.GetMyTeamID
local glUniform, glMatrix, glTexture = gl.Uniform, gl.UniformMatrix, gl.Texture
local glPushMatrix, glPopMatrix = gl.PushMatrix, gl.PopMatrix
local glUnitMatrix, glUnitRaw = gl.UnitMultMatrix, gl.UnitRaw
local glGetMatrix, glGetSun = gl.GetMatrixData, gl.GetSun
local bitAnd, bitOr = math.bit_and, math.bit_or
local profiles, active, loc = {}, {}, {}
local shader, owner
local layers = 15

local function release(id)
    local item = active[id]
    if not item then return end
    active[id] = nil
    local mask = spGetMask(id)
    if mask then spSetMask(id, bitOr(mask, item.bits)) end
end

-- Imported bounds can be in authoring units (e.g. a 28-high turret has
-- a reported span of 1391). Project each part's box onto the model Y axis
-- once per design, after its script has posed it. Ignore off-model helpers.
local function measure(id, def)
    local low,high=math.huge,-math.huge
    for piece,name in ipairs(Spring.GetUnitPieceList(id) or {}) do
        local key=name:lower()
        if not key:find("^aimpiece") and not key:find("^firepiece") then
            local box=Spring.GetUnitPieceInfo(id,piece)
            if box and not box.isEmpty then
                local m={Spring.GetUnitPieceMatrix(id,piece)}
                if m[14] then
                    local a,b=m[14],m[14]
                    for axis=1,3 do
                        local scale=m[4*axis-2]
                        local u,v=scale*box.min[axis],scale*box.max[axis]
                        a,b=a+math.min(u,v),b+math.max(u,v)
                    end
                    low,high=math.min(low,a),math.max(high,b)
                end
            end
        end
    end
    if high<=low then return end
    local profile={low=low, scale=layers/(high-low),
        paint="%"..def..":0", material="%"..def..":1"}
    profiles[def]=profile
    return profile
end

local function track(id, def)
    if not owner or spGetTeam(id)~=owner or active[id] or not machines[def] or not spBuilding(id) then return end
    local profile=profiles[def] or measure(id,def)
    if not profile then return end
    local mask = spGetMask(id)
    if not mask or bitAnd(mask,1)==0 then return end
    -- Suppress the engine nanoframe, including its whole-model shadow and
    -- water passes. Preserve icon flags and restore only the bits we took.
    local bits = bitAnd(mask,63)
    spSetMask(id,mask-bits)
    if spGetMask(id)==mask-bits then active[id]={profile=profile, bits=bits} end
end

function gadget:UnitCreated(id, def, team, builder)
    if team==owner and builder and machines[def] and assemblies[spGetDef(builder)] then track(id,def) end
end
function gadget:UnitFinished(id) release(id) end
function gadget:UnitDestroyed(id) active[id]=nil end

function gadget:UnitTaken(id) release(id) end

-- Only a playing team owns this effect. Full-view spectators and allied
-- teams retain normal engine visibility, including any fog or cloak rules.
local function refreshOwner()
    local team = shader and not spSpectating() and spMyTeam() or nil
    if team==owner then return end
    for id in pairs(active) do release(id) end
    owner=team
    if not owner then return end
    -- Reattach after a reload or a change of player, without scanning the city.
    for def in pairs(assemblies) do
        for _,id in ipairs(Spring.GetTeamUnitsByDefs(owner,def) or {}) do
            local product=Spring.GetUnitIsBuilding(id)
            if product then track(product,spGetDef(product)) end
        end
    end
end

function gadget:PlayerChanged(player)
    if player==Spring.GetMyPlayerID() then refreshOwner() end
end

function gadget:Initialize()
    if not (gl.CreateShader and glUnitRaw and glUnitMatrix and glGetMatrix and spGetMask and spSetMask and bitAnd and bitOr) then
        return false
    end
    local path="luarules/gadgets/shaders/assemblyCells."
    shader=gl.CreateShader({
        vertex=VFS.LoadFile(path.."vert"), fragment=VFS.LoadFile(path.."frag"),
        uniformInt={diffuseTex=0, materialTex=1},
    })
    if not shader then
        Spring.Echo("[Assembly cells] Keeping engine construction rendering",gl.GetShaderLog())
        return false
    end
    for _,name in ipairs({"unitView","viewInverse","teamColor","sunDirection","diffuseLight","ambientLight","build"}) do
        loc[name]=gl.GetUniformLocation(shader,name)
    end
    refreshOwner()
end

function gadget:Shutdown()
    for id in pairs(active) do release(id) end
    if shader then gl.DeleteShader(shader) end
end

function gadget:DrawWorld()
    if not next(active) then return end
    if spSpectating() or spMyTeam()~=owner then refreshOwner(); return end
    local drawing=false
    for id,item in pairs(active) do
        local building,progress=spBuilding(id)
        if not building or not progress or progress>=1 or spGetTeam(id)~=owner then
            release(id)
        elseif progress>0 and spInView(id) and not spIcon(id) and not spNoDraw(id)
            and not spCloaked(id)
            and spGetRules(id,"raid_interior_hidden")~=1 then
            if not drawing then
                drawing=true
                gl.PushAttrib(GL.ALL_ATTRIB_BITS)
                gl.DepthTest(true)
                gl.DepthMask(true)
                gl.Blending(false)
                gl.Culling(false)
                gl.UseShader(shader)
                local r,g,b=spTeamColor(owner)
                glUniform(loc.teamColor,r,g,b)
                glMatrix(loc.viewInverse,"viewinverse")
                glUniform(loc.sunDirection,glGetSun("pos"))
                glUniform(loc.ambientLight,glGetSun("ambient","unit"))
                glUniform(loc.diffuseLight,glGetSun("diffuse","unit"))
            end
            local p=item.profile
            glUniform(loc.build,p.low,p.scale,progress,layers)
            glTexture(0,p.paint)
            glTexture(1,p.material)
            glPushMatrix()
            glUnitMatrix(id)
            glMatrix(loc.unitView,glGetMatrix(GL.MODELVIEW))
            glUnitRaw(id,true)
            glPopMatrix()
        end
    end
    if drawing then
        glTexture(1,false)
        glTexture(0,false)
        gl.UseShader(0)
        gl.PopAttrib()
    end
end
