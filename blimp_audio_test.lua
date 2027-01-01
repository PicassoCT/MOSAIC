-- Only numbered voice ads get fixed gain and pitch. Exercise both branches
-- of the production loop and its normal non-positional playback helper.
local root='sounds/advertising/'
local function read(path)
    local f=assert(io.open(path))
    local code=f:read('*a')
    f:close()
    return code
end
local function run(code,env)
    setmetatable(env,{__index=_G})
    if setfenv then return setfenv(assert(loadstring(code)),env)() end
    return assert(load(code,'test','t',env))()
end
local vfs={Include=dofile,DirList=function(dir,pattern)
    if dir=='sounds/army/border/' then return {} end
    assert(dir==root and pattern=='advertisement*.ogg')
    return {root..'advertisement1.ogg',root..'advertisement835.ogg',root..'advertisementTheme.ogg'}
end}
local items=run(read('gamedata/sounds.lua'),{VFS=vfs}).SoundItems
for _,n in ipairs({1,835}) do
    local path=root..'advertisement'..n..'.ogg'
    local item=assert(items[path])
    assert(item.file==path and item.gainmod==0 and item.pitchmod==0 and item.in3d==0)
    assert(item.preload==nil,'keep blimp ads lazy')
end
assert(not items[root..'advertisementTheme.ogg'] and not items[root..'blimp.ogg'])
assert(items.default.gainmod==.35 and items.default.pitchmod==.1)
local loop=assert(read('scripts/advertisingblimpscript.lua'):match('(function advertisingLoop%(%)%s*.-\nend)'))
local play=assert(read('scripts/lib_UnitScript.lua'):match('(function PlaySoundByUnitDefID%(.-\nend)'))
for _,jingle in ipairs({true,false}) do
    local env={UnitDefs={[11]={name="advertising_blimp"}},unitID=10,unitDefID=11,advertisingFilePath=root,maxSoundFiles=835,
        Sleep=function()end,transit={Safe=function()return true end},GG={},maRa=function()return true end,
        advertiseTimeOfDay=function()return jingle end,getDayTime=function()return 10 end,
        attachHologram=function()end,Spring={PlaySoundFile=coroutine.yield}}
    env.StartThread=function(fn,...) return fn(...) end
    run(play..'\n'..loop,env)
    local path,vol,x=coroutine.wrap(env.advertisingLoop)()
    assert(x==nil,'spatial attenuation on blimp voice')
    if jingle then assert(path==root..'blimp.ogg' and vol>=.5 and vol<=.9)
    else assert(path:match('advertisement%d+%.ogg$') and vol==1.0) end
end
print('PASS: numbered blimp ads have fixed gain and pitch, with independent jingle and effects settings')
