-- disable for intel cards (else it will render solid dark screen)
if Platform ~= nil and Platform.gpuVendor == 'Intel' then
	Spring.Echo("GUIShader: Intel hardware is not supported - not even by intel. Some projects need sepuku.")
    return
end

function widget:GetInfo()
  return {
    name      = "GUI Shader",
    desc      = "Blurs the 3D-world under several other widgets UI elements.",
    author    = "Floris (original blurapi widget by: jK)",
    date      = "17 february 2015",
    license   = "GNU GPL, v2 or later",
    layer     = -99999999,
    enabled   = true  --  loaded by default?
  }
end

--------------------------------------------------------------------------------
-------------------------------------------------------------------

local defaultBlurIntensity = 0.002

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--hardware capability

local canRTT    = (gl.RenderToTexture ~= nil)
local canCTT    = (gl.CopyToTexture ~= nil)
local canShader = (gl.CreateShader ~= nil)
local pipeline  = VFS.Include("luaui/widgets_mosaic/include/fbo_pipeline.lua").New()

local glTexture = gl.Texture
local glCopyToTexture = gl.CopyToTexture
local glTexRect = gl.TexRect
local glUniform = gl.Uniform
local glUseShader = gl.UseShader
local glBlending = gl.Blending
local glColor = gl.Color
local glCallList = gl.CallList
local glRect = gl.Rect
local spGetViewGeometry = Spring.GetViewGeometry
local spIsGUIHidden = Spring.IsGUIHidden

local NON_POWER_OF_TWO = gl.HasExtension("GL_ARB_texture_non_power_of_two")

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
local renderDlists = {}
local deleteDlistQueue = {}
local blurShader, intensityLoc
local screencopy
local blurtex
local blurtex2
local stenciltex
local stenciltexScreen
local screenBlur = false

local blurIntensity = defaultBlurIntensity
local guishaderRects = {}
local guishaderDlists = {}
local guishaderScreenRects = {}
local guishaderScreenDlists = {}
local updateStencilTexture = false
local updateStencilTextureScreen = false

local vsx, vsy = widgetHandler:GetViewSizes()
local blurOptions = {wrap_s = GL.CLAMP, wrap_t = GL.CLAMP}
local stencilOptions = {
  min_filter = GL.NEAREST, mag_filter = GL.NEAREST,
  wrap_s = GL.CLAMP, wrap_t = GL.CLAMP,
}

local function releaseTextures()
  pipeline:Delete(blurtex)
  pipeline:Delete(blurtex2)
  pipeline:Delete(stenciltex)
  pipeline:Delete(stenciltexScreen)
  if screencopy then gl.DeleteTexture(screencopy) end
  blurtex, blurtex2, stenciltex, stenciltexScreen, screencopy = nil, nil, nil, nil, nil
end

function widget:ViewResize(viewSizeX, viewSizeY)
  if vsx == viewSizeX and vsy == viewSizeY then return end
  vsx, vsy = viewSizeX, viewSizeY
  releaseTextures()
  updateStencilTexture, updateStencilTextureScreen = true, true
end

function widget:UpdateCallIns()
  self.DrawScreenEffects = self.DrawScreenEffectsBlur
  widgetHandler:UpdateCallIn("DrawScreenEffects")
end

-- Keep independent world and UI masks. Only the two scratch targets can be
-- reused across these call-ins, as the scene changes between them.
local function ensureTargets(world)
  if not blurtex then
    blurtex = pipeline:Texture(vsx, vsy, blurOptions)
    blurtex2 = pipeline:Texture(vsx, vsy, blurOptions)
  end
  local mask
  if world then
    stenciltex = stenciltex or pipeline:Texture(vsx, vsy, stencilOptions)
    mask = stenciltex
  else
    stenciltexScreen = stenciltexScreen or pipeline:Texture(vsx, vsy, stencilOptions)
    mask = stenciltexScreen
  end
  if not pipeline.optimized and not screencopy then
    screencopy = gl.CreateTexture(vsx, vsy, {min_filter = GL.NEAREST, mag_filter = GL.NEAREST})
  end
  if not blurtex or not blurtex2 or not mask or (not pipeline.optimized and not screencopy) then
    releaseTextures()
    Spring.Log(widget:GetInfo().name, LOG.ERROR, "guishader api: texture error")
    widgetHandler:RemoveWidget(widget)
    return nil
  end
  return mask
end

