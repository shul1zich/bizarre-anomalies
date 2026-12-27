-- Orders set a goal at the decision cadence. The NextBot coroutine only
-- advances the current follower. A partial Compute is never a route.
local P,C=BZ.Paradox,BZ.Paradox.C
local up=Vector(0,0,1)
function P.HasMesh()
    return navmesh.IsLoaded() and not navmesh.IsGenerating() and navmesh.GetNavAreaCount()>0
end
local function areaAt(pos)
    -- Avoid selecting the floor above a stairwell or the far side of a wall.
    local area=navmesh.GetNearestNavArea(pos,false,110,true,true)
    if not area or not area:IsValid() or area:IsBlocked() then return end
    local point=area:GetClosestPointOnArea(pos)
    if math.abs(point.z-pos.z)>48 then return end
    return point,area
end
P.AreaAt=areaAt
function P.OnMesh(pos)
    local point=areaAt(pos)
    return point and (point-pos):Length2D()<38 and math.abs(point.z-pos.z)<22
end
local function state(x,mode)
    if (x.nav=='blocked')~=(mode=='blocked') then x.s.dirty=true end
    x.nav=mode
end
local function stop(x)
    if x.path and x.path:IsValid() then x.path:Invalidate() end
    x.lane=nil; x.drive=nil; x.goal=nil; x.progress=nil; x.finish=nil
    if IsValid(x.e) then x.e.loco:SetDesiredSpeed(0) end
end
function P.ClearPath(x)
    stop(x)
    x.retry=nil; x.repath=nil
    state(x,'idle')
end
local function failed(x,t)
    stop(x)
    x.retry=t+C.retry
    state(x,'blocked')
end
function P.Drive(x,t)
    local e=x.e
    if BZ.TimeStop.world or BZ.Mandom.TemporalBusy() then return end
    if x.lane then
        if e.loco:IsStuck() then e.loco:ClearStuck(); failed(x,t); return end
        e.loco:FaceTowards(x.lane.at)
        e.loco:Approach(x.lane.at,1)
        return
    end
    if not x.path:IsValid() then
        -- A closed door or deleted nav area can invalidate a good path.
        -- Do not immediately recompute the same failing route.
        if x.finish and e:GetPos():DistToSqr(x.finish)>(x.tolerance+18)^2 then failed(x,t) else stop(x) end
        return
    end
    if e.loco:IsStuck() then
        e.loco:ClearStuck()
        if P.StepAround(x,t) then return end
        failed(x,t)
        return
    end
    local m=x.mode==P.shy and x.roam
    if m and m.react=='flee' and not x.entry and not x.stairs then
        if m.bypass then
            if t>=m.byUntil then m.bypass=nil
            elseif e:GetPos():DistToSqr(m.bypass)<14^2 then
                m.bypass=m.exit; m.exit=nil
            end
        end
        local point=m.bypass or m.weave
        if point then e.loco:Approach(point,1); return end
    end
    x.path:Update(e)
    if x.inv then
        local v=e.loco:GetVelocity()
        local speed=v:Length2D()
        if speed>x.speed then
            local k=x.speed/speed
            e.loco:SetVelocity(Vector(v.x*k,v.y*k,v.z))
        end
    end
end

