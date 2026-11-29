-- Geometry and kinematics for the existing gCScrapHeap rig. No engine calls in
-- the clearance/IK hot paths; static bounds are cached once by the unit script.
local M = {}
M.profile = {
    radius = 58, clearance = 3, height = 85,
    travelStep = 8, maxAdvance = 150, travelSpeed = 7,
    reach = {42, 48, 54, 60, 66}, digHeightLimit = 32,
}
local pi, sqrt, sin, cos = math.pi, math.sqrt, math.sin, math.cos
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function atan2(y, x)
    if math.atan2 then return math.atan2(y, x) end
    if x > 0 then return math.atan(y / x) end
    if x < 0 then return math.atan(y / x) + (y >= 0 and pi or -pi) end
    return y >= 0 and pi / 2 or -pi / 2
end
M.atan2 = atan2

function M.geometry(infos, visible)
    local positions, machine, sinking = {}, {}, {}
    local function resolve(name)
        if positions[name] then return positions[name] end
        local info = infos[name]
        if not info or not info.offset then return nil end
        local parent = infos[info.parent] and resolve(info.parent) or {0, 0, 0}
        if not parent then return nil end
        positions[name] = {parent[1]+info.offset[1], parent[2]+info.offset[2], parent[3]+info.offset[3]}
        machine[name] = name == 'excavatorcenter' or machine[info.parent] == true
        sinking[name] = name == 'center' or sinking[info.parent] == true
        return positions[name]
    end
    local names = {}; for name in pairs(infos) do names[#names+1] = name end
    table.sort(names)
    local boxes, bounds = {}, {minX=math.huge,maxX=-math.huge,minZ=math.huge,maxZ=-math.huge}
    for _, name in ipairs(names) do
        local p, info = resolve(name), infos[name]
        if not p then return nil end -- no unvalidated route through unknown geometry
        if not machine[name] and not info.isEmpty and visible[name] ~= false then
            if not info.min or not info.max then return nil end
            local b = {name=name, minX=p[1]+info.min[1], maxX=p[1]+info.max[1],
                minY=p[2]+info.min[2], maxY=p[2]+info.max[2],
                minZ=p[3]+info.min[3], maxZ=p[3]+info.max[3], sinking=sinking[name]}
            boxes[#boxes+1] = b
            bounds.minX=math.min(bounds.minX,b.minX); bounds.maxX=math.max(bounds.maxX,b.maxX)
            bounds.minZ=math.min(bounds.minZ,b.minZ); bounds.maxZ=math.max(bounds.maxZ,b.maxZ)
        end
    end
    if #boxes == 0 or not positions.Base or not infos.Base.min then return nil end
    return {boxes=boxes,bounds=bounds,positions=positions,infos=infos,
        trackBottom=positions.Base[2]+infos.Base.min[2]}
end

local function segmentBox(ax, az, bx, bz, box, radius)
    local t0, t1 = 0, 1
    local function clip(a, d, lo, hi)
        if math.abs(d)<1e-9 then return a>=lo and a<=hi end
        local enter, leave=(lo-a)/d,(hi-a)/d
        if enter>leave then enter,leave=leave,enter end
        t0=math.max(t0,enter);t1=math.min(t1,leave)
        return t0<=t1
    end
    return clip(ax,bx-ax,box.minX-radius,box.maxX+radius)
       and clip(az,bz-az,box.minZ-radius,box.maxZ+radius)
end

-- Test the entire swept footprint, not only the destination or the centre.
-- Sinking geometry only gets less obstructive after a route has been approved.
function M.pathClear(g, ax, az, bx, bz, ground, sink)
    local radius=M.profile.radius+M.profile.clearance
    for _, b in ipairs(g.boxes) do
        local drop=b.sinking and sink or 0
        if b.maxY-drop > ground+0.5 and b.minY-drop < ground+M.profile.height
            and segmentBox(ax,az,bx,bz,b,radius) then return false,b.name end
    end
    return true
end

function M.surfaceHeight(g, x, z, ground, sink)
    local height, debris = ground, false
    for _, b in ipairs(g.boxes) do
        if x>=b.minX and x<=b.maxX and z>=b.minZ and z<=b.maxZ then
            local top=b.maxY-(b.sinking and sink or 0)
            if top>height then height=top;debris=true end
        end
    end
    return height,debris
end

function M.parkingSites(g)
    local b=g.bounds; local pad=M.profile.radius+M.profile.clearance+12
    local cx,cz=(b.minX+b.maxX)/2,(b.minZ+b.maxZ)/2
    local sites = {}
    -- Multiple lanes expose low debris around the tall central building pieces.
    for _,fraction in ipairs({0,-0.65,0.65,-0.9,0.9}) do
        local x=cx+(b.maxX-b.minX)*fraction/2
        local z=cz+(b.maxZ-b.minZ)*fraction/2
        sites[#sites+1]={x=b.maxX+pad,z=z,dx=-1,dz=0,yaw=-pi/2}
        sites[#sites+1]={x=b.minX-pad,z=z,dx=1,dz=0,yaw=pi/2}
        sites[#sites+1]={x=x,z=b.minZ-pad,dx=0,dz=1,yaw=0}
        sites[#sites+1]={x=x,z=b.maxZ+pad,dx=0,dz=-1,yaw=pi}
    end
    return sites
end

-- Solve in the model Y/Z plane, then negate for Spring's script rotation.
-- S3DModelPiece::ComposeTransform applies RotateEulerYXZ(-scriptRotation).
-- Keep the authored rest angles; the lower arm starts pointing down, not forward.
function M.solveArm(g, reach, height, bucketAngle)
    local a=g.infos.ExArmLow.offset;local b=g.infos.Shovell.offset
    local l1=sqrt(a[2]^2+a[3]^2);local l2=sqrt(b[2]^2+b[3]^2)
    local distance=sqrt(reach^2+height^2)
    if distance<math.abs(l1-l2)+1 or distance>l1+l2-1 then return nil end
    local elbow=-math.acos(clamp((distance^2-l1^2-l2^2)/(2*l1*l2),-1,1))
    local shoulder=atan2(height,reach)-atan2(l2*sin(elbow),l1+l2*cos(elbow))
    local boom=shoulder-atan2(a[2],a[3])
    local stick=elbow+atan2(a[2],a[3])-atan2(b[2],b[3])
    if boom < math.rad(-45) or boom > math.rad(75)
        or stick < math.rad(-65) or stick > math.rad(95) then return nil end
    return {boom=-boom,stick=-stick,bucket=-(bucketAngle-boom-stick)}
end

function M.bucketBottom(g, angle)
    local b=g.infos.Shovell;local c,s=cos(angle),sin(angle)
    return c*(c>=0 and b.min[2] or b.max[2])+s*(s>=0 and b.min[3] or b.max[3])
end
return M
