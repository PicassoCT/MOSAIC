-- Route the real LuaUI alias through MOSAIC's synced chat action dispatcher.
local function noop() end
local states={normal="normal",launchLeak="launchleak",anarchy="anarchy",
    postLaunch="postlaunch",pacification="pacification",gameOver="gameover"}
local chat=dofile("luarules/actions.lua")
local cheats,player,output=false,0,""
local env=setmetatable({
    gadget={ghInfo={layer=0}}, GG={GlobalGameState="normal"},
    Spring={IsCheatingEnabled=function() return cheats end,Echo=function(msg) output=msg end},
    getGameConfig=function() return {game={states=states}} end,
    VFS={Include=noop},
    gadgetHandler={IsSyncedCode=function() return true end},
},{__index=_G})
function env.gadgetHandler:AddChatAction(...) return chat.AddChatAction(env.gadget,...) end
function env.gadgetHandler:RemoveChatAction(...) return chat.RemoveChatAction(env.gadget,...) end
setfenv(assert(loadfile("luarules/gadgets/game_guiLuaRulesMsgReciver.lua")),env)()
env.gadget:Initialize()
local ui=setmetatable({
    Spring={Echo=noop,SendCommands=function(s)
        if type(s)=="string" and s:match("^luarules ") then
            assert(chat.GotChatMsg(s:sub(10),player))
        end
    end},
    LUAUI_DIRNAME="LuaUI/",LUAUI_VERSION="test",VFS={Include=noop},
    widgetHandler={ConfigureLayout=function(_,cmd) return "other:"..cmd end},
},{__index=_G})
setfenv(assert(loadfile("luaui/mosaicmain.lua")),ui)()
local function check(cmd,want)
    output=""
    assert(ui.ConfigureLayout(cmd)==true)
    assert(output~="" and env.GG.GlobalGameStateOverride==want,cmd)
end
assert(ui.ConfigureLayout("gamestates")=="other:gamestates")
check("gamestate",nil)
check("gamestate normal",nil)
cheats=true
player=1
check("gamestate launchleak",nil)
player=0
for _,state in ipairs({"normal","launchleak","anarchy","postlaunch","pacification"}) do
    check("gamestate "..state,state)
end
check("gamestate gameover","pacification")
check("gamestate wrong","pacification")
check("gamestate normal more","pacification")
check("gamestate status","pacification")
assert(output:find("normal") and output:find("pacification"))
env.gadget:RecvLuaMsg("ResetGameState",0)
env.gadget:RecvLuaMsg("SetGameState:anarchy",0)
assert(env.GG.GlobalGameStateOverride=="pacification")
env.gadget:RecvLuaMsg("SET_TRACKED:42",0)
assert(env.GG.TrackedPersons[42])
env.gadget:RecvLuaMsg("SET_UNTRACKED:42",0)
assert(not env.GG.TrackedPersons[42])
player=1
check("gamestate reset","pacification")
player=255
check("gamestate reset",nil)
env.gadget:Shutdown()
assert(not chat.GotChatMsg("gamestate normal",0))
print("PASS: game state command, permissions, status, five phases, reset, invalid inputs, legacy messages and shutdown")
