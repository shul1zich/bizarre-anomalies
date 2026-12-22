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

function P.StrikeDoor(x,tr,t)
    local e=tr.Entity
    if x.inv or (blows[e] or 0)>t or not canBreak(x,e,tr.HitPos) then return end
    blows[e]=t+P.C.double.kickCD
    e:EmitSound('physics/wood/wood_crate_impact_hard'..math.random(1,4)..'.wav')
    if x.order==P.O.HUNT then
        hgBlastThatDoor(e,x.e:GetForward()*125)
        x.entry=nil
    else
        e.HP=(e.HP or 200)-(tr.MatType==MAT_METAL and 10 or 20)
        if e.HP<=0 then hgBlastThatDoor(e,x.e:GetForward()*125) end
    end
end

-- Use the documented PathFollower cost, vetoing only edges that cross
-- this particular panel. A door can bisect a single large area, so also
-- verify the final polyline including the segment to the destination.
function P.Route(x,path,dest)
    local door=x.avoid
    if not closed(door) or x.e:GetPos():DistToSqr(door:GetPos())>380^2 then
        x.avoid=nil; x.avoidPoint=nil
        return path:Compute(x.e,dest) and path:IsValid()
    end
    local origin,ang=door:GetPos(),door:GetAngles()
    local lo,hi=door:OBBMins(),door:OBBMaxs()
    local margin=Vector(4,4,0)
    lo,hi=lo-margin,hi+margin
    local radius=math.max(lo:Length(),hi:Length())+4
    local function crosses(a,b)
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
        return dist+from:GetCostSoFar()
    end
    if not path:Compute(x.e,dest,cost) or not path:IsValid() then return false end
    local prev=x.e:GetPos()
    for _,seg in ipairs(path:GetAllSegments()) do
        if crosses(prev,seg.pos) then return false end
        prev=seg.pos
    end
    return not crosses(prev,dest)
end

function P.Obstacle(x,tr,t,dest,failed)
    local door=tr.Entity
    if not closed(door) then x.door=nil; return end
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
    if x.inv or curious or locked(door) or not canBreak(x,door,tr.HitPos) then
        if x.avoid~=door then
            -- Recompute once through the common path budget next step.
            P.ClearPath(x)
            x.avoid=door; x.avoidPoint=tr.HitPos; x.inspect=0
            return true
        end
        if not x.inv or not canBreak(x,door,tr.HitPos) then return true end
    end
    if not failed and distance>48 and x.drive and x.path:IsValid() then return end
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
    if not closed(door) then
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
    local tr=util.TraceLine({start=src,endpos=src+dir*56,filter=e,mask=MASK_SHOT})
    local victim=BZ.Body(x.target)
    if victim:GetPos():DistToSqr(a.goal)>110^2 and P.traces>0 then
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
        hgBlastThatDoor(door,dir*125)
        P.ClearPath(x)
    end
    return true
end
