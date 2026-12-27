-- Close-up, depth-tested bloom for explicitly illuminated model pieces.
-- gl.UnitPiece ignores Show/Hide. Owners must stop the effect when hidden
-- or supply a pieceSource that returns the currently lit piece or nil.
-- A pieceSetSource shares the unit checks across many independently lit pieces.
local UnitPieceLight = {}
UnitPieceLight.__index = UnitPieceLight

function UnitPieceLight.GetInfo()
  return {
    name = "UnitPieceLight", backup = "", layer = 32,
    desc = "Close-up bloom on a model piece",
    fbo = true, shader = true, rtt = true, ctt = true, ms = 0,
  }
end

UnitPieceLight.Default = {
  layer = 32, life = math.huge, repeatEffect = true,
  worldspace = true, piecenum = 0, colormap = {{1,1,1,0}},
}

local spGetCameraPosition = Spring.GetCameraPosition
local spGetCameraDirection = Spring.GetCameraDirection
local spGetCameraFOV = Spring.GetCameraFOV
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPiecePosDir = Spring.GetUnitPiecePosDir
local spGetUnitPieceMatrix = Spring.GetUnitPieceMatrix
local spGetUnitDrawPosition = Spring.GetUnitDrawPosition or Spring.GetUnitPosition
local spGetUnitTeam, spGetTeamColor = Spring.GetUnitTeam, Spring.GetTeamColor
local glTranslate = gl.Translate
local spIsUnitIcon = Spring.IsUnitIcon
local spIsSphereInView = Spring.IsSphereInView
local spWorldToScreenCoords = Spring.WorldToScreenCoords
local spValidUnitID = Spring.ValidUnitID
local pairs = pairs
local ceil, floor, min, max = math.ceil, math.floor, math.min, math.max
local sqrt, tan, rad, abs = math.sqrt, math.tan, math.rad, math.abs
local glCulling, glScissor = gl.Culling, gl.Scissor
local glColor, glTexture, glTexRect = gl.Color, gl.Texture, gl.TexRect
local glPushMatrix, glPopMatrix = gl.PushMatrix, gl.PopMatrix
local glUnitMultMatrix, glUnitPieceMultMatrix = gl.UnitMultMatrix, gl.UnitPieceMultMatrix
local glUnitPiece, glRenderToTexture = gl.UnitPiece, gl.RenderToTexture
local glUniform, glUniformInt, glUseShader = gl.Uniform, gl.UniformInt, gl.UseShader

-- Match the projected scale of the civilian detail fade. Use the actual
-- emitter, since the parent unit may be far away (e.g. a circling plane).
local fadeStart, fadeWidth = 0.00055, 0.00060
local padding = 32 -- seven quarter-resolution taps plus filtering margin
local queue, count = {}, 0
local left, bottom, right, top
local targets, maskShader, blurShader, texelStep, useArtwork
local liveEffects, lastDraw = 0, 0

local function releaseTargets()
  if not targets then return end
  -- DeleteTexture owns both the texture and its attached FBO in Spring.
  for i = 1, #targets do gl.DeleteTexture(targets[i]) end
  targets = nil
end

function UnitPieceLight.Finalize()
  releaseTargets()
  if maskShader then gl.DeleteShader(maskShader) end
  if blurShader then gl.DeleteShader(blurShader) end
  maskShader, blurShader = nil, nil
end

