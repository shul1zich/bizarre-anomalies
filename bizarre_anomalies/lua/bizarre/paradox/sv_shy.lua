-- Only observations may read the threat's transform. Route scoring uses
-- a snapshot, including a short velocity lead that decays after LOS loss.
local P=BZ.Paradox
local eyes=Vector(0,0,56)
local offsets={0,40,-40,82,-82,22,-22}
function P.Remember(x,m,body,t)
    local pos=x.e:GetPos()
    local v=body:GetVelocity()
    local lead=Vector(v.x,v.y,0)
    if lead:Length2D()>280 then lead=lead:GetNormalized()*280 end
    local old=m.danger
    -- Keep a second hot spot after a long pursuit or a new sighting.
    if not old then m.anchor=nil; m.previous=nil end
    if not m.anchor or m.anchor:DistToSqr(m.lastPos)>520^2 then
        if m.anchor then m.previous={at=m.anchor,untilTime=m.anchorExpiry} end
        m.anchor=m.lastPos
    end
    if m.lastPos:DistToSqr(m.anchor)<150^2 then m.anchorExpiry=t+60 end
    m.danger={at=m.lastPos,lead=lead,untilTime=t+60}
    m.hide=nil
    if not old or not m.start then
        m.start=pos; m.planAt=t
    elseif x.mode==P.shy and m.dest then
        local leg=x.path and x.path:IsValid() and x.path:GetCurrentGoal()
        local delta=(leg and leg.pos or m.dest)-pos
        local offset=m.lastPos-pos
        local forward=delta:GetNormalized()
        local along=offset:Dot(forward)
        -- A chase from behind does not invalidate a working escape.
        if along>0 and along<math.min(340,delta:Length()+40) and (offset-forward*along):Length2D()<105 then
            m.cutoff=true
        end
    elseif m.dest and t>=(m.planAt or 0) then
        local toward=lead:Dot((pos-m.lastPos):GetNormalized())
        if toward>32 or m.origin and m.origin:DistToSqr(m.lastPos)>112^2 then
            m.reconsider=true
        end
    end
end
local function dangerAt(d,point,t)
    if not d or t>=d.untilTime then return 0 end
    return math.max(0,1-point:DistToSqr(d.at)/950^2)*math.min(1,(d.untilTime-t)/30)
end
function P.Risk(m,point,t)
    return math.max(dangerAt(m.danger,point,t),dangerAt(m.previous,point,t))
