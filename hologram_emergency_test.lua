local groups,letters,visible={},{},{}
for ch in ('ABCDEFGHIJKLMNOPQRSTUVWXYZ'):gmatch('.') do
 groups[ch]={}
 local count=('AEINORST'):find(ch) and 6 or 4
 for i=1,count do
  local id=#letters+1
  letters[id]=ch
  groups[ch][i]=id
 end
end
local sent,steps,moves={},0,0
local env=setmetatable({unitID=6,GG={GlobalGameState='anarchy'},textSpinner=999,sizeSpacingLetter=321,
 hideResetAllLetters=function()end,reset=function()end,
 Move=function(id,axis,offset,speed)
  assert(letters[id] and axis==2 and speed>=0)
  moves=moves+1
 end,
 ShowReg=function(id)
  assert(not visible[id],'glyph already in use')
  visible[id]=true
  sent[#sent+1]=letters[id]
 end,
 HideReg=function(id) assert(visible[id]);visible[id]=nil end,
},{__index=_G})
local state=env.GG
env.Sleep=function(ms)
 assert(ms==200);steps=steps+1
 if steps==900 then state.GlobalGameState='normal' end
 assert(steps<=900)
end
local run=setfenv(assert(loadfile('scripts/lib_hologram_emergency.lua')),env)()
run(groups,'normal')
assert(not next(visible) and moves<2*920+15)
local text=table.concat(sent)
assert(text:find('LOOKFORSHELTER.*LEAVETHECITYIFPOSSIBLE.*EYEFORANEYEGODRODDROPDUCKANDCOVERBENEATHYOURDESK.*LOOKFORSHELTER'))
for _,path in ipairs({'scripts/house_western_hologram_script.lua','scripts/house_western_brothel_hologram_script.lua'}) do
 assert(loadfile(path))
 local f=assert(io.open(path));local s=f:read('*a');f:close()
 assert(s:find('runEmergencyFeed(TableOfPiecesGroups, normal)',1,true))
end
print('PASS: continuous emergency ticker, reuse and return to normal')