local shaderFailed = false
local function ensureShaders()
  if shaderFailed then return false end
  if blurShader then return true end
  maskShader = gl.CreateShader({
    fragment = [[
      #version 150 compatibility
      uniform sampler2D sceneDepth;
      uniform sampler2D artwork;
      uniform sampler2D shading;
      uniform int useArtwork;
      void main() {
        ivec2 pixel = ivec2(gl_FragCoord.xy * 2.0);
        if (texelFetch(sceneDepth, pixel, 0).r < gl_FragCoord.z - 0.0005) discard;
        vec3 glow = gl_Color.rgb * gl_Color.a;
        if (useArtwork == 1) {
          // Bright ink emits its own colour. Keep dark print legible.
          vec3 ink = texture(artwork, gl_TexCoord[0].st).rgb;
          glow *= ink;
        } else if (useArtwork == 2) {
          // Holograms use diffuse alpha for team colour and shading alpha
          // for coverage. Transparent atlas pixels must not leave a halo.
          float coverage = texture(shading, gl_TexCoord[0].st).a;
          if (coverage <= 0.04) discard;
          vec4 ink = texture(artwork, gl_TexCoord[0].st);
          glow = mix(ink.rgb, gl_Color.rgb, ink.a) * gl_Color.a * coverage;
        }
        // Retain coverage through both blur passes to protect printed details.
        gl_FragColor = vec4(glow, useArtwork != 0 ? 0.85 : 0.0);
      }
    ]],
    uniformInt = {sceneDepth = 0, artwork = 1, shading = 2},
  })
  if maskShader then
    blurShader = gl.CreateShader({
      fragment = [[
        #version 150 compatibility
        uniform sampler2D source;
        uniform vec2 stepUV;
        vec3 pairAt(vec2 uv, float offset) {
          return texture(source, uv + stepUV * offset).rgb
               + texture(source, uv - stepUV * offset).rgb;
        }
        void main() {
          vec2 uv = gl_TexCoord[0].xy;
          // Adjacent weights of the 15-tap kernel share a linear sample.
          vec4 center = texture(source, uv);
          vec3 sum = center.rgb * 0.400
                   + pairAt(uv, 1.44725) * 0.673
                   + pairAt(uv, 3.37830) * 0.341
                   + pairAt(uv, 5.43902) * 0.123
                   + pairAt(uv, 7.00000) * 0.013;
          gl_FragColor = vec4(sum / 2.7, center.a);
        }
      ]],
      uniformInt = {source = 0},
    })
  end
  if not blurShader then
    print(PRIO_MAJOR, "LUPS UnitPieceLight shader error: " .. gl.GetShaderLog())
    UnitPieceLight.Finalize()
    shaderFailed = true
    return false
  end
  useArtwork = gl.GetUniformLocation(maskShader, "useArtwork")
  texelStep = gl.GetUniformLocation(blurShader, "stepUV")
  return true
end

local depthOptions = {format = 0x81A6, min_filter = GL.NEAREST, mag_filter = GL.NEAREST}
local colorOptions = {
  min_filter = GL.LINEAR, mag_filter = GL.LINEAR,
  wrap_s = GL.CLAMP_TO_BORDER, wrap_t = GL.CLAMP_TO_BORDER, fbo = true,
}

local function ensureTargets(w, h)
  if targets and targets.w == w and targets.h == h then return true end
  releaseTargets()
  targets = {w = w, h = h}
  for i = 1, 5 do
    local divisor = i == 1 and 1 or (i <= 3 and 2 or 4)
    local tex = gl.CreateTexture(w / divisor, h / divisor, i == 1 and depthOptions or colorOptions)
    if not tex then
      releaseTargets()
      return false
    end
    targets[i] = tex
  end
  return true
end

-- Keep the same allocation while pieces move within a size bucket.
local function crop(lo, hi, size)
  local length = min(ceil(size / 4) * 4, ceil((hi - lo) / 128) * 128)
  local start = max(0, min(floor(lo / 4), floor((size - length) / 4))) * 4
  return start, length
end

local function drawMask(x, y)
  gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
  gl.Viewport(-x / 2, -y / 2, ceil(vsx / 2), ceil(vsy / 2))
  gl.MatrixMode(GL.PROJECTION)
  gl.LoadMatrix("projection")
  gl.MatrixMode(GL.MODELVIEW)
  gl.LoadMatrix("view")
  local bound, shading
  for i = 1, count do
    local fx = queue[i]
    if fx.artwork ~= bound or fx.shading ~= shading then
      if fx.shading ~= shading then
        shading = fx.shading
        glTexture(2, shading or false)
      end
      bound = fx.artwork
      glTexture(1, bound or false)
      glUniformInt(useArtwork, shading and 2 or bound and 1 or 0)
    end
    glColor(fx.r, fx.g, fx.b, fx.a * fx.fade)
    glPushMatrix()
    if fx.translateOnly then
      glTranslate(fx.ox, fx.oy, fx.oz)
    else
      glUnitMultMatrix(fx.unit)
    end
    glUnitPieceMultMatrix(fx.unit, fx.piecenum)
    glUnitPiece(fx.unit, fx.piecenum)
    glPopMatrix()
  end
  if shading then glTexture(2, false) end
  if bound then
    glTexture(1, false)
    glUniformInt(useArtwork, 0)
  end
