-- Lua 5.1. Exercise the scene root, sparse piece IDs and cached selection.
local selected,lookups,visible,locked=nil,0,false,false
local env=setmetatable({script={},GG={},include=function()end,unitID=100},{__index=_G})
env.Game={mapSizeX=8192,mapSizeZ=8192,mapName="Dhubai",gameSpeed=30}
env.VFS={Include=function()end}
env.Spring={
    GetUnitPieceList=function() return {'scene','sculpture','helper','group'} end,
    GetUnitPieceInfo=function(_,piece) lookups=lookups+1;return {isEmpty=piece%2==1} end,
    GetUnitDefID=function() return 5 end,
    GetUnitPosition=function() return env.unitID,0,20 end,
    SetUnitAlwaysVisible=function(_,flag) visible=flag end,
    SetUnitNoSelect=function(_,flag) locked=flag end
}
setfenv(assert(loadfile('scripts/lib_UnitScript.lua')),env)()
env.hideAll=function() selected=nil end
env.Show=function(piece) assert(not selected); selected=piece end
setfenv(assert(loadfile('scripts/statueScript.lua')),env)()
for i=1,8 do
    env.unitID=i
    env.script.Create()
    assert(selected==2 or selected==4)
    assert(visible and locked)
end
local v=env.GG.StatueSelectorTable[5]
assert(lookups==4 and not v[1] and not v[3] and v[2]==4 and v[4]==4)
print('PASS: all sculpture variants selectable, empty root and helper excluded, piece query cached')
