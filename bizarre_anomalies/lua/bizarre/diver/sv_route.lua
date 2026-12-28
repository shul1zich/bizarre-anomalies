-- Admission only. The accepted faces and landings remain fixed in flight.
local D=BZ.Diver
local C=D.config
local up=vector_up
local abs=math.abs
-- Player collision is the authority. WINDOW and GRATE aren't in all
-- shot masks, and a narrow line through a model's holes is inconclusive.
local panes=bit.bor(CONTENTS_GRATE,CONTENTS_WINDOW)
local sectionMask=bit.bor(MASK_PLAYERSOLID,panes,CONTENTS_MOVEABLE)
local bareMask=bit.band(sectionMask,bit.bnot(CONTENTS_PLAYERCLIP))
local function record(q,label,tr)
    if not q.traces then return end
    local e=tr.Entity
    local name=tr.HitWorld and 'world' or IsValid(e) and e:GetClass() or '-'
    if tr.HitWorld and (tr.HitBox or 0)>0 then name='static#'..tr.HitBox end
    local result=tr.AllSolid and 'allsolid' or tr.StartSolid and 'inside' or tr.HitSky and 'sky'
        or tr.Hit and ('z%.1f'):format(tr.HitPos.z) or 'miss'
    q.traces[label]=('%s=%s %s f%.3f c%X %s'):format(label,name,result,
        tr.Fraction or 1,tr.Contents or 0,(tr.HitTexture or ''):sub(1,38))
end
local unsafe=bit.bor(CONTENTS_SLIME,CONTENTS_WATER,CONTENTS_LADDER,CONTENTS_PLAYERCLIP)
local forbidden={trigger_hurt=true,trigger_teleport=true,trigger_push=true,trigger_changelevel=true}
local function ray(a,b,skip,mask)
    return util.TraceLine({start=a,endpos=b,filter=skip,mask=mask or MASK_PLAYERSOLID})
end
local fixed={func_breakable_surf=true,func_window=true,func_wall=true,prop_static=true,func_wall_toggle=true,func_brush=true,func_breakable=true,prop_dynamic=true,
    prop_dynamic_override=true,func_door=true,func_door_rotating=true,prop_door=true,prop_door_rotating=true}
local physical={prop_physics=true,prop_physics_multiplayer=true,prop_physics_override=true,
    prop_physics_respawnable=true,func_physbox=true,func_physbox_multiplayer=true}
local function furniture(e)
    if not IsValid(e) then return false end
    local name=e:GetClass()
    return physical[name]
        and IsValid(e:GetPhysicsObject()) and not (BZ.Doors and BZ.Doors.Manages(e))
end
local function barrier(tr,ground,back)
    if not tr.Hit then return nil,'miss' end
    if tr.StartSolid or tr.AllSolid then return nil,'starts inside' end
    if tr.HitSky then return nil,'sky' end
    if bit.band(tr.Contents or 0,CONTENTS_PLAYERCLIP)~=0 then return nil,'player clip' end
    if bit.band(tr.Contents or 0,unsafe)~=0 then return nil,'unsafe contents' end
    if tr.HitWorld or (IsValid(tr.Entity) and tr.Entity:IsWorld()) then
        local name=(tr.HitTexture or ''):lower()
        local tool=name:find('tools/',1,true)
        if name:find('skybox',1,true) or name:find('playerclip',1,true)
            or tool and (name:find('sky',1,true) or name:find('clip',1,true)
                or name:find('invisible',1,true)) then return nil,'technical brush' end
        -- A brush may only have one rendered side. NODRAW on the inside
        -- of a verified layer isn't a landing and cannot authorize a void.
        local hidden=tr.HitNoDraw or name:find('nodraw',1,true)
        if hidden and back then return 'world' end
        if not ground and bit.band(tr.Contents or 0,panes)~=0 then return 'world' end
        if hidden or tool then return nil,'hidden surface' end
        return 'world'
    end
    local e=tr.Entity
    if not IsValid(e) then return end
    if BZ.Doors and BZ.Doors.Manages(e) then return nil,'Door Paradox' end
    local class=e:GetClass()
    if ground and class~='func_wall' and class~='func_brush' and class~='prop_static'
        and class~='func_breakable' and class~='func_breakable_surf' then return end
    if physical[class] then
        local obj=e:GetPhysicsObject()
        if not IsValid(obj) then return nil,'missing physics' end
        if obj:IsMotionEnabled() and not (obj.IsAsleep and obj:IsAsleep()) then return nil,'moving prop' end
    elseif not fixed[class] then return nil,'unsupported '..class end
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
local function support(base,skip,rise,drop,q)
    local tr=ray(base+up*(rise+1),base-up*(drop+1),skip)
    if q then record(q,"feet",tr) end
    if barrier(tr,true) and tr.HitNormal.z>=.75 and tr.HitPos.z<=base.z+rise+.12
        and tr.HitPos.z>=base.z-drop-.12 then return tr.HitPos.z end
