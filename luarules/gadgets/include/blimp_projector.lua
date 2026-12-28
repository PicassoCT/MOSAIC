-- Only the neon renderer submits a display, after its visibility checks.
-- HoloCenter is one mesh with a lens at each end of its local Z axis.
local pieceInfo, pieceMatrix = Spring.GetUnitPieceInfo, Spring.GetUnitPieceMatrix
local unitMatrix, param = Spring.GetUnitTransformMatrix, Spring.GetUnitRulesParam
local min, max, sqrt = math.min, math.max, math.sqrt
local texCoord, vertex = gl.TexCoord, gl.Vertex
local adColors = VFS.Include("luarules/gadgets/include/blimp_ad_colors.lua")
local shader, style, tint, lens
local bounds, beams, count = {}, {}, 0
local M = {}

function M.Initialize()
    shader = gl.CreateShader({
        vertex = VFS.LoadFile("luarules/gadgets/shaders/hotelCard.vert"),
        fragment = VFS.LoadFile("luarules/gadgets/shaders/hotelCard.frag"),
        uniformInt = {sheet=0},
    })
    if shader then
        style = gl.GetUniformLocation(shader, "style")
        tint = gl.GetUniformLocation(shader, "projectorTint")
    else
        Spring.Echo("[Blimp projector]", gl.GetShaderLog())
    end
end

local function transform(x,y,z, a,b,c,_, d,e,f,_, g,h,i,_, tx,ty,tz)
    if tz then return a*x+d*y+g*z+tx, b*x+e*y+h*z+ty, c*x+f*y+i*z+tz end
end

local function getLens(id)
    if lens then return lens end
    local p = Spring.GetUnitPieceMap(id).HoloCenter
    local info = p and pieceInfo(id,p)
    if not info then return end
    local lo, hi = info.min, info.max
    local x,y = (lo[1]+hi[1])*.5, (lo[2]+hi[2])*.5
    -- Fixed to the hull. Cache the two model-space positions across all blimps.
    local ax,ay,az = transform(x,y,lo[3],pieceMatrix(id,p))
    local bx,by,bz = transform(x,y,hi[3],pieceMatrix(id,p))
    if ax and bx then lens = {ax,ay,az,bx,by,bz} end
    return lens
end

-- Cache local bounds by model. Helpers, limbs, coins and clock hands must
-- never take over the beam as they appear and disappear during animation.
local function artwork(id,p,def)
    local info = pieceInfo(id,p)
    if not info or info.isEmpty then return false end
    local name = info.name
    local index = name:match("^Add(%d+)$") or name:match("^PornoRama(%d+)$")
        or name:match("^buisness_holo(%d+)$")
    local main = index or name:match("^Joy%d") or name=="tigLil"
    local panel = name:match("^CasinoFlicker") or name:match("^BrothelFlicker") or name=="SlamPiece"
    if not main and not panel and name~="Clock" then return false end
    local lo,hi = info.min, info.max
    local palette = index and adColors[UnitDefs[def].name]
    local color = palette and palette[tonumber(index)]
    local span = max(hi[1]-lo[1], hi[2]-lo[2], hi[3]-lo[3])
    return {x=(lo[1]+hi[1])*.5, y=(lo[2]+hi[2])*.5, z=(lo[3]+hi[3])*.5,
        span=span, priority=main and 3 or panel and 2 or 1,
        color=color, hue=(name:match("^PornoRama") or name:match("^Joy") or name=="tigLil" or name:match("^Brothel")) and .87 or .1}
end

local function target(b, a,c,d,_, e,f,g,_, h,i,j,_, x,y,z)
    if not z then return end
    return a*b.x+e*b.y+h*b.z+x, c*b.x+f*b.y+i*b.z+y, d*b.x+g*b.y+j*b.z+z,
        b.span*sqrt(a*a+c*c+d*d)
end