end

local function blur(source, temp, w, h)
  glTexture(source)
  glUniform(texelStep, 1 / w, 0)
  glRenderToTexture(temp, glTexRect, -1, 1, 1, -1)
  glTexture(temp)
  glUniform(texelStep, 0, 1 / h)
  glRenderToTexture(source, glTexRect, -1, 1, 1, -1)
end

local function drawBatch()
  local x, w = crop(left, right, vsx)
  local y, h = crop(bottom, top, vsy)
  if not ensureShaders() or not ensureTargets(w, h) then return end
  lastDraw = spGetGameFrame()
  local depth, half, halfTemp, quarter, quarterTemp = unpack(targets)
  -- Other particle layers can leave face culling or a scissor test enabled.
  -- Both faces of a panel and the full blur quads must reach the mask.
  glCulling(false)
  glScissor(false)
  gl.DepthTest(false)
  gl.DepthMask(false)
  gl.AlphaTest(false)
  gl.Blending(false)
  gl.CopyToTexture(depth, 0, 0, x + vpx, y + vpy, min(w, vsx - x), min(h, vsy - y))
  glTexture(depth)
  glUseShader(maskShader)
  glRenderToTexture(half, drawMask, x, y)
  glUseShader(0)
  glColor(1,1,1,1)
  glTexture(half)
  glRenderToTexture(quarter, glTexRect, -1, 1, 1, -1)
  glUseShader(blurShader)
  blur(half, halfTemp, w / 2, h / 2)
  blur(quarter, quarterTemp, w / 4, h / 4)
  glUseShader(0)

  -- Keep the halo bright outside the artwork and the lettering legible inside.
  -- Solid-colour effects have zero mask alpha and remain fully additive.
  gl.Blending(GL.ONE_MINUS_SRC_ALPHA, GL.ONE)
  gl.MatrixMode(GL.PROJECTION)
  glPushMatrix()
  gl.LoadIdentity()
  gl.MatrixMode(GL.MODELVIEW)
  glPushMatrix()
  gl.LoadIdentity()
  local x1, y1 = 2*x/vsx - 1, 2*y/vsy - 1
  local x2, y2 = 2*(x+w)/vsx - 1, 2*(y+h)/vsy - 1
  glTexture(half)
  glTexRect(x1, y2, x2, y1)
  glTexture(quarter)
  glTexRect(x1, y2, x2, y1)
  glPopMatrix()
  gl.MatrixMode(GL.PROJECTION)
  glPopMatrix()
  gl.MatrixMode(GL.MODELVIEW)
  glTexture(false)
end

function UnitPieceLight.BeginDraw()
  left, bottom, right, top = vsx, vsy, 0, 0
end

local function queuePiece(self)
  local x, y = spWorldToScreenCoords(self.x, self.y, self.z)
  -- Perspective magnifies the side of the sphere nearest the camera.
  local offset = max(abs(x - vsx/2), abs(y - vsy/2))
  local radius = self.near > 0 and ceil((self.focal*vsy + offset) * self.radius / self.near) or max(vsx,vsy)
  radius = radius + padding
  if x + radius <= 0 or y + radius <= 0 or x - radius >= vsx or y - radius >= vsy then return end
  left, bottom = min(left, x-radius), min(bottom, y-radius)
  right, top = max(right, x+radius), max(top, y+radius)
  count = count + 1
  queue[count] = self
end

function UnitPieceLight:Draw()
  -- The renderer can switch to a strategic icon after the visibility pass.
  if spIsUnitIcon(self.unit) then return end
  if self.members then
    for i = 1, self.visibleCount do queuePiece(self.visiblePieces[i]) end
  else
    queuePiece(self)
  end
end