end

-- A standing axis-aligned hull rests on the highest tread, not necessarily
-- on the centre ray. Check support under all feet, then fit the whole hull.
function D.Landing(q,base,rag,rise,drop,filter)
    local skip=filter or (IsValid(rag) and {q.p,rag} or q.p)
    rise,drop=rise or 2,drop or 2
    local z=support(base,skip,rise,math.max(drop,C.step),q)
    if not z then return nil,'no floor' end
    local low,high=z,z
    for _,v in ipairs(q.feet) do
        local h=support(base+v,skip,rise,math.max(drop,C.step))
        if not h then return nil,'unsupported edge' end
        low,high=math.min(low,h),math.max(high,h)
    end
    if high-low>C.step+.1 or high<base.z-drop-.12 then return nil,'step' end
    local pt=Vector(base.x,base.y,high+.2)
    if not hull(q,pt,pt,skip) then
        -- A slope may rise a little beyond the corner samples. Sweep
        -- down onto it, never lift over a crate or through a ceiling.
        local tr=util.TraceHull({start=pt+up*4,endpos=pt,mins=q.lo,maxs=q.hi,filter=skip,
            mask=MASK_PLAYERSOLID,collisiongroup=COLLISION_GROUP_PLAYER_MOVEMENT})
        if not barrier(tr,true) or tr.HitNormal.z<.75 or tr.HitPos.z>base.z+rise+.2
            or tr.HitPos.z-low>C.step then return nil,'hull obstructed' end
        pt=tr.HitPos+up*.2
        if not hull(q,pt,pt,skip) then return nil,'hull obstructed' end
    end
    if not util.IsInWorld(pt+up) or not util.IsInWorld(pt+up*(q.hi.z-1)) then return nil,'outside map' end
    if bit.band(util.PointContents(pt+up*3),unsafe)~=0
        or bit.band(util.PointContents(pt+up*(q.hi.z*.65)),unsafe)~=0 then return nil,'unsafe contents' end
    if dangerous(pt+q.lo,pt+q.hi) then return nil,'trigger' end
    return pt
end

local function reservation(q)
    for other,r in pairs(D.active) do
        if other~=q.p then
            -- A vertical lane includes the clear drop below its release.
            -- Project onto the other finite lane in XY, not along gravity.
            if q.vertical or r.vertical or q.drop>C.drop or r.drop>C.drop then
                local function crosses(a,b)
                    local k=b.vertical and 0 or math.Clamp((a.b-b.a):Dot(b.dir)/b.length,0,1)
                    local pos=D.Point(b,k)
                    return (a.b-pos):Length2DSqr()<(a.width+b.width+2)^2
                        and a.ground.z<pos.z+b.hi.z and (a.vertical and a.a.z or a.b.z)+a.hi.z>pos.z
                end
                if crosses(q,r) or crosses(r,q) then return true end
            end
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

