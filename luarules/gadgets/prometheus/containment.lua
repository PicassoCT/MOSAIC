-- A boundary spans the map: water and public, blocking city buildings are
-- anchors; every remaining crossing must fit a checkpoint and a vehicle lane.
-- No hidden enemy positions, global GG, RNG, new call-ins or terrain edits.
local policy = VFS.Include('luarules/configs/prometheus/containment.lua')
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
local function point(axis,cut,along)
    if axis==1 then return {x=cut,z=along} end
    return {x=along,z=cut}
end
local function normal(p,axis) return axis==1 and p.x or p.z end
local function longitudinal(p,axis) return axis==1 and p.z or p.x end

return function(side,terrain)
    local M={status=side=='protagon' and 'waiting: economy' or 'not applicable'}
    local checkpoint,wall=UnitDefNames.checkpoint,UnitDefNames.brehmerwall
    local plan,search,nextSearch=nil,nil,0
    local geometryCache,geometryFrame
    local failedLines={}
    local reserved={}
    local enabled=side=='protagon' and checkpoint and wall and Spring.Pos2BuildPos
        and Spring.GetGroundHeight and Spring.GetUnitBlocking
        and checkpoint.xsize and checkpoint.zsize and wall.xsize and wall.zsize
    local step=policy.sampleStep

    local function snapshot(houses)
        local geometry={cells={},houses={},byID={}}
        for _,h in ipairs(houses) do
            local def=UnitDefs[Spring.GetUnitDefID(h.id) or -1]
            if def and Spring.GetUnitBlocking(h.id) and def.xsize and def.zsize then
                local rx,rz=def.xsize*4,def.zsize*4 -- UnitDefs sizes are 8-unit squares.
                local facing=Spring.GetUnitBuildFacing and Spring.GetUnitBuildFacing(h.id) or 0
                if facing%2==1 then rx,rz=rz,rx end
                local box={id=h.id,x=h.pos.x,z=h.pos.z,rx=rx,rz=rz}
                geometry.houses[#geometry.houses+1]=box
                geometry.byID[h.id]=box
                for x=floor((box.x-rx)/256),floor((box.x+rx)/256) do
                    for z=floor((box.z-rz)/256),floor((box.z+rz)/256) do
                        local key=x..':'..z
                        local cell=geometry.cells[key] or {};geometry.cells[key]=cell
                        cell[#cell+1]=box
                    end
                end
            end
        end
        return geometry
    end
    local function open(geometry,p)
        if p.x<0 or p.z<0 or p.x>=Game.mapSizeX or p.z>=Game.mapSizeZ
            or Spring.GetGroundHeight(p.x,p.z)<0 then return false end
        for _,b in ipairs(geometry.cells[floor(p.x/256)..':'..floor(p.z/256)] or {}) do
            if abs(p.x-b.x)<b.rx and abs(p.z-b.z)<b.rz then return false end
        end
        return true
    end
    local function snapped(name,p,facing)
        local def=UnitDefNames[name]
        local x,y,z=Spring.Pos2BuildPos(def.id,p.x,Spring.GetGroundHeight(p.x,p.z),p.z,facing)
        if x then return {name=name,pos={x=x,y=y,z=z},facing=facing} end
    end
    local function buildable(slot)
        local p=slot.pos
        local result,feature=Spring.TestBuildOrder(UnitDefNames[slot.name].id,p.x,p.y,p.z,slot.facing)
        -- Operatives cannot reclaim. A moving car can clear a site on a later tick.
        return result and result>1 and not feature
    end
    local function structureAt(slot,context)
        for _,u in ipairs(context.structures) do
            if u.name==slot.name and distance(u.pos,slot.pos)<step^2 then return u end
        end
    end
    local vehicle=UnitDefNames.truck_western0 or UnitDefNames.ground_truck_mg
    local function traversable(geometry,p,unit)
        return open(geometry,p) and (not unit or not Spring.TestMoveOrder or
            Spring.TestMoveOrder(unit.id,p.x,Spring.GetGroundHeight(p.x,p.z),p.z,0,0,0,true,false,false))
    end
    local function clearPassage(geometry,gate)
        local setback=normal(gate.slot.pos,gate.axis)-gate.cut
        for across=min(0,setback)-policy.passageDepth,max(0,setback)+policy.passageDepth,32 do
            -- Keep the middle vehicle lane clear even on an already narrow road.
            for along=-32,32,32 do
                local p=point(gate.axis,gate.cut+across,gate.center+along)
                if not traversable(geometry,p,vehicle) then return false end
            end
        end
        return true
    end
    local function candidate(line,geometry,context)
        if (failedLines[line.axis..':'..line.cut] or 0)>context.frame then return end
        if not line.anchored or #line.gaps==0 or #line.gaps>policy.maximumGates then return end
        local result={axis=line.axis,cut=line.cut,gates={},walls={},geometry=geometry}
        local wallLength=max(wall.xsize,wall.zsize)*8
        local facing=(wall.zsize>=wall.xsize) and (line.axis==1 and 0 or 1)
            or (line.axis==1 and 1 or 0)
        local cost=0
        for _,gap in ipairs(line.gaps) do
            local width=gap[2]-gap[1]
            if width<policy.minimumCrossingWidth or width>policy.maximumGap then return end
            local n=max(0,floor((width-policy.passageWidth)/wallLength))
            local left=floor(n/2)
            local center=(gap[1]+left*wallLength+gap[2]-(n-left)*wallLength)/2
            local slot
            for _,offset in ipairs(policy.checkpointOffsets) do
                -- The model's lane is along X at facing 0, Z at facing 1.
                -- Traffic crosses the partition along its normal.
                local option=snapped('checkpoint',point(line.axis,line.cut+offset,center),line.axis-1)
                -- A setback must still cover the whole crossing with the
                -- checkpoint's 125-unit reveal radius, including grid rounding.
                local covered=offset==0 or width-n*wallLength<=policy.passageWidth+step*2
                if covered and option and (structureAt(option,context) or buildable(option)) then slot=option;break end
            end
            if not slot then return end
            local gate={axis=line.axis,cut=line.cut,center=longitudinal(slot.pos,line.axis),slot=slot}
            -- Grid snapping cannot move the checkpoint out of the protected lane.
            if abs(normal(slot.pos,line.axis)-line.cut)>64 or
                abs(gate.center-center)>step or not clearPassage(geometry,gate) then return end
            result.gates[#result.gates+1]=gate
            cost=cost+(checkpoint.metalCost or 0)
            for i=1,n do
                local at=i<=left and (gap[1]+(i-.5)*wallLength)
                    or (gap[2]-(i-left-.5)*wallLength)
                local segment
                -- A half-width stagger follows building corners without opening
                -- a vehicle-sized gap between adjoining wall segments.
                local halfWidth=min(wall.xsize,wall.zsize)*4
                for _,shift in ipairs({0,-halfWidth,halfWidth}) do
                    local option=snapped('brehmerwall',point(line.axis,line.cut+shift,at),facing)
                    if option and (structureAt(option,context) or buildable(option)) then segment=option;break end
                end
                if not segment or
                    abs(longitudinal(segment.pos,line.axis)-gate.center)<policy.passageWidth/2+wallLength/2 then return end
                result.walls[#result.walls+1]=segment
                cost=cost+(wall.metalCost or 0)
            end
        end
        if #result.walls>policy.maximumWalls then return end
        local fromHome=abs(normal(context.home,line.axis)-line.cut)
        if fromHome<256 or fromHome>policy.maximumBuilderDistance then return end
        local separating=0
        for _,target in ipairs(context.targets) do
            if target.kind=='enemy' and (normal(target.pos,line.axis)-line.cut)
                *(normal(context.home,line.axis)-line.cut)<0 then separating=separating+1 end
        end
        result.score=cost+fromHome*.1+line.imbalance*400-min(separating,4)*50
        result.slots={}
        -- Establish all controlled passages before filling any gaps with walls.
        for _,gate in ipairs(result.gates) do result.slots[#result.slots+1]=gate.slot end
        for _,segment in ipairs(result.walls) do result.slots[#result.slots+1]=segment end
        for i,slot in ipairs(result.slots) do
            slot.key=line.axis..':'..line.cut..':'..i
            slot.attempts=0;slot.retry=0
        end
        return result
    end
    local function beginSearch(context)
        local geometry=snapshot(context.houses)
        -- Occupied districts tell us where to divide the city. Only solid
        -- houses and water actually close a route. A passable house must
        -- never leave an unguarded gap in a claimed boundary.
        if #context.houses<4 then return end
        local lines={}
        for axis=1,2 do
            local coordinates={}
            for _,h in ipairs(context.houses) do coordinates[#coordinates+1]=normal(h.pos,axis) end
            table.sort(coordinates)
            local used={}
            for _,fraction in ipairs(policy.candidateFractions) do
                local index=max(1,min(#coordinates-1,floor(#coordinates*fraction)))
                -- Sample between building rows, rather than always through their centres.
                local middle=(coordinates[index]+coordinates[index+1])/2
                for _,offset in ipairs(policy.candidateOffsets) do
                    local cut=floor((middle+offset)/step+.5)*step
                    if not used[cut] then
                        used[cut]=true
                        local before=0
                        for _,v in ipairs(coordinates) do if v<cut then before=before+1 end end
                        local balance=min(before,#coordinates-before)/#coordinates
                        if balance>=policy.minimumPartition then
                            lines[#lines+1]={axis=axis,cut=cut,imbalance=abs(before/#coordinates-.5),
                                cursor=0,gaps={},extent=axis==1 and Game.mapSizeZ or Game.mapSizeX}
                        end
                    end
                end
            end
        end
        return {geometry=geometry,lines=lines,index=1}
    end
    local function searchTick(context)
        local remaining=policy.samplesPerTick
        while remaining>0 and search.lines[search.index] do
            local line=search.lines[search.index]
            local pass=open(search.geometry,point(line.axis,line.cut,line.cursor+step/2))
            if not pass and line.cursor>0 and line.cursor+step<line.extent then line.anchored=true end
            if pass and not line.start then line.start=line.cursor end
            if line.start and (not pass or line.cursor+step>=line.extent) then
                line.gaps[#line.gaps+1]={line.start,pass and line.extent or line.cursor}
                line.start=nil
            end
            line.cursor=line.cursor+step;remaining=remaining-1
            if line.start and line.cursor-line.start>policy.maximumGap then
                -- An open field cannot be closed within this doctrine's budget.
                line.rejected=true;line.cursor=line.extent
            end
            if line.cursor>=line.extent then
                if not line.rejected then
                    local proposal=candidate(line,search.geometry,context)
                    if proposal and (not search.best or proposal.score<search.best.score) then search.best=proposal end
                end
                search.index=search.index+1
            end
        end
        if not search.lines[search.index] then
            plan=search.best;search=nil;nextSearch=context.frame+policy.retryFrames
            M.status=plan and ('planned '..#plan.gates..' crossings / '..#plan.walls..' walls')
                or 'waiting: no affordable anchored dividing line'
        else M.status='surveying city boundaries' end
    end
    local function guards(context)
        local force={}
        for _,u in ipairs(context.guards) do force[#force+1]=u end
        local limit=min(#plan.gates,floor(#force/2))
        if #force<policy.minimumGuardForce or context.emergency then return end
        for _,gate in ipairs(plan.gates) do
            local structure=structureAt(gate.slot,context)
            if limit>0 and structure and structure.ready then
                local best,score
                for _,u in ipairs(force) do
                    if not reserved[u.id] then
                        local d=distance(u.pos,gate.slot.pos)
                        if not score or d<score then best,score=u,d end
                    end
                end
                if best then
                    -- Keep the guard off the lane, including at a setback gate.
                    local sign=normal(context.home,plan.axis)<plan.cut and -1 or 1
                    local front=normal(gate.slot.pos,plan.axis)
                    local depth=sign*policy.passageDepth+(sign<0 and min(front,plan.cut) or max(front,plan.cut))
                    local def=UnitDefs[Spring.GetUnitDefID(best.id) or -1] or vehicle
                    for side=-1,1,2 do
                        local post=point(plan.axis,depth,gate.center+side*policy.passageWidth/2)
                        if traversable(geometryCache,post,def) then
                            reserved[best.id]=true;limit=limit-1
                            if distance(best.pos,post)>32^2 then context.move(best.id,post,'defend checkpoint',CMD.FIGHT) end
                            break
                        end
                    end
                end
            end
        end
    end
    -- When a citywide line is infeasible, cover observed production sites.
    -- The caller supplies public evidence only. Never follow a hidden unit.
    local nextWatch=0
    local directions={{1,0},{0,1},{-1,0},{0,-1}}
    -- Only district posts lack a planned exit axis. Index the published
    -- street centrelines once per revision, never individual cars or paths.
    local streetCells,streetRevision
    local cellSize=policy.watchSpacing
    local function streets()
        local get=Spring.GetGameRulesParam
        local revision=get and get('city_roads_revision')
        if not revision or revision==streetRevision then return streetCells end
        local n=get('city_roads_chunks')
        if not n or n<1 or n>2048 then return end
        local chunks={}
        for i=1,n do
            chunks[i]=get('city_roads_chunk_'..i)
            if type(chunks[i])~='string' then return end
        end
        local ok,network=pcall(VFS.Include('scripts/lib_city_roads.lua').decode,table.concat(chunks))
        if not ok then return end
        streetRevision=revision
        if #network.roads==0 then streetCells=nil;return end
        streetCells={}
        for _,road in ipairs(network.roads) do
            for i=2,#road.points do
                local a,b=road.points[i-1],road.points[i]
                local dx,dz=b[1]-a[1],b[2]-a[2]
                local length=max(abs(dx),abs(dz))
                -- A cardinal build facing cannot follow a sharp diagonal.
                if length>0 and min(abs(dx),abs(dz))<=length*.5
                    and min(a[1],b[1],a[2],b[2])>=0 and max(a[1],b[1])<=Game.mapSizeX
                    and max(a[2],b[2])<=Game.mapSizeZ then
                    local steps=math.ceil(length/32)
                    local facing=abs(dx)>abs(dz) and 0 or 1
                    for j=0,steps-1 do
                        local x,z=a[1]+dx*(j+.5)/steps,a[2]+dz*(j+.5)/steps
                        local key=floor(x/cellSize)..':'..floor(z/cellSize)
                        local cell=streetCells[key] or {}
                        streetCells[key]=cell
                        cell[#cell+1]={x=x,z=z,facing=facing}
                    end
                end
            end
        end
        return streetCells
    end
    local function districtSite(name,pos,offset,geometry)
        local function usable(p,facing)
            local slot=snapped(name,p,facing)
            if not slot or not buildable(slot) then return end
            if name=='checkpoint' then
                local axis=facing+1
                if not clearPassage(geometry,{axis=axis,cut=normal(slot.pos,axis),
                    center=longitudinal(slot.pos,axis),slot=slot}) then return end
            end
            return slot
        end
        local cells=name=='checkpoint' and streets()
        if cells then
            local cx,cz=floor(pos.x/cellSize),floor(pos.z/cellSize)
            local candidates={}
            for x=cx-1,cx+1 do for z=cz-1,cz+1 do
                local cell=cells[x..':'..z]
                if cell then
                    for _,p in ipairs(cell) do
                        local d=distance(pos,p)
                        if d>=96^2 and d<(cellSize-step)^2 then
                            candidates[#candidates+1]={point=p,score=abs(d-offset^2),index=#candidates}
                        end
                    end
                end
            end end
            table.sort(candidates,function(a,b)
                if a.score==b.score then return a.index<b.index end
                return a.score<b.score
            end)
            for i=1,min(#candidates,12) do
                local p=candidates[i].point
                local slot=usable(p,p.facing)
                if slot then return slot end
            end
            return
        end
        -- Without a street network, try a clear lane parallel to the frontage.
        for _,dir in ipairs(directions) do
            local facing=name=='checkpoint' and dir[1]~=0 and 1 or 0
            local slot=usable({x=pos.x+dir[1]*offset,z=pos.z+dir[2]*offset},facing)
            if slot then return slot end
        end
    end
    -- Find adjacent completed wall ends on the same line. Skipping over an
    -- intervening segment would invent a gate in the middle of a solid wall.
    local function wallOpenings(structures,offer)
        local ends={}
        local length=max(wall.xsize,wall.zsize)*8
        for _,u in ipairs(structures) do
            if u.ready and u.name=='brehmerwall' then
                local facing=Spring.GetUnitBuildFacing(u.id)
                if facing then
                    local axis=1+facing%2
                    if wall.xsize>wall.zsize then axis=3-axis end
                    ends[#ends+1]={axis=axis,cut=normal(u.pos,axis),at=longitudinal(u.pos,axis)}
                end
            end
        end
        table.sort(ends,function(a,b)
            if a.axis~=b.axis then return a.axis<b.axis end
            if a.cut~=b.cut then return a.cut<b.cut end
            return a.at<b.at
        end)
        for i=2,#ends do
            local a,b=ends[i-1],ends[i]
            local width=b.at-a.at-length
            if a.axis==b.axis and a.cut==b.cut and width>=policy.passageWidth and width<=policy.crossingWidth then
                local p=point(a.axis,a.cut,(a.at+b.at)/2)
                p.facing,p.width=a.axis-1,width
                offer(p,'wall gap')
            end
        end
    end

    local function crossingSite(context)
        local candidates={}
        local function offer(p,kind)
            if p.width<policy.minimumCrossingWidth or p.width>policy.crossingWidth then return end
            for _,u in ipairs(context.structures) do
                if u.name=='checkpoint' and distance(u.pos,p)<policy.watchSpacing^2 then return end
            end
            local nearest,travel
            for _,u in ipairs(context.builders) do
                local d=distance(u.pos,p)
                if d<policy.maximumBuilderDistance^2 and (not travel or d<travel)
                    and (not terrain or not terrain.ready or terrain.Connected(u.pos,p)~=false) then
                    nearest,travel=u,d
                end
            end
            if nearest then
                candidates[#candidates+1]={pos=p,kind=kind,builder=nearest,
                    score=math.sqrt(travel)+p.width*2,index=#candidates+1}
            end
        end
        if terrain and terrain.ready then
            for _,p in ipairs(terrain.crossings or {}) do offer(p,'terrain crossing') end
        end
        if Spring.GetUnitBuildFacing then wallOpenings(context.structures,offer) end
        if #candidates==0 then return end
        table.sort(candidates,function(a,b)
            if a.score==b.score then return a.index<b.index end
            return a.score<b.score
        end)
        local geometry=snapshot(context.houses)
        -- The survey is coarse and may include a non-buildable bridge deck.
        -- Try both approaches, retaining the traffic axis and the lane checks.
        for i=1,min(#candidates,policy.crossingChecks) do
            local c=candidates[i]
            local axis=c.pos.facing+1
            local cut,center=normal(c.pos,axis),longitudinal(c.pos,axis)
            for _,offset in ipairs(policy.crossingOffsets) do
                local slot=snapped('checkpoint',point(axis,cut+offset,center),c.pos.facing)
                if slot and abs(longitudinal(slot.pos,axis)-center)<=step
                    and distance(c.builder.pos,slot.pos)<policy.maximumBuilderDistance^2
                    and context.risk(slot.pos,500)<2 and buildable(slot)
                    and clearPassage(geometry,{axis=axis,cut=cut,center=longitudinal(slot.pos,axis),slot=slot}) then
                    return slot,c.builder.id,c.kind
                end
            end
        end
    end

    local function watchDistrict(context)
        if context.emergency or context.frame<nextWatch or #context.builders==0
            or next(context.pending) then return end
        nextWatch=context.frame+policy.watchInterval
        local totals={checkpoint=0,spycam=0}
        for _,u in ipairs(context.structures) do
            if totals[u.name] then totals[u.name]=totals[u.name]+1 end
        end
        local site,builder,best,geometry,kind
        if totals.checkpoint<policy.localPosts.checkpoint.limit
            and context.metal-(checkpoint.metalCost or 0)>=max(policy.reserveMetal,context.reserveMetal)
            and context.energy-(checkpoint.energyCost or 0)>=max(policy.reserveEnergy,context.reserveEnergy) then
            site,builder,kind=crossingSite(context)
        end
        for _,lead in ipairs(context.targets) do
            if kind then break end
            if lead.kind=='production' then
                local covered={}
                for _,u in ipairs(context.structures) do
                    if distance(u.pos,lead.pos)<policy.watchSpacing^2 then covered[u.name]=true end
                end
                local name=not covered.checkpoint and 'checkpoint' or 'spycam'
                local spec,def=policy.localPosts[name],UnitDefNames[name]
                if not covered[name] and def and totals[name]<spec.limit
                    and context.metal-(def.metalCost or 0)>=max(policy.reserveMetal,context.reserveMetal)
                    and context.energy-(def.energyCost or 0)>=max(policy.reserveEnergy,context.reserveEnergy)
                    and context.risk(lead.pos,500)<2 then
                    local nearest,travel
                    for _,u in ipairs(context.builders) do
                        local d=distance(u.pos,lead.pos)
                        if d<policy.maximumBuilderDistance^2 and (not travel or d<travel) then
                            nearest,travel=u.id,d
                        end
                    end
                    if nearest and (not best or travel<best) then
                        if name=='checkpoint' and not geometry then geometry=snapshot(context.houses) end
                        local slot=districtSite(name,lead.pos,spec.offset,geometry)
                        if slot then site,builder,best=slot,nearest,travel end
                    end
                end
            end
        end
        if site and context.build(builder,site.name,{pos=site.pos,facing=site.facing,
            containment='watch:'..site.pos.x..':'..site.pos.z}) then
            M.status=kind and ('guarding '..kind) or ('watching district: '..site.name)
        end
    end
    function M.Update(context)
        reserved={}
        if not enabled then return end
        if context.frame<policy.startFrame or context.servers<policy.minimumServers then
            M.status='waiting: established income';return
        end
        if not plan then
            if not search and context.frame>=nextSearch then
                search=beginSearch(context);nextSearch=context.frame+policy.retryFrames
                if not search then M.status='waiting: four city sites' end
            end
            if search then searchTick(context) end
            if not plan then
                if not search then watchDistrict(context) end
                return
            end
        end
        -- Refresh public anchors: a destroyed building must never be treated as
        -- a permanent wall. Do not silently close a newly obstructed passage.
        if not geometryCache or context.frame>=(geometryFrame or 0)+900 then
            geometryCache=snapshot(context.houses);geometryFrame=context.frame
        end
        local geometry=geometryCache
        for _,b in ipairs(plan.geometry.houses) do
            local radius=plan.axis==1 and b.rx or b.rz
            if abs(normal(b,plan.axis)-plan.cut)<radius+step then
                local current=geometry.byID[b.id]
                if not current or current.x~=b.x or current.z~=b.z then
                    plan=nil;search=nil;nextSearch=context.frame
                    M.status='replanning: boundary anchor lost';return
                end
            end
        end
        for _,gate in ipairs(plan.gates) do
            if not clearPassage(geometry,gate) then M.status='waiting: passage obstructed';return end
        end
        guards(context)
        local checkpoints,walls=0,0
        for _,u in ipairs(context.structures) do
            if u.name=='checkpoint' then checkpoints=checkpoints+1 elseif u.name=='brehmerwall' then walls=walls+1 end
        end
        local ordered={}
        for _,slot in ipairs(plan.slots) do
            local existing=structureAt(slot,context)
            local priority=(context.pending[slot.key] or existing and not existing.ready) and 0
                or (existing and 1 or (slot.name=='checkpoint' and 2 or 3))
            local travel=math.huge
            for _,builder in ipairs(context.builders) do travel=min(travel,distance(builder.pos,slot.pos)) end
            ordered[#ordered+1]={slot=slot,priority=priority,travel=travel}
        end
        table.sort(ordered,function(a,b)
            if a.priority~=b.priority then return a.priority<b.priority end
            if a.travel~=b.travel then return a.travel<b.travel end
            return a.slot.key<b.slot.key
        end)
        local completed=0
        for _,entry in ipairs(ordered) do
            local slot=entry.slot
            local existing=structureAt(slot,context)
            if existing then
                slot.seen=true
                if not existing.ready then M.status='constructing '..slot.name;return end
                completed=completed+1
            else
                if slot.seen then slot.seen=false;slot.retry=context.frame+policy.retryFrames end
                if context.pending[slot.key] then M.status='constructing '..slot.name;return end
                if context.frame<slot.retry then M.status='waiting: construction retry';return end
                if slot.attempts>=policy.maximumAttempts then
                    failedLines[plan.axis..':'..plan.cut]=context.frame+policy.retryFrames*10
                    plan=nil;search=nil;nextSearch=context.frame+policy.retryFrames
                    M.status='replanning: site attempts exhausted';return
                end
                if (slot.name=='checkpoint' and checkpoints>=policy.maximumGates)
                    or (slot.name=='brehmerwall' and walls>=policy.maximumWalls) then M.status='at fortification limit';return end
                local def=UnitDefNames[slot.name]
                if context.metal-(def.metalCost or 0)<max(policy.reserveMetal,context.reserveMetal)
                    or context.energy-(def.energyCost or 0)<max(policy.reserveEnergy,context.reserveEnergy) then
                    M.status='waiting: fortification budget';return
                end
                if context.risk(slot.pos,650)>=2 or not buildable(slot) then
                    slot.retry=context.frame+policy.retryFrames;M.status='waiting: safe build site';return
                end
                local builder,score
                for _,u in ipairs(context.builders) do
                    local d=distance(u.pos,slot.pos)
                    if d<=policy.maximumBuilderDistance^2 and (not score or d<score) then builder,score=u,d end
                end
                if builder and context.build(builder.id,slot.name,{pos=slot.pos,facing=slot.facing,containment=slot.key}) then
                    slot.attempts=slot.attempts+1;slot.retry=context.frame+policy.retryFrames
                    M.status='building '..slot.name
                else M.status='waiting: available investigator' end
                return -- One construction order at a time; no wall spam.
            end
        end
        M.status='holding boundary: '..completed..' structures'
    end
    function M.Reserved(id) return reserved[id]==true end
    function M.Invalidate(id)
        if geometryCache and geometryCache.byID[id] then geometryCache=nil end
        if search and search.geometry.byID[id] then search=nil;nextSearch=0 end
    end
    function M.GetPlan() return plan end
    return M
end