end
local function plan(x,m,t)
    local pos=x.e:GetPos()
    local d=m.danger
    local future=d.at+d.lead*math.Clamp(1.3-(t-m.seen),0,1.3)
    local away=pos-d.at
    away.z=0
    local dist=away:Length2D()
    away=dist>1 and away:GetNormalized() or x.e:GetForward()
    local candidates={}
    local function add(p,deadEnd)
        if not p then return end
        local delta=p-pos
        local len=delta:Length2D()
        if len<95 or math.abs(delta.z)>145 or m.failed and p:DistToSqr(m.failed)<100^2 then return end
        local margin=math.min(p:Distance(d.at),p:Distance(future))
        if margin<math.min(380,dist*.85) then return end
        if x.mode==P.shy and away:Dot(delta:GetNormalized())<-.25 then return end
        local score=math.min(margin,2250)+math.min(len,1450)*.36+away:Dot(delta:GetNormalized())*235
        if x.mode==P.shy and margin<dist+math.min(95,len*.18) then score=score-1050 end
        if deadEnd then score=score-850 end
        score=score-480*P.Risk(m,p,t)
        candidates[#candidates+1]={point=p,score=score}
    end
    -- Bounded breadth-first walk for corners; directional samples cover
    -- large outdoor areas. The actual path must pass the normal Compute.
    local _,area=P.AreaAt(pos)
    if area then
        local queue,visited={area},{[area]=true}
        for i=1,28 do
            local a=queue[i]
            if not a then break end
            local exits=a:GetAdjacentAreas()
            if i>1 then add(a:GetCenter(),#exits<=1) end
            for _,b in ipairs(exits) do
                if #queue>=28 then break end
                if not visited[b] and b:IsValid() and not b:IsBlocked() then
                    visited[b]=true
                    queue[#queue+1]=b
                end
            end
        end
    end
    for _,offset in ipairs(offsets) do
        local point,a=P.AreaAt(pos+Angle(0,away:Angle().y+offset,0):Forward()*(math.abs(offset)==22 and 720 or 1490))
        if point then add(point,a~=area and #a:GetAdjacentAreas()<=1) end
    end
    table.sort(candidates,function(a,b) return a.score>b.score end)
    local best,score,shelter
    -- Reserve two of the six cover rays for nearer corners. A straight
    -- open corridor shouldn't crowd out every side exit before LOS tests.
    local n=#candidates
    for i=1,math.min(6,n) do
        local j=i
        if n>6 and i>4 then j=4+math.ceil((n-4)*(i==5 and .32 or .69)) end
        local c=candidates[j]
        if P.traces>0 then
            P.traces=P.traces-1
            local tr=util.TraceLine({start=d.at+eyes,endpos=c.point+eyes,filter={x.e,m.person},mask=MASK_VISIBLE})
            if tr.Hit and not tr.StartSolid and not tr.HitSky and (not IsValid(tr.Entity) or not tr.Entity:IsPlayer()) then
                c.score=c.score+1580; c.shelter=true
            end
        end
        if not score or c.score>score then best,score,shelter=c.point,c.score,c.shelter end
    end
    m.planAt=t+.92; m.origin=d.at; m.reconsider=nil; m.failed=nil
    if best then
        if x.mode==P.shy then
            m.routeAt=t; m.routePos=pos; m.travelled=0; m.cutoff=nil; m.detourAt=nil
            m.routes=(m.routes or 0)+1
        end
        m.dest=best; m.shelter=shelter; m.arrive=t+math.Clamp(pos:Distance(best)/math.max(1,x.speed)*2+2,5,14)
    end
end
-- Steer via a short reachable waypoint on the way to real cover. The
-- follower retains sole control of the feet. No lateral velocity kicks.
local step=Vector(0,0,10)
local bounds=Vector(14,14,52)
local function weave(x,m,pos,t)
    if m.weave and (pos:DistToSqr(m.weave)<35^2 or t>=m.straighten or x.nav=='blocked') then
        m.weave=nil
    end
    if m.weave or t>=(m.pressure or 0) or t<(m.dodgeAt or 0) or not m.visible or t-m.seen>.36
        or P.traces<2 or x.entry or x.stairs or x.e.loco:IsUsingLadder() then return end
    local leg=math.Rand(146,197)
    m.dodgeAt=t+math.Rand(.82,1.12)
    local direction=m.dest-pos
    if direction:Length2D()<leg+123 then return end
    local nextGoal=x.path and x.path:IsValid() and x.path:GetCurrentGoal()
    if nextGoal and nextGoal.pos then
        local segment=nextGoal.pos-pos
        if segment:Length2D()<leg or segment:Dot(direction)<0 then return end
        direction=segment
    end
    direction.z=0
    direction=direction:GetNormalized()
    local lateral=Vector(-direction.y,direction.x,0)
    local width=math.Rand(78,112)
    local side=m.side or x.side
    local best,score
    for sign=1,-1,-2 do
        local v=side*sign
        local candidate=P.AreaAt(pos+direction*leg+lateral*(width*v))
        if candidate and math.abs(candidate.z-pos.z)<20
            and (candidate-pos):Dot(lateral)*v>width*.65 and (candidate-pos):Dot(direction)>leg*.72
            and candidate:DistToSqr(m.lastPos)>pos:DistToSqr(m.lastPos) and P.traces>=2 then
            P.traces=P.traces-2
            local tr=util.TraceHull({start=pos+step,endpos=candidate+step,filter=x.e,
                mins=Vector(-14,-14,0),maxs=bounds,mask=MASK_PLAYERSOLID})
            if not tr.Hit and not tr.StartSolid then
                local sight=util.TraceLine({start=m.lastPos+eyes,endpos=candidate+eyes,filter={m.person,x.e},mask=MASK_VISIBLE})
                local rank=sign+(sight.Hit and not sight.StartSolid and not sight.HitSky and 4 or 0)
                if not score or rank>score then best,score=candidate,rank; m.side=-v end
            end
        end
    end
    if best then
        m.weave=best; m.straighten=t+math.min(1.42,leg/math.max(x.speed,1)+.42)
    end
end
-- A short local detour is independent of the path goal. Test both
-- shoulders, including the forward exit, without invalidating the path.
local feet=Vector(-14,-14,0)
function P.StepAround(x,t)
    local m=x.roam
    if x.mode~=P.shy or not m or m.react~='flee' or not m.dest or x.entry or x.stairs
        or t<(m.detourAt or 0) or not x.e.loco:IsOnGround() or P.traces<2 then return false end
    m.detourAt=t+1.25
    local pos=x.e:GetPos()
    local leg=x.path:GetCurrentGoal()
    local dir=(leg and leg.pos or m.dest)-pos
    dir.z=0; dir=dir:GetNormalized()
    local side=Vector(-dir.y,dir.x,0)*x.side
    local function clear(a,b)
        P.traces=P.traces-1
        local tr=util.TraceHull({start=a+step,endpos=b+step,filter=x.e,mins=feet,maxs=bounds,mask=MASK_PLAYERSOLID})
        return not tr.StartSolid and not tr.Hit
    end
    for _,offset in ipairs({30,-30,52,-52}) do
        if P.traces<2 then break end
        local p=P.AreaAt(pos+side*offset+dir*6)
        local beyond=p and P.AreaAt(p+dir*56)
        if beyond and math.abs(p.z-pos.z)<12 and math.abs(beyond.z-p.z)<15 and
            (p-pos):Dot(side)*offset>offset*offset*.6 and clear(pos,p) and clear(p,beyond) then
            m.bypass=p; m.exit=beyond; m.byUntil=t+.95
            m.weave=nil; m.detours=(m.detours or 0)+1
            x.sample=pos; x.progress=t+1.25
            return true
        end
    end
    return false
end

function P.Flee(x,m,t,dt)
    local pos=x.e:GetPos()
    m.fast=true
    local unseen=t-m.seen
    local far=pos:DistToSqr(m.start)>1100^2 and pos:DistToSqr(m.lastPos)>1200^2
    local settled=not m.dest or pos:DistToSqr(m.dest)<65^2
    if not m.visible and unseen>=2.4 and not m.hide and
        (far and settled and (m.shelter or unseen>=6) or unseen>16) then
        m.hide=t+math.Rand(4,7); m.dest=nil; m.weave=nil
        P.ClearPath(x)
    end
    if m.hide then
        P.Rest(x,dt,(m.lastPos-pos):Angle().y,0,true)
        return
    end
    x.low=nil; x.aimPitch=nil
    if x.mode==P.shy then
        if m.routePos then
            m.travelled=m.travelled+m.routePos:Distance(pos); m.routePos=pos
        end
        local blocked=x.nav=='blocked'
        local extend=m.dest and pos:DistToSqr(m.dest)<240^2 and (m.visible or unseen<1.6)
        if blocked or m.cutoff or extend and t>=m.planAt and P.paths>0 then
            m.reason=blocked and 'blocked' or m.cutoff and 'intercept' or 'extend'
            m.previousDistance=m.travelled
            m.failed=m.dest; m.dest=nil; m.weave=nil; m.bypass=nil; m.cutoff=nil
            m.planAt=blocked and t+.55 or t
            if blocked or not extend then P.ClearPath(x) end
        end
    elseif x.nav=='blocked' or m.dest and t>=m.arrive then
        m.failed=m.dest; m.dest=nil; m.planAt=t+.65
        P.ClearPath(x)
    end
    if (not m.dest or m.reconsider) and t>=m.planAt then plan(x,m,t) end
    if not m.dest then P.Rest(x,dt); return end
    if x.mode==P.shy and not m.bypass then weave(x,m,pos,t) end
    if P.Travel(x,m.dest,t,dt,x.speed,18) then
        m.dest=nil; m.planAt=t+.1
    end
end
