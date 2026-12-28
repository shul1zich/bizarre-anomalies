-- Admission only. The accepted faces and landings remain fixed in flight.
local D=BZ.Diver
local C=D.config
local up=vector_up
local abs=math.abs
local unsafe=bit.bor(CONTENTS_SLIME,CONTENTS_WATER,CONTENTS_LADDER,CONTENTS_PLAYERCLIP)
local forbidden={trigger_hurt=true,trigger_teleport=true,trigger_push=true,trigger_changelevel=true}
local function ray(a,b,skip,mask)
    return util.TraceLine({start=a,endpos=b,filter=skip,mask=mask or MASK_PLAYERSOLID})
end
local fixed={func_wall=true,func_brush=true,func_breakable=true,prop_dynamic=true,
    prop_dynamic_override=true,func_door=true,func_door_rotating=true,prop_door=true,prop_door_rotating=true}
local function barrier(tr,ground)
    if not tr.Hit or tr.StartSolid or tr.AllSolid or tr.HitSky or bit.band(tr.Contents or 0,unsafe)~=0 then return end
    if tr.HitWorld then
        local name=(tr.HitTexture or ''):lower()
        if tr.HitNoDraw or name:find('tools/',1,true) or name:find('nodraw',1,true)
            or name:find('playerclip',1,true) or name:find('skybox',1,true) then return end
        return 'world'
    end
    local e=tr.Entity
    if not IsValid(e) then return end
    if BZ.Doors and BZ.Doors.Manages(e) then return nil,'Door Paradox' end
    local class=e:GetClass()
    if ground and class~='func_wall' and class~='func_brush' then return end
    if class=='prop_physics' or class=='prop_physics_multiplayer' then
        local obj=e:GetPhysicsObject()
        if not IsValid(obj) or obj:IsMotionEnabled() then return end
    elseif not fixed[class] then return end
    if class=='prop_door_rotating' or class=='prop_door' then
        local state=e:GetInternalVariable('m_eDoorState')
        if state==1 or state==3 then return nil,'moving door' end
    elseif class=='func_door' or class=='func_door_rotating' then
        local state=e:GetInternalVariable('m_toggle_state')
        if state==2 or state==3 then return nil,'moving door' end
    end
    if e:GetVelocity():LengthSqr()>.01 then return nil,'moving barrier' end
    return e
end
local function dangerous(lo,hi)
    for _,e in ipairs(ents.FindInBox(lo,hi)) do
        if forbidden[e:GetClass()] then return true end
    end
    return false
end
local function hull(q,a,b,skip,mask)
    local tr=util.TraceHull({start=a,endpos=b,mins=q.lo,maxs=q.hi,filter=skip,
        mask=mask or MASK_PLAYERSOLID,collisiongroup=COLLISION_GROUP_PLAYER_MOVEMENT})
    return not tr.StartSolid and not tr.AllSolid and not tr.Hit
end
local function support(base,skip,rise,drop)
    local tr=ray(base+up*(rise+1),base-up*(drop+1),skip)
    if barrier(tr,true) and tr.HitNormal.z>=.75 and tr.HitPos.z<=base.z+rise+.12
        and tr.HitPos.z>=base.z-drop-.12 then return tr.HitPos.z end
end

-- A standing axis-aligned hull rests on the highest tread, not necessarily
-- on the centre ray. Check support under all feet, then fit the whole hull.
function D.Landing(q,base,rag,rise,drop)
    local skip=IsValid(rag) and {q.p,rag} or q.p
    rise,drop=rise or 2,drop or 2
    local z=support(base,skip,rise,math.max(drop,C.rise))
    if not z then return nil,'no floor' end
    local low,high=z,z
    for _,v in ipairs(q.feet) do
        local h=support(base+v,skip,rise,math.max(drop,C.rise))
        if not h then return nil,'unsupported edge' end
        low,high=math.min(low,h),math.max(high,h)
    end
    if high-low>C.rise+.1 or high<base.z-drop-.12 then return nil,'step' end
    local pt=Vector(base.x,base.y,high+.2)
    if not hull(q,pt,pt,skip) then
        -- A slope may rise a little beyond the corner samples. Sweep
        -- down onto it, never lift over a crate or through a ceiling.
        local tr=util.TraceHull({start=pt+up*4,endpos=pt,mins=q.lo,maxs=q.hi,filter=skip,
            mask=MASK_PLAYERSOLID,collisiongroup=COLLISION_GROUP_PLAYER_MOVEMENT})
        if not barrier(tr,true) or tr.HitNormal.z<.75 or tr.HitPos.z>base.z+rise+.2
            or tr.HitPos.z-low>C.rise then return nil,'hull obstructed' end
        pt=tr.HitPos+up*.2
        if not hull(q,pt,pt,skip) then return nil,'hull obstructed' end
    end
    if not util.IsInWorld(pt+up) or not util.IsInWorld(pt+up*(q.hi.z-1)) then return nil,'outside map' end
    if bit.band(util.PointContents(pt+up*3),unsafe)~=0
        or bit.band(util.PointContents(pt+up*(q.hi.z*.65)),unsafe)~=0 then return nil,'unsafe contents' end
    if dangerous(pt+q.lo,pt+q.hi) then return nil,'trigger' end
    return pt
