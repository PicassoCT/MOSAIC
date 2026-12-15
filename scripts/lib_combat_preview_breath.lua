-- Additive chest/shoulder breathing during standing recovery. The existing
-- clip coroutine owns the finite updates; no idle polling thread is created.
local M={styles={[1]=true,[2]=true,[3]=true,[4]=true,[5]=true,[6]=true,[18]=true}}
local pi,sin,min,max,abs=math.pi,math.sin,math.min,math.max,math.abs
local function delta(a,b)return (a-b+pi)%(2*pi)-pi end
function M.new(map)
    local profiles={
        [map.UpBody or map.Torso]={[1]=4,[3]=.8},
        [map.Head1 or map.Head]={[1]=-2,[3]=-.5},
        [map.UpArm1]={[1]=-2.5,[3]=1},[map.UpArm2]={[1]=-3,[3]=-1},
    }
    local frame=Spring.GetGameFrame
    local rotation=Spring.UnitScript.GetPieceRotation
    local offsets,started,phase={},frame(),0
    local function amount(piece,axis,at,source,style,ending)
        local amplitude=profiles[piece] and profiles[piece][axis]
        if not amplitude then return 0 end
        local contact=style==18 and 15 or 12
        local recovery=min(1,max(0,(source-contact-3)/max(1,ending-contact-3)))
        local weight=.12+.88*recovery
        local fatigue=min(1,.35+(at-started)/1350)
        local lag=piece==map.UpArm2 and .35 or piece==(map.Head1 or map.Head) and -.25 or 0
        return math.rad(amplitude)*fatigue*weight*sin((at-started)*2*pi/36+phase+lag)
    end
    return {
        reset=function(slot)offsets={};started=frame();phase=(slot-1)*2.1 end,
        clear=function()offsets={} end,
        segment=function(commands,startFrame,sourceStart,sourceEnd,speed,style,ending)
            local channels={}
            for _,cmd in ipairs(commands) do
                if cmd.c=='turn' and profiles[cmd.p] and profiles[cmd.p][cmd.a] then
                    local angles={rotation(cmd.p)}
                    local from=angles[cmd.a]-((offsets[cmd.p] or {})[cmd.a] or 0)
                    channels[#channels+1]={piece=cmd.p,axis=cmd.a,from=from,step=delta(cmd.t,from),speed=cmd.s*speed}
                else
                    (cmd.c=='turn' and Turn or Move)(cmd.p,cmd.a,cmd.t,cmd.s*speed)
                end
            end
            local begin=frame()
            local finish=startFrame+math.ceil(sourceEnd/speed)
            repeat
                local now=frame()
                local nextFrame=min(finish,now+3)
                local seconds=max(1,nextFrame-now)/30
                local elapsed=max(0,nextFrame-begin)/30
                local source=min(sourceEnd,sourceStart+max(0,nextFrame-begin)*speed)
                for _,c in ipairs(channels) do
                    local step=min(abs(c.step),c.speed*elapsed)*(c.step<0 and -1 or 1)
                    local offset=amount(c.piece,c.axis,nextFrame,source,style,ending)
                    local target=c.from+step+offset
                    local angles={rotation(c.piece)}
                    Turn(c.piece,c.axis,target,max(.01,abs(delta(target,angles[c.axis]))/seconds))
                    offsets[c.piece]=offsets[c.piece] or {};offsets[c.piece][c.axis]=offset
                end
                local remaining=nextFrame-frame()
                if remaining>0 then Sleep(remaining*34) end
            until frame()>=finish
        end,
    }
end
return M
