-- Lua 5.1. Exercise the real appearance selector and body/gear reveal callbacks.
local function read(path)
    local f=assert(io.open(path))
    local data=f:read('*a')
    f:close()
    return data
end
local file=assert(read('units/protagon/operativeInvestigator.lua'):match('objectName%s*=%s*"([^"]+)"'))
local model=read('objects3d/'..file)
local source=read('scripts/operativeInvestigatorScript.lua')
local code=assert(source:match('(local function selectInvestigatorAppearance.-)\nboolHasPonyTail = false'))..
    '\n'..assert(source:match('(function showFoldLaptop.-\nend)'))..
    '\n'..assert(source:match('(function showHideIcon.-\nend)'))..
    '\nreturn selectInvestigatorAppearance'
local GG={}
local function spawn(team,coat)
    local groups={}
    local visible={}
    for name in model:gmatch('<node name="([^"]+)"') do
        local group,n=name:match('^(.-)(%d+)$')
        if group then
            groups[group]=groups[group] or {}
            groups[group][tonumber(n)]=name
        end
    end
    assert(#groups.CoatBody==15 and #groups.CoatTail==7 and #groups.LockLeft==3 and #groups.LockRight==3)
    local function show(p) visible[p]=true end
    local function showT(t) for _,p in pairs(t) do show(p) end end
    local function noop()end
    local env=setmetatable({GG=GG,TablesOfPiecesGroups=groups,upperBodyPieces={'Head','Pistol','backpack'},
        lowerBodyPieces={'UpLeg1'},Show=show,showT=showT,Hide=function(p)visible[p]=nil end,
        hideAll=function()visible={}end,hideT=noop,StartThread=noop,Sleep=noop,
        Spring={GetUnitPieceMap=function()return {}end},getGlobalLimitedRessource=function()return true end,
        cigaretteSmoke={Show=noop,SetIconMode=noop},cigarette='HeadDeco7',Icon='Icon',Drone='Drone',
        Pistol='Pistol',backpack='backpack',FoldtopUnfolded='open',FoldtopFolded='folded'}, {__index=_G})
    local choose=setfenv(assert(loadstring(code)),env)()
    choose(groups,team)
    env.shownPieces={groups.HeadDeco[8]}
    for i=1,3 do
        env.showHideIcon(true)
        assert(visible.Icon and not visible.Head and not visible.CoatBody9)
        env.showHideIcon(false)
        assert(visible.backpack and visible.Pistol and visible.open and not visible.folded)
        for _,k in ipairs({'CoatBody9','CoatTail1','LockLeft2','LockRight3','CoatHeadDeco008'}) do
            assert((visible[k] or false)==coat,k)
        end
        for _,k in ipairs({'Head','UpLeg1','Tail1','HeadDeco008'}) do
            assert((visible[k] or false)~=coat,k)
        end
        env.showFoldLaptop(false)
        assert(visible.folded and not visible.open)
        env.showFoldLaptop(true)
        assert(visible.open and not visible.folded)
    end
end
spawn(0,false);spawn(0,true);spawn(1,false);spawn(0,false);spawn(1,true);spawn(0,true)
print('PASS: independent team sequences, cloak/reveal, animated hair, backpack and laptop')
