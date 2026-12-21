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
    x.drive=nil; x.goal=nil; x.progress=nil; x.finish=nil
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
    if not x.path:IsValid() then
        -- A closed door or deleted nav area can invalidate a good path.
        -- Do not immediately recompute the same failing route.
        if x.finish and e:GetPos():DistToSqr(x.finish)>(x.tolerance+18)^2 then failed(x,t) else stop(x) end
        return
    end
    if e.loco:IsStuck() then
        e.loco:ClearStuck()
        failed(x,t)
        return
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

function P.Travel(x,goal,t,dt,desired,stopAt,look)
    local e=x.e
    local pos=e:GetPos()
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
    if x.drive and x.progress and t>=x.progress then
        if pos:DistToSqr(x.sample)<9^2 and not e.loco:IsUsingLadder() then
            failed(x,t)
            return false
        end
        x.sample=pos; x.progress=t+1.25
    end
    local moved=x.goal and x.goal:DistToSqr(goal)>54^2
    if x.drive and not path:IsValid() and not moved then
        if x.finish and pos:DistToSqr(x.finish)>(x.tolerance+18)^2 then
            failed(x,t)
            return false
        end
    end
    if not path:IsValid() or (moved and t>=(x.repath or 0)) then
        if P.paths<=0 then return false end
        P.paths=P.paths-1
        local dest=areaAt(goal)
        if not dest or (dest-goal):Length2D()>math.max(18,stopAt) then
            failed(x,t)
            return false
        end
        if (pos-dest):Length2D()<=tolerance+2 and math.abs(pos.z-dest.z)<22 then
            P.Rest(x,dt,look)
            return true
        end
        path:SetGoalTolerance(tolerance)
        if not path:Compute(e,dest) or not path:IsValid() then
            failed(x,t)
            return false
        end
        x.goal=goal; x.repath=t+C.refresh; x.retry=nil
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
