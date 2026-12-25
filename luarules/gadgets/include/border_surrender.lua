-- One possible incident per match. A match ID is stable across all peers
-- and replays. No repeated rolls on pedestrians, frames, or patrol changes.
local M={}
function M.Selected(gameID)
    if type(gameID)~="string" or #gameID~=32 or not gameID:match("^%x+$") then return false end
    return tonumber(gameID:sub(9,16),16)%20==0
end

function M.New(S,Game,CMD,eligible,closedEdge,scatter,signal)
    local self={}
    local fps=Game.gameSpeed or 30
    local dubai=(Game.mapName or ""):lower():find("lastdayofdubai",1,true)
    local members,slots={},{}
    local scripts=S.UnitScript
    local function pose(id,mode)
        local env=scripts.GetScriptEnv(id)
        if env and env.borderSurrender then
            return scripts.CallAsUnit(id,env.borderSurrender,mode)
        end
    end
    local function desert(x,z)
        if S.GetGroundHeight(x,z)<=0 then return false end
        local first,second=S.GetGroundInfo(x,z)
        local name=type(first)=="string" and first or second
        if type(name)~="string" then return false end
        name=name:lower()
        -- Dubai's terrain map distinguishes Ground and Street only.
        return (dubai and name=="ground") or name=="sand" or name=="desert" or name=="dunes"
    end
    local function available(id)
        return eligible(id) and not S.GetUnitIsStunned(id)
            and #(S.GetUnitIsTransporting(id) or {})==0 and pose(id,"check")
    end
    local function endScene(completed)
        local guard=self.guard
        self.edge,self.guard,self.target=nil,nil,nil
        signal(completed and "linger" or "off",guard.id)
        for _,slot in ipairs(slots) do
            local id=slot.id
            if members[id] and S.ValidUnitID(id) and not S.GetUnitIsDead(id) then
                pose(id,"release")
                if eligible(id) then S.GiveOrderToUnit(id,CMD.STOP,{}, {}) end
            end
        end
        members,slots={},{}
    end
    function self.Cancel() if self.guard then endScene(false) end end
    function self.Owns(id) return members[id]~=nil end
    function self.Removed(id)
        if not members[id] then return end
        members[id]=nil
        if id==self.target then
            self.target=nil
            self.witnessed=true
            if not next(members) then endScene(true) end
        else
            self.cancelled=true
        end
    end
    function self.Hit(id,attacker)
        if self.target==id and self.guard and attacker==self.guard.id then self.witnessed=true end
    end
    function self.CanEngage(id,attacker)
        if id~=self.target or self.cancelled or not self.guard or attacker~=self.guard.id then return false end
        if not eligible(id) then return false end
        local slot=members[id]
        local x,_,z=S.GetUnitPosition(id)
        return slot and closedEdge(id,x,z)==self.edge and (x-slot.x)^2+(z-slot.z)^2<=16^2
    end
    function self.Try(group,guard,edge,frame,challenges)
        if self.used or self.edge or #group<3 then return false end
        local chosen={}
        for _,p in ipairs(group) do
            local state=challenges[p.id]
            if p.visible and state and state.guard==guard and state.fire and state.refused
                and (not chosen[1] or (p.x-chosen[1].x)^2+(p.z-chosen[1].z)^2<160^2)
                and desert(p.x,p.z) and available(p.id) then
                chosen[#chosen+1]=p
                if #chosen==3 then break end
            end
        end
        if #chosen<3 then return false end
        local vertical=edge<=2
        table.sort(chosen,function(a,b)
            local u,v=vertical and a.z or a.x,vertical and b.z or b.x
            return u<v or (u==v and a.id<b.id)
        end)
        local x,z=chosen[2].x,chosen[2].z
        local depth=145
        if vertical then x=edge==1 and depth or Game.mapSizeX-depth
        else z=edge==3 and depth or Game.mapSizeZ-depth end
        local row={}
        for i,p in ipairs(chosen) do
            local shift=(i-2)*48
            local tx,tz=x+(vertical and 0 or shift),z+(vertical and shift or 0)
            local ty=S.GetGroundHeight(tx,tz)
            if closedEdge(p.id,tx,tz)~=edge or not desert(tx,tz)
                or math.abs(ty-S.GetGroundHeight(x,z))>8
                or not S.TestMoveOrder(S.GetUnitDefID(p.id),tx,ty,tz,0,0,0,true,true,false) then
                return false
            end
            row[i]={id=p.id,x=tx,y=ty,z=tz}
        end
        self.guard,self.edge,self.used,self.deadline=guard,edge,true,frame+20*fps
        self.x,self.z=x,z
        slots=row
        for _,s in ipairs(row) do
            members[s.id]=s
            challenges[s.id]=nil
            pose(s.id,"surrender")
            S.GiveOrderToUnit(s.id,CMD.MOVE,{s.x,s.y,s.z},{})
        end
        signal("sweep",guard.id,x,z,vertical and 1 or 0,row[2].id)
        return true
    end
    function self.Step(group,guard,frame)
        if guard~=self.guard or S.GetUnitIsStunned(guard.id) or self.cancelled or frame>=self.deadline then endScene(false);return end
        local live,aligned=0,true
        for _,p in ipairs(group) do
            local s=members[p.id]
            if s and p.visible then s.seen=frame end
        end
        if self.witnessed then
            self.witnessed=nil
            for _,p in ipairs(group) do
                if not members[p.id] and p.visible and (p.x-self.x)^2+(p.z-self.z)^2<210^2 then
                    scatter(p,self.edge,frame)
                end
            end
        end
        for _,s in ipairs(slots) do
            if members[s.id] then
                if s.seen~=frame or not available(s.id) or closedEdge(s.id,s.x,s.z)~=self.edge then
                    endScene(false);return
                end
                live=live+1
                local x,_,z=S.GetUnitPosition(s.id)
                local d=(x-s.x)^2+(z-s.z)^2
                if not s.still and d<=12^2 then
                    S.GiveOrderToUnit(s.id,CMD.STOP,{}, {})
                    s.still=true
                end
                if s.still and d>16^2 then endScene(false);return end
                if not s.still then aligned=false end
            end
        end
        if live==0 then endScene(true);return end
        if not aligned then return end
        if not self.fireAt then
            self.fireAt,self.deadline=frame+8*fps,frame+45*fps
            signal("hold",guard.id,self.x,self.z,self.edge<=2 and 1 or 0,slots[2].id)
        end
        if frame<self.fireAt then return end
        -- Normal weapon, reload, terrain and damage rules. Never delete
        -- a surrendered civilian to simulate a successful shot.
        for _,s in ipairs(slots) do
            if members[s.id] then self.target=s.id;return s.id end
        end
    end
    return self
end
return M
