local A=BZ.Axis
local function ground(s,ent)
    local p=s.p
    s.floor=ent
    if ent then
        p:SetGroundEntity(ent)
        p:AddFlags(FL_ONGROUND)
    else
        p:SetGroundEntity(NULL)
        p:RemoveFlags(FL_ONGROUND)
    end
end
local function flag(p,duck)
    if duck then p:AddFlags(FL_DUCKING) else p:RemoveFlags(FL_DUCKING) end
end
function A.Hull(s,n,duck)
    local p=s.p
    -- hg.SetFreemove and the delayed spawn hull initializer can run after
    -- Fake Up. Never assume a cached orientation means the hull survived.
    local _,current=p:GetHull()
    if s.hull~=n or not s.maximum
        or current:DistToSqr(s.maximum)>.001 then
        local e,c=A.Box(s,n,false)
        local f,d=A.Box(s,n,true)
        p:SetHull(c-e,c+e)
        p:SetHullDuck(d-f,d+f)
        p:SetViewOffset(n*s.eye.z)
        p:SetViewOffsetDucked(n*s.lowEye.z)
        s.hull=n; s.maximum=c+e; s.bounds=nil
    end
    if s.bounds~=n or s.duck~=duck then
        local e,c=A.Box(s,n,duck)
        p:SetCollisionBounds(c-e,c+e)
        s.bounds=n
    end
    s.duck=duck
    flag(p,duck)
    p:SetCurrentViewOffset(n*(duck and s.lowEye.z or s.eye.z))
end
function A.Restore(s,duck)
    local p=s.p
    if s.hull and IsValid(p) then
        p:SetHull(s.lo,s.hi)
        p:SetHullDuck(s.dl,s.dh)
        p:SetViewOffset(s.eye)
        p:SetViewOffsetDucked(s.lowEye)
        if duck~=nil then flag(p,duck) end
        if p:Crouching() then p:SetCollisionBounds(s.dl,s.dh) else p:SetCollisionBounds(s.lo,s.hi) end
        p:SetRenderAngles(Angle(0,p:EyeAngles().y,0))
        p:SetCurrentViewOffset(p:Crouching() and s.lowEye or s.eye)
        if s.floor then ground(s,nil) end
    end
    s.hull=nil; s.duck=nil; s.floor=nil; s.bounds=nil; s.maximum=nil; s.wasGround=nil
end
-- Emergency exit and forced removals must not stand a world-Z hull through
-- the ceiling. Prefer the same centre, then the original feet and a low hull.
function A.Exit(s,pos,n)
    local _,offset=A.Box(s,n,s.duck)
    local mid=pos+offset
    for _,duck in ipairs({s.duck==true,true}) do
        local _,c=A.Box(s,vector_up,duck)
        local floor=mid-c
        local flat=Vector(0,0,c.z-s.radius)
        for _,q in ipairs({floor,pos,floor+flat,floor-flat,floor+n*s.radius,
                floor+vector_up*s.radius,floor-vector_up*s.radius}) do
            if A.Fits(s,q,vector_up,duck) then
                local trace=A.Trace(s,mid,q+c,Vector(2,2,2))
                if not trace.Hit and not trace.StartSolid then return q,duck end
            end
        end
    end
    return pos,true,true
end
local function support(s,x,n,e,length)
    local tr=A.Trace(s,x,x-n*length,e)
    if tr.Hit and not tr.StartSolid and tr.HitNormal:Dot(n)>.68 then
        return tr.HitPos+n*A.skin,tr.Entity
    end
end
local function slide(s,x,v,e,n,dt,on)
    local left=dt
    local impact=0
    for _=1,3 do
        if v:LengthSqr()<.001 then break end
        local finish=x+v*left
        local tr=A.Trace(s,x,finish,e)
        if tr.StartSolid then return x,vector_origin,impact end
        if not tr.Hit then return finish,v,impact end
        local h=tr.HitNormal
        local slope=h:Dot(n)
        if on and math.abs(slope)<.65 then
            local rise=n*s.p:GetStepSize()
            local up=A.Trace(s,x,x+rise,e)
            if not up.Hit and not up.StartSolid then
                local step=A.Trace(s,x+rise,finish+rise,e)
                if not step.StartSolid and step.Fraction>tr.Fraction+.01 then
                    local land=support(s,step.HitPos,n,e,rise:Length()+2)
                    if land then return land,v,impact end
                end
            end
        end
        x=tr.HitPos+h*.04
        if slope>.68 then impact=math.max(impact,-v:Dot(h)) end
        v=A.Plane(v,h)
        left=left*(1-tr.Fraction)
    end
    return x,v,impact
