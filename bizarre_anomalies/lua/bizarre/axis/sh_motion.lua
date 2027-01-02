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
    local minimum,current=p:GetHull()
    if s.hull~=n or not s.maximum
        or minimum:DistToSqr(s.minimum)>.001 or current:DistToSqr(s.maximum)>.001 then
        local e,c=A.Box(s,n,false)
        local f,d=A.Box(s,n,true)
        p:SetHull(c-e,c+e)
        p:SetHullDuck(d-f,d+f)
        p:SetViewOffset(n*s.eye.z)
        p:SetViewOffsetDucked(n*s.lowEye.z)
        s.hull=n; s.minimum=c-e; s.maximum=c+e; s.bounds=nil
    end
    if s.bounds~=n or s.lowBounds~=duck then
        local e,c=A.Box(s,n,duck)
        s.boxMin,s.boxMax=c-e,c+e
        p:SetCollisionBounds(s.boxMin,s.boxMax)
        s.bounds=n; s.lowBounds=duck
    end
    s.duck=duck
    flag(p,duck)
    p:SetCurrentViewOffset(n*(duck and s.lowEye.z or s.eye.z))
end
function A.Restore(s,duck)
    A.ReleaseGun(s)
    if CLIENT then A.ReleaseBounds(s) end
    local p=s.p
    if s.hull and IsValid(p) and IsValid(p.FakeRagdoll) then
        local lo,hi=p:GetHull()
        -- Don't overwrite the tiny free-move hull installed by Z-City.
        if not s.minimum or lo:DistToSqr(s.minimum)>.001 or hi:DistToSqr(s.maximum)>.001 then s.hull=nil end
    end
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
    s.facing=nil; s.poseAt=nil; s.moving=nil; s.gait=nil; s.seqSpeed=nil; s.recent=nil
    s.boxMin=nil; s.boxMax=nil
    s.hull=nil; s.duck=nil; s.floor=nil; s.bounds=nil; s.minimum=nil; s.maximum=nil; s.wasGround=nil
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
    if tr.StartSolid then return nil,nil,true end
    if tr.Hit and not tr.StartSolid and tr.HitNormal:Dot(n)>.68 then
        return tr.HitPos+n*A.skin,tr.Entity
    end
end
local function slide(s,x,v,e,n,dt,on,catch)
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
        if catch and not on and slope<=.68 and v:Dot(h)<-10 and A.Stable(tr) then
            local r=A.Catch(s,tr.HitPos,n,v,tr,CurTime(),dt)
            if r then return tr.HitPos,r.drift,-v:Dot(h),r end
        end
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
local function buttons(mv)
    return (mv:KeyDown(IN_FORWARD) and 1 or 0)-(mv:KeyDown(IN_BACK) and 1 or 0),
        (mv:KeyDown(IN_MOVERIGHT) and 1 or 0)-(mv:KeyDown(IN_MOVELEFT) and 1 or 0)
end
local function acceleration(s,mv,n,v,on,dt)
    local forward=A.Flat(mv:GetMoveAngles():Forward(),n)
    local side=forward:Cross(n)
    local limit=math.max(0,math.min(mv:GetMaxSpeed(),mv:GetMaxClientSpeed()))
    local u,w=buttons(mv)
    -- SetupMove already accounts for inertia, wounds, fatigue, sprint and load.
    local tangent=A.Plane(v,n)
    if on then
        -- Preserve the take-off velocity even if the player releases W
        -- in the same command as Jump. Apply friction only on the ground.
        if mv:KeyPressed(IN_JUMP) and s.p:GetJumpPower()>0 then
            local push=n*s.p:GetJumpPower()
            mv:SetFinalJumpVelocity(push)
            s.detach=CurTime()+A.jumpLock
            s.arc=nil
            return tangent+push,false
        end
        local fw,sw=mv:GetForwardSpeed(),mv:GetSideSpeed()
        local wish=A.Limit(forward*fw+side*sw,limit)
        -- HG produces inertia in world yaw. At +/-90 pitch the yaw basis
        -- reverses even for a held W. Keep its scalar limits and debuffs.
        if (u~=0 or w~=0) and n.z<.99999 then
            wish=(forward*u+side*w):GetNormalized()*wish:Length()
        end
        local accel=math.max(limit,tangent:Length(),80)*(wish:LengthSqr()>.01 and 12 or 16)
        tangent=tangent+A.Limit(wish-tangent,dt*accel)
        if tangent:LengthSqr()<.01 then tangent=vector_origin end
        return tangent,true
    end
    -- HG limits air input and seeds it from world XY. It is not a new
    -- target velocity. Like Source AirAccelerate, add only the missing
    -- projection along actual input. Never rescale existing momentum.
    if limit>0 and (u~=0 or w~=0) then
        local dir=(forward*u+side*w):GetNormalized()
        local air=math.min(limit,s.p:GetRunSpeed())
        local add=math.min(30,air)-tangent:Dot(dir)
        if add>0 then tangent=tangent+dir*math.min(add,dt*air*1.6) end
    end
    return tangent+n*math.max(-3500,v:Dot(n)-A.Gravity(s.p)*dt),false
