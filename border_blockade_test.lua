local geo=dofile('luarules/gadgets/include/border_warning_geometry.lua')
local map={mapSizeX=1024,mapSizeZ=1024}
local water=function(x,z) return x<512 and -10 or 20 end
local segments,labels=geo.Build(map,water,{})
assert(#segments>0)
for _,s in ipairs(segments) do
 assert(water(s[1],s[3])>0 and water(s[4],s[6])>0,'hologram extends into water')
 assert(water((s[1]+s[4])/2,(s[3]+s[6])/2)>0)
end
for _,p in ipairs(labels) do assert(water(p[1],p[3])>0,'danger label over water') end
assert(#geo.Build(map,function() return -1 end,{})==0,'all-water border must be empty')
local coast=function(x,z) return x-511.3 end
segments=geo.Build(map,coast,{})
for _,s in ipairs(segments) do assert(s[1]>511.3 and s[4]>511.3,'coastline not clipped') end
local gap=geo.Gap(map,700,100,160);assert(gap.edge==1)
segments,labels=geo.Build(map,function() return 20 end,{gap})
for _,s in ipairs(segments) do
 if s[3]==8 and s[6]==8 then assert(s[4]<=540.01 or s[1]>=859.99,'safe exit not left open') end
end
-- Renderer goes dormant without a blockade, restores GL state, and uses only
-- known checkpoints to open gates. Shader/list objects are released on shutdown.
local active,copies,draws,deletes,shaderDeletes=0,0,0,0,0
local attrib,matrix=0,0
local g={}
local noop=function() end
local env=setmetatable({gadget=g,gadgetHandler={IsSyncedCode=function() return false end,RemoveGadget=noop},
 Game=map,UnitDefNames={checkpoint={id=1}},GL={QUADS=1,ALL_ATTRIB_BITS=2,LEQUAL=3,SRC_ALPHA=4,ONE_MINUS_SRC_ALPHA=5},
 Spring={GetGameRulesParam=function() return active end,GetGameFrame=function() return 60 end,
 GetFrameTimeOffset=function() return 0 end,GetAllUnits=function() return {10} end,
 GetUnitDefID=function() return 1 end,GetUnitRulesParam=function() return 1 end,
 GetUnitPosition=function() return 700,20,100 end,GetUnitAllyTeam=function() return 2 end,
 GetUnitLosState=function() return {los=false} end,GetMyAllyTeamID=function() return 1 end,
 GetSpectatingState=function() return false,false end,GetGroundHeight=water,Echo=noop},
 VFS={Include=function() return geo end},
 gl={CreateShader=function() return 1 end,GetUniformLocation=function() return 1 end,
 CreateList=function(fn) copies=copies+1;fn();return 5 end,DeleteList=function() deletes=deletes+1 end,
 DeleteShader=function() shaderDeletes=shaderDeletes+1 end,BeginEnd=function(_,fn) fn() end,TexCoord=noop,
 Vertex=function(x,y,z) assert(water(x,z)>0) end,
 CallList=function() draws=draws+1 end,UseShader=noop,Uniform=noop,
 PushAttrib=function() attrib=attrib+1 end,PopAttrib=function() attrib=attrib-1 end,
 PushMatrix=function() matrix=matrix+1 end,PopMatrix=function() matrix=matrix-1 end,
 DepthTest=noop,DepthMask=function(v) assert(not v) end,Culling=noop,Blending=noop,
 Color=noop,Translate=noop,Billboard=noop,Text=noop}},{__index=_G})
setfenv(assert(loadfile('luarules/gadgets/gfx_border_blockade.lua')),env)()
g:Initialize();g:DrawWorld();assert(copies==0)
active=1;g:DrawWorld();assert(draws==1 and copies==1 and attrib==0 and matrix==0)
g:DrawWorld();assert(copies==1,'geometry rebuilt every render frame')
active=0;g:DrawWorld();assert(deletes==1 and draws==2)
g:Shutdown();assert(shaderDeletes==1)
print('PASS: land-only borders, shoreline clipping, safe-exit gaps, inactive lifecycle and render-state cleanup')
