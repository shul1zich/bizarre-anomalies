-- Local hull sweeps are authoritative even when a navmesh exists. The mesh
-- suggests corners only. No path generation, global Find or unstuck teleport.
local P,C=BZ.Paradox,BZ.Paradox.C
local up=Vector(0,0,1)
local function valid(a) return a and a:IsValid() end
local function plan(x,pos,goal,t)
    if t<(x.repath or 0) or P.nodes<=0 then return end
    x.repath=t+C.refresh
    x.route=nil
    if not navmesh.IsLoaded() then x.nav='steer'; return end
    local start=navmesh.GetNearestNavArea(pos,false,180,true,true)
    local dest=navmesh.GetNearestNavArea(goal,false,200,true,true)
    if not valid(start) or not valid(dest) or start==dest then x.nav='steer'; return end
    x.search={open={[start]=0},cost={[start]=0},parent={},target=dest,goal=goal,n=0}
end
local function expand(x,t)
    local path=x.search
    if not path then return end
    for _=1,math.min(P.nodes,10) do
        P.nodes=P.nodes-1
        local a,score
        for area,value in pairs(path.open) do if not a or value<score then a,score=area,value end end
        if not valid(a) or path.n>=C.navLimit then x.search=nil; x.nav='steer'; return end
        if a==path.target then
            local route={}
            while path.parent[a] do
                local prev=path.parent[a]
                local entrance=a:GetClosestPointOnArea(prev:GetCenter())
                table.insert(route,1,entrance+(a:GetCenter()-entrance):GetNormalized()*10)
                a=prev
            end
            x.route=route; x.search=nil; x.repath=t+C.refresh; x.nav='mesh'; return
        end
        path.open[a]=nil; path.n=path.n+1
        local from=a:GetCenter()
        for _,adj in ipairs(a:GetAdjacentAreas()) do
            if valid(adj) and not adj:IsBlocked() then
                local to=adj:GetCenter()
                local cost=path.cost[a]+from:Distance(to)
                if cost<(path.cost[adj] or math.huge) then
                    path.cost[adj]=cost; path.parent[adj]=a
                    path.open[adj]=cost+to:Distance(path.goal)
                end
            end
        end
    end
end
local function sweep(x,a,b)
    P.traces=P.traces-1
    return util.TraceHull({start=a,endpos=b,filter=x.e,mins=P.mins,maxs=P.maxs,mask=MASK_PLAYERSOLID})
end
local function step(x,pos,dir,dist,side)
    if P.traces<5 then return end
    local target=pos+dir*dist
    local f=sweep(x,pos,target)
    if f.StartSolid or f.AllSolid then return end
    local reached=f.HitPos
    if f.Hit and x.target and (f.Entity==x.target or f.Entity==BZ.Body(x.target)) then
        -- Leave the floor sweep just outside the target hull.
        reached=reached-dir*math.min(.5,(reached-pos):Length2D())
    elseif f.Hit then
        local a=pos+up*18
        local lift=sweep(x,pos,a)
        if lift.Hit or lift.StartSolid then return end
        local raised=sweep(x,a,target+up*18)
        if raised.StartSolid or raised.Hit then return end
        reached=raised.HitPos
    end
    if (reached-pos):Length2D()<.15 then return end
    local floor=sweep(x,reached,reached-up*42)
    if floor.StartSolid or not floor.Hit or floor.HitNormal.z<.68 or math.abs(floor.HitPos.z-pos.z)>24 then return end
    if IsValid(floor.Entity) and (floor.Entity:IsPlayer() or floor.Entity:IsRagdoll() or floor.Entity.BZParallel) then return end
    local dest=floor.HitPos+up*.5
    if side and dest:DistToSqr(pos)<1 then return end
    return dest
end
local straight={0,33,-33,64,-64,92,-92,127,-127,170}
local around={0,24,-24,52,-52,88,-88,137,-137}
local function routeTo(x,pos,goal,t)
    if t>=(x.check or 0) and P.traces>0 then
        x.check=t+.25
        -- A clear eye ray can still clip a shoulder or strand us above a stair.
        local tr=sweep(x,pos+up*2,goal+up*2)
        x.blocked=tr.StartSolid or tr.Hit and (not x.target or tr.Entity~=BZ.Body(x.target))
            or math.abs(goal.z-pos.z)>20
        if not x.blocked then
            x.route=nil; x.search=nil; x.nav='direct'
        elseif x.pathGoal and x.pathGoal:DistToSqr(goal)>130^2 then
            x.repath=nil; x.search=nil; x.route=nil
        end
    end
    if x.blocked and not x.search then
        if not x.repath or t>=x.repath then x.pathGoal=goal end
        plan(x,pos,goal,t)
    end
    expand(x,t)
    local route=x.route
    while route and route[1] and (route[1]-pos):Length2D()<23 and math.abs(route[1].z-pos.z)<35 do
        table.remove(route,1)
    end
    return route and route[1] or goal
