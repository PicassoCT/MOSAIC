local Audio=dofile('luarules/gadgets/include/weapon_fire_audio.lua')
local function check(name,fn) fn();print('PASS: '..name) end
local function loadIn(path,env)
 setmetatable(env,{__index=_G})
 if setfenv then return setfenv(assert(loadfile(path)),env)() end
 return assert(loadfile(path,'t',env))()
end
local function fixture()
 local f={played={},units={},callbacks={},time=0,los=true,cx=0}
 local profiles=dofile('gamedata/weapon_fire_audio_defs.lua').families
 for _,p in pairs(profiles) do p.clips=dofile(p.clips) end
 -- A second future family shares the player without merging into MG groups.
 profiles.future={radius=384,maxDistance=2400,volume=.3,clips={
  short={name='future_short',duration=.2},merged={{{name='future_merged',duration=.1}}}}}
 local S={GetCameraPosition=function()return f.cx,100,0 end,
  GetSpectatingState=function()return false,f.fullView end,
  GetMyAllyTeamID=function()return 1 end,
  IsPosInLos=function()return f.los end,
  GetGameSpeed=function()return 1,1,f.paused end,
  GetLastUpdateSeconds=function()return .05 end,
  GetUnitPosition=function(id)local u=f.units[id];if u then return u[1],u[2],u[3] end end,
  PlaySoundFile=function(...)f.played[#f.played+1]={...}end}
 f.S=S;f.profiles=profiles;f.player=Audio.NewPlayer(S,profiles)
 function f:start(id,slot,x,family)
  self.units[id]={x or 0,0,0}
  self.player:Push(id,slot or 1,family or 'machinegun',true,x or 0,0,0)
 end
 function f:stop(id,slot,family)self.player:Push(id,slot or 1,family or 'machinegun',false)end
 function f:step(seconds)
  for i=1,math.ceil(seconds/.01) do self.time=self.time+.01;self.player:Update(.01) end
 end
 return f
end
check('short isolated salvo plays once; explicit end suppresses continuation',function()
 local f=fixture();f:start(1);f:step(.1)
 assert(#f.played==1 and f.played[1][1]=='mosaic_mg_short')
 f:stop(1);f:step(4);assert(#f.played==1)
 assert(f.played[1][6]=='battle' and f.played[1][3]==0)
end)
check('single prolonged fire transitions into a full merged recording and stops on pushed end',function()
 local f=fixture();f:start(1);f:step(2.5)
 assert(#f.played>=2 and f.played[1][1]=='mosaic_mg_short')
 assert(f.played[2][1]:find('mosaic_mg_merged',1,true))
 local n=#f.played;f:stop(1);f:step(30);assert(#f.played==n)
end)
check('nearby guns and multiple weapon slots share one voice; no per-unit clip stacking',function()
 local f=fixture();f:start(1);f:start(2,1,20);f:start(1,2,0);f:step(.1)
 assert(#f.played==1 and f.played[1][1]:find('mosaic_mg_merged',1,true))
 f:stop(1);f:stop(2);f:step(20);assert(#f.played==2,'remaining gun must continue after the full recording finishes')
 local n=#f.played;f:stop(1,2);f:step(2);assert(#f.played==n)
end)
check('a joining gun does not layer over the initial short salvo',function()
 local f=fixture();f:start(1);f:step(.1);f:start(2);f:step(.8)
 assert(#f.played==1)
 f:step(.3);assert(#f.played==2 and f.played[2][1]:find('merged',1,true))
end)
check('different battles/families remain separate, duplicate pushes are idempotent',function()
 local f=fixture();f:start(1);f:start(1);f:start(2,1,900);f:start(3,1,0,'future');f:step(.1)
 assert(#f.played==3)
 f:stop(1);f:stop(2);f:stop(3,1,'future');f:step(2);assert(#f.played==3)
end)
check('same-frame start/end still produces a short report; pause, LOS and distance do not queue a backlog',function()
 local f=fixture();f:start(1);f:stop(1);f:step(.1);assert(#f.played==1)
 f:step(3);assert(#f.played==1)
 f=fixture();f.los=false;f:start(1);f.los=true;f:step(1);assert(#f.played==0)
 f.cx=5000;f:start(2);f.cx=0;f:step(1);assert(#f.played==0)
 f.paused=true;f:start(3);f:step(1);assert(#f.played==0)
 f.paused=false;f:start(4);f:step(.1);assert(#f.played==1)
 f.paused=true;f:step(3);assert(#f.played==1)
 f:stop(4);f.paused=false;f:step(2);assert(#f.played==1)
end)
check('sound group cap stays bounded with many simultaneous units',function()
 local f=fixture();f.fullView=true;f.cx=1800
 for id=1,1000 do f:start(id,1,(id%10)*400) end
 f:step(.1);assert(#f.played<=Audio.maxGroups)
 for id=1,1000 do f:stop(id) end
 local n=#f.played;f:step(4);assert(#f.played==n)
end)
check('unit wrapper pushes only selected slots and preserves callbacks/returns; death ends all',function()
 local pushes={};local called={}
 local c={FireWeapon=function(slot,arg)called.fire={slot,arg};return 11,12 end,
  EndBurst=function(slot,arg)called.finish={slot,arg};return 13 end,
  Killed=function(arg)called.killed=arg;return 4 end}
 Audio.Wrap(c,{[2]='machinegun'},function(...)pushes[#pushes+1]={...}end)
 local a,b=c.FireWeapon(2,'start');assert(a==11 and b==12 and #pushes==1)
 assert(pushes[1][1]==2 and pushes[1][2]=='machinegun' and pushes[1][3]==true)
 assert(c.EndBurst(2,'stop')==13 and #pushes==2 and pushes[2][3]==false)
 c.FireWeapon(1,'unmanaged');c.EndBurst(1);assert(#pushes==2)
 assert(c.Killed(42)==4 and called.killed==42 and #pushes==3 and pushes[3][1]==nil)
 assert(called.finish[1]==1)
 local slots=Audio.WeaponSlots({[9]={weapons={{weaponDef=1},{weaponDef=2}}}},
  {[1]={customParams={fire_audio_family='machinegun'}},[2]={customParams={}}})
 assert(slots[9][1]=='machinegun' and slots[9][2]==nil)
end)
check('real unit-script dispatch installs start/end pushes for numbered callbacks',function()
 local file=assert(io.open('luarules/gadgets/unit_script.lua'));local source=file:read('*a');file:close()
 local first=assert(source:find('    -- AimWeapon/AimShield is required',1,true))
 local last=assert(source:find('    -- A queued or explicit target',first,true))
 local pushed,original=0,0
 local callins={AimWeapon1=function()return true end,FireWeapon1=function()original=original+1 end}
 local env={callins=callins,ud={weapons={{weaponDef=1}}},unitID=7,unitDefID=4,
  weapon_funcs={'AimWeapon','FireWeapon','EndBurst'},default_return_values={AimWeapon=false},
  weaponAudioSlots={[4]={[1]='machinegun'}},weaponFireAudio=Audio,
  GG={WeaponFireAudio={Set=function(unit,slot,family,on)
   assert(unit==7 and slot==1 and family=='machinegun');pushed=pushed+(on and 1 or -1)
  end}}}
 setmetatable(env,{__index=_G})
 local chunk
 if setfenv then chunk=assert(loadstring(source:sub(first,last-1)));setfenv(chunk,env)
 else chunk=assert(load(source:sub(first,last-1),'unit audio dispatch','t',env)) end
 chunk();callins.FireWeapon(1);assert(pushed==1 and original==1)
 callins.EndBurst(1);assert(pushed==0)
end)
check('actual gadget routes balanced pushes, death and shutdown; has no projectile or frame callins',function()
 local f=fixture();local callbacks={}
 local env={gadget={},Spring=f.S,VFS={Include=dofile},
  gadgetHandler={IsSyncedCode=function()return false end,
   AddSyncAction=function(_,name,fn)callbacks[name]=fn end,
   RemoveSyncAction=function(_,name)callbacks[name]=nil end}}
 loadIn('luarules/gadgets/snd_weapon_fire_audio.lua',env);env.gadget:Initialize()
 local synced={gadget={},Spring=f.S,GG={},VFS={Include=dofile},
  gadgetHandler={IsSyncedCode=function()return true end},
  SendToUnsynced=function(name,...)callbacks[name](name,...)end}
 loadIn('luarules/gadgets/snd_weapon_fire_audio.lua',synced);synced.gadget:Initialize()
 assert(not synced.gadget.ProjectileCreated and not synced.gadget.GameFrame)
 f.units[1]={0,0,0};local api=synced.GG.WeaponFireAudio
 api.Set(1,1,'machinegun',true);api.Set(1,1,'machinegun',true);env.gadget:Update()
 assert(#f.played==1)
 synced.gadget:UnitDestroyed(1)
 for i=1,100 do env.gadget:Update() end
 assert(#f.played==1)
 api.Set(1,2,'machinegun',true);env.gadget:Update();assert(#f.played==2)
 synced.gadget:Shutdown();assert(not synced.GG.WeaponFireAudio)
 for i=1,100 do env.gadget:Update() end
 assert(#f.played==2)
 env.gadget:Shutdown();assert(not callbacks[Audio.event])
end)
check('definition hook mutes only managed start sounds and leaves bullet properties unchanged',function()
 local defs={machinegun={soundStart='old',burst=15,burstrate=.1,damage={default=10}},
  railgun={soundstart='rail',burst=1},escortantiair={burst=12,burstrate=.12}}
 loadIn('gamedata/weapondefs_post.lua',{WeaponDefs=defs,VFS={Include=dofile}})
 assert(defs.machinegun.soundStart==nil and defs.machinegun.customparams.fire_audio_family=='machinegun')
 assert(defs.machinegun.burst==15 and defs.machinegun.burstrate==.1 and defs.machinegun.damage.default==10)
 assert(defs.railgun.soundstart=='rail' and not defs.railgun.customparams)
 assert(defs.escortantiair.burst==12 and defs.escortantiair.burstrate==.12)
 local sounds=loadIn('gamedata/sounds.lua',{VFS={Include=dofile,DirList=function()return {} end}}).SoundItems
 local clips=dofile('gamedata/machinegun_audio_clips.lua')
 for _,sequence in ipairs(clips.merged) do for _,clip in ipairs(sequence) do
  local item=assert(sounds[clip.name]);assert(item.file==clip.file and item.pitchmod==0 and item.gainmod==0)
  assert(clip.duration>0 and clip.file:match('/merged/merged%d%.wav$'),'use original full recordings')
  local file=assert(io.open(clip.file,'rb'));assert(file:read(4)=='RIFF');file:close()
 end end
 assert(sounds.mosaic_mg_short.file=='sounds/weapons/machinegun/salvo2.ogg')
end)