end
function A.Forget(s)
    s.previous=nil; s.detach=nil; s.retry=nil; s.stride=nil; s.floor=nil
    s.history=nil; s.arc=nil; s.reason=nil; s.depart=nil; s.untilTurn=nil; s.verify=nil
end
local function start(s,r)
    s.turn=r; s.reason=nil; s.retry=nil
    if SERVER then
        s.transitions=(s.transitions or 0)+1
        A.Sync(s)
        A.Contact(s,r)
    elseif IsFirstTimePredicted() then
        s.verify=s.verify or CurTime()+.65
    end
end
local function interrupt(s,mv,n,reason)
    local r=s.turn
    -- A blocked next swept box doesn't imply the current hull is trapped.
    -- Keep the last simulated pose and let the next Move find support.
    if r and not r.free and A.Fits(s,mv:GetOrigin(),n,r.duck) then
        s.up=n; s.turn=nil; s.arc=nil; s.retry=CurTime()+.1; s.reason=reason
        A.Hull(s,n,r.duck)
        ground(s,nil)
        if SERVER then
            A.Record(s,reason)
            A.Sync(s)
        elseif IsFirstTimePredicted() then s.verify=s.verify or CurTime()+.65 end
        return
    end
    if SERVER then
        A.Abort(s,mv,n,reason)
    elseif s.turn and CurTime()>=s.turn.start+s.turn.duration then
        -- A late snapshot may arrive after Source corrected the position.
        -- Never pin the client in a finished transfer or pull it backwards.
        local r=s.turn
        s.up=r.reverse and r.from or r.to
        s.turn=nil
        A.Hull(s,s.up,r.duck)
    end
end
-- A slow outside wrap may take much longer than a sprint. Anchor the
-- traversal clock when input stops and retrace the same checked arc when
-- backing out. Do not mutate a route retained by the prediction history.
local function steer(s,r,mv,at)
    if r.free or r.catch then return r end
    local u,w=buttons(mv)
    local stop=u==0 and w==0 and math.abs(mv:GetForwardSpeed())+math.abs(mv:GetSideSpeed())<2
    local reverse=r.reverse==true
    if u~=0 or w~=0 then
        local n=A.Up(s,at)
        local f=A.Flat(mv:GetMoveAngles():Forward(),n)
        local along=A.Rotate(r.forward,r.axis,math.rad(r.angle)*A.Phase(r,at))
        local dot=(f*u+f:Cross(n)*w):Dot(along)
        if math.abs(dot)>.55 then reverse=dot<0 end
    end
    if stop==(r.hold~=nil) and reverse==(r.reverse==true) then return r end
    local q={}
    for k,v in pairs(r) do q[k]=v end
    local elapsed=A.Elapsed(r,at)
    q.start=at-(reverse and r.duration-elapsed or elapsed)
    q.reverse=reverse; q.hold=stop and at or nil
    s.turn=q
    if SERVER then A.Sync(s) end
    return q
end
local function transfer(s,mv,t,dt)
    local r=s.turn
    if SERVER and r.anchor and not A.Stable(r.anchor) then
        s.up=A.Up(s,t-dt); s.turn=nil; s.arc=nil; s.reason='lost support'
        ground(s,nil)
        A.Record(s,s.reason)
        A.Sync(s)
        return
    end
    r=steer(s,r,mv,t-dt)
    if r.hold then
        mv:SetVelocity(vector_origin)
        A.Hull(s,A.Up(s,t),r.duck)
        return
    end
    local before=A.Up(s,t-dt)
    -- Source exposes CurTime as a float. A tick-aligned arc must not
    -- acquire an idle tick at its end due to accumulated rounding.
    local tolerance=math.min(dt*.2,math.max(dt*.0001,t*1.2e-7))
    local done=t+tolerance>=r.start+r.duration
    if done and t<r.start+r.duration then t=r.start+r.duration end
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
        nextPos=A.Path(s,r,t)
        if x:DistToSqr(nextPos)>(math.max(24,dt*1200))^2 then
            return interrupt(s,mv,before,'path displacement')
        end
        if r.catch then
            v=r.drift
        else
            v=A.Rotate(r.reverse and -r.carry or r.carry,r.axis,math.rad(r.angle)*A.Phase(r,t))
        end
    end
    if not A.Sweep(s,x,nextPos,e,f) then
        if SERVER and impact and impact>65 then A.Land(s,x,vector_up,impact) end
        if s.turn==r and not s.removed then interrupt(s,mv,before,'sweep obstructed') end
        return
    end
    local base=r.base
    if done and not r.free then
        local at,ent=support(s,nextPos,n,f,2)
        base=ent
        if at then nextPos=at end
        v=A.Plane(v,n)
    end
    local pos=nextPos-d
    A.Hull(s,n,r.duck)
    ground(s,base)
    mv:SetOrigin(pos)
    mv:SetVelocity(v)
    if SERVER and impact and impact>65 then A.Land(s,pos,n,impact) end
    if done and s.turn==r and not s.removed then
        s.up=r.reverse and r.from or r.to; s.turn=nil
        if r.free then
            A.Restore(s,r.duck)
            A.Forget(s); s.active=false
            if SERVER then A.Sync(s) else A.ClearView(s) end
        else
            s.detach=nil
            s.previous=r.reverse and r.to or r.from
            s.arc=r.plane and not r.reverse and r or nil
            s.depart=r.reverse and -r.forward or r.exit; s.untilTurn=t+.12
            -- Spectators already know the end normal and time. No second
            -- packet per facet. The next state change resynchronises them.
        end
    end
