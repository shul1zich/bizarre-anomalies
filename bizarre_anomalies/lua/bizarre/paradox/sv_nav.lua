-- Local hull sweeps are authoritative even when a navmesh exists. The mesh
-- suggests corners only. No path generation, global Find or unstuck teleport.
local P,C=BZ.Paradox,BZ.Paradox.C
local up=Vector(0,0,1)
local function valid(a) return a and a:IsValid() end
local function plan(x,pos,goal,t)
    if t<(x.repath or 0) or P.nodes<=0 then return end
    x.repath=t+C.refresh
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
    if f.Hit and (f.Entity==x.target or f.Entity==BZ.Body(x.target)) then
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
function P.Chase(x,target,t,dt)
    local e=x.e
    local pos=e:GetPos()
    local goal=BZ.Body(target):WorldSpaceCenter()
    if t>=(x.check or 0) and P.traces>0 then
        x.check=t+.24
        P.traces=P.traces-1
        local tr=util.TraceLine({start=e:WorldSpaceCenter(),endpos=goal,filter={e,target,BZ.Body(target)},mask=MASK_PLAYERSOLID})
        x.blocked=tr.Hit
        if not tr.Hit then x.route=nil; x.search=nil; x.nav='direct' end
    end
    if x.blocked and not x.search then plan(x,pos,goal,t) end
    expand(x,t)
    local route=x.route
    while route and route[1] and (route[1]-pos):Length2D()<19 do table.remove(route,1) end
    local delta=(route and route[1] or goal)-pos
    delta.z=0
    local speed=x.speed
    local wanted=delta:Angle().y
    local distance=math.min(speed*dt,delta:Length())
    local move,angle
    local sign=x.side
    local detour=x.detour and t<x.detour
    local offsets=detour and {sign*78,sign*42,0,-sign*60} or {0,sign*44,-sign*44,sign*85,-sign*85,sign*130}
    for _,offset in ipairs(offsets) do
        if P.traces<5 then break end
        local dir=Angle(0,wanted+offset,0):Forward()
        move=step(x,pos,dir,distance,offset~=0)
        if move then
            angle=wanted+offset
            if offset~=0 and not detour then
                x.side=offset>0 and 1 or -1
                x.detour=t+.34
            end
            break
        end
    end
    local yaw=math.ApproachAngle(e:GetAngles().y,angle or wanted,dt*460)
    e:SetAngles(Angle(0,yaw,0))
    if not move then P.Animate(x,'idle',1); return end
    e:SetPos(move)
    e:SetPoseParameter('move_x',1); e:SetPoseParameter('move_y',0)
    e:SetPoseParameter('head_yaw',math.Clamp(math.AngleDifference(wanted,yaw),-45,45))
    P.Animate(x,'run',math.Clamp(speed/240,.65,1.55))
end
