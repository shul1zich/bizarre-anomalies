-- TIME ERASURE: position-only, server-authoritative snapshots.
BZ.ErasureConfig={Class='weapon_bz_erasure',Duration=6,Cooldown=30,Radius=600,Early=1,MaxReturnOffset=96,SkipCooldown=40,SkipSeconds=6,HoldDelay=0.22}
BZ.Erasure=BZ.Erasure or {}
function BZ.Erasure.IsActive(p)
    return IsValid(p) and p:GetNWBool('BZ.Erasure.Active',false)
end

-- Shared deterministic navigation: client previews, server validates on release.
local E,C=BZ.Erasure,BZ.ErasureConfig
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
    return math.Clamp(speed*C.SkipSeconds,0,2400)
end
E.SkipBudget=budget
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
        if tr.Hit and not tr.StartSolid and not tr.AllSolid and tr.HitNormal and tr.HitNormal.z>=0.68 then
            -- Do not stand on players, moving props or doors.
            if IsValid(tr.Entity) and not tr.Entity:IsWorld() then
                local class=tr.Entity:GetClass()
                if class~='func_brush' and class~='func_detail' then return end
            end
            return tr.HitPos
        end
    end
    local left=math.Clamp(distance,0,2400)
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

function E.AimedRoute(p)
    local origin=p:GetPos()
    local distance=budget(p,true)
    if distance<=0 then return origin end
    local eye=p:EyePos()
    local aim=p:EyeAngles():Forward()
    local tr=util.TraceLine({start=eye,endpos=eye+aim*math.max(64,distance+96),mask=MASK_PLAYERSOLID,filter=p})
    local target=tr.HitPos or (eye+aim*distance)
    local dir=flat(target-origin)
    return route(p,dir,math.min(distance,length2(dir)),true)
end
