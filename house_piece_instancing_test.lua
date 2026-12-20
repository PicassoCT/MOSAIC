local file = "luarules/gadgets/gfx_house_piece_instances.lua"
local calls, registrations, active = 0, 0, {}
local names = {"root","WallBlock1","RoofDeco1","DoorDeco1","spinner","RoofDecoSub1","Placeable1","Ruin_Deco","Office_Industrial_Pod_BaseDeco6","Window1","DoorDeco2","BaseDeco3"}
for i = #names+1, 65537 do names[i] = "Panel"..i end
names[255],names[256],names[257] = "WallDeco255","WallBlock256","spinner257"
names[65535],names[65536],names[65537] = "Graphiti_A","RoofDeco65536","YardDeco2"
local defs = { [10]=1, [12]=2, [13]=3 }
UnitDefs = { {name="house_western0"}, {name="house_asian1"}, {name="house_asian_split_1_2",customParams={house_asian_base="house_asian0"}} }
gadget = {}
gadgetHandler = {IsSyncedCode=function() return false end}
VFS = { Include=function(path, env) return setfenv(assert(loadfile(path)),env)() end }
local enabled = 0
Spring = {
 GetUnitDefID=function(id) return defs[id] end,
 GetConfigInt=function() return enabled end,
 GetAllUnits=function() return {10,12} end,
 GetUnitPieceList=function() calls=calls+1;return names end,
 GetUnitPieceInfo=function(id,i)
  return {parent=i==257 and names[255] or i==11 and names[3] or i==5 and names[4] or i==1 and "[null]" or "root"}
 end,
}
gl = {}
assert(dofile(file)==false)
function gl.SetUnitDefPieceInstancing(def,t,w)
 assert(def==1 or def==3)
 if t then
  registrations=registrations+1
  assert(w>0 and #t==#names)
  assert(t[1]==0 and t[2]==0 and t[3]==0 and t[4]>0 and t[4]==t[5])
  assert(t[6]==0 and t[7]>0 and t[8]==0 and t[9]==0 and t[10]==0 and t[11]==0 and t[12]>0)
  assert(t[255]>0 and t[256]==0 and t[257]==t[255])
  assert(t[65535]>0 and t[65536]==0 and t[65537]>0)
 end
 active[def]=t
 return t~=nil
end
assert(dofile(file)==false)
enabled=1
dofile(file)
gadget:Initialize()
gadget:UnitEnteredLos(10)
gadget:UnitCreated(11,1)
assert(calls==1 and registrations==1 and active[1])
gadget:UnitEnteredLos(13)
assert(calls==2 and registrations==2 and active[3])
gadget:Shutdown()
assert(next(active)==nil)
print("House piece instancing passed, including 255/256 and 65535/65536 boundaries")
