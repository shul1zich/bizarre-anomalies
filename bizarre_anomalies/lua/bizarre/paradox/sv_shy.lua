-- Only observations may read the threat's transform. Route scoring uses
-- a snapshot, including a short velocity lead that decays after LOS loss.
local P=BZ.Paradox
local eyes=Vector(0,0,56)
function P.Remember(x,m,body,t)
    local pos=x.e:GetPos()
    local v=body:GetVelocity()
    local lead=Vector(v.x,v.y,0)
    if lead:Length2D()>280 then lead=lead:GetNormalized()*280 end
    local old=m.danger
    m.danger={at=m.lastPos,lead=lead,untilTime=t+60}
    m.hide=nil
    if not old or not m.start then
        m.start=pos; m.planAt=t
    elseif m.dest and t>=(m.planAt or 0) then
        local toward=lead:Dot((pos-m.lastPos):GetNormalized())
        if toward>45 or m.origin and m.origin:DistToSqr(m.lastPos)>160^2 then
            m.reconsider=true
        end
    end
end
function P.Risk(m,point,t)
    local d=m and m.danger
    if not d or t>=d.untilTime then return 0 end
    return math.max(0,1-point:DistToSqr(d.at)/800^2)*math.min(1,(d.untilTime-t)/30)
end
local function plan(x,m,t)
    local pos=x.e:GetPos()
    local d=m.danger
    local future=d.at+d.lead*math.Clamp(1-(t-m.seen),0,1)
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
        local score=math.min(margin,1750)+math.min(len,970)*.5+away:Dot(delta:GetNormalized())*235
        if deadEnd then score=score-540 end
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
    for _,offset in ipairs({0,43,-43,85,-85,22,-22}) do
        local point,a=P.AreaAt(pos+Angle(0,away:Angle().y+offset,0):Forward()*(math.abs(offset)==22 and 490 or 980))
        if point then add(point,a~=area and #a:GetAdjacentAreas()<=1) end
    end
    table.sort(candidates,function(a,b) return a.score>b.score end)
    local best,score,shelter
    for i=1,math.min(6,#candidates) do
        local c=candidates[i]
        if P.traces>0 then
            P.traces=P.traces-1
            local tr=util.TraceLine({start=d.at+eyes,endpos=c.point+eyes,filter=x.e,mask=MASK_VISIBLE})
            if tr.Hit and not tr.StartSolid and not tr.HitSky and (not IsValid(tr.Entity) or not tr.Entity:IsPlayer()) then
                c.score=c.score+680; c.shelter=true
            end
        end
        if not score or c.score>score then best,score,shelter=c.point,c.score,c.shelter end
    end
    m.planAt=t+1.15; m.origin=d.at; m.reconsider=nil; m.failed=nil
    if best then
        m.dest=best; m.shelter=shelter; m.arrive=t+math.Clamp(pos:Distance(best)/math.max(1,x.speed)*2+2,5,14)
    end
end
function P.Flee(x,m,t,dt)
    local pos=x.e:GetPos()
    m.fast=true
    if not m.visible and t-m.seen>=.46 and not m.hide and
        (pos:DistToSqr(m.start)>710^2 and pos:DistToSqr(m.lastPos)>760^2
        and (not m.shelter or not m.dest or pos:DistToSqr(m.dest)<65^2) or t-m.seen>12) then
        m.hide=t+math.Rand(2.4,4.2); m.dest=nil
        P.ClearPath(x)
    end
    if m.hide then
        P.Rest(x,dt,(m.lastPos-pos):Angle().y,0,true)
        return
    end
    x.low=nil; x.aimPitch=nil
    if x.nav=='blocked' or m.dest and t>=m.arrive then
        m.failed=m.dest; m.dest=nil; m.planAt=t+.65
        P.ClearPath(x)
    end
    if (not m.dest or m.reconsider) and t>=m.planAt then plan(x,m,t) end
    if not m.dest then P.Rest(x,dt); return end
    if P.Travel(x,m.dest,t,dt,x.speed,18) then
        m.dest=nil; m.planAt=t+.1
    end
end