-- Both modes use the standing hull, including after a crouch tap.
local function body(p,a)
    local lo,hi=p:GetHull()
    if hi.z<40 or hi.z>110 or lo.z<-.1 then return nil,'hull dimensions' end
    local x,y=math.max(-lo.x,hi.x),math.max(-lo.y,hi.y)
    if x<4 or y<4 or x>32 or y>32 then return nil,'hull dimensions' end
    return {p=p,a=a,traces=D.owners[p] and D.owners[p].diag and {} or nil,lo=lo,hi=hi,x=x,y=y,width=math.sqrt(x*x+y*y),
        feet={Vector(-x*.94,-y*.94,0),Vector(x*.94,-y*.94,0),Vector(x*.94,y*.94,0),Vector(-x*.94,y*.94,0)}}
end

-- Use the width of the moving body. A centre ray can go straight
-- through the holes in a fence or miss a post touching one shoulder.
local function sweep(a,b,lo,hi,skip,group,mask)
    return util.TraceHull({start=a,endpos=b,mins=lo,maxs=hi,mask=mask or sectionMask,
        filter=skip,collisiongroup=group or COLLISION_GROUP_PLAYER_MOVEMENT})
end
-- A section query must also see solid breakables and model collision
-- meshes in groups filtered out by PLAYER_MOVEMENT. Standing / release
-- checks retain the native movement group.
function D.Contact(p,a,fwd)
    local q,err=body(p,a)
    if not q then return nil,err end
    local lo,hi,x,y=q.lo,q.hi,q.x,q.y
    local tr=sweep(a,a+fwd*(C.notice+9),lo+Vector(.35,.35,2),hi-Vector(.35,.35,.5),p,COLLISION_GROUP_NONE)
    if tr.StartSolid then
        tr=sweep(a-fwd*2,a+fwd*(C.notice+9),lo+Vector(.35,.35,4),hi-Vector(.35,.35,2),p,COLLISION_GROUP_NONE)
    end
    -- A map can wrap the real collision mesh in a thin player clip.
    -- Only pair it with a positively identified window/grate at that face.
    -- Exit and return hulls always include the original player clip.
    if tr.Hit and not tr.StartSolid and not tr.HitSky and bit.band(tr.Contents or 0,CONTENTS_PLAYERCLIP)~=0 then
        local other=sweep(a,a+fwd*(C.notice+9),lo+Vector(.35,.35,2),hi-Vector(.35,.35,.5),p,COLLISION_GROUP_NONE,bareMask)
        local e=other.Entity
        local pane=bit.band(other.Contents or 0,panes)~=0 or IsValid(e) and e:GetClass()=='func_breakable_surf'
        if pane and barrier(other) and tr.HitPos:DistToSqr(other.HitPos)<=C.join^2
            and tr.HitNormal:Dot(other.HitNormal)>.94 then
            q.section=bareMask
            q.clip=tr.HitPos
            tr=other
        end
    end
    record(q,'front',tr)
    if not tr.Hit or tr.StartSolid then return nil,tr.StartSolid and 'contact inside' or 'no contact',nil,q end
    local target,why=barrier(tr)
    if not target then return false,why or 'unsupported surface',tr.HitPos,q end
    if abs(tr.HitNormal.z)>.64 then return false,'wall slope',tr.HitPos,q end
    local dir=Vector(-tr.HitNormal.x,-tr.HitNormal.y,0):GetNormalized()
    if dir:Dot(fwd)<.72 then return false,'approach angle',tr.HitPos,q end
    local radius=x*abs(dir.x)+y*abs(dir.y)
    local near=(tr.HitPos-a):Dot(dir)+radius-.35*(abs(dir.x)+abs(dir.y))
    if near>radius+C.notice then return nil,'too far' end
    -- Admission happens on physical contact with the clip. Keep the
    -- actual panel position for measuring thickness and the camera.
    if q.clip then q.contact=(q.clip-a):Dot(dir) end
    near=math.max(radius,near)
    q.hit=a+dir*near+up*(hi.z*.5)
    q.dir=dir; q.near=near; q.radius=radius; q.barrier=target
    return q
end

