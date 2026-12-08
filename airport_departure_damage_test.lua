-- Real damage policy with cooperative unit-script threads and deterministic rolls.
local frame, threads, rolls, crashes, cleanup = 0,{},0,{},0
Game={gameSpeed=30}
Spring={GetGameFrame=function() return frame end}
SFX={FALL=0,FIRE=16,SMOKE=8,NO_HEATCLOUD=128,NO_CEG_TRAIL=64}
function Explode(p,flags)
    assert(flags==216,'wreckage lost fire/smoke or gained unintended damage')
    crashes[#crashes+1]=p
end
function Sleep(ms) assert(ms==200);coroutine.yield() end
function StartThread(fn)
    local co=coroutine.create(fn);threads[#threads+1]=co
    local ok,err=coroutine.resume(co);assert(ok,err)
end
local function tick(frames)
    frame=frame+frames
    for _,co in ipairs(threads) do
        if coroutine.status(co)~='dead' then local ok,err=coroutine.resume(co);assert(ok,err) end
    end
end
local roll=1
local env=setmetatable({math=setmetatable({random=function(a,b)
    assert(a==1 and b==100);rolls=rolls+1;return roll
end},{__index=math})},{__index=_G})
local chunk=assert(loadfile('scripts/lib_airport_departure_damage.lua'));setfenv(chunk,env)
local damage=chunk()(42)
local function begin(parts) return damage.Begin(parts or {1},function() cleanup=cleanup+1 end) end
local peaceful=begin();tick(30)
assert(rolls==0 and #crashes==0,'peaceful airport crashed aircraft')
assert(damage.Hit(1,0)==0);damage.Hit(-1,500);damage.Hit(nil,20);tick(30)
assert(rolls==0,'non-weapon/zero damage armed crashes')
damage.Finish(peaceful)
assert(damage.Hit(1,100)==100,'incoming airport damage was changed')
local doomed=begin({2,3});tick(6)
assert(#crashes==0,'parked aircraft crashed before lifting off')
tick(12)
assert(damage.Lost(doomed) and rolls==1 and #crashes==2 and cleanup==1)
tick(30);damage.Hit(1,100);tick(30)
assert(rolls==1 and #crashes==2,'one flight crashed more than once')
damage.Finish(doomed)
roll=100
local lucky=begin();tick(30)
for _=1,10 do damage.Hit(1,100);tick(30) end
assert(rolls==2 and not damage.Lost(lucky),'rapid fire bypassed one roll per departure')
damage.Finish(lucky)
tick(451)
local stale=begin();tick(30)
assert(rolls==2,'old airport damage affected a new flight')
roll=1;damage.Hit(1,20);tick(6)
assert(damage.Lost(stale) and rolls==3,'attack after takeoff failed to affect active flight')
damage.Finish(stale)
local cancelled=begin();damage.Finish(cancelled);tick(30)
assert(rolls==3,'finished flight monitor survived')
local one,two=begin({4}),begin({5});tick(30)
assert(damage.Lost(one) and damage.Lost(two) and rolls==5,'concurrent departures shared crash state')
local destroyed=begin();damage.Shutdown();tick(30)
assert(rolls==5 and damage.Lost(destroyed),'airport destruction left active crash monitor')
assert(damage.Lost(begin()),'dead airport accepted a new departure')
print('PASS: peaceful/attacked departures, airborne delay, expiry, late attack, single roll, concurrent crashes, damage passthrough and cleanup')