local function drawStencil(world)
  gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
  gl.PushMatrix()
  gl.Translate(-1, -1, 0)
  gl.Scale(2 / vsx, 2 / vsy, 0)
  if not world and screenBlur then
    glRect(0, 0, vsx, vsy)
  else
    local rects = world and guishaderRects or guishaderScreenRects
    local dlists = world and guishaderDlists or guishaderScreenDlists
    for _, rect in pairs(rects) do
      glRect(rect[1], rect[2], rect[3], rect[4])
    end
    for _, dlist in pairs(dlists) do
      glCallList(dlist)
    end
  end
  gl.PopMatrix()
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local function CheckHardware()
  if (not canCTT) then
    Spring.Echo("guishader api: your hardware is missing the necessary CopyToTexture feature")
    widgetHandler:RemoveWidget(self)
    return false
  end

  if not canRTT and not pipeline.optimized then
    Spring.Echo("guishader api: your hardware is missing the necessary RenderToTexture feature")
    widgetHandler:RemoveWidget(self)
    return false
  end

  if (not canShader) then
    Spring.Echo("guishader api: your hardware does not support shaders, OR: change springsettings: \"enable lua shaders\" ")
    widgetHandler:RemoveWidget(self)
    return false
  end

  if (not NON_POWER_OF_TWO) then
    Spring.Echo("guishader api: your hardware does not non-2^n-textures")
    widgetHandler:RemoveWidget(self)
    return false
  end

  --if Platform ~= nil then
  --   if Platform.gpuVendor == 'Intel' then
  --       widgetHandler:RemoveWidget(self)
  --       Spring.SendCommands("luaui disablewidget GUI Shader")
  --       return false
  --   end
  --end
  return true
end


function widget:Initialize()
  Spring.Echo("GuiShader:Starting gfx_guishader")
  if (not CheckHardware()) then return false end
  
  if not CreateShaders() then return false end

  self:UpdateCallIns()
  
  WG['guishader'] = {}
  WG['guishader'].InsertDlist = function(dlist,name)
      guishaderDlists[name] = dlist
      updateStencilTexture = true
  end
  WG['guishader'].RemoveDlist = function(name)
      local found = false
      if guishaderDlists[name] ~= nil then
          found = true
      end
      guishaderDlists[name] = nil
      updateStencilTexture = true
      return found
  end
  WG['guishader'].DeleteDlist = function(name)
      local found = false
      if guishaderDlists[name] ~= nil then
          found = true
          deleteDlistQueue[name] = guishaderDlists[name]
      end
      return found
  end
  WG['guishader'].InsertRect = function(left,top,right,bottom,name)
      guishaderRects[name] = {left,top,right,bottom}
      updateStencilTexture = true
  end
  WG['guishader'].RemoveRect = function(name)
      local found = false
      if guishaderRects[name] ~= nil then
          found = true
      end
      guishaderRects[name] = nil
      updateStencilTexture = true
      return found
  end
  WG['guishader'].InsertScreenDlist = function(dlist,name)
      guishaderScreenDlists[name] = dlist
      updateStencilTextureScreen = true
  end
  WG['guishader'].RemoveScreenDlist = function(name)
      local found = false
      if guishaderScreenDlists[name] ~= nil then
          found = true
      end
      guishaderScreenDlists[name] = nil
      updateStencilTextureScreen = true
      return found
  end
  WG['guishader'].DeleteScreenDlist = function(name)
      local found = false
      if guishaderScreenDlists[name] ~= nil then
          found = true
          deleteDlistQueue[name] = guishaderScreenDlists[name]
      end
      return found
  end
  WG['guishader'].InsertScreenRect = function(left,top,right,bottom,name)
      guishaderScreenRects[name] = {left,top,right,bottom}
      updateStencilTextureScreen = true
  end
  WG['guishader'].RemoveScreenRect = function(name)
      local found = false
      if guishaderScreenRects[name] ~= nil then
          found = true
      end
      guishaderScreenRects[name] = nil
      updateStencilTextureScreen = true
      return found
  end
  WG['guishader'].getBlurDefault = function()
  	return defaultBlurIntensity
  end
  WG['guishader'].getBlurIntensity = function()
  	return blurIntensity
  end
  WG['guishader'].setBlurIntensity = function(value)
  	if value == nil then value = defaultBlurIntensity end
  	blurIntensity = value
  end

  WG['guishader'].setScreenBlur = function(value)
    updateStencilTextureScreen = true
  	screenBlur = value
  end
  WG['guishader'].getScreenBlur = function(value)
  	return screenBlur
  end

  -- will let it draw a given dlist to be rendered on top of screenblur
  WG['guishader'].insertRenderDlist = function(value)
      renderDlists[value] = true
  end
  WG['guishader'].removeRenderDlist = function(value)
      if renderDlists[value] then
          renderDlists[value] = nil
      end
  end

  widgetHandler:RegisterGlobal('GuishaderInsertRect', WG['guishader'].InsertRect)
  widgetHandler:RegisterGlobal('GuishaderRemoveRect', WG['guishader'].RemoveRect)
  Spring.Echo("GuiShader: Completed loading")
end


