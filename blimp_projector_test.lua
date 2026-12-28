-- Real projector code, with model-local coordinates and a rolling carrier.
local pieces={
    [1]={"HoloCenter",0,90}, [2]={"Joy1",-80,45}, [3]={"CasinoChip1",245,90},
    [4]={"buisness_holo01",175,80}, [5]={"tllegUp",-210,85}, [6]={"Clock",315,225},
    [9]={"buisness_holo042",185,125},
    [7]={"Add01",-145,65}, [8]={"PornoRama1",210,75},
}
local linked,tilted,offset=true,false,0
local calls,created,deleted,alpha,vertices,stack={},0,0,0,{},0
local function unit(id)
    assert(id==1 or id==2)
    if tilted then return 0,-1,0,0,1,0,0,0,0,0,1,0,20,30,0,1 end
    return 1,0,0,0,0,1,0,0,0,0,1,0,20,30,0,1
end
local s={
    GetUnitPieceMap=function(id) assert(id==1);return {HoloCenter=1} end,
    GetUnitRulesParam=function(id,key)
        if key=="blimp_carrier" and id==2 then return 1 end
        if id==1 and key=="blimp_display" then return linked and 2 or -1 end
    end,
    GetUnitPieceInfo=function(id,p)
        local a=pieces[p]
        return {name=a[1],min={-1,-1,0},max={1,1,a[3]}}
    end,
    GetUnitPieceMatrix=function(id,p)
        local a=pieces[p]
        return 1,0,0,0,0,0,-1,0,0,1,0,0, (p==7 and offset or 0),a[2]-(p==1 and 0 or a[3]/2),0,1
    end,
    GetUnitTransformMatrix=unit, GetCameraPosition=function() return 20,30,360 end,
    GetGameSeconds=function() return 1 end
}
local color, accent, mode
local function noop() end
local gl={
    CreateShader=function(spec) assert(spec.fragment:find("hotelCard.frag"));created=created+1;return 5 end,
    DeleteShader=function(id) assert(id==5);deleted=deleted+1 end,
    GetUniformLocation=function(_,name) return name end,UseShader=noop,TexCoord=noop,Culling=noop,DepthTest=noop,
    PushAttrib=function() stack=stack+1 end,PopAttrib=function() stack=stack-1 end,
    DepthMask=function(v) assert(not v) end,Blending=function(a,b) assert(a==1 and b==2) end,
    Uniform=function(key,a,b,c,d)
        if key=="projectorTint" then color={a,b,c} else alpha,accent,mode=a,c,d end
    end,
    Vertex=function(x,y,z) vertices[#vertices+1]={x,y,z} end,
    BeginEnd=function(_,fn,...)
        fn(...)
        local a,b,c,d=unpack(vertices)
        calls[#calls+1]={(a[1]+b[1])/2,(a[2]+b[2])/2,(c[1]+d[1])/2,(c[2]+d[2])/2,alpha,mode,accent,color}
        vertices={}
    end
}
local env=setmetatable({Spring=s,gl=gl,GL={ONE=1,ONE_MINUS_SRC_ALPHA=2},UnitDefs={[7]={name="advertising_blimp_hologram"}},VFS={Include=dofile,LoadFile=function(p)return p end}},{__index=_G})
local path="luarules/gadgets/include/blimp_projector.lua"
local M=(setfenv and setfenv(assert(loadfile(path)),env) or assert(loadfile(path,'t',env)))()
M.Initialize()
local function draw(list,distance)
    calls={}
    M.Queue(2,7,list,(distance or 500)^2)
    M.Draw()
    assert(stack==0)
    return #calls
end
assert(draw({3,5})==0 and draw({})==0)
assert(draw({2,3,4,5,6})==2)
assert(calls[1][2]==30 and calls[1][4]==-50 and calls[2][2]==120 and calls[2][4]==205)
assert(draw({2,9})==2)
assert(calls[1][6]==1 and calls[1][7]==.87, "Joy must retain her pink beam")
local red=calls[2][8]
assert(calls[2][6]==2 and red[1]>2*red[2] and red[1]>2*red[3], "red ad projected blue")
assert(draw({4})==1 and calls[1][8][3]>calls[1][8][1], "reused beam kept stale red tint")
assert(draw({8})==1 and calls[1][4]==240)
assert(draw({7})==1 and calls[1][3]==20)
offset=133
assert(draw({7})==1 and calls[1][3]==153)
tilted=true
assert(draw({4})==1 and calls[1][1]==110 and calls[1][3]==195)
local close=calls[1][5]
assert(draw({4},2900)==1 and calls[1][5]<close and draw({4},3000)==0)
linked=false
assert(draw({2,4})==0)
M.Shutdown()
assert(deleted==1 and created==1)
print("blimp projector OK")
