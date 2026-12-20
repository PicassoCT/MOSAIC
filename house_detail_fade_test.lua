local file = "luarules/gadgets/gfx_house_detail.lua"
local calls, tags, uploads, binds = 0, {}, 0, 0
local names = {"root","WallBlock1","RoofDeco1","DoorDeco1","spinner","RoofDecoSub1","Placeable1","Ruin_Deco","Office_Industrial_Pod_BaseDeco6","Window1","DoorDeco2","BaseDeco3"}
local defs = { [10]=1, [12]=2, [13]=3 }
UnitDefs = { {name="house_western0"}, {name="house_asian1"}, {name="house_asian_split_1_2",customParams={house_asian_base="house_asian0"}} }
gadget = {}
gadgetHandler = {IsSyncedCode=function() return false end}
VFS = { Include=function(path, env) return setfenv(assert(loadfile(path)),env)() end }
Spring = {
 GetUnitDefID=function(id) return defs[id] end,
 GetAllUnits=function() return {10,12} end,
 GetUnitPieceList=function() calls=calls+1;return names end,
 GetUnitPieceInfo=function(id,i) return {parent=i==11 and "RoofDeco1" or i==5 and "DoorDeco1" or i==1 and "[null]" or "root"} end,
}
GL = {SHADER_STORAGE_BUFFER=37074}
local b={}
function b:Define(n) self.n=n end
function b:Upload(v)
 uploads=uploads+1
 assert(#v==self.n*4 and v[1]==0 and v[2]==0 and v[3]==0 and v[4]>0 and v[4]==v[5])
 assert(v[6]==0 and v[7]>0 and v[8]==0 and v[9]==0 and v[10]==0 and v[11]==0 and v[12]>0)
end
function b:BindBufferRange(i) assert(i==5); binds=binds+1 end
function b:UnbindBufferRange(i) assert(i==5) end
function b:Delete() end
gl = {
 GetVBO=function() return b end,
 SetUnitBufferUniforms=function(id,t,o) assert(o==16); tags[id]=t end,
}
dofile(file)
gadget:Initialize()
gadget:DrawGenesis()
assert(calls==1 and tags[10][1]==1 and not tags[12])
gadget:UnitEnteredLos(10)
gadget:UnitCreated(11,1)
for i=1,60 do gadget:DrawGenesis() end
assert(calls==1 and uploads==1 and binds==61)
gadget:UnitCreated(13,3)
gadget:DrawGenesis()
assert(calls==2 and uploads==2 and tags[13][1]==13)
gadget:UnitDestroyed(11)
gadget:Shutdown()
assert(tags[10][1]==0 and tags[13][1]==0)
print("House detail classification and lifecycle passed")