local function candidate(slot, x,y,z, span,b,p)
    local beam = beams[slot]
    if not beam then beam = {}; beams[slot] = beam end
    if not beam.priority or b.priority>beam.priority or (b.priority==beam.priority
        and (span>beam.span or (span==beam.span and p<beam.piece))) then
        beam.x,beam.y,beam.z = x,y,z
        beam.color = b.color
        beam.span,beam.priority,beam.piece,beam.hue = span,b.priority,p,b.hue
    end
end

function M.Queue(id,def,pieces,distanceSq)
    if not shader or not pieces[1] or distanceSq>=3000^2 then return end
    local carrier = param(id,"blimp_carrier")
    if not carrier or param(carrier,"blimp_display")~=id then return end
    local l = getLens(carrier)
    if not l then return end
    local world, hull = {unitMatrix(id)}, {unitMatrix(carrier)}
    if not world[16] or not hull[16] then return end
    local ax,ay,az = transform(l[1],l[2],l[3],unpack(hull))
    local bx,by,bz = transform(l[4],l[5],l[6],unpack(hull))
    local dx,dy,dz = bx-ax,by-ay,bz-az
    local lengthSq = dx*dx+dy*dy+dz*dz
    local cache = bounds[def]
    if not cache then cache = {}; bounds[def] = cache end
    local first = count+1
    for _,p in ipairs(pieces) do
        if cache[p]==nil then cache[p] = artwork(id,p,def) end
        local b = cache[p]
        if b then
            local x,y,z,span = target(b,pieceMatrix(id,p))
            if x then
                x,y,z = transform(x,y,z,unpack(world))
                -- Choose the outward-facing lens even while the ship banks.
                local dot = (x-ax)*dx+(y-ay)*dy+(z-az)*dz
                if dot<0 then candidate(first,x,y,z,span,b,p)
                elseif dot>lengthSq then candidate(first+1,x,y,z,span,b,p) end
            end
        end
    end
    for slot=first,first+1 do
        local beam = beams[slot]
        if beam and beam.priority then
            if slot==first then beam.sx,beam.sy,beam.sz=ax,ay,az
            else beam.sx,beam.sy,beam.sz=bx,by,bz end
            beam.alpha = .56*min(1,(3000-sqrt(distanceSq))/900)
            count = count+1
            beams[slot],beams[count] = beams[count],beam
        end
    end
end

local function quad(b,x,y,z)
    texCoord(-1,-1); vertex(b.sx-x,b.sy-y,b.sz-z)
    texCoord( 1,-1); vertex(b.sx+x,b.sy+y,b.sz+z)
    texCoord( 1, 1); vertex(b.x+x,b.y+y,b.z+z)
    texCoord(-1, 1); vertex(b.x-x,b.y-y,b.z-z)
end

function M.Draw()
    if count==0 then return end
    local cx,cy,cz = Spring.GetCameraPosition()
    local t = Spring.GetGameSeconds()
    gl.PushAttrib(GL.ALL_ATTRIB_BITS)
    gl.DepthTest(true); gl.DepthMask(false); gl.Culling(false)
    gl.Blending(GL.ONE,GL.ONE_MINUS_SRC_ALPHA)
    gl.UseShader(shader)
    for n=1,count do
        local b = beams[n]
        local dx,dy,dz = b.x-b.sx,b.y-b.sy,b.z-b.sz
        local vx,vy,vz = cx-b.sx,cy-b.sy,cz-b.sz
        local x,y,z = dy*vz-dz*vy,dz*vx-dx*vz,dx*vy-dy*vx
        local norm = sqrt(x*x+y*y+z*z)
        local length = sqrt(dx*dx+dy*dy+dz*dz)
        if norm>.001 and length>1 then
            local scale = min(58,b.span*.36,length*.44)/norm
            if b.color then gl.Uniform(tint,b.color[1],b.color[2],b.color[3]) end
            gl.Uniform(style,b.alpha,t,b.hue,b.color and 2 or 1)
            gl.BeginEnd(GL.QUADS,quad,b,x*scale,y*scale,z*scale)
        end
        b.priority = nil
    end
    gl.UseShader(0)
    gl.PopAttrib()
    count = 0
end

function M.Shutdown()
    if shader then gl.DeleteShader(shader); shader = nil end
end
return M