-- Don't silently bridge a room or a second floor when a wide hull hits
-- the far side of several brushes. Follow up to four contiguous sections.
local function continuous(q,filter)
    local start=q.a+up*math.max(C.rise+2,q.hi.z*.5)
    local stop=start+q.dir*(q.far+1)
    local tr=ray(start,stop,filter,q.section)
    if not tr.Hit then return true end -- a gap in an openwork model
    for _=1,4 do
        if not barrier(tr) or abs(tr.HitNormal.z)>.70 then return false end
        local inside=tr.HitPos+q.dir*.15
        local span=ray(inside,stop,filter,q.section)
        local f=span.FractionLeftSolid
        if not span.StartSolid or not f or f<=0 or f>=1 then
            if tr.HitWorld and (stop-inside):Dot(q.dir)>C.join then
                local gap=0
                for d=1,(stop-inside):Dot(q.dir)-1,2 do
                    gap=util.IsInWorld(inside+q.dir*d) and gap+2 or 0
                    if gap>C.join then return false end
                end
            end
            return true
        end
        local outside=inside+(stop-inside)*f+q.dir*.12
        if (stop-outside):Dot(q.dir)<1 then return true end
        tr=ray(outside,stop,filter,q.section)
        if not tr.Hit or tr.StartSolid then return true end
        if (tr.HitPos-outside):Dot(q.dir)>C.join then return false end
    end
    return false
end

-- The reverse sweep reads the OUTERMOST colliding shape across the full
-- width of the lane, including trim, columns, grates and recessed faces.
local function backFace(q,filter)
    local base=q.near+q.radius
    local lo=Vector(q.lo.x,q.lo.y,math.min(C.rise+1,q.hi.z-6))
    local hi=Vector(q.hi.x,q.hi.y,math.min(q.hi.z-2,54))
    for d=4,C.maxDepth+12,12 do
        local a=q.a+q.dir*(base+d)
        local tr=sweep(a,q.a,lo,hi,filter,COLLISION_GROUP_NONE,q.section)
        if not tr.Hit then tr=sweep(a,q.a,q.lo+up*2,q.hi-up*.5,filter,COLLISION_GROUP_NONE,q.section) end
        record(q,'back',tr)
        if not tr.StartSolid and not tr.AllSolid then
            local hit,why=barrier(tr,false,true)
            if not hit or tr.HitNormal:Dot(q.dir)<.45 then return nil,why or 'back face' end
            local far=(tr.HitPos-q.a):Dot(q.dir)-q.radius
            local depth=far-q.near
            if depth<-.1 or depth>C.maxDepth+.12 then return nil,'thickness' end
            -- Two opposite contacts on a sheet can be coplanar.
            if depth<.06 then depth=.06; far=q.near+depth end
            q.depth=depth; q.far=far
            if not continuous(q,filter) then return nil,'separate layers' end
            return far
        end
    end
    return nil,'no back face'
end

-- Bound the search by the Source world, never by floor count. Stop at
-- the FIRST surface. Do not look through a roof, sky brush or player clip.
local function below(q,base,skip)
    if base.z<=C.minZ then return nil,'outside map' end
    local tr=ray(base,Vector(base.x,base.y,C.minZ),skip)
    record(q,'down',tr)
    if not barrier(tr,true) or tr.HitNormal.z<.75 then
        return nil,tr.HitSky and 'sky below' or tr.Hit and 'unsafe floor' or 'no floor'
    end
    return D.Landing(q,tr.HitPos,nil,2,C.step,skip)
end
local function wallFloor(q,dst,skip)
    local g,why=D.Landing(q,dst,nil,C.rise,C.drop,skip)
    if g or why~='no floor' then return g,why end
    local deep,reason=below(q,dst,skip)
    if not deep or deep.z>=dst.z-C.drop then return nil,reason or why end
    return deep
end