function UnitPieceLight.EndDraw()
  if count == 0 then return end
  gl.PushAttrib()
  drawBatch()
  gl.PopAttrib()
  for i = 1, count do queue[i] = nil end
  count = 0
end

local function visiblePiece(self, focal, cx, cy, cz, fx, fy, fz)
  local x, y, z
  if self.translateOnly then
    -- gfx_iconalphadraw draws these in model space without unit yaw. Use
    -- the same animated matrix for the crop, including off-centre pieces.
    local a,b,c,_, d,e,f,_, g,h,i,_, tx,ty,tz = spGetUnitPieceMatrix(self.unit, self.piecenum)
    if not a then return false end
    x = self.ox + tx + a*self.mx + d*self.my + g*self.mz
    y = self.oy + ty + b*self.mx + e*self.my + h*self.mz
    z = self.oz + tz + c*self.mx + f*self.my + i*self.mz
  else
    x, y, z = spGetUnitPiecePosDir(self.unit, self.piecenum)
  end
  if not x then return false end
  local dx, dy, dz = x-cx, y-cy, z-cz
  local distanceSq = dx*dx + dy*dy + dz*dz
  if distanceSq * fadeStart * fadeStart >= focal * focal then return false end
  if not spIsSphereInView(x, y, z, self.radius) then return false end
  local t = min(1, (focal / sqrt(max(distanceSq, 1)) - fadeStart) / fadeWidth)
  self.fade = t*t*(3 - 2*t)
  self.x, self.y, self.z = x, y, z
  self.focal = focal
  self.near = dx*fx + dy*fy + dz*fz - self.radius
  return true
end

-- Live handles keep their shared owner alive. No unit IDs survive permanently.
local owners = setmetatable({}, {__mode="v"})
local cameraPass, cx, cy, cz, fx, fy, fz, focal, fadeDistance

function UnitPieceLight:InViewRange(pass)
  if shaderFailed or self.a <= 0 then return false end
  local owner = self.owner
  if not pass or owner.pass ~= pass then
    owner.pass, owner.distanceSq, owner.visible = pass, nil, nil
  end
  if not pass or cameraPass ~= pass then
    cameraPass = pass
    cx, cy, cz = spGetCameraPosition()
    fx, fy, fz = spGetCameraDirection()
    focal = 0.5 / tan(rad(spGetCameraFOV()) * 0.5)
    fadeDistance = focal / fadeStart
  end

  -- Only mounted lamps opt in. If the nearest possible emitter has already
  -- faded to zero, skip script queries and animated mesh transforms entirely.
  -- Unbounded emitters (airport navigation, rocket plumes) use their own pose.
  if self.maxPieceOffset and spGetUnitDrawPosition then
    if not owner.distanceSq then
      local x, y, z = spGetUnitDrawPosition(self.unit)
      if x then
        local dx, dy, dz = x-cx, y-cy, z-cz
        owner.distanceSq = dx*dx + dy*dy + dz*dz
      end
    end
    local limit = fadeDistance + self.maxPieceOffset
    if owner.distanceSq and owner.distanceSq >= limit*limit then return false end
  end
  if owner.visible == nil then
    owner.visible = not spIsUnitIcon(self.unit) and GetUnitLosState(self.unit)
  end
  if not owner.visible then return false end
  self.rangePass = pass
  return true
end