function CreateShaders()

  if (blurShader) then
    gl.DeleteShader(blurShader or 0)
  end
  
  -- create blur shaders
  blurShader = gl.CreateShader({
    fragment = [[
		#version 150 compatibility
        uniform sampler2D tex2;
        uniform sampler2D tex0;
        uniform float intensity;

        void main(void)
        {
            vec2 texCoord = vec2(gl_TextureMatrix[0] * gl_TexCoord[0]);
            float stencil = texture2D(tex2, texCoord).a;
            if (stencil<0.01)
            {
                gl_FragColor = texture2D(tex0, texCoord);
                return;
            }
            gl_FragColor = vec4(0.0,0.0,0.0,1.0);

            float sum = 0.0;
            for (int i = -1; i <= 1; ++i)
                for (int j = -1; j <= 1; ++j) {
                    vec2 samplingCoords = texCoord + vec2(i, j) * intensity;
                    float samplingCoordsOk = float( all( greaterThanEqual(samplingCoords, vec2(0.0)) ) && all( lessThanEqual(samplingCoords, vec2(1.0)) ) );
                    gl_FragColor.rgb += texture2D(tex0, samplingCoords).rgb * samplingCoordsOk;
                    sum += samplingCoordsOk;
            }
            gl_FragColor.rgb /= sum;
        }
    ]],

    uniformInt = {
      tex0 = 0,
      tex2 = 2,
    },
    uniformFloat = {
      intensity = blurIntensity,
    }
  })
	
  if (blurShader == nil) then
    Spring.Log(widget:GetInfo().name, LOG.ERROR, "guishader blurShader: shader error: "..gl.GetShaderLog())
    widgetHandler:RemoveWidget(self)
    return false
  end

  intensityLoc = gl.GetUniformLocation(blurShader, "intensity")
  return true
end

function widget:Shutdown()
  releaseTextures()
  if blurShader then gl.DeleteShader(blurShader) end
  blurShader = nil
  WG['guishader'] = nil
end

local function drawSample(source)
  glTexture(0, source)
  glTexRect(-1, 1, 1, -1)
end

local function blurPasses(pass, secondPair)
  glUniform(intensityLoc, screenBlur and math.max(blurIntensity, 0.0015) or blurIntensity)
  pass(blurtex2, drawSample, blurtex)
  if secondPair then
    pass(blurtex, drawSample, blurtex2)
    glUniform(intensityLoc, blurIntensity * 0.5)
    pass(blurtex2, drawSample, blurtex)
  end
  if not pipeline.optimized then
    pass(blurtex, drawSample, blurtex2)
  end
end

local function drawBlur(world)
  local width, height, x, y = spGetViewGeometry()
  if width < 1 or height < 1 then return end
  if width ~= vsx or height ~= vsy then widget:ViewResize(width, height) end
  local mask = ensureTargets(world)
  if not mask then return end

  glTexture(0, false)
  glColor(1, 1, 1, 1)
  glBlending(false)
  if world and updateStencilTexture then
    pipeline:Draw(mask, drawStencil, true)
    updateStencilTexture = false
  elseif not world and updateStencilTextureScreen then
    pipeline:Draw(mask, drawStencil, false)
    updateStencilTextureScreen = false
  end

  if pipeline.optimized then
    glCopyToTexture(blurtex, 0, 0, x, y, vsx, vsy)
  else
    glCopyToTexture(screencopy, 0, 0, x, y, vsx, vsy)
    pipeline:Draw(blurtex, drawSample, screencopy)
  end

  -- Both pairs must see the same stencil, including screen-only display lists.
  glUseShader(blurShader)
  glTexture(2, mask)
  pipeline:Run(blurtex2, blurPasses, not world or blurIntensity >= 0.0016)
  if pipeline.optimized then
    -- The last blur pass can write straight back to the caller's framebuffer.
    glTexture(0, blurtex2)
    glTexRect(0, vsy, vsx, 0)
  end
  glTexture(2, false)
  glUseShader(0)

  if not pipeline.optimized then
    glTexture(0, blurtex)
    glTexRect(0, vsy, vsx, 0)
  end
  glTexture(0, false)
  glBlending(true)
end

function widget:DrawScreenEffectsBlur()
  if spIsGUIHidden() or screenBlur or not blurShader then return end
  if not next(guishaderRects) and not next(guishaderDlists) then return end
  drawBlur(true)
end

function widget:DrawScreen()
  if spIsGUIHidden() then return end
  if blurShader and (screenBlur or next(guishaderScreenRects) or next(guishaderScreenDlists)) then
    drawBlur(false)
  end
    for k,v in pairs(renderDlists) do
        glCallList(k)
    end

    for k,v in pairs(deleteDlistQueue) do
        gl.DeleteList(deleteDlistQueue[v])
        if guishaderDlists[k] then
            guishaderDlists[k] = nil
            updateStencilTexture = true
        elseif guishaderScreenDlists[k] then
            guishaderScreenDlists[k] = nil
            updateStencilTextureScreen = true
        end
    end
    deleteDlistQueue = {}
end

function widget:GetConfigData(data)
    savedTable = {}
    savedTable.blurIntensity = blurIntensity
    return savedTable
end

function widget:SetConfigData(data)
    if data.blurIntensity ~= nil then
        blurIntensity = data.blurIntensity
    end
end

function widget:RecvLuaMsg(msg, playerID)
    if msg:sub(1,18) == 'LobbyOverlayActive' then
        screenBlur = (msg:sub(1,19) == 'LobbyOverlayActive1')
        updateStencilTextureScreen = true
    end
end
