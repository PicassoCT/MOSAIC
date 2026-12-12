-- Unsynced cosmetic grains. Only live, visible hologram pieces contribute;
-- clear weather exits before any camera, piece, wind or GL work.
local spGetUnitPieceInfo, spGetUnitPieceMatrix = Spring.GetUnitPieceInfo, Spring.GetUnitPieceMatrix
local spGetUnitTransformMatrix, spGetUnitDefID = Spring.GetUnitTransformMatrix, Spring.GetUnitDefID
local spGetCameraPosition, spGetCameraVectors = Spring.GetCameraPosition, Spring.GetCameraVectors
local spGetUnitPosition, spIsUnitInView = Spring.GetUnitPosition, Spring.IsUnitInView
local spGetWind, spGetGameSeconds = Spring.GetWind, Spring.GetGameSeconds
local glBeginEnd, glVertex, glTexCoord = gl.BeginEnd, gl.Vertex, gl.TexCoord
local glColor, glTexture, glBlending = gl.Color, gl.Texture, gl.Blending
local glDepthTest, glDepthMask = gl.DepthTest, gl.DepthMask
local mathMin, mathMax, mathSqrt, mathSin = math.min, math.max, math.sqrt, math.sin
local bounds={}
local function transform(m,x,y,z)
    return m[1]*x+m[5]*y+m[9]*z+m[13],
        m[2]*x+m[6]*y+m[10]*z+m[14],m[3]*x+m[7]*y+m[11]*z+m[15]
end
local function fraction(seed) return (seed*0.61803398875)%1 end
local function pieceBounds(id,piece)
    local def=spGetUnitDefID(id)
    bounds[def]=bounds[def] or {}
    if bounds[def][piece]==nil then
        local info=spGetUnitPieceInfo(id,piece)
        bounds[def][piece]=info and not info.isEmpty and info.min and info.max and info or false
    end
    return bounds[def][piece]
end
local function quad(p,right,up)
    local r,u=p.size,p.size
    glColor(p.color[1],p.color[2],p.color[3],p.alpha)
    glTexCoord(0,0);glVertex(p.x-right[1]*r-up[1]*u,p.y-right[2]*r-up[2]*u,p.z-right[3]*r-up[3]*u)
    glTexCoord(1,0);glVertex(p.x+right[1]*r-up[1]*u,p.y+right[2]*r-up[2]*u,p.z+right[3]*r-up[3]*u)
    glTexCoord(1,1);glVertex(p.x+right[1]*r+up[1]*u,p.y+right[2]*r+up[2]*u,p.z+right[3]*r+up[3]*u)
    glTexCoord(0,1);glVertex(p.x-right[1]*r+up[1]*u,p.y-right[2]*r+up[2]*u,p.z-right[3]*r+up[3]*u)
end
local colors={{0.35,0.8,1},{1,0.35,0.7},{1,0.75,0.3},{0.5,1,0.8}}
local M={}
function M.Draw(strength,units,visible)
    if not strength or strength<=0.01 or not next(units) then return 0 end
    local cx,cy,cz=spGetCameraPosition()
    local wx,_,wz=spGetWind()
    wx,wz=wx or 1,wz or 0
    local windLength=mathSqrt(wx*wx+wz*wz)
    if windLength<0.01 then wx,wz,windLength=1,0,1 end
    wx,wz=wx/windLength,wz/windLength
    local time=spGetGameSeconds()
    local particles={}
    for id,pieces in pairs(units) do
        if #particles>=768 then break end
        if visible(id) and spIsUnitInView(id) then
            local x,y,z=spGetUnitPosition(id)
            if x and (x-cx)^2+(y-cy)^2+(z-cz)^2<2500^2 then
                local unitMatrix={spGetUnitTransformMatrix(id)}
                local used=0
                if #unitMatrix==16 then
                    for _,piece in ipairs(pieces) do
                        if used>=4 or #particles>=768 then break end
                        local b=pieceBounds(id,piece)
                        if b then
                            local matrix={spGetUnitPieceMatrix(id,piece)}
                            if #matrix==16 then
                                used=used+1
                                local dx,dy,dz=b.max[1]-b.min[1],b.max[2]-b.min[2],b.max[3]-b.min[3]
                                local span=mathMin(180,mathMax(20,mathSqrt(dx*dx+dy*dy+dz*dz)))
                                local speed=35+mathMin(40,windLength*2)
                                for grain=1,16 do
                                    local seed=id*17+piece*31+grain*43
                                    local phase=(time*speed/(span*2)+fraction(seed))%1
                                    local lx=b.min[1]+dx*fraction(seed+7)
                                    local ly=b.min[2]+dy*fraction(seed+13)
                                    local lz=b.min[3]+dz*fraction(seed+23)
                                    local px,py,pz=transform(matrix,lx,ly,lz)
                                    px,py,pz=transform(unitMatrix,px,py,pz)
                                    local travel=(phase-0.5)*span*2
                                    particles[#particles+1]={x=px+wx*travel,y=py+mathSin(phase*6.28+seed)*2,
                                        z=pz+wz*travel,size=mathMin(2,mathMax(0.7,span*0.012)),
                                        alpha=strength*mathSin(phase*math.pi)^4*0.8,color=colors[(id+piece)%#colors+1]}
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if #particles==0 then return 0 end
    local camera=spGetCameraVectors()
    glDepthTest(true);glDepthMask(false)
    glBlending(GL.SRC_ALPHA,GL.ONE)
    glTexture("bitmaps/ProjectileTextures/glow.png")
    glBeginEnd(GL.QUADS,function()
        for _,p in ipairs(particles) do quad(p,camera.right,camera.up) end
    end)
    glTexture(false);glColor(1,1,1,1)
    glBlending(GL.SRC_ALPHA,GL.ONE_MINUS_SRC_ALPHA);glDepthMask(true);glDepthTest(false)
    return #particles
end
return M