-- Only inspect the next segment of an active follower. Leave moving
-- doors, scripted locks and doors owned by an anomaly alone.
include('bizarre/paradox/sv_passage.lua')
local probe=Vector(14,14,13)
local function ahead(x,t,blockedGoal)
    if x.entry or x.kick or t<(x.inspect or 0) or P.traces<1 or x.carry or x.warn then return end
    x.inspect=t+.21
    local e,path=x.e,x.path
    local goal=not blockedGoal and path:GetCurrentGoal()
    local point=blockedGoal or goal and goal.pos
    if not point then return end
    local delta=point-e:GetPos()
    if blockedGoal and x.avoidPoint and IsValid(x.avoid) then
        delta=x.avoidPoint-e:WorldSpaceCenter()
    end
    local stairs=math.abs(delta.z)>9 or e.loco:IsUsingLadder()
    if stairs~=x.stairs then
        x.stairs=stairs
        path:SetMinLookAheadDistance(stairs and 13 or 38)
    end
    if e.loco:IsUsingLadder() or not e.loco:IsOnGround() then return end
    delta.z=0
    local dir=delta:Length2D()>5 and delta:GetNormalized() or e:GetForward()
    local src=e:WorldSpaceCenter()
    P.traces=P.traces-1
    local tr=util.TraceLine({start=src,endpos=src+dir*78,mask=MASK_SHOT,filter=P.PanelFilter(x)})
    -- A centre ray can miss a partially swung leaf at a narrow frame.
    if not tr.Hit and P.traces>0 then
        P.traces=P.traces-1
        local edge=util.TraceHull({start=src,endpos=src+dir*67,mins=-probe,maxs=probe,
            mask=MASK_SHOT,filter=P.PanelFilter(x)})
        if edge.Hit and not edge.StartSolid then
            tr=edge
            if IsValid(tr.Entity) and tr.Entity:GetClass()=='prop_door_rotating' then
                tr.HitPos=tr.Entity:NearestPoint(tr.HitPos)
            end
        end
    end
    if not blockedGoal and tr.Entity==x.avoid and IsValid(x.avoid) then return end
    return P.Obstacle(x,tr,t,blockedGoal or x.finish,blockedGoal~=nil)
end
function P.Travel(x,goal,t,dt,desired,stopAt,look)
    local e=x.e
    if (x.panel or x.door or x.avoid or x.yielding) and P.YieldDoor(x,t) then return false end
    if x.lane and P.Crossing(x,goal,t,desired) then return false end
    local pos=e:GetPos()
    local f=x.front
    if f then
        if not IsValid(f.door) or f.door:GetNoDraw() or goal:DistToSqr(f.goal)>180^2 then
            x.front=nil; P.ClearPath(x)
        elseif (pos-f.point):Length2D()<18 and math.abs(pos.z-f.point.z)<26 then
            x.front=nil; P.ClearPath(x)
            x.inspect=0
            if ahead(x,t,f.hit) then return false end
        else
            goal=f.point; stopAt=10
        end
    end
    local delta=goal-pos
    local tolerance=math.max(stopAt,10)
    if delta:Length2D()<=tolerance+2 and math.abs(delta.z)<26 then
        P.Rest(x,dt,look)
        return true
    end
    x.face=look; x.head=0
    if x.retry and t<x.retry then return false end
    local path=x.path
    if not path then
        path=Path('Follow')
        path:SetMinLookAheadDistance(38)
        x.path=path
    end
    -- Watch progress along the path, not distance to the ultimate target.
    -- Walking up a switchback can take us farther from the target.
    if x.drive and not e.loco:IsUsingLadder() and x.progress and t>=x.progress then
        if pos:DistToSqr(x.sample)<9^2 then
            x.inspect=0
            if ahead(x,t,goal) then
                if x.drive and not x.lane then failed(x,t) end
                return false
            end
            if P.StepAround(x,t) then return false end
            failed(x,t)
            return false
        end
        x.sample=pos; x.progress=t+1.25
    end
    local following=x.roam and x.roam.react=='watch'
    local moved=x.goal and x.goal:DistToSqr(goal)>(following and 38 or 54)^2
    if x.drive and not path:IsValid() and not moved then
        if x.finish and pos:DistToSqr(x.finish)>(x.tolerance+18)^2 then
            failed(x,t)
            return false
        end
    end
    if not path:IsValid() or (moved and t>=(x.repath or 0) and not e.loco:IsUsingLadder()) then
        if P.paths<=0 then return false end
        P.paths=P.paths-1
        local dest=areaAt(goal)
        if not dest or (dest-goal):Length2D()>math.max(18,stopAt) then
            if not P.FindPanel(x,path,goal,t) then x.front=nil; failed(x,t) end
            return false
        end
        if (pos-dest):Length2D()<=tolerance+2 and math.abs(pos.z-dest.z)<22 then
            P.Rest(x,dt,look)
            return true
        end
        path:SetGoalTolerance(tolerance)
        if not P.Route(x,path,dest) then
            -- Probe at contact first, then plan a separate approach.
            local avoiding=x.avoid
            x.inspect=0
            ahead(x,t,dest)
            if x.lane or x.entry or x.avoid~=avoiding or x.yielding or x.door and x.retry and x.retry>t then return false end
            if P.FindPanel(x,path,dest,t) then return false end
            x.front=nil
            failed(x,t)
            return false
        end
        x.goal=goal; x.repath=t+(following and .32 or C.refresh); x.retry=nil
        x.finish=dest; x.tolerance=tolerance
        if not x.drive then x.sample=pos; x.progress=t+1.25 end
        x.drive=true
        state(x,'mesh')
    end
    if not x.inv and not x.target and not x.carry then
        -- Brake on final approach only. A goal directly above the bot
        -- must not slow it down while it is looking for a stairwell.
        local rem=math.max(delta:Length2D(),math.abs(delta.z))
        desired=math.min(desired,math.sqrt(1800*math.max(1,rem-tolerance)))
    end
    if ahead(x,t) then
        if x.drive and not x.lane then failed(x,t) end
        return false
    end
    if x.stairs and not x.inv and not x.carry then desired=math.min(desired,155) end
    e.loco:SetDesiredSpeed(x.inv and x.speed or desired)
    return false