-- Reject a detached 3D sky room when the map exposes its visibility
-- cluster. A normal street with a view of the sky remains usable.
local function skyRoom(q,pt)
    if not ents.FindByClass then return false end
    q.cameras=q.cameras or ents.FindByClass('sky_camera')
    for _,cam in ipairs(q.cameras) do
        if IsValid(cam) and cam:TestPVS(pt+up*4) and not cam:TestPVS(q.a+up*4) then return true end
    end
    return false
end

-- Release above a lower landing. Source then owns the entire drop,
-- including the fall velocity, impact and Z-City injury handling.
local function release(q,ground,skip)
    local z=q.vertical and q.b.z or q.a.z
    if ground.z>z+.05 and q.vertical then return nil,'low room' end
    if not q.vertical and ground.z>=z-.5 then return ground end
    local pt=Vector(ground.x,ground.y,z)
    if not util.IsInWorld(pt+up) or bit.band(util.PointContents(pt+up),unsafe)~=0
        or bit.band(util.PointContents(pt+up*(q.hi.z-1)),unsafe)~=0 then return nil,'outside map' end
    if q.vertical or z-ground.z>C.drop then
        if dangerous(ground+q.lo,pt+q.hi) then return nil,'trigger' end
        if skyRoom(q,pt) or skyRoom(q,ground) then return nil,'sky room' end
    end
    if not util.IsInWorld(pt+up*(q.hi.z-1)) or not hull(q,pt,ground,skip) then
        return nil,'drop obstructed'
    end
    return pt
end
function D.Endpoint(q,sign)
    if sign<0 then return D.Landing(q,q.a) end
    local g,why=D.Landing(q,q.ground)
    if not g then return nil,why end
    if D.Obstacle(q,q.b,g) then return nil,'exit occupied' end
    return release(q,g,q.p)
end

local function candidate(q,filter)
    local a,dir=q.a,q.dir
    local far,why=backFace(q,filter)
    if not far then return false,why end
    -- A short lintel or skirting board can extend beyond the main
    -- section. Clear it without accepting a long low tunnel as a wall.
    local outer=a+dir*(far+q.radius+16)
    local rim=sweep(outer,a,q.lo+up*.5,q.hi,filter,COLLISION_GROUP_NONE,q.section)
    if not rim.StartSolid and barrier(rim) and rim.HitNormal:Dot(dir)>.45 then
        local edge=(rim.HitPos-a):Dot(dir)-q.radius
        if edge>far and edge-q.near<=C.maxDepth+.12 then
            local gap=ray(a+dir*(far+.25)+up*math.max(C.rise+2,q.hi.z*.5),
                a+dir*(edge+.25)+up*math.max(C.rise+2,q.hi.z*.5),filter)
            if not gap.Hit or gap.StartSolid then
                far=edge; q.far=edge; q.depth=edge-q.near
            end
        end
    end
    local dst=a+dir*(far+q.radius+4)
    q.candidate=dst
    local floor,err=wallFloor(q,dst,filter)
    local pt,reason
    if floor then pt,reason=release(q,floor,filter) end
    local length=far+q.radius+4
    if not pt and (err=='unsupported edge' or err=='step' or reason=='drop obstructed') then
        -- A projecting sill can catch the *back* of a falling hull even
        -- when the ray under the window sees the street. Only extend in
        -- clear air over that lip, never past a solid wall or trigger.
        for extra=8,24,8 do
            local out=dst+dir*extra
            if not hull(q,dst,out,filter) then break end
            local g=below(q,out,filter)
            if g and g.z<dst.z-C.drop then
                local b=release(q,g,filter)
                if b then
                    pt=b; floor=g; length=length+extra; q.candidate=out
                    break
                end
            end
        end
    end
    q.floor=floor~=nil or (err~='no floor' and err~='unsupported edge')
    if not floor then return false,'exit / '..err end
    if not pt then return false,reason end

    -- If a physical item occupies the exit, continue only as far as
    -- needed to clear it. A second wall, a pit or a low ceiling vetoes it.
    local reach=0
    local first=floor
    while D.Obstacle(q,pt,floor) do
        if reach>=C.propReach then return false,'furniture too deep' end
        reach=reach+8
        local nextBase=first+dir*reach
        local nextFloor=D.Landing(q,nextBase,nil,C.step,C.step,filter)
        if not nextFloor or nextFloor.z>a.z+C.rise+.35 or nextFloor.z<math.min(a.z-C.drop,first.z)-.1 then
            return false,'unsafe furniture exit'
        end
        local delta=nextFloor.z-floor.z
        if not hull(q,floor+up*math.max(delta,0),nextFloor-up*math.min(delta,0),filter) then
            return false,'second wall'
        end
        floor=nextFloor
        pt,reason=release(q,floor,filter)
        if not pt then return false,reason end
    end
    q.length=length+reach
    q.b=pt; q.ground=floor; q.drop=math.max(0,pt.z-floor.z)
    if reservation(q) then return false,'occupied route' end
    local room=floor
    if q.drop>C.drop then
        -- The landing can be several storeys down. A second walkable
        -- footprint beyond it is neither the release nor a rescue point.
        q.spare=floor
    else
        room=floor+dir*math.max(18,q.radius*1.25)
        q.spare,why=D.Landing(q,room,nil,C.step,C.step,filter)
        if not q.spare then return false,'runout / '..why end
        local dz=q.spare.z-floor.z
        if not hull(q,floor+up*math.max(0,dz),room+up*math.max(0,dz),filter) then return false,'pocket' end
    end
    local mins=Vector(math.min(a.x,room.x),math.min(a.y,room.y),math.min(a.z,first.z,floor.z,q.spare.z))
    local maxs=Vector(math.max(a.x,room.x),math.max(a.y,room.y),math.max(a.z,first.z,floor.z,q.spare.z))
    if q.drop>C.drop then mins.z=a.z end
    if dangerous(mins+q.lo,maxs+q.hi) then return false,'trigger' end
    if not D.Collect(q) then return false,'too many props' end
    -- Keep the camera inside the existing cover until clear of furniture.
    q.extension=reach
    q.far=far+reach
    return true