end
local function walk(s,mv,t,dt,fromEdge)
    local n=s.up
    local pos=mv:GetOrigin()
    local duck=mv:KeyDown(IN_DUCK)
    if not duck and s.duck and not A.Fits(s,pos,n,false) then duck=true end
    A.Hull(s,n,duck)
    local e,c=A.Box(s,n,duck)
    local x=pos+c
    local v=mv:GetVelocity()
    local detached=t<(s.detach or 0)
    local at,base,blocked
    -- Once airborne, the two-unit walking probe must not snap us back
    -- before the swept hull lands. slide leaves a .04 unit contact gap.
    local reach=s.detach and .08 or 2
    if not detached and v:Dot(n)<=1 then at,base,blocked=support(s,x,n,e,reach) end
    if blocked then
        -- A closing door or moving solid may invalidate the current hull.
        -- Try ducking in place before the normal safe release path.
        if duck or not A.Fits(s,pos,n,true) then return interrupt(s,mv,n,'occupied hull') end
        duck=true
        A.Hull(s,n,duck)
        e,c=A.Box(s,n,duck)
        x=pos+c
        at,base=support(s,x,n,e,reach)
    end
    local was=s.floor
    local on
    v,on=acceleration(s,mv,n,v,fromEdge or at~=nil,dt)
    if on then
        local r=A.FindTurn(s,x,n,v,t,dt)
        if r then
            r.base=base; r.carry=v
            start(s,r)
            return transfer(s,mv,t,dt)
        end
    end
    local speed=math.max(0,-v:Dot(n))
    local hit,r
    x,v,hit,r=slide(s,x,v,e,n,dt,on,not on)
    if r then
        r.carry=v; r.base=game.GetWorld()
        mv:SetOrigin(x-c); mv:SetVelocity(v)
        if SERVER and hit>65 then A.Land(s,x-c,r.to,hit) end
        if s.active and not IsValid(s.p.FakeRagdoll) then
            start(s,r)
            transfer(s,mv,t,dt)
        end
        return
    end
    local feet,ent
    if (on or v:Dot(n)<=1) and t>=(s.detach or 0) then
        feet,ent=support(s,x,n,e,on and s.p:GetStepSize()+1 or math.min(1.5,reach))
    end
    if feet then
        s.detach=nil
        x=feet
        v=A.Plane(v,n)
    end
    if SERVER and util.IsInWorld and not util.IsInWorld(x) then return interrupt(s,mv,n,'left world') end
    ground(s,ent)
    mv:SetOrigin(x-c)
    mv:SetVelocity(v)
    if SERVER and not was and feet and math.max(hit,speed)>65 then A.Land(s,x-c,n,math.max(hit,speed)) end
end

-- Source replays commands after a correction. Lua state isn't automatically
-- rewound with CMoveData. Keep a bounded, owner-only history of immutable
-- turn references and the few counters that affect the next prediction.
local function predict(s,t,dt)
    local tick=math.floor(t/dt+.5)
    local history=s.history or {}
    s.history=history
    local i=tick%96
    local h=history[i]
    if h and h[1]==tick then
        s.up,s.turn,s.previous,s.depart,s.untilTurn,s.detach,s.retry,s.duck,s.arc=unpack(h,2,10)
    else
        history[i]={tick,s.up,s.turn,s.previous,s.depart,s.untilTurn,s.detach,s.retry,s.duck,s.arc}
    end
end
function A.Move(p,mv)
    local s=A.Active(p)
    if not s or not p:Alive() or p:GetMoveType()~=MOVETYPE_WALK or p:IsFrozen() then return end
    mv:SetFinalJumpVelocity(vector_origin)
    local dt,t=engine.TickInterval(),CurTime()
    if CLIENT then predict(s,t,dt) end
    local r=s.turn
    local fromEdge=false
    if r and not r.free and not r.catch and mv:KeyPressed(IN_JUMP) and s.p:GetJumpPower()>0 then
        s.up=A.Up(s,t-dt); s.turn=nil
        -- A convex seam can briefly have neither flat face under the hull.
        fromEdge=true
        if SERVER then A.Sync(s) end
    end
    if s.turn then
        if CLIENT and not (s.turn.free or s.turn.origin) then return end
        transfer(s,mv,t,dt)
    else
        walk(s,mv,t,dt,fromEdge)
    end
    if SERVER and s.active then A.Step(s,mv,dt) end
    return true
end
A.OnWalker('Move','BZ.Axis',A.Move)
