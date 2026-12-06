local frame,runs,errors=0,0,{}
local e=setmetatable({gadget={},GG={},Spring={GetGameFrame=function()return frame end,
    Echo=function(message)errors[#errors+1]=message end},
    gadgetHandler={IsSyncedCode=function()return true end}},{__index=_G})
assert(loadfile('luarules/gadgets/game_eventstream.lua','t',e))()
local stream=e.GG.EventStream
local broken=stream:CreateEvent(function()error('expected failure')end,{},1)
local other=stream:CreateEvent(function(_,f,p)
    runs=runs+1
    assert(p.count==runs);p.count=p.count+1
    if runs<3 then return f+1,p end
end,{count=1},1)
for i=1,100 do frame=i;e.gadget:GameFrame(frame) end
assert(runs==3 and not stream[broken] and not stream[other],'failed callback stranded other events or leaked itself')
assert(#errors==1 and errors[1]:find('expected failure',1,true),'callback error was hidden or repeated')
local later
stream:CreateEvent(function()stream:DeactivateEvent(later)end,{},101)
later=stream:CreateEvent(function()error('cancelled callback ran')end,{},101)
frame=101;e.gadget:GameFrame(frame);assert(#errors==1 and not stream[later])
print('PASS: callback failure isolation, logged once, survivor rescheduling, completion and same-bucket cancellation')