end
function P.ClearPath(x)
    x.search=nil; x.route=nil; x.repath=nil; x.check=nil; x.pathGoal=nil
    x.avoid=nil; x.blocked=nil; x.nav='idle'; x.course=nil
end
-- Steer toward the next portal, not the ultimate goal through a wall.
-- Carry the evasive heading across several steps instead of alternating sides.
function P.Travel(x,goal,t,dt,desired,stop,look,sprint)
    if dt<=0 then return end
    local e=x.e
    local pos=e:GetPos()
    local delta=goal-pos
    local remaining=delta:Length2D()
    if remaining<stop+2 and math.abs(delta.z)<36 then
        P.Rest(x,dt,look)
        return true
    end
    local waypoint=sprint and goal or routeTo(x,pos,goal,t)
    local wanted=(waypoint-pos):Angle().y
    local previous=x.velocity and x.velocity:Length2D() or 0
    local speed=math.Approach(previous,math.min(desired,math.sqrt(1900*math.max(1,remaining-stop))),dt*995)
    local distance=math.min(speed*dt,math.max(1,remaining-stop))
    local turning=x.avoid and t<x.avoid
    local heading=math.ApproachAngle(x.course or wanted,turning and x.bypass or wanted,dt*305)
    local move,angle
    for _,offset in ipairs(turning and around or straight) do
        if P.traces<5 then break end
        local yaw=heading+offset*x.side
        local dir=Angle(0,yaw,0):Forward()
        -- Short feeler for an impending collision. Try a stair before turning.
        move=step(x,pos,dir,distance,offset~=0)
        if move then
            angle=yaw
            if offset~=0 then
                if offset<0 then x.side=-x.side end
                x.avoid=t+.34; x.bypass=yaw
                if sprint then x.escapeYaw=yaw end
            end
            break
        end
    end
    if not move then
        if P.traces>=5 then x.check=0; x.avoid=nil; x.repath=nil end
        P.Rest(x,dt,look or wanted)
        return false
    end
    x.course=angle
    e:SetPos(move)
    local v=(move-pos)*(1/dt)
    v.z=0
    P.Motion(x,v,look or angle,x.aimPitch,dt,x.low)
    return false
end
function P.Chase(x,target,t,dt)
    local body=BZ.Body(target)
    P.Travel(x,body:GetPos(),t,dt,x.speed,0)
end

-- Continue into a traversable side street after an escape. Use nearby nav
-- portals when present; look ahead with a swept hull on an unmeshed map.
function P.Cover(x,t)
    local pos=x.e:GetPos()
    local dir=Angle(0,x.escapeYaw,0):Forward()
    local best,score
    -- Rank cover against a sightline from behind the original runner.
    -- Prefer a hidden corner over a longer stretch of exposed pavement.
    local function consider(candidate,value)
        if x.escapeFrom and P.traces>0 then
            P.traces=P.traces-1
            local sight=util.TraceLine({start=x.escapeFrom+up*57,endpos=candidate+up*50,
                mask=MASK_SOLID_BRUSHONLY,filter=x.e})
            if sight.Hit and not sight.StartSolid and not sight.HitSky then value=value+2 end
        end
        if not score or score<value then best,score=candidate,value end
    end
    if navmesh.IsLoaded() and P.nodes>0 then
        local area=navmesh.GetNearestNavArea(pos,false,150,true,true)
        if valid(area) then
            for _,a in ipairs(area:GetAdjacentAreas()) do
                if P.nodes<=0 then break end
                P.nodes=P.nodes-1
                if valid(a) and not a:IsBlocked() then
                    local candidate=a:GetCenter()
                    local delta=candidate-pos
                    local dot=delta:GetNormalized():Dot(dir)
                    if dot>-.1 and delta:Length2D()>55 and math.abs(delta.z)<60 then
                        consider(candidate,1-math.abs(dot-.58))
                    end
                end
            end
        end
    end
    if not best then
        for _,offset in ipairs({43,-43,0,85,-85}) do
            if P.traces<=0 then break end
            local horizontal=Angle(0,x.escapeYaw+x.side*offset,0):Forward()
            local dest=pos+horizontal*310
            local tr=sweep(x,pos,dest)
            local length=pos:DistToSqr(tr.HitPos)
            if not tr.StartSolid and length>45^2 then
                consider(tr.HitPos-horizontal*5,length/310^2+(math.abs(offset)==43 and .12 or 0))
            end
        end
    end
    return best or pos+dir*165
end