end

function D.Plan(q)
    local entry,reason=D.Landing(q,q.a)
    if not entry then return false,'entrance / '..reason end
    local function filter(e)
        return e~=q.p and (e==q.barrier or not furniture(e))
    end
    local ok,why=candidate(q,filter)
    if ok or why=='occupied route' or why=='trigger' or why=='separate layers'
        or why=='thickness' or why=='no back face' or why=='too many props'
        or why=='second wall' or why=='furniture too deep' then return ok,why end
    -- Try adjacent exits only when a direct one failed. A conservative
    -- fan limits the offset and cannot turn the passage around a corner.
    local len=q.near+(q.depth or 0)+q.radius+4
    local side=q.dir:Cross(up)
    for _,shift in ipairs({C.offset*.5,-C.offset*.5,C.offset,-C.offset}) do
        local dir=(q.dir*len+side*shift):GetNormalized()
        local scale=q.dir:Dot(dir)
        if scale>=.91 then
            local r={a=q.a,hit=q.hit,barrier=q.barrier,p=q.p,lo=q.lo,hi=q.hi,feet=q.feet,width=q.width,
                dir=dir,near=q.near/scale,radius=q.radius/scale,section=q.section,traces=q.traces and {front=q.traces.front}}
            if candidate(r,filter) and math.abs((r.b-q.a):Dot(side))<=C.offset+.1 then
                for k,v in pairs(r) do q[k]=v end
                return true
            end
        end
    end
    return false,why
end
D.Furniture=furniture

