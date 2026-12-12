-- TIME ERASURE: position-only, server-authoritative snapshots.
BZ.ErasureConfig={Class='weapon_bz_erasure',Duration=6,Cooldown=30,Radius=600,Early=1,MaxReturnOffset=96,SkipCooldown=25,SkipSeconds=3,HoldDelay=0.22}
BZ.Erasure=BZ.Erasure or {}
function BZ.Erasure.IsActive(p)
    return IsValid(p) and p:GetNWBool('BZ.Erasure.Active',false)
end

-- Shared deterministic navigation: client previews, server validates on release.
local E,C=BZ.Erasure,BZ.ErasureConfig
-- Preserve the previous speed ceiling (2400 units over six seconds).
local MAX_SKIP_DISTANCE=400*C.SkipSeconds
local function length2(v) return math.sqrt(v.x*v.x+v.y*v.y) end
local function flat(v) return Vector(v.x,v.y,0) end
function E.CanTravel(p)
    return IsValid(p) and p:IsPlayer() and p:Alive() and BZ.Body(p)==p and not p:InVehicle()
        and p:GetMoveType()==MOVETYPE_WALK and p:IsOnGround()
        and not (p.organism and (p.organism.otrub or p.organism.incapacitated))
        and not (p.GetNetVar and p:GetNetVar('handcuffed',false))
end
local function budget(p,choose)
    if not E.CanTravel(p) then return 0 end
    local actual=length2(p:GetVelocity())
    if not choose and actual<5 then return 0 end
    -- CurrentSpeed is Z-City's already computed injury/stamina-adjusted speed.
    -- When stopped, choose uses that value instead of granting sprint speed.
    local limit=tonumber(p.CurrentSpeed) or (p:GetWalkSpeed())
    local speed=choose and math.max(actual,limit) or actual
    return math.Clamp(speed*C.SkipSeconds,0,MAX_SKIP_DISTANCE)
end
E.SkipBudget=budget
-- Use the same slope and support rules for picking and walking.
local function walkable(tr)
    if not tr.Hit or tr.StartSolid or tr.AllSolid or not tr.HitNormal or tr.HitNormal.z<0.68 then return false end
    if not IsValid(tr.Entity) or tr.Entity:IsWorld() then return true end
    local class=tr.Entity:GetClass()
    return class=='func_brush' or class=='func_detail'
end
local function route(p,dir,distance,precise)
    local pos=p:GetPos()
    if not E.CanTravel(p) or distance<=0 then return pos end
    local len=length2(dir)
    if len<0.001 then return pos end
    dir=flat(dir)*(1/len)
    local mins,maxs
    if p:Crouching() then mins,maxs=p:GetHullDuck() else mins,maxs=p:GetHull() end
    local filter={p}
    local function trace(a,b)
        return util.TraceHull({start=a,endpos=b,mins=mins,maxs=maxs,mask=MASK_PLAYERSOLID,filter=filter})
    end
    local function free(tr) return not tr.Hit and not tr.StartSolid and not tr.AllSolid end
    local function ground(a,down)
        local tr=trace(a,a-Vector(0,0,down))
        if walkable(tr) then return tr.HitPos end
    end
    local left=math.Clamp(distance,0,MAX_SKIP_DISTANCE)
    -- Bounded swept hull steps: no remote floor snap, no wall traversal,
    -- no arbitrary roof/basement search. 18 is the native stair step height.
    local up=Vector(0,0,18)
    local function stepTo(step)
        local delta=dir*step
        local ahead=pos+delta
        local tr=trace(pos,ahead)
        local candidate
        if free(tr) then
            candidate=ground(ahead+Vector(0,0,0.5),18.5)
        elseif not tr.StartSolid and not tr.AllSolid and free(trace(pos,pos+up)) and free(trace(pos+up,ahead+up)) then
            candidate=ground(ahead+up,18.5)
        end
        if not candidate or math.abs(candidate.z-pos.z)>18.01
            or (util.IsInWorld and not util.IsInWorld(candidate)) then return end
        return candidate
    end
    while left>0.01 do
        local step=math.min(12,left)
        local candidate=stepTo(step)
        if not candidate then
            -- Only refine the aimed endpoint, never the moving bystanders.
            -- Probe from the same supported position on both client and server.
            if precise then
                local lo,hi,best=0,step,pos
                for i=1,4 do
                    local mid=(lo+hi)*0.5
                    local test=stepTo(mid)
                    if test then lo,best=mid,test else hi=mid end
                end
                return best
            end
            break
        end
        pos=candidate
        left=left-step
    end
    return pos
end
E.SkipRoute=route

local function aimedEndpoint(p)
    local origin=p:GetPos()
    local distance=budget(p,true)
    if distance<=0 then return origin end
    local angles=p:EyeAngles()
    local aim=angles:Forward()
    -- A ray is only a request for a shorter trip when it actually selects
    -- walkable ground. A wall, sky or empty air cannot shorten the budget.
    if aim.z<0 then
        local eye=p:EyePos()
        local tr=util.TraceLine({start=eye,endpos=eye+aim*math.max(64,distance+96),mask=MASK_PLAYERSOLID,filter=p})
        if walkable(tr) and not tr.HitSky and tr.HitPos then
            local dir=flat(tr.HitPos-origin)
            local length=length2(dir)
            if length<=distance then
                local point=route(p,dir,length,true)
                -- A floor on another storey may be visible through an opening.
                -- Never snap vertically or use its distance as a stop below it.
                if math.abs(point.z-tr.HitPos.z)<=18.01 and length2(point-tr.HitPos)<1 then return point end
                -- An obstruction already limits travel along this same ray.
                if length2(point-origin)<length-0.01 then return point end
            end
        end
    end
    if length2(aim)<0.001 then
        local yaw=math.rad(angles.y)
        aim=Vector(math.cos(yaw),math.sin(yaw),0)
    end
    return route(p,aim,distance,true)
end

-- Match the server's final occupancy test even if a point is only just
-- touching another hull. The server still rechecks the live world at release.
function E.AimedRoute(p)
    local point=aimedEndpoint(p)
    if point:DistToSqr(p:GetPos())<0.01 then return p:GetPos() end
    local mins,maxs
    if p:Crouching() then mins,maxs=p:GetHullDuck() else mins,maxs=p:GetHull() end
    local tr=util.TraceHull({start=point,endpos=point,mins=mins,maxs=maxs,mask=MASK_PLAYERSOLID,filter={p}})
    if tr.Hit or tr.StartSolid or tr.AllSolid then return p:GetPos() end
    return point
end