end

-- The only authoritative thickness is measured by a trace from OUTSIDE
-- back towards the entrance. FractionLeftSolid is an optional shortcut.
-- Props/studio meshes and several BSP seams don't supply that fraction.
local function span(q)
    local dir,face=q.dir,q.hit
    local function back(distance)
        local tr=ray(face+dir*distance,face-dir*2,q.p)
        if tr.StartSolid or tr.AllSolid then return end
        if barrier(tr)~=q.barrier or tr.HitNormal:Dot(dir)<.65 then return false end
        return (tr.HitPos-face):Dot(dir)
    end
    local inner=face+dir*.2
    local tr=ray(inner,inner+dir*(C.maxDepth+2),q.p)
    local frac=tr.FractionLeftSolid
    if tr.StartSolid and not tr.AllSolid and frac and frac>0 and frac<1 then
        local approx=.2+frac*(C.maxDepth+2)
        local depth=back(approx+1)
        if depth and abs(depth-approx)<1 then return depth end
    end
    -- At most 21 probes. Stop at the first exposed back face. Never
    -- skip a different blocker in order to find a more convenient room.
    for d=8,C.maxDepth+8,8 do
        local depth=back(d)
        if depth==false then return nil,'back face' end
        if depth then
            if q.barrier=='world' then
                -- If a BSP gap fitted between probes, the reverse hit
                -- could belong to a second wall. Reject separated spans.
                for j=1,depth-1,2 do
                    if util.IsInWorld(face+dir*j) then return nil,'separate layers' end
                end
            end
            return depth
        end
    end
    return nil,'no back face'
end
local function reservation(q)
    for other,r in pairs(D.active) do
        if other~=q.p then
            -- Exact distance between two finite 2D segments if disjoint.
            -- Also reject crossing lanes before either body enters the BSP.
            local gap=q.width+r.width+2
            local function near(a,b)
                local k=math.Clamp((a-b.a):Dot(b.dir),0,b.length)
                local delta=a-D.Point(b,k/b.length)
                return abs(delta.z)<math.max(q.hi.z,r.hi.z) and delta.x^2+delta.y^2<gap*gap
            end
            if near(q.a,r) or near(q.b,r) or near(r.a,q) or near(r.b,q) then return true end
            local det=q.dir:Cross(r.dir).z
            if abs(det)>.001 then
                local v=r.a-q.a
                local u=v:Cross(r.dir).z/det
                local t=v:Cross(q.dir).z/det
                if u>=0 and u<=q.length and t>=0 and t<=r.length
                    and abs(D.Point(q,u/q.length).z-D.Point(r,t/r.length).z)<math.max(q.hi.z,r.hi.z) then return true end
            end
        end
    end
end

-- One short probe per sample. If a central ray goes through a railing
-- while the hull is blocked, alternate lower and lateral samples.
function D.Contact(p,a,fwd,probe)
    local lo,hi=p:GetHull()
    if hi.z<40 or hi.z>110 or lo.z<-.1 then return nil,'hull dimensions' end
    local x,y=math.max(-lo.x,hi.x),math.max(-lo.y,hi.y)
    if x<4 or y<4 or x>32 or y>32 then return nil,'hull dimensions' end
    local middle=a+up*(hi.z*(probe==1 and .28 or .5))
    if probe==2 or probe==3 then
        middle=middle+fwd:Cross(up)*(math.min(x,y)*(probe==2 and .7 or -.7))
    end
    local reach=fwd*(x+y+34)
    local tr=ray(middle,middle+reach,p)
    if not tr.Hit or tr.StartSolid then return nil,'no contact' end
    local target,why=barrier(tr)
    if not target then return false,why or 'unsupported surface',tr.HitPos end
    if abs(tr.HitNormal.z)>.1 then return false,'wall slope',tr.HitPos end
    local dir=Vector(-tr.HitNormal.x,-tr.HitNormal.y,0):GetNormalized()
    local near=(tr.HitPos-a):Dot(dir)
    local radius=x*abs(dir.x)+y*abs(dir.y)
    if dir:Dot(fwd)<.78 then return false,'approach angle',tr.HitPos end
    if near<radius-.3 then return false,'overlap',tr.HitPos end
    if near>radius+C.notice then return nil,'too far' end
    local name=(tr.HitTexture or ''):lower()
    local mesh=bit.band(tr.Contents or 0,CONTENTS_GRATE)~=0 or name:find('fence',1,true) or name:find('grate',1,true)
    return {p=p,a=a,hit=tr.HitPos,barrier=target,mesh=mesh,lo=lo,hi=hi,dir=dir,near=near,radius=radius,width=math.sqrt(x*x+y*y),
        feet={Vector(-x*.94,-y*.94,0),Vector(x*.94,-y*.94,0),Vector(-x*.94,y*.94,0),Vector(x*.94,y*.94,0)}}
