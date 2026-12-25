-- Tactical reliefs projected onto the orbital track. Coordinates are in the
-- same 96-unit frame as the embedded meshes, with +Y towards the antenna.
local vertex, color = gl.Vertex, gl.Color
local createList, deleteList, callList = gl.CreateList, gl.DeleteList, gl.CallList
local cos, sin, pi, sqrt = math.cos, math.sin, math.pi, math.sqrt

-- All contours are convex and counterclockwise. Offset each edge by the
-- same amount so the dark keyline survives against snow and bright roofs.
local function edge(p, i, j)
    local x,y = p[j]-p[i], p[j+1]-p[i+1]
    local inv = 1/sqrt(x*x+y*y)
    return y*inv,-x*inv
end

local function outline(p, width)
    local result, n = {}, #p
    local x,y = edge(p,n-1,1)
    for i=1,n,2 do
        local u,v = edge(p,i,i+2>n and 1 or i+2)
        local k = width / math.max(0.35, 1+x*u+y*v)
        result[i],result[i+1] = p[i]+(x+u)*k,p[i+1]+(y+v)*k
        x,y = u,v
    end
    return result
end

local function disc(x,y,r,n)
    local p = {}
    for i=0,n-1 do
        local a = 2*pi*i/n
        p[2*i+1],p[2*i+2] = x+r*cos(a),y+r*sin(a)
    end
    return p
end

local function face(p,z,c)
    color(c[1],c[2],c[3],c[4])
    for i=3,#p-2,2 do
        vertex(p[1],p[2],z)
        vertex(p[i],p[i+1],z)
        vertex(p[i+2],p[i+3],z)
    end
end

local function build(role, r, g, b)
    -- Compile once per livery. A broad team field, a pale identifying mark
    -- and open slots keep the profiles distinct even at tactical zoom.
    local function ink(white,alpha)
        return {r+(1-r)*white, g+(1-g)*white, b+(1-b)*white, alpha or 1}
    end
    local key = {0.014,0.038,0.067,0.97}
    local team, edgeLight, light = ink(0.16), ink(0.66), ink(0.94)
    local function plate(p,z)
        face(outline(p,2.4),z-0.8,key)
        face(p,z-0.4,edgeLight)
        face(outline(p,-1.45),z,team)
    end
    local function bar(x,y,w,h,z,c)
        face({x-w,y-h,x+w,y-h,x+w,y+h,x-w,y+h},z,c)
    end
    -- Soft local light, drawn with the emblem in the same list.
    for i=0,19 do
        local a,nextAngle = i*pi/10,(i+1)*pi/10
        color(team[1],team[2],team[3],0.37)
        vertex(0,0,-4)
        color(r,g,b,0)
        vertex(65*cos(a),42*sin(a),-4)
        vertex(65*cos(nextAngle),42*sin(nextAngle),-4)
    end
    bar(0,0,31,4.5,-3,key)
    bar(0,0,31,2.2,-2,light)
    for side=-1,1,2 do
        -- Two folding leaves with clipped outboard corners.
        local x = 34*side
        plate({x-14,-10,x-11,-13,x+11,-13,x+14,-10,x+14,10,x+11,13,x-11,13,x-14,10},0)
        bar(x,0,1.35,13,0.2,key)
    end
    if role=="scan" then
        plate({-10,-13,-6,-17,6,-17,10,-13,10,10,-10,10},1)
        bar(0,0,5,2.2,1.3,light)
        bar(0,30,3.8,8,1,key)
        bar(0,30,1.8,8,1.3,light)
        face(disc(0,38,5.6,12),1.5,key)
        face(disc(0,38,3.8,12),1.8,light)
        local dish = {-20,25,-17,19,-13,13,-9,11,9,11,13,13,17,19,20,25}
        face(outline(dish,2),2,key)
        face(dish,2.3,light)
    elseif role=="anti" then
        plate(disc(0,0,19,24),1)
        face(disc(0,0,12,24),1.4,key)
        face(disc(0,0,5.5,16),1.8,light)
        for side=-1,1,2 do
            bar(0,side*21,4,10,2,key)
            bar(0,side*21,2.1,8,2.3,light)
        end
    else
        -- Kinetic strike. A descending lance and swept fins.
        plate({-10,-4, -6,-10,6,-10,10,-4,10,14,6,18,-6,18,-10,14},1)
        bar(0,9,5,1.8,1.2,light)
        for side=-1,1,2 do
            local x=side*13
            local fin={x,-24,x-3.5,-7,x+3.5,-7}
            face(outline(fin,1.8),1.4,key)
            face(fin,1.7,edgeLight)
        end
        local rod={0,-39,5,-12,5,1,-5,1,-5,-12}
        face(outline(rod,2),2,key)
        face(rod,2.3,light)
    end
end

local function compile(role,r,g,b)
    gl.BeginEnd(GL.TRIANGLES,build,role,r,g,b)
end

local lists = {}
local M = {}
function M.Draw(role,team,r,g,b)
    local teams = lists[role]
    if not teams then teams = {}; lists[role] = teams end
    local entry = teams[team]
    if not entry or entry.r~=r or entry.g~=g or entry.b~=b then
        if entry and entry.id then deleteList(entry.id) end
        local id = createList and createList(compile,role,r,g,b)
        entry = {id=id,r=r,g=g,b=b}
        teams[team] = entry
    end
    if entry.id then callList(entry.id) else compile(role,r,g,b) end
end

function M.Shutdown()
    for _,teams in pairs(lists) do
        for _,entry in pairs(teams) do
            if entry.id then deleteList(entry.id) end
        end
    end
    lists = {}
end
return M
