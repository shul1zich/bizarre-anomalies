-- Only an ordinary, continuous span of static BSP may be crossed. There is
-- no search for "the next free point": that would skip rooms and air gaps.
local D=BZ.Diver
local C=D.config
local up=vector_up
local abs=math.abs
local unsafe=bit.bor(CONTENTS_SLIME,CONTENTS_WATER,CONTENTS_LADDER,CONTENTS_PLAYERCLIP)
local forbidden={trigger_hurt=true,trigger_teleport=true,trigger_push=true,trigger_changelevel=true}
local function ray(a,b,skip,mask)
    return util.TraceLine({start=a,endpos=b,filter=skip,mask=mask or MASK_PLAYERSOLID})
end
local function solid(tr)
    if not tr.HitWorld or not tr.Hit or tr.StartSolid or tr.AllSolid or tr.HitSky or tr.HitNoDraw
        or bit.band(tr.Contents or 0,unsafe)~=0 then return false end
    local name=(tr.HitTexture or ''):lower()
    return name~='' and not name:find('tools/',1,true) and not name:find('nodraw',1,true)
        and not name:find('playerclip',1,true) and not name:find('skybox',1,true)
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
    if solid(tr) and tr.HitNormal.z>=.8 and tr.HitPos.z<=base.z+rise+.1
        and tr.HitPos.z>=base.z-drop-.1 then return tr.HitPos+up*.2 end
end
-- Test the standing hull, even if the key state changed after admission.
-- A ray down the middle alone would accept ledges narrower than the feet.
function D.Landing(q,base,rag,rise,drop)
    local skip=IsValid(rag) and {q.p,rag} or q.p
    local pt=support(base,skip,rise or 2,drop or 2)
    if not pt or not util.IsInWorld(pt+up) or not util.IsInWorld(pt+up*(q.hi.z-1))
        or bit.band(util.PointContents(pt+up*3),unsafe)~=0
        or bit.band(util.PointContents(pt+up*(q.hi.z*.65)),unsafe)~=0
        or not hull(q,pt,pt,skip) then return end
    for _,v in ipairs(q.feet) do
        if not support(pt+v,skip,3,9) then return end
    end
    if dangerous(pt+q.lo,pt+q.hi) then return end
    return pt
end
-- Read the FIRST exit from a world brush. Starting in solid is deliberate
-- only in this trace. Require a matching, playable face on the reverse ray.
local function span(q,origin)
    local dir=q.dir
    local front=ray(origin,origin+dir*(q.near+1),q.p)
    if not solid(front) or front.HitNormal:Dot(dir)>-.999
        or abs((front.HitPos-origin):Dot(dir)-q.near)>.6 then return end
    local inside=front.HitPos+dir*.25
    local length=C.maxDepth+2
    local tr=ray(inside,inside+dir*length,q.p,MASK_SOLID_BRUSHONLY)
    local frac=tr.FractionLeftSolid
    if not tr.StartSolid or tr.AllSolid or not frac or frac<=0 or frac>=1 then return end
    local depth=frac*length+.25
    if depth<.5 or depth>C.maxDepth then return end
    local second=front.HitPos+dir*depth
    local back=ray(second+dir*(q.radius+3),inside,q.p)
    if not solid(back) or back.HitNormal:Dot(dir)<.999 or back.HitPos:DistToSqr(second)>.36 then return end
    return depth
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

-- Broad phase: at most one short ray while walking forward. Distances are
-- measured perpendicular to the plane, independent of the player's pitch.
function D.Contact(p,a,fwd)
    local lo,hi=p:GetHull()
    if hi.z<40 or hi.z>110 or lo.z<-.1 then return end
    local x,y=math.max(-lo.x,hi.x),math.max(-lo.y,hi.y)
    if x<4 or y<4 or x>32 or y>32 then return end
    local middle=a+up*(hi.z*.5)
    local tr=ray(middle,middle+fwd*(x+y+34),p)
    if not tr.Hit or tr.StartSolid then return end
    local target=tr.Entity
    if not tr.HitWorld and IsValid(target) and (target:IsPlayer() or target:IsNPC() or target:IsNextBot() or target:IsWeapon()) then return end
    if not solid(tr) or abs(tr.HitNormal.z)>.01 then return false end
    local dir=Vector(-tr.HitNormal.x,-tr.HitNormal.y,0):GetNormalized()
    local near=(tr.HitPos-middle):Dot(dir)
    local radius=x*abs(dir.x)+y*abs(dir.y)
    if dir:Dot(fwd)<.78 or near<radius-.1 then return false end
    if near>radius+C.notice then return end
    return {p=p,a=a,lo=lo,hi=hi,dir=dir,near=near,radius=radius,width=math.sqrt(x*x+y*y),
        feet={Vector(-x*.76,-y*.76,0),Vector(x*.76,-y*.76,0),Vector(-x*.76,y*.76,0),Vector(x*.76,y*.76,0)}}
end

function D.Plan(q)
    local a,dir=q.a,q.dir
    local depth=span(q,a+up*(q.hi.z*.5))
    if not depth then return false,'span' end
    q.far=q.near+depth
    q.length=q.far+q.radius+4
    local dest=a+dir*q.length
    local b=D.Landing(q,dest,nil,C.rise,C.drop)
    if not b then return false,'exit' end
    if not D.Landing(q,a) then return false,'entrance' end
    q.b=b
    -- Reject exits into narrow sealed pockets, or over the edge of a pit.
    local room=b+dir*math.max(22,q.radius*1.5)
    if not hull(q,b,room,q.p) then return false,'pocket' end
    q.spare=D.Landing(q,room,nil,3,9)
    if not q.spare then return false,'ledge' end
    if reservation(q) then return false,'occupied route' end
    -- Sample both shoulders, shins and crown in the common vertical band.
    -- A corner, second wall, opening or mismatched back face invalidates it.
    local side=dir:Cross(up)
    local w=math.abs(side.x)*q.hi.x+math.abs(side.y)*q.hi.y
    local low=math.max(a.z,b.z)-a.z+5
    local high=math.min(a.z,b.z)-a.z+q.hi.z-5
    if high-low<16 then return false,'height' end
    for _,h in ipairs({low,high}) do
        for _,k in ipairs({-1,1}) do
            local sample=span(q,a+side*(w-.5)*k+up*h)
            if not sample or abs(sample-depth)>.65 then return false,'irregular wall' end
        end
    end
    -- On diagonal approaches a shoulder can cross a perpendicular wall
    -- even when the centre ray is valid. Sweep both exposed sections.
    local before=a+dir*math.max(0,q.near-q.radius-.1)
    if not hull(q,a+up*.2,before+up*.2,q.p) or not hull(q,b,b-dir*3.8,q.p) then return false,'corner' end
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
