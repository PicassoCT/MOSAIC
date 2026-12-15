-- Terrain clearance for the two preview actors while the arena rolls them.
-- Uses current body-piece bounds, excluding weapons and hidden accessories.
local M={}
local body={'UpBody','Torso','Head1','Head','UpArm1','UpArm2','LowArm1','LowArm2',
    'Hand1','Hand2','UpLeg1','UpLeg2','LowLeg1','LowLeg2','Feet1','Feet2'}
function M.new(id,map)
    local samples={}
    local contacts={}
    for side=1,2 do
        local hand=map['Hand'..side]
        local piece=hand or map['LowArm'..side]
        local info=Spring.GetUnitPieceInfo(id,piece)
        contacts[side]={piece=piece,point=hand and {0,0,0} or {
            (info.min[1]+info.max[1])*.5,(info.min[2]+info.max[2])*.5,(info.min[3]+info.max[3])*.5}}
    end
    for side=1,2 do
        contacts['elbow'..side]={piece=map['LowArm'..side],point={0,0,0}}
        contacts['shoulder'..side]={piece=map['UpArm'..side],point={0,0,0}}
    end
    for name,piece in pairs({torso=map.Torso or map.UpBody,head=map.Head or map.Head1})do
        local info=Spring.GetUnitPieceInfo(id,piece)
        contacts[name]={piece=piece,point={
            (info.min[1]+info.max[1])*.5,(info.min[2]+info.max[2])*.5,(info.min[3]+info.max[3])*.5}}
    end
    for _,name in ipairs(body) do
        if map[name] then
            local info=Spring.GetUnitPieceInfo(id,map[name])
            samples[#samples+1]={piece=map[name],min=info.min,max=info.max}
        end
    end
    local getMatrix=Spring.GetUnitPieceMatrix
    local getPosition=Spring.GetUnitPosition
    local getVectors=Spring.GetUnitVectors
    local getGround=Spring.GetGroundHeight
    local getFrame=Spring.GetGameFrame
    local currentContact,previousContact,changedAt
    local function contactPoint(key)
        local contact=contacts[key]
        local m={getMatrix(id,contact.piece)}
        local a,b,c=unpack(contact.point)
        return m[1]*a+m[5]*b+m[9]*c+m[13],
            m[2]*a+m[6]*b+m[10]*c+m[14],m[3]*a+m[7]*b+m[11]*c+m[15]
    end
    return function(carrierBasis,carrierX,carrierZ,anchorX,anchorZ,contactSide)
        local x,_,z=getPosition(id)
        local front,up,right=getVectors(id)
        if carrierBasis then
            front,up,right=carrierBasis[1],carrierBasis[2],carrierBasis[3]
            x,z=carrierX,carrierZ
        end
        local contactHeight=0
        if anchorX then
            local cx,cy,cz=0,0,0
            if contactSide then
                if currentContact~=contactSide then
                    previousContact=currentContact or contactSide
                    currentContact,changedAt=contactSide,getFrame()
                end
                local blend=math.min(1,(getFrame()-changedAt)/9)
                local px,py,pz=contactPoint(previousContact)
                cx,cy,cz=contactPoint(currentContact)
                cx,cy,cz=px+(cx-px)*blend,py+(cy-py)*blend,pz+(cz-pz)*blend
            else
                local ax,ay,az=contactPoint(1)
                local bx,by,bz=contactPoint(2)
                cx,cy,cz=(ax+bx)*.5,(ay+by)*.5,(az+bz)*.5
            end
            x=anchorX-(-right[1]*cx+up[1]*cy+front[1]*cz)
            z=anchorZ-(-right[3]*cx+up[3]*cy+front[3]*cz)
            contactHeight=-right[2]*cx+up[2]*cy+front[2]*cz
        end
        local height=-math.huge
        for _,sample in ipairs(samples) do
            local m={getMatrix(id,sample.piece)}
            for corner=0,7 do
                local a=corner%2==0 and sample.min[1] or sample.max[1]
                local b=math.floor(corner/2)%2==0 and sample.min[2] or sample.max[2]
                local c=corner<4 and sample.min[3] or sample.max[3]
                local px=m[1]*a+m[5]*b+m[9]*c+m[13]
                local py=m[2]*a+m[6]*b+m[10]*c+m[14]
                local pz=m[3]*a+m[7]*b+m[11]*c+m[15]
                local wx=x-right[1]*px+up[1]*py+front[1]*pz
                local wz=z-right[3]*px+up[3]*py+front[3]*pz
                local dy=-right[2]*px+up[2]*py+front[2]*pz
                height=math.max(height,getGround(wx,wz)-dy+.12)
            end
        end
        return height,x,z,contactHeight
    end
end
return M
