-- Door policy for a single follower. Never change shared NavArea flags.
local P=BZ.Paradox
local up=Vector(0,0,36)
local kinds=P.panels
local blows=setmetatable({},{__mode='k'})
local function flag(v) return v==true or v==1 or v=='1' end
local function locked(e)
    if flag(e:GetInternalVariable('m_bLocked')) or flag(e:GetInternalVariable('m_bIsLocked')) then return true end
    local master=e:GetInternalVariable('m_hMaster')
    return IsValid(master) and (flag(master:GetInternalVariable('m_bLocked')) or flag(master:GetInternalVariable('m_bIsLocked')))
end
local function closed(e)
    if not IsValid(e) or not kinds[e:GetClass()] or e:GetNoDraw() then return false end
    local state=e:GetInternalVariable('m_eDoorState')
    if state~=nil then return state==0 end
    return e:GetInternalVariable('m_toggle_state')==1
end
local function protected(e)
    -- LockedDoor represents tape/barricades in Z-City, not a key lock.
    return e.LockedDoor or e.LockedDoorNail or e.DuctTape or istable(e.Nails) and next(e.Nails)
        or IsValid(e:GetParent()) or BZ.Doors.Manages(e) or BZ.Mandom.IsProtected(e)
        or BZ.TimeStop.Frozen(e) or BZ.WOU and BZ.WOU.doorJobs and BZ.WOU.doorJobs[e]
end
local function canBreak(x,e,hit)
    if not closed(e) or protected(e) or (not x.inv and locked(e)) or e:GetClass()~='prop_door_rotating'
        or not hgIsDoor(e) or e.NoBreak or e.Indestructible or e:GetName()~=''
        or flag(e:GetInternalVariable('m_bForceClosed')) or not util.IsValidProp(e:GetModel()) then return false end
    local kv=e:GetKeyValues()
    if kv then
        for key,value in pairs(kv) do
            if isstring(key) and key:lower():sub(1,2)=='on' and value~='' then return false end
        end
    end
    return hook.Run('hg_CanDestroyDoor',e,x.s.p,hit,1,1)~=false
end

-- hgBlastThatDoor does not return the slab. Only accept the fresh
-- replacement from this synchronous call, never a similar prop nearby.
local debris=setmetatable({},{__mode='k'})
local function blast(door,velocity)
    local pos=door:GetPos()+Vector(0,0,1)
    local model=door:GetModel()
    local before={}
    for _,v in ipairs(ents.FindInSphere(pos,56)) do before[v]=true end
    hgBlastThatDoor(door,velocity)
    for _,v in ipairs(ents.FindInSphere(pos,56)) do
        if not before[v] and v:GetClass()=='prop_physics' and v:GetModel()==model
            and v:GetPos():DistToSqr(pos)<4 and math.abs(v:GetModelScale()-.9)<.01 then
            debris[v]=true
            v:CollisionRulesChanged()
            break
        end
    end
end
-- Another player can break a door before the follower reaches it.
-- Only inspect a slab actually blocking our trace. Match the hidden,
-- non-solid original as well as Z-City's replacement scale and skin.
function P.CheckSlab(v)
    if not IsValid(v) or v:GetClass()~='prop_physics' or debris[v]
        or math.abs(v:GetModelScale()-.9)>.001 then return end
    for _,door in ipairs(ents.FindInSphere(v:GetPos(),112)) do
        if kinds[door:GetClass()] and door:GetNoDraw() and not door:IsSolid()
            and door:GetModel()==v:GetModel() and door:GetSkin()==v:GetSkin() then
            debris[v]=true
            v:CollisionRulesChanged()
            return true
        end
    end
end
function P.DoorCollision(a,b)
    if debris[a] and b:GetClass()==P.class or debris[b] and a:GetClass()==P.class then return false end
end
function P.PanelFilter(x)
    if not x.panelFilter then
        x.panelFilter=function(v) return v~=x.e and not debris[v] end
    end
    return x.panelFilter
end
local function moving(e)
    if not IsValid(e) or not kinds[e:GetClass()] or e:GetNoDraw() then return false end
    local state=e:GetInternalVariable('m_eDoorState')
    if state~=nil then return state==1 or state==3 end
    state=e:GetInternalVariable('m_toggle_state')
    return state==2 or state==3