end

function D.Plan(q)
    local a,dir=q.a,q.dir
    local depth,reason=span(q)
    if not depth then return false,reason end
    q.depth=depth
    if depth<.1 or depth>C.maxDepth+.12 then return false,'thickness' end
    q.far=q.near+depth
    q.length=q.far+q.radius+4
    q.candidate=a+dir*q.length
    local b,why=D.Landing(q,q.candidate,nil,C.rise,C.drop)
    q.floor=b~=nil or (why~='no floor' and why~='unsupported edge')
    if not b then return false,'exit / '..why end
    q.b=b
    local source,problem=D.Landing(q,a)
    if not source then return false,'entrance / '..problem end
    if reservation(q) then return false,'occupied route' end
    -- One more standing position out of the doorway, including stairs.
    local room=b+dir*math.max(18,q.radius*1.25)
    q.spare,why=D.Landing(q,room,nil,C.rise,C.rise)
    if not q.spare then return false,'runout / '..why end
    local dz=q.spare.z-b.z
    if not hull(q,b+up*math.max(0,dz),room+up*math.max(0,dz),q.p) then return false,'pocket' end
    -- At least one paired cross-section per shoulder on BSP. A lower
    -- fence may have no upper section. Entity barriers have their own
    -- identity, permitting door relief and holes in a fence mesh.
    if q.barrier=='world' then
        local side=dir:Cross(up)
        local w=abs(side.x)*q.hi.x+abs(side.y)*q.hi.y
        local low=math.max(a.z,b.z)-a.z+7
        local high=math.min(a.z,b.z)-a.z+q.hi.z-7
        for _,k in ipairs({-1,1}) do
            local hits=0
            for _,h in ipairs({low,high}) do
                local point=a+side*(w-1)*k+up*h
                local front=ray(point,point+dir*(q.near+3),q.p)
                local back=ray(point+dir*q.length,point+dir*(q.far-3),q.p)
                if front.Hit or back.Hit then
                    if barrier(front)~='world' or barrier(back)~='world'
                        or abs((front.HitPos-point):Dot(dir)-q.near)>3
                        or abs((back.HitPos-point):Dot(dir)-q.far)>3 then return false,'irregular wall' end
                    hits=hits+1
                end
            end
            if hits==0 and not q.mesh then return false,'corner' end
        end
    end
    local before=a+dir*math.max(0,q.near-q.radius-.25)
    if not hull(q,a+up*.2,before+up*.2,q.p) or not hull(q,b,b-dir*2,q.p) then return false,'corner' end
    local mins=Vector(math.min(a.x,room.x),math.min(a.y,room.y),math.min(a.z,b.z))
    local maxs=Vector(math.max(a.x,room.x),math.max(a.y,room.y),math.max(a.z,b.z))
    if dangerous(mins+q.lo,maxs+q.hi) then return false,'trigger' end
    return true
end

-- Only for interrupted transfers. A player or a physics prop can have
-- entered a previously validated endpoint. Do not search through walls.
function D.Rescue(q,rag,exit)
    local first,second=exit and q.b or q.a,exit and q.a or q.b
    local pt=D.Landing(q,first,rag) or D.Landing(q,second,rag) or D.Landing(q,q.spare,rag)
    if pt then return pt end
    local side=q.dir:Cross(up)
    local width=q.width*2+4
    for _,base in ipairs({first,second}) do
        local out=base==q.a and -q.dir or q.dir
        for _,delta in ipairs({out,side,-side,out+side,out-side,out*2,side*2,-side*2,out*3}) do
            local near=base+delta*width
            if hull(q,base+up*.5,near+up*.5,q.p,MASK_PLAYERSOLID_BRUSHONLY) then
                pt=D.Landing(q,near,rag,3,9)
                if pt then return pt end
            end
        end
    end
end

function D.BodyRoom(q,pt,out,rag)
    local outside=pt+out*18
    if hull(q,pt,outside,{q.p,rag}) then return D.Landing(q,outside,rag,3,9) or pt end
    return pt
end
