-- Local visual only. Borrow the belly light of an airborne Gaia Blackhawk,
-- never its orders, weapons, position or sensors. No aircraft are spawned.
return function(S,Game,defs,gl,GL)
    local api, beams = {}, {}
    local aircraft = defs.air_copter_blackhawk
    local fps, radius = Game.gameSpeed or 30, 600
    local gaia = S.GetGaiaTeamID()
    local frame, ground, pos = S.GetGameFrame, S.GetGroundHeight, S.GetUnitPosition
    local cos,sin,pi = math.cos,math.sin,math.pi
    local scene

    local function visible(id)
        if not id or not S.ValidUnitID(id) or S.GetUnitIsDead(id) then return false end
        local _,full = S.GetSpectatingState()
        if full then return true end
        local los=S.GetUnitLosState(id,S.GetMyAllyTeamID())
        return los and los.los
    end
    local function clear(guard)
        for id,b in pairs(beams) do if b.guard==guard then beams[id]=nil end end
    end
    local function focus(guard,x,z,wide)
        if not aircraft or not x then return end
        local closest,dist=nil,radius^2
        local now=frame()
        for _,id in ipairs(S.GetTeamUnitsByDefs(gaia,aircraft.id) or {}) do
            local prior=beams[id]
            if (not prior or prior.guard==guard or prior.expires<=now) and visible(id)
                and not S.GetUnitIsStunned(id) and not S.GetUnitTransporter(id) then
                local hx,hy,hz=pos(id)
                if hx and hy>ground(hx,hz)+55 then
                    local d=(x-hx)^2+(z-hz)^2
                    if d<dist then closest,dist=id,d end
                end
            end
        end
        if not closest then clear(guard);return end
        local b=beams[closest]
        if not b or b.guard~=guard then
            b={guard=guard,started=now,piece=(S.GetUnitPieceMap(closest) or {}).turrret}
        end
        clear(guard)
        b.x,b.z,b.wide,b.expires=x,z,wide,now+fps
        beams[closest]=b
    end

    function api.Contact(_,guard,id)
        if scene and scene.guard==guard then return end
        if not visible(id) then clear(guard);return end
        local x,_,z=pos(id)
        focus(guard,x,z,false)
        for _,b in pairs(beams) do if b.guard==guard then b.contact=id end end
    end

    function api.Scene(_,phase,guard,x,z,vertical,speaker)
        if phase=="off" then clear(guard);scene=nil;return end
        if phase=="linger" then
            if scene and scene.guard==guard then scene.untilFrame=frame()+4*fps end
            return
        end
        clear(guard)
        if not visible(speaker) then scene=nil;return end
        scene={guard=guard,x=x,z=z,vertical=vertical==1,speaker=speaker,
            sweep=phase=="sweep",started=frame(),untilFrame=frame()+50*fps}
        focus(guard,x,z,true)
        scene.refresh=frame()+15
    end

    local function cone(hx,hy,hz,x,y,z,r,alpha)
        gl.Color(0.72,0.86,1,alpha*0.095)
        gl.Vertex(hx,hy,hz)
        gl.Color(0.60,0.83,1,alpha*0.024)
        for i=0,20 do
            local a=i*pi/10
            gl.Vertex(x+r*cos(a),y,z+r*sin(a))
        end
    end
    local function pool(x,y,z,r,alpha)
        gl.Color(0.72,0.89,1,alpha*0.46)
        gl.Vertex(x,y,z)
        gl.Color(0.55,0.77,1,0)
        for i=0,20 do
            local a=i*pi/10
            local px,pz=x+r*cos(a),z+r*sin(a)
            gl.Vertex(px,ground(px,pz)+2,pz)
        end
    end

    function api.Draw()
        if not scene and not next(beams) then return end
        local now=frame()
        local _,full=S.GetSpectatingState()
        local ally=S.GetMyAllyTeamID()
        if scene then
            if now>=scene.untilFrame then clear(scene.guard);scene=nil
            elseif now>=scene.refresh then
                scene.refresh=now+15
                if full or S.IsPosInLos(scene.x,ground(scene.x,scene.z),scene.z,ally) then
                    focus(scene.guard,scene.x,scene.z,true)
                end
            end
        end
        for id,b in pairs(beams) do
            if now>=b.expires or not visible(id) or S.GetUnitTeam(id)~=gaia
                or S.GetUnitDefID(id)~=aircraft.id or (b.contact and not visible(b.contact)) then
                beams[id]=nil
            else
                local hx,hy,hz
                if b.piece then hx,hy,hz=S.GetUnitPiecePosDir(id,b.piece) end
                if not hx then hx,hy,hz=pos(id) end
                local x,z=b.x,b.z
                if b.contact then x,_,z=pos(b.contact) end
                if x and scene and scene.guard==b.guard and scene.sweep then
                    local offset=55*sin((now-scene.started)*1.25/fps)
                    if scene.vertical then z=z+offset else x=x+offset end
                end
                if x and hx and (x-hx)^2+(z-hz)^2<=radius^2 and hy>ground(hx,hz)+40 then
                    local y=ground(x,z)+2
                    if (full or S.IsPosInLos(x,y,z,ally)) and S.IsSphereInView(x,y,z,90) then
                        local r=b.wide and 80 or 42
                        local alpha=math.min(1,(now-b.started+1)/10)
                        if scene and scene.guard==b.guard then alpha=math.min(alpha,(scene.untilFrame-now)/fps) end
                        gl.DepthTest(true)
                        gl.Blending(GL.SRC_ALPHA,GL.ONE)
                        gl.BeginEnd(GL.TRIANGLE_FAN,cone,hx,hy,hz,x,y,z,r,alpha)
                        gl.BeginEnd(GL.TRIANGLE_FAN,pool,x,y,z,r,alpha)
                        gl.Blending(GL.SRC_ALPHA,GL.ONE_MINUS_SRC_ALPHA)
                        gl.DepthTest(false)
                        gl.Color(1,1,1,1)
                    end
                end
            end
        end
    end
    return api
end