end

function P.Chase(x,target,t,dt)
    P.Travel(x,BZ.Body(target):GetPos(),t,dt,x.speed,18)
end

-- Pick one endpoint for each leg of the escape. Prefer a side passage
-- hidden from the runner's back. PathFollower handles the corners.
function P.Cover(x,straight)
    local pos=x.e:GetPos()
    local dir=Angle(0,x.escapeYaw,0):Forward()
    local best,score
    local function consider(candidate)
        local d=candidate-pos
        if d:Length2D()<55 or math.abs(d.z)>55 then return end
        local dot=d:GetNormalized():Dot(dir)
        if dot<-.12 then return end
        local value=(straight and dot or 1-math.abs(dot-.56))+math.min(d:Length2D()/600,1)*.4
        if not straight and x.escapeFrom and P.traces>0 then
            P.traces=P.traces-1
            local line=util.TraceLine({start=x.escapeFrom+up*57,endpos=candidate+up*50,
                mask=MASK_SOLID_BRUSHONLY,filter=x.e})
            if line.Hit and not line.StartSolid and not line.HitSky then value=value+2 end
        end
        if not score or score<value then best,score=candidate,value end
    end
    local radius=straight and math.Clamp(x.velocity:Length2D()*C.swap.identity,145,730) or 320
    for _,offset in ipairs({0,43,-43,84,-84}) do
        if P.traces<=0 then break end
        local heading=Angle(0,x.escapeYaw+offset*x.side,0):Forward()
        local dest=pos+heading*radius
        P.traces=P.traces-1
        local tr=util.TraceHull({start=pos,endpos=dest,filter=x.e,mins=P.mins,maxs=P.maxs,mask=MASK_PLAYERSOLID})
        if not tr.StartSolid then
            local point=areaAt(tr.HitPos-heading*8)
            if point then consider(point) end
            if straight and offset==0 and not tr.Hit and point then return point end
        end
    end
    local _,area=areaAt(pos)
    if area then
        for i,a in ipairs(area:GetAdjacentAreas()) do
            if i>10 then break end
            if a:IsValid() and not a:IsBlocked() then consider(a:GetCenter()) end
        end
    end
    return best or pos+dir*145
end
