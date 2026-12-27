-- Door policy for a single follower. Never change shared NavArea flags.
local P=BZ.Paradox
local up=Vector(0,0,36)
local kinds={prop_door_rotating=true,func_door=true,func_door_rotating=true}
local blows=setmetatable({},{__mode='k'})
local function flag(v) return v==true or v==1 or v=='1' end
local function locked(e)
    return flag(e:GetInternalVariable('m_bLocked')) or flag(e:GetInternalVariable('m_bIsLocked'))
end
local function closed(e)
    if not IsValid(e) or not kinds[e:GetClass()] or e:GetNoDraw() then return false end
    if e:GetClass()=='prop_door_rotating' then return e:GetInternalVariable('m_eDoorState')==0 end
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
        if door:GetClass()=='prop_door_rotating' and door:GetNoDraw() and not door:IsSolid()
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
    if e:GetClass()=='prop_door_rotating' then
        local state=e:GetInternalVariable('m_eDoorState')
        return state==1 or state==3
    end
    local state=e:GetInternalVariable('m_toggle_state')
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
            if dir:Length2D()<86 and e.loco:IsOnGround() and P.traces>0 then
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
        and (x.inv or x.order==P.O.HUNT)) then
        x.yielding=nil; x.retreat=nil; x.panel=nil; x.door=nil
        x.avoid=nil; x.avoidPoint=nil; x.waitKey=nil; x.inspect=0
        P.ClearPath(x)
    end
    return false
end

-- Failed routes sometimes terminate one NavArea short of a door. Use
-- the frontier only as a probe origin. A fresh complete path to the
-- near side is still mandatory, including on maps with several floors.
function P.FindPanel(x,path,dest,t)
    if not (x.inv or x.order==P.O.HUNT) or x.avoid or x.entry or x.panel or x.front or x.warn then return end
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
        if not tr.Hit or tr.StartSolid or not closed(tr.Entity) then return end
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

function P.StrikeDoor(x,tr,t)
    local e=tr.Entity
    if x.inv or (blows[e] or 0)>t or not canBreak(x,e,tr.HitPos) then return end
    blows[e]=t+P.C.double.kickCD
    e:EmitSound('physics/wood/wood_crate_impact_hard'..math.random(1,4)..'.wav')
    if x.order==P.O.HUNT then
        blast(e,x.e:GetForward()*125)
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

function P.Obstacle(x,tr,t,dest,failed)
    local door=tr.Entity
    if moving(door) then
        x.panel=door
        return P.YieldDoor(x,t)
    end
    if not closed(door) then x.door=nil; P.CheckSlab(door); return end
    local hunt=x.order==P.O.HUNT
    local curious=x.order==P.O.MIMIC and x.mode==P.curious
    if not (x.inv or hunt or curious) then
        if protected(door) or locked(door) then return end
        if x.door==door and t>=x.tryKick and t>=(x.kickAt or 0) and (blows[door] or 0)<=t and canBreak(x,door,tr.HitPos) then
            P.Kick(x,door,t)
        elseif x.door~=door or t>=(x.openAgain or 0) then
            x.door=door; x.openAgain=t+3; x.tryKick=t+1.05
            door:Fire('Open','',0,x.e,x.e)
            x.progress=t+1.7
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
            door:Fire('Open','',0,x.e,x.e)
        end
        P.ClearPath(x)
        x.retry=t+.24
        return true
    end
    if x.inv or curious or locked(door) or not canBreak(x,door,tr.HitPos) then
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
    if tr.Entity~=door or tr.StartSolid or not canBreak(x,door,tr.HitPos) then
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
