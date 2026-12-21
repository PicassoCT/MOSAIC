-- Run the real selected-unit widget against a changing bottom HUD.
local width,height,scale=1920,1031,1
local counts,sorted,defs={n=0},{n=0},{}
local chosen,tip,texture,mask,removed
local images,lists={},{}
local mx,my=-1,-1
local function noop() end
local function disabled() return false end
for i=1,120 do defs[i]={name='u'..i,humanName='Unit '..i,buildpicname=i..'.png'} end
local function selectTypes(n)
    counts,sorted={n=n},{n=n}
    for i=1,n do counts[i]=2; sorted[i]={1000+i,2000+i} end
end
local gl=setmetatable({
    LoadFont=function() return setmetatable({},{__index=function() return noop end}) end,
    Texture=function(t) texture=t end,
    TexRect=function(x,y,r,t)
        local id=texture and texture:match('unitpics/(%d+)%.png')
        if id and x>=0 then images[#images+1]={id=tonumber(id),x=x,y=y,r=r,t=t} end
    end,
    CreateList=function(fn) local id={}; lists[id]=true; fn();return id end,
    DeleteList=function(id) assert(lists[id]);lists[id]=nil end,
}, {__index=function() return noop end})
local spring={
    GetViewGeometry=function() return width,height end,
    GetConfigString=function(_,value) return value end,
    GetConfigFloat=function(key,value) if key=='ui_scale' then return scale end;return value end,
    GetSelectedUnitsCounts=function() return counts end,
    GetSelectedUnitsSorted=function() return sorted end,
    GetMouseState=function() return mx,my,false,false,false end,
    GetModKeyState=disabled, Echo=noop, IsGUIHidden=disabled, SetMouseCursor=noop,
    SelectUnitArray=function(units) chosen=units[1] end, PlaySoundFile=noop,
    GetSelectedUnits=function() local id=images[#images].id;return {999,1000+id,2000+id} end,
    SelectUnitMap=function(map) removed=map end,
}
local wg={
    guishader={InsertDlist=function(id) assert(lists[id]);mask=id end,RemoveDlist=function() mask=nil end},
    tooltip={ShowTooltip=function(key,text) if key=='selectedunitbuttons_unit' then tip=text end end},
}
local w={}
local env=setmetatable({widget=w,WG=wg,GL={},Spring=spring,gl=gl,UnitDefs=defs,
    widgetHandler={InTweakMode=disabled},LUAUI_DIRNAME='luaui/',
    VFS={Include=dofile,FileExists=disabled}},{__index=_G})
local path='luaui/widgets_mosaic/gui_selected_units_buttons.lua'
local chunk
if setfenv then chunk=assert(loadfile(path));setfenv(chunk,env)
else chunk=assert(loadfile(path,'t',env)) end
chunk()
w:Initialize()
local function check(left,bottom)
    images={}
    w:Update(.6)
    assert(#images==counts.n and mask,'missing selection icons or shader')
    local rows,seen={},{}
    for i,q in ipairs(images) do
        assert(q.x>=left and q.r<=width and q.y>=bottom and q.t<=height,'icon hit adjacent panel or viewport edge')
        assert(not seen[q.id]);seen[q.id]=true
        local row=rows[q.y] or {first=q.x}
        assert(not row.right or q.x>=row.right)
        row.right=q.r;rows[q.y]=row
        local x,y=(q.x+q.r)/2,(q.y+q.t)/2
        assert(env.MouseOverIcon(x,y)==i-1)
        chosen=nil
        assert(w:MousePress(x,y,1)); w:MouseRelease(x,y,1)
        assert(chosen==1000+q.id,'click and displayed type differ')
    end
    local n=0
    for y,row in pairs(rows) do
        n=n+1
        assert(math.abs(row.first+row.right-width-left)<=3,'row not centred')
        assert(env.MouseOverIcon(row.first-15,y)==-1,'blank area owns clicks')
    end
    local last=images[#images]
    mx,my=(last.x+last.r)/2,(last.y+last.t)/2
    w:DrawScreen()
    assert(tip:sub(5)=='Unit '..last.id,'wrong tooltip')
    return n
end
selectTypes(14)
assert(check(0,0)==1)
local edge=838
wg.ordermenu={getPosition=function() return edge/2/width,.15,edge/2/width,.15 end}
assert(check(edge,0)==1)
assert(env.MouseOverIcon(640,20)==-1)
selectTypes(26);w:SelectionChanged()
assert(check(edge,0)==2)
local oldMask=mask
w:Update(.6)
assert(mask==oldMask,'unchanged HUD rebuilt')
local last=images[#images]
mx,my=(last.x+last.r)/2,(last.y+last.t)/2
assert(w:MousePress(mx,my,3))
w:MouseRelease(mx,my,3)
assert(removed[999] and not removed[1000+last.id] and not removed[2000+last.id])
scale=1.15;edge=925;check(edge,0)
scale=.75;check(edge,0)
width,height,edge=1366,768,622;w:ViewResize();check(edge,0)
width,height,edge=1024,768,812;w:ViewResize();selectTypes(100);w:SelectionChanged();check(edge,0)
edge=width-5;check(math.ceil(edge/2),height*.15)
wg.ordermenu=nil
wg.buildmenu={getBottomPosition=function() return true end,getSize=function() return .14,0 end}
check(0,height*.14)
wg.buildmenu=nil;check(0,0)
selectTypes(0);w:SelectionChanged();w:Update(.2)
assert(not mask and not next(lists) and env.MouseOverIcon(512,20)==-1)
w:Shutdown()
print('PASS: selected units avoid order/build menus, wrap, resize, respect UI scale and retain tooltip, click and shader alignment')

-- The left panel used to extend into the buttons, including its click area.
local info={}
local infoEnv=setmetatable({widget=info,WG={},GL={},gl=gl,Spring=spring,LUAUI_DIRNAME='luaui/'},{__index=_G})
spring.GetSelectedUnitsCount=function() return 1 end
spring.GetSpectatingState=disabled
spring.SetDrawSelectionInfo=noop
spring.SendCommands=noop
local hover='selection'
spring.GetCurrentTooltip=function() return hover end
local printedSize
gl.LoadFont=function(_,size)
    return {
        Begin=noop,End=noop,lineheight=1.2,
        WrapText=function(_,text,limit)
            local columns=math.floor(limit/(size*.5))
            local lines={}
            for line in (text..'\n'):gmatch('(.-)\n') do
                for i=1,#line,columns do lines[#lines+1]=line:sub(i,i+columns-1) end
            end
            return table.concat(lines,'\n'),#lines
        end,
        Print=function(self,text,x,y,px)
            local _,breaks=text:gsub('\n','')
            assert(y-breaks*self.lineheight*px-px*.2>=0,'Long tooltip clipped by bottom of screen')
            assert(text:gsub('\n',''):find(hover:gsub('\n',''),1,true),'Tooltip text lost')
            printedSize=px
        end,
    }
end
gl.DeleteList=function(id) if id then assert(lists[id]);lists[id]=nil end end
local infoPath='luaui/widgets_mosaic/gui_info.lua'
if setfenv then chunk=assert(loadfile(infoPath));setfenv(chunk,infoEnv)
else chunk=assert(loadfile(infoPath,'t',infoEnv)) end
width,height,scale=1920,1031,1.07
chunk()
info:Initialize()
assert(info:MousePress(422,20,1))
local orderX=422
infoEnv.WG.ordermenu={getPosition=function() return orderX/width,.149,416/width,.149 end}
for _,s in ipairs({1.07,.75,1.15}) do
    scale=s
    orderX=math.floor(.2125*height*1.78*scale)+math.floor(.0045*height*scale)
    info:Update(.6)
    assert(not info:MousePress(orderX+1,20,1),'info panel owns first order column')
    assert(info:MousePress(orderX-10,20,1),'info panel shrank too far')
end
infoEnv.WG.ordermenu=nil
info:Update(.01)
assert(info:MousePress(orderX+1,20,1))
info:Update(.1);info:DrawScreen()
local normalSize=assert(printedSize)
hover='Presidential palace of '..string.rep('Grand Marshal of Testland, ',8)..'El Presidente\n<Objective> Protagon must defend / Antagon must destroy\nHealth 15000/15000\nExperience 0.00 Cost 5 Range 0\nGaia'
info:Update(.1);info:DrawScreen()
assert(printedSize>0 and printedSize<normalSize)
hover='selection'
info:Update(.1);info:DrawScreen()
assert(printedSize==normalSize)
info:Shutdown()
print('PASS: info panel releases first command column on late menu load and scale changes')