end
local function acceleration(s,mv,n,v,on,dt)
    local forward=A.Flat(mv:GetMoveAngles():Forward(),n)
    local side=forward:Cross(n)
    local limit=math.max(0,math.min(mv:GetMaxSpeed(),mv:GetMaxClientSpeed()))
    local wish=A.Limit(forward*mv:GetForwardSpeed()+side*mv:GetSideSpeed(),limit)
    -- SetupMove already accounts for inertia, wounds, fatigue, sprint and load.
    local tangent=A.Plane(v,n)
    if on then
        local accel=math.max(limit,tangent:Length(),80)*(wish:LengthSqr()>.01 and 12 or 16)
        tangent=tangent+A.Limit(wish-tangent,dt*accel)
        if tangent:LengthSqr()<.01 then tangent=vector_origin end
        if mv:KeyPressed(IN_JUMP) and s.p:GetJumpPower()>0 then
            local push=n*s.p:GetJumpPower()
            mv:SetFinalJumpVelocity(push)
            return tangent+push,false
        end
        return tangent,true
    end
    -- HG seeds airborne inertia from world XY velocity. On a wall this
    -- includes gravity itself. Do not feed a free fall back into strafing.
    if wish:LengthSqr()>.1 and (mv:KeyDown(IN_FORWARD) or mv:KeyDown(IN_BACK)
        or mv:KeyDown(IN_MOVELEFT) or mv:KeyDown(IN_MOVERIGHT)) then
        local air=math.min(limit,s.p:GetRunSpeed())
        tangent=tangent+A.Limit(A.Limit(wish,air)-tangent,dt*air*1.6)
    end
    return tangent+n*math.max(-3500,v:Dot(n)-A.Gravity(s.p)*dt),false
end
local function walk(s,mv,dt)
    local n=s.turn and s.turn.to or s.up
    local pos=mv:GetOrigin()
    local duck=mv:KeyDown(IN_DUCK)
    if not duck and s.duck and not A.Fits(s,pos,n,false) then duck=true end
    A.Hull(s,n,duck)
    local e,c=A.Box(s,n,duck)
    local x=pos+c
    local v=mv:GetVelocity()
    local on=v:Dot(n)<=1 and support(s,x,n,e,2)~=nil
    local was=s.floor
    v,on=acceleration(s,mv,n,v,on,dt)
    local speed=math.max(0,-v:Dot(n))
    local hit
    x,v,hit=slide(s,x,v,e,n,dt,on)
    local feet,base
    if v:Dot(n)<=1 then feet,base=support(s,x,n,e,on and s.p:GetStepSize()+1 or 1.5) end
    if feet then
        x=feet
        v=A.Plane(v,n)
    end
    if SERVER and util.IsInWorld and not util.IsInWorld(x) then
        A.Abort(s,mv,n)
        return
    end
    ground(s,base)
    mv:SetOrigin(x-c)
    mv:SetVelocity(v)
    if SERVER and not was and feet and math.max(hit,speed)>65 then A.Land(s,x-c,n,math.max(hit,speed)) end
end
local function transfer(s,mv,t,dt)
    local r=s.turn
    -- Keep a completed turn available to replay unacknowledged client
    -- commands until the authoritative landing snapshot replaces it.
    if CLIENT and t-dt>=r.start+r.travel then
        if r.to.z>.99999 then return false end
        walk(s,mv,dt)
        return
    end
    local before=A.Up(s,t-dt)
    local n=A.Up(s,t)
    local e,c=A.Box(s,before,r.duck)
    local f,d=A.Box(s,n,r.duck)
    local x=mv:GetOrigin()+c
    local v=mv:GetVelocity()
    local nextPos,impact
    if r.free then
        v=v-vector_up*A.Gravity(s.p)*dt
        nextPos,v,impact=slide(s,x,v,e,vector_up,dt,false)
    else
        nextPos=A.Path(r,t)
        -- Stop on an unexpected displacement (rewind, stuck player, delayed
        -- command), never catch up by teleporting across old predicted frames.
        if x:DistToSqr(nextPos)>(math.max(24,dt*1200))^2 then
            if SERVER then A.Abort(s,mv,before) end
            return
        end
        v=(nextPos-x)/dt
    end
    if not A.Sweep(s,x,nextPos,e,f) then
        if SERVER then
            if impact and impact>65 then A.Land(s,nextPos,vector_up,impact) end
            if s.turn==r and not s.removed then A.Abort(s,mv,before) end
        end
        return
    end
    local done=t>=r.start+r.travel
    local base
    if done and not r.free then
        local at,ent=support(s,nextPos,n,f,2)
        if at then
            nextPos,base=at,ent
            impact=math.max(0,2*r.distance/r.travel-r.speed)
            v=A.Rotate(r.carry,r.axis,math.rad(r.angle))
            v=A.Plane(v,n)
        end
    end
    local pos=nextPos-d
    A.Hull(s,n,r.duck)
    ground(s,base)
    mv:SetOrigin(pos)
    mv:SetVelocity(v)
    if SERVER and impact and (base or impact>65) then A.Land(s,pos,n,impact) end
    if done and s.turn==r and not s.removed then
        if SERVER then s.up=r.to; s.turn=nil end
        if n.z>.99999 then
            if SERVER then s.active=false end
            A.Restore(s,r.duck)
            if base then ground(s,base) end
        end
        if SERVER then A.Sync(s) end
    end
end
function A.Move(p,mv)
    local s=A.Active(p)
    if not s or not p:Alive() or p:GetMoveType()~=MOVETYPE_WALK or p:IsFrozen() then return end
    mv:SetFinalJumpVelocity(vector_origin)
    local dt=engine.TickInterval()
    if s.turn then
        if CLIENT and not (s.turn.free or s.turn.origin) then return end
        if transfer(s,mv,CurTime(),dt)==false then return end
    else
        walk(s,mv,dt)
    end
    return true
end
hook.Add('Move','BZ.Axis',A.Move)