-- Only on the second crouch press. A thin footprint swept back UP from
-- air finds the underside, even with a projecting beam or shallow trim.
-- Never search past a habitable void to find a better floor farther down.
function D.FloorRoute(p,pos)
    local q,err=body(p,pos)
    if not q then return nil,err end
    q.vertical=true; q.dir=-up; q.near=0; q.hit=pos; q.radius=0
    local entry,reason=D.Landing(q,pos)
    if q.traces then q.traces.front=q.traces.feet end
    if not entry or math.abs(entry.z-pos.z)>2 then return nil,reason or 'unsupported entrance',q end
    local lo=Vector(q.lo.x,q.lo.y,-.25)
    local hi=Vector(q.hi.x,q.hi.y,0)
    local depth=2
    for _=1,math.ceil(C.maxDepth/4)+5 do
        if depth>C.maxDepth+4 then break end
        local sample=pos-up*depth
        local tr=sweep(sample,pos,lo,hi,p)
        record(q,'back',tr)
        if not tr.StartSolid and not tr.AllSolid then
            if not barrier(tr,true,true) or tr.HitNormal.z>-.60 then return nil,'unsupported underside',q end
            local far=pos.z-tr.HitPos.z
            if far<.5 or far>C.maxDepth+.5 then return nil,'thickness',q end
            -- The first object below the slab may be a second brush of
            -- the same assembly. Accept only closely joined solid layers.
            local gap=sweep(tr.HitPos-up*.25,tr.HitPos-up*(q.hi.z+2.75),lo,hi,p)
            if gap.Hit and gap.HitPos.z<tr.HitPos.z-C.join then
                return nil,'low room',q
            elseif gap.Hit then
                if not barrier(gap,true,true) then return nil,'obstructed underside',q end
                depth=math.max(depth+1,pos.z-gap.HitPos.z+1)
            else
                -- A pillar along one shoulder can keep the wide footprint
                -- solid across an entire intervening storey. Veto a clear
                -- central span inside the supposed slab, even on brushes
                -- without a reliable FractionLeftSolid.
                local span=q.hi.z*.5
                for d=3,far-span,span*.5 do
                    local mid=ray(pos-up*d,pos-up*(d+span),p)
                    if not mid.Hit and not mid.StartSolid and not mid.AllSolid then
                        return nil,'intermediate room',q
                    end
                end
                q.far=far; q.depth=far
                q.length=far+q.hi.z+3
                q.b=pos-up*q.length
                local g,why=below(q,tr.HitPos-up*.5,p)
                q.floor=g~=nil
                if not g then return nil,why,q end
                q.ground=g; q.drop=math.max(0,q.b.z-g.z)
                local safe,blocked=release(q,g,p)
                if not safe then return nil,blocked,q end
                if dangerous(g+q.lo,pos+q.hi) then return nil,'trigger',q end
                if reservation(q) then return nil,'occupied route',q end
                return q
            end
        else
            depth=depth+4
        end
    end
    return nil,'no underside',q
end

-- Only for interrupted transfers. A player or a physics prop can have
-- entered a previously validated endpoint. Do not search through walls.
function D.Rescue(q,rag,exit)
    -- An interrupt never teleports a falling player down to street level.
    local high=q.vertical or q.drop>C.drop
    local first,second=q.a,q.ground
    if exit and not high then first,second=second,first end
    local pt=D.Landing(q,first,rag)
    if not pt and not high then pt=D.Landing(q,second,rag) or D.Landing(q,q.spare,rag) end
    if pt then return pt end
    local side=q.vertical and Vector(0,1,0) or q.dir:Cross(up)
    local width=q.width*2+4
    for _,base in ipairs(high and {first} or {first,second}) do
        local out=q.vertical and Vector(1,0,0) or (base==q.a and -q.dir or q.dir)
        for _,delta in ipairs({out,side,-side,out+side,out-side,out*2,side*2,-side*2,out*3}) do
            local near=base+delta*width
            if hull(q,base+up*.5,near+up*.5,q.p,MASK_PLAYERSOLID_BRUSHONLY) then
                pt=D.Landing(q,near,rag,3,9)
                if pt then return pt end
            end
        end
    end
    if high and D.Endpoint(q,1) then return q.b end
end

function D.BodyRoom(q,pt,out,rag)
    if q.vertical or pt==q.b then return pt end
    local outside=pt+out*18
    if hull(q,pt,outside,{q.p,rag}) then return D.Landing(q,outside,rag,3,9) or pt end
    return pt
end