end
-- Wait for the panel to clear. Walk backwards on the same floor only,
-- with a clear hull and a fixed destination (never back up indefinitely).
function P.YieldDoor(x,t)
    local door=x.panel or x.avoid or x.door
    if moving(door) and (x.yielding or door:WorldSpaceCenter():DistToSqr(x.e:WorldSpaceCenter())<112^2) then
        if not x.yielding then
            P.ClearPath(x)
            x.entry=nil; x.kick=nil; x.yielding=door
            local e=x.e
            local pos=e:GetPos()
            local dir=door:WorldSpaceCenter()-e:WorldSpaceCenter()
            dir.z=0
            x.face=dir:Angle().y
            -- Compare the panel centre before/after opening. A rotating
            -- prop can have zero linear velocity at its hinge.
            local travel=door==x.openLeaf and door:WorldSpaceCenter()-x.openCenter or door:GetVelocity()
            local away=travel:Dot(dir:GetNormalized())>1
            if not away and dir:Length2D()<86 and e.loco:IsOnGround() and P.traces>0 then
                local point=pos-dir:GetNormalized()*38
                P.traces=P.traces-1
                local tr=util.TraceHull({start=pos+Vector(0,0,3),endpos=point+Vector(0,0,3),
                    filter=P.PanelFilter(x),mins=P.mins,maxs=P.maxs,mask=MASK_PLAYERSOLID})
                if not tr.Hit and not tr.StartSolid and P.OnMesh(point) then
                    x.retreat=point; x.backUntil=t+.5; e.loco:SetDesiredSpeed(105)
                end
            end
        end
        return true
    end
    if x.yielding or door and (not closed(door) or door==x.avoid and x.waitKey and not locked(door)
        and not (x.order==P.O.MIMIC and x.mode==P.curious)) then
        x.yielding=nil; x.retreat=nil; x.panel=nil; x.door=nil; x.attempted=nil; x.openLeaf=nil; x.openCenter=nil
        x.triedLane=nil
        x.avoid=nil; x.avoidPoint=nil; x.waitKey=nil; x.inspect=0
        P.ClearPath(x)
    end
    return false
end

