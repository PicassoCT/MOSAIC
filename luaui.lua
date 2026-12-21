--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    luaui.lua
--  brief:   entry point for LuaUI
--  author:  Dave Rodgers
--
--  Copyright (C) 2008.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- Recoil headless has no graphics API or window to close. Only the local
-- match launcher opts into automatic shutdown and the stop file.
if Platform and Platform.isHeadless then
    if Spring.GetConfigInt("HeadlessMatch", 0) == 1 then
        local elapsed = 0
        function Update()
            elapsed = elapsed + Spring.GetLastUpdateSeconds()
            if elapsed < 0.5 then return end
            elapsed = 0
            if VFS.FileExists("stop-match", VFS.RAW) then
                Spring.Echo("[Headless] Stop requested")
                Spring.Quit()
            end
        end

        function GameOver()
            Spring.Echo("[Headless] Game over")
            Spring.Quit()
        end

        Spring.Echo("[Headless] Match controller ready")
    end
    return
end

LUAUI_VERSION = "LuaUI v0.3"
LUAUI_DIRNAME = 'LuaUI/'
VFS.DEF_MODE = VFS.RAW_FIRST
local STARTUP_FILENAME = LUAUI_DIRNAME .. 'mosaicmain.lua'


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

do
  -- use a versionned directory name if it exists
  local sansslash = string.sub(LUAUI_DIRNAME, 1, -2)
  local versiondir = sansslash .. '-' .. ((Game and Game.version) or (Engine and Engine.version) or "Engine version error") .. '/'
  if (VFS.FileExists(versiondir  .. 'mosaicmain.lua', VFS.ZIP)) then
    LUAUI_DIRNAME = versiondir
  end
end

Spring.Echo('Using LUAUI_DIRNAME = ' .. LUAUI_DIRNAME)


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
-- load the user's UI
--

do
  local text = VFS.LoadFile(STARTUP_FILENAME, VFS.ZIP)
  if (text == nil) then
    Script.Kill('Failed to load ' .. STARTUP_FILENAME)
  end
  local chunk, err = loadstring(text)
  if (chunk == nil) then
    Script.Kill('Failed to load ' .. STARTUP_FILENAME .. ' (' .. err .. ')')
  else
    chunk()
    return
  end
end


-------------------------------------------------------------------------------- 
-------------------------------------------------------------------------------- 