function UnitPieceLight:Visible(pass)
  -- LUPS normally preflights the range before reading unit health. Direct
  -- calls without a visibility pass must always sample the current camera.
  if (not pass or self.rangePass ~= pass) and not self:InViewRange(pass) then return false end
  local active
  if self.pieceSetSource then
    active = self.pieceSetSource(self.unit)
    if not active then return false end
  elseif self.pieceSource then
    local piece = self.pieceSource(self.unit, self.piecenum)
    if not piece or piece < 0 then return false end
    if piece ~= self.piecenum and not self:SetPiece(piece) then return false end
  end
  if not active then return visiblePiece(self, focal, cx, cy, cz, fx, fy, fz) end

  -- Only visit live emitters. Cache geometry once, but project each lamp at
  -- its own position, including moving pieces far from the unit origin.
  local ox, oy, oz
  if self.translateOnly then
    ox, oy, oz = spGetUnitDrawPosition(self.unit)
    if not ox then return false end
  end
  if self.shading or self.teamTint then
    local team = spGetUnitTeam(self.unit)
    if not team then return false end
    self.r, self.g, self.b = spGetTeamColor(team)
  end
  local frame, n = spGetGameFrame(), 0
  for piece, record in pairs(active) do
    local strength, tint = self.pieceStyle(piece, record, frame)
    if strength and strength > 0 then
      local member = self.members[piece]
      if member == nil then
        member = {unit=self.unit, translateOnly=self.translateOnly, shading=self.shading}
        if not UnitPieceLight.SetPiece(member, piece) then member = false end
        self.members[piece] = member
      end
      if member and self.translateOnly then member.ox, member.oy, member.oz = ox, oy, oz end
      if member and visiblePiece(member, focal, cx, cy, cz, fx, fy, fz) then
        member.a = self.a * strength
        if tint then
          member.r, member.g, member.b = tint[1], tint[2], tint[3]
          member.artwork = nil
        else
          member.r, member.g, member.b = self.r, self.g, self.b
          member.artwork = self.artwork
        end
        n = n + 1
        self.visiblePieces[n] = member
      end
    end
  end
  self.visibleCount = n
  return n > 0
end

function UnitPieceLight:Update(frames)
  if not spValidUnitID(self.unit) then
    RemoveParticles(self.id)
    return
  end
  if targets and spGetGameFrame() - lastDraw > 30 then releaseTargets() end
  if #self.colormap > 1 then
    self.life = self.life + frames / self.clife
    self.r, self.g, self.b, self.a = GetColor(self.colormap, self.life)
  end
end

function UnitPieceLight:ReInitialize()
  self.life = 0
  self.dieGameFrame = self.dieGameFrame + self.clife
  self.r, self.g, self.b, self.a = GetColor(self.colormap, 0)
end

-- GetUnitPiecePosDir returns a vertex. Bound the full diagonal from that
-- vertex, accounting for the model's inherited scale once at creation.
local function pieceRadius(unit, piece, low, high)
  local ax,ay,az,_, bx,by,bz,_, cx,cy,cz = spGetUnitPieceMatrix(unit, piece)
  local w, h, d = high[1]-low[1], high[2]-low[2], high[3]-low[3]
  return sqrt(w*w*(ax*ax + ay*ay + az*az)
            + h*h*(bx*bx + by*by + bz*bz)
            + d*d*(cx*cx + cy*cy + cz*cz))
end

function UnitPieceLight:SetPiece(piece)
  local info = Spring.GetUnitPieceInfo(self.unit, piece)
  if not info or info.isEmpty then return false end
  self.piecenum = piece
  if self.translateOnly then
    local lo, hi = info.min, info.max
    self.mx, self.my, self.mz = (lo[1]+hi[1])/2, (lo[2]+hi[2])/2, (lo[3]+hi[3])/2
  end
  self.radius = self.fixedRadius or pieceRadius(self.unit, piece, info.min, info.max)
  return true
end

function UnitPieceLight.Create(options)
  local fx = setmetatable(MergeTable(options, UnitPieceLight.Default), UnitPieceLight)
  if not fx.unit or fx.life <= 0 then return false end
  fx.fixedRadius = options.radius
  if fx.pieceSetSource then
    fx.members, fx.visiblePieces, fx.visibleCount = {}, {}, 0
  elseif fx.pieceSource and not options.piecenum then
    -- Screen slots can register before the script chooses its first ad.
    fx.piecenum = nil
  elseif not fx:SetPiece(fx.piecenum) then
    return false
  end
  fx.owner = owners[fx.unit] or {}
  owners[fx.unit] = fx.owner
  fx.alwaysVisible = false
  fx.clife, fx.life = fx.life, 0
  fx.dieGameFrame = spGetGameFrame() + fx.clife
  fx.r, fx.g, fx.b, fx.a = GetColor(fx.colormap, 0)
  liveEffects = liveEffects + 1
  return fx
end

function UnitPieceLight:Destroy()
  liveEffects = liveEffects - 1
  if liveEffects == 0 then releaseTargets() end
end

return UnitPieceLight