-- Failed routes sometimes terminate one NavArea short of a door. Use
-- the frontier only as a probe origin. A fresh complete path to the
-- near side is still mandatory, including on maps with several floors.
function P.FindPanel(x,path,dest,t)
    if x.order==P.O.HOLD or x.avoid or x.entry or x.panel or x.front or x.warn then return end
    local e=x.e
    local function probe(pos,limit)
        if P.traces<1 then return end
        local dir=dest-pos
        dir.z=0
        local len=dir:Length2D()
        if len<8 then return end
        dir=dir:GetNormalized()
        local src=pos+up
        P.traces=P.traces-1
        local tr=util.TraceLine({start=src,endpos=src+dir*math.min(len,limit),mask=MASK_SHOT,filter=P.PanelFilter(x)})
        if not tr.Hit or tr.StartSolid or not closed(tr.Entity) or x.doorOrder and x.doorOrder.door==tr.Entity then return end
        local at=tr.HitPos-up
        if (at-e:GetPos()):Length2D()<64 then return end
        local point=P.AreaAt(at-dir*36)
        if not point or (at-point):Dot(dir)<16 or (at-point):Length2D()>62 then return end
        P.ClearPath(x)
        x.front={door=tr.Entity,point=point,goal=dest,hit=tr.HitPos}
        x.inspect=0
        return true
    end
    if probe(e:GetPos(),1800) then return true end
    if path.GetAllSegments and path:IsValid() then
        local segments=path:GetAllSegments()
        local last=segments and segments[#segments]
        if last then
            if probe(last.pos,300) then return true end
            -- A partial path can end right at the collision plane. Check
            -- from one hull width back, along the last reachable segment.
            local prev=segments[#segments-1]
            if prev then
                local step=last.pos-prev.pos
                step.z=0
                return probe(last.pos-step:GetNormalized()*math.min(44,step:Length2D()),220)
            end
        end
    end
end

-- Z-City's leg kick uses OpenAwayFrom (swinging props) / Open (brushes).
-- FastOpenDoor itself calls Player:ViewPunch and modifies player stamina.
-- Keep the physical hit, direction and door input on the NextBot instead.
local function openPanel(x,door)
    x.openLeaf=door; x.openCenter=door:WorldSpaceCenter()
    local e=x.e
    if door:GetClass()=='prop_door_rotating' then
        local name='bz_pp_kicker_'..e:EntIndex()..'_'..x.serial
        e:SetName(name)
        door:Fire('OpenAwayFrom',name,0,e,e)
    else door:Fire('Open','',0,e,e) end
end

-- One explicit MOVE order. Sample both sides at floor level, starting
-- with the side facing the actor, independent of the summoner's side.
function P.DoorOrder(x,door,tr)
    if not closed(door) or protected(door) then return end
    local center=door:WorldSpaceCenter()
    local normal=Vector(tr.HitNormal.x,tr.HitNormal.y,0)
    if normal:Length2D()<.7 then return end
    normal=normal:GetNormalized()
    if (x.e:GetPos()-center):Dot(normal)<0 then normal=-normal end
    local points={}
    for sign=1,-1,-2 do
        local at=center+normal*(sign*43)
        local floor=util.TraceLine({start=at,endpos=at-up*4,filter=P.PanelFilter(x),mask=MASK_PLAYERSOLID})
        if floor.Hit and not floor.StartSolid and floor.HitNormal.z>=.65 then
            local pt=P.AreaAt(floor.HitPos)
            if pt and pt:DistToSqr(floor.HitPos)<15^2 and (pt-center):Dot(normal)*sign>24 then
                local test=util.TraceHull({start=pt+Vector(0,0,1),endpos=pt+Vector(0,0,1),
                    mins=P.mins,maxs=P.maxs,mask=MASK_PLAYERSOLID,filter=P.PanelFilter(x)})
                if not test.Hit and not test.StartSolid then points[#points+1]=pt end
            end
        end
    end
    if points[1] then return {door=door,points=points,center=center} end
end
function P.MoveDoor(x,t,dt)
    local a,e=x.doorOrder,x.e
    local door=a.door
    local function finish()
        P.Retarget(x,nil,P.O.HOLD)
    end
    local function otherSide()
        if not a.points[2] then return finish() end
        x.point=a.points[2]; a.points[2]=nil
        P.ClearPath(x)
        x.avoid=nil; x.avoidPoint=nil; x.inspect=0
    end
    local delta=a.center-e:WorldSpaceCenter()
    delta.z=0
    if moving(door) then
        x.panel=door
        if not P.YieldDoor(x,t) then finish() end
        return
    end
    if a.started then
        if not x.kick then return finish() end
        P.Rest(x,dt,delta:Angle().y)
        return
    end
    if not closed(door) or protected(door) or door:WorldSpaceCenter():DistToSqr(a.center)>4^2 then return finish() end
    if not P.Travel(x,x.point,t,dt,x.speed,10) then
        if x.nav=='blocked' then otherSide() end
        return
    end
    local dir=delta:GetNormalized()
    P.Rest(x,dt,dir:Angle().y)
    if e:GetForward():Dot(dir)<.985 or P.traces<1 or t<(x.kickAt or 0) then return end
    P.traces=P.traces-1
    local src=e:WorldSpaceCenter()
    local tr=util.TraceLine({start=src,endpos=src+dir*78,filter=P.PanelFilter(x),mask=MASK_SHOT})
    if tr.StartSolid or tr.Entity~=door then return otherSide() end
    P.Kick(x,door,t)
    if x.kick and x.kick.target==door then a.started=true end
end

-- Brush doors cannot produce Z-City prop debris. Honor the key,
-- scripted controls and native veto, and kick an unlocked brush open.
local function kickable(x,door,hit)
    if x.inv or door:GetClass()=='prop_door_rotating' then return canBreak(x,door,hit) end
    return x.order==P.O.HUNT and closed(door) and not protected(door) and not locked(door)
        and hgIsDoor(door) and not door.NoBreak and not door.Indestructible
        and hook.Run('hg_CanDestroyDoor',door,x.s.p,hit,1,1)~=false
end
function P.StrikeDoor(x,tr,t)
    local e=tr.Entity
    if x.doorOrder and x.doorOrder.door==e then
        if not closed(e) or protected(e) then return end
        e:EmitSound('physics/wood/wood_crate_impact_hard'..math.random(1,4)..'.wav')
        if not locked(e) then openPanel(x,e) end
        return
    end
    if x.inv or (blows[e] or 0)>t or not kickable(x,e,tr.HitPos) then return end
    blows[e]=t+P.C.double.kickCD
    e:EmitSound('physics/wood/wood_crate_impact_hard'..math.random(1,4)..'.wav')
    if x.order==P.O.HUNT then
        if e:GetClass()=='prop_door_rotating' then blast(e,x.e:GetForward()*125)
        else openPanel(x,e); x.panel=e end
        x.entry=nil
    else
        e.HP=(e.HP or 200)-(tr.MatType==MAT_METAL and 10 or 20)
        if e.HP<=0 then blast(e,x.e:GetForward()*125) end
    end
end

-- Use the documented PathFollower cost, vetoing only edges that cross
-- this particular panel. A door can bisect a single large area, so also
-- verify the final polyline including the segment to the destination.
function P.Route(x,path,dest)
    local door=x.avoid
    local memory=x.mode==P.shy and x.roam and x.roam.danger
    local now=x.last
    if not closed(door) or x.e:GetPos():DistToSqr(door:GetPos())>380^2 then
        x.avoid=nil; x.avoidPoint=nil
        if not memory or memory.untilTime<=now then return path:Compute(x.e,dest) and path:IsValid() end
        door=nil
    end
    local origin,ang,lo,hi,radius
    if door then
        origin,ang=door:GetPos(),door:GetAngles()
        local margin=Vector(4,4,0)
        lo,hi=door:OBBMins()-margin,door:OBBMaxs()+margin
        radius=math.max(lo:Length(),hi:Length())+4
    end
    local function crosses(a,b)
        if not door then return false end
        local d=b-a
        if a:DistToSqr(origin)>(radius+d:Length()+36)^2 then return false end
        return util.IntersectRayWithOBB(a+up,d,origin,ang,lo,hi)~=nil
    end
    local loco=x.e.loco
    local function cost(area,from,ladder,_,length)
        if not IsValid(from) then return 0 end
        if not loco:IsAreaTraversable(area) then return -1 end
        local a,b=from:GetCenter(),area:GetCenter()
        if crosses(a,b) then return -1 end
        local dist=IsValid(ladder) and ladder:GetLength() or length>0 and length or a:Distance(b)
        local z=from:ComputeAdjacentConnectionHeightChange(area)
        if z>=loco:GetStepHeight() then
            if z>=loco:GetMaxJumpHeight() then return -1 end
            dist=dist*6
        elseif z< -loco:GetDeathDropHeight() then return -1 end
        if memory then
            if x.roam.react=='flee' then
                local delta=b-a
                local f=math.Clamp((memory.at-a):Dot(delta)/math.max(1,delta:LengthSqr()),0,1)
                if f>.05 and (a+delta*f):DistToSqr(memory.at)<105^2 then return -1 end
            end
            local increase=P.Risk(x.roam,b,now)-P.Risk(x.roam,a,now)
            if increase>0 then dist=dist+increase*2500 end
        end
        return dist+from:GetCostSoFar()
    end
    if not path:Compute(x.e,dest,cost) or not path:IsValid() then return false end
    if not door then return true end
    local prev=x.e:GetPos()
    for _,seg in ipairs(path:GetAllSegments()) do
        if crosses(prev,seg.pos) then return false end
        prev=seg.pos
    end
    return not crosses(prev,dest)
end

-- PathFollower often routes down the seam of a double door, even with
-- one leaf open. Validate an actual hull corridor on the current floor,
-- then commit to the entry and exit without recomputing the same path.
local lift=Vector(0,0,2)
local function clearLeg(x,a,b)
    P.traces=P.traces-1
    local h=util.TraceHull({start=a+lift,endpos=b+lift,filter=P.PanelFilter(x),
        mins=P.mins,maxs=P.maxs,mask=MASK_PLAYERSOLID})
    return not h.StartSolid and not h.Hit
end
local function bypass(x,tr,t,dest)
    local door=tr.Entity
    if not dest or not tr.HitNormal or tr.StartSolid or x.lane or x.entry or x.stairs
        or not x.e.loco:IsOnGround() or P.traces<2 or x.triedLane==door and t<x.laneAt then return end
    local pos=x.e:GetPos()
    local center=door:WorldSpaceCenter()
    local fwd=-tr.HitNormal
    fwd.z=0
    if fwd:Length2D()<.7 then return end
    fwd=fwd:GetNormalized()
    local dir=dest-pos
    dir.z=0
    if dir:Dot(fwd)<15 or not closed(door) then
        fwd=dir:GetNormalized()
        center=tr.HitPos
    end
    local across=Vector(-fwd.y,fwd.x,0)
    local distance=(center-pos):Dot(fwd)
    if distance<8 or distance>88 or dir:Dot(fwd)<distance+7 then return end
    x.triedLane=door; x.laneAt=t+.85
    local width=door:OBBMaxs()-door:OBBMins()
    local offset=math.Clamp(math.max(width.x,width.y)*.5+23,37,78)
    if not closed(door) then offset=26 end
    local first=(pos+dir*.25-center):Dot(across)<0 and -1 or 1
    for side=first,-first,-2*first do
        if P.traces<2 then return end
        local mid=center+across*(offset*side)
        mid.z=pos.z
        local a=mid-fwd*math.Clamp(distance,29,44)
        local b=mid+fwd*36
        if P.OnMesh(a) and P.OnMesh(b) and clearLeg(x,pos,a) and clearLeg(x,a,b) then
            P.ClearPath(x)
            x.front=nil; x.avoid=nil; x.avoidPoint=nil; x.door=nil
            x.lane={at=a,exit=b,goal=dest,untilTime=t+math.Clamp((pos:Distance(a)+a:Distance(b))/math.max(1,x.speed)+1,1.4,6),test=t+.16}
            x.drive=true
            x.e.loco:SetDesiredSpeed(math.min(x.speed,145))
            return true
        end
    end
end
function P.Crossing(x,goal,t,speed)
    local lane=x.lane
    local pos=x.e:GetPos()
    if pos:DistToSqr(lane.at)<9^2 then lane.at=lane.exit; lane.exit=nil end
    if not lane.at or t>=lane.untilTime or goal:DistToSqr(lane.goal)>185^2 then
        P.ClearPath(x); x.inspect=0
        return false
    end
    if t>=lane.test and P.traces>0 then
        lane.test=t+.16
        if not clearLeg(x,pos,lane.at) then
            P.ClearPath(x); x.inspect=0
            return false
        end
    end
    x.e.loco:SetDesiredSpeed(math.min(speed,145))
    return true
end

function P.Obstacle(x,tr,t,dest,failed)
    local door=tr.Entity
    if moving(door) then
        x.panel=door
        return P.YieldDoor(x,t)
    end
    if x.doorOrder and x.doorOrder.door==door then
        if not closed(door) or not dest or not tr.HitPos then return end
        -- A look-ahead ray can extend beyond the end of our approach.
        local from,to=x.e:GetPos()-tr.HitPos,dest-tr.HitPos
        from.z=0; to.z=0
        if to:Dot(from)>=0 then return end
        if x.avoid~=door then
            P.ClearPath(x)
            x.avoid=door; x.avoidPoint=tr.HitPos
        end
        return true
    end
    if IsValid(door) and kinds[door:GetClass()] and not door:GetNoDraw() and bypass(x,tr,t,dest) then return true end
    if not closed(door) then
        x.door=nil
        if P.CheckSlab(door) then x.inspect=0 end
        return
    end
    local hunt=x.order==P.O.HUNT
    local curious=x.order==P.O.MIMIC and x.mode==P.curious
    if not (x.inv or hunt or curious or protected(door) or locked(door)) then
        if x.avoid==door then return true end
        if x.door==door and x.attempted~=door and t>=x.tryKick and t>=(x.kickAt or 0) and (blows[door] or 0)<=t and canBreak(x,door,tr.HitPos) then
            P.Kick(x,door,t)
            if x.kick then x.attempted=door end
        elseif x.attempted==door and not x.kick then
            P.ClearPath(x)
            x.avoid=door; x.avoidPoint=tr.HitPos
            return true
        elseif x.door~=door or t>=(x.openAgain or 0) then
            x.door=door; x.openAgain=t+3; x.tryKick=t+1.05
            openPanel(x,door)
            P.ClearPath(x); x.retry=t+.24
            return true
        end
        return
    end
    if not dest or not tr.Hit or tr.StartSolid then return end
    local distance=tr.HitPos:Distance(x.e:WorldSpaceCenter())
    if distance>78 or dest:Distance(x.e:GetPos())+5<distance then return end
    if distance>48 and x.drive and not failed and (x.front or hunt and not x.avoid) then
        x.inspect=t+.075
        return
    end
    x.front=nil
    if x.inv and not locked(door) and not protected(door) then
        if x.door~=door or t>=(x.openAgain or 0) then
            x.door=door; x.openAgain=t+2
            openPanel(x,door)
        end
        P.ClearPath(x)
        x.retry=t+.24
        return true
    end
    if x.inv or curious or locked(door) or not kickable(x,door,tr.HitPos) then
        if x.avoid~=door then
            -- Recompute once through the common path budget next step.
            P.ClearPath(x)
            x.avoid=door; x.avoidPoint=tr.HitPos; x.waitKey=locked(door); x.inspect=0
            return true
        end
        if not x.inv or not canBreak(x,door,tr.HitPos) then return true end
    end
    P.ClearPath(x)
    x.avoid=nil; x.avoidPoint=nil
    x.entry={door=door,point=tr.HitPos,goal=dest,beats=0,deadline=t+2.2}
    return true
end

-- Approach on foot, stop, and check the same panel before each beat.
-- All timing is driven by the existing decision scheduler.
function P.Passage(x,t,dt)
    local a=x.entry
    if not a then return false end
    local door,e=a.door,x.e
    if moving(door) then x.panel=door; return P.YieldDoor(x,t) end
    if not closed(door) or x.inv and not locked(door) then
        x.entry=nil; x.kick=nil; P.ClearPath(x)
        return false
    end
    local delta=a.point-e:WorldSpaceCenter()
    delta.z=0
    local dir=delta:GetNormalized()
    if delta:Length2D()>48 then
        if t>a.deadline or a.beats>0 then x.entry=nil; P.ClearPath(x); return false end
        P.Travel(x,e:GetPos()+dir*(delta:Length2D()-27),t,dt,x.speed,10)
        return true
    end
    P.Rest(x,dt,dir:Angle().y)
    e.loco:SetVelocity(vector_origin)
    if t<(a.next or 0) or P.traces<1 then return true end
    P.traces=P.traces-1
    local src=e:WorldSpaceCenter()
    local tr=util.TraceLine({start=src,endpos=src+dir*56,filter=P.PanelFilter(x),mask=MASK_SHOT})
    local victim=BZ.Body(x.target)
    if not x.search and IsValid(victim) and victim:GetPos():DistToSqr(a.goal)>110^2 and P.traces>0 then
        P.traces=P.traces-1
        local direct=util.TraceLine({start=src,endpos=victim:WorldSpaceCenter(),
            filter={e,victim,x.target},mask=MASK_SHOT})
        if not direct.Hit or (victim:GetPos()-a.point):Dot(dir)<-24 then
            x.entry=nil; x.kick=nil; P.ClearPath(x); return false
        end
        a.goal=victim:GetPos()
    end
    if tr.Entity~=door or tr.StartSolid or not kickable(x,door,tr.HitPos) then
        x.entry=nil; x.kick=nil; x.inspect=0
        return false
    end
    if e:GetForward():Dot(dir)<.92 then return true end
    if not x.inv then
        if not x.kick and t>=(x.kickAt or 0) and t>=(blows[door] or 0) then P.Kick(x,door,t) end
        return true
    end
    if a.beats<3 then
        a.beats=a.beats+1
        door:EmitSound('physics/wood/wood_box_impact_hard'..a.beats..'.wav',73,72-a.beats*3,.78)
        a.next=t+({.79,.92,.72})[a.beats]
    else
        x.entry=nil
        blast(door,dir*125)
        P.ClearPath(x)
        return false
    end
    return true
end
