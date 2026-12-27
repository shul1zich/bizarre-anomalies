local A=BZ.Axis
local abs=math.abs
local function positive(v) return Vector(abs(v.x),abs(v.y),abs(v.z)) end
-- Source hulls cannot rotate. Bound an axial capsule, compensating the support
-- function on inclines so the feet (the entity origin) remain on the plane.
function A.Box(s,n,duck)
    local h=(duck and s.dh or s.hi).z*.5
    local r=math.min(s.radius,h)
    local a=positive(n)
    local ext=Vector(r,r,r)+a*(h-r)
    return ext,n*ext:Dot(a)
end
function A.Trace(s,start,finish,e,filter)
    return util.TraceHull({start=start,endpos=finish,mins=-e,maxs=e,mask=MASK_PLAYERSOLID,
        collisiongroup=COLLISION_GROUP_PLAYER_MOVEMENT,filter=filter or s.p})
end
function A.Fits(s,pos,n,duck,filter)
    local e,c=A.Box(s,n,duck)
    local tr=A.Trace(s,pos+c,pos+c,e,filter)
    return not tr.StartSolid and not tr.AllSolid
end
local allowed={prop_physics=true,prop_physics_multiplayer=true,prop_dynamic=true,
    prop_dynamic_override=true,func_wall=true,func_brush=true}
function A.Stable(hit)
    if not hit.Hit or hit.StartSolid or hit.HitSky or hit.HitNoDraw then return false end
    local tex=string.lower(hit.HitTexture or '')
    if string.find(tex,'tools/',1,true) or string.find(tex,'nodraw',1,true)
        or string.find(tex,'playerclip',1,true) then return false end
    if hit.HitWorld then return true end
    local e=hit.Entity
    if not IsValid(e) or not allowed[e:GetClass()] or IsValid(e:GetParent()) or not e:IsSolid()
        or e:GetNoDraw() or e:GetVelocity():LengthSqr()>1 then return false end
    local phys=e:GetPhysicsObject()
    if e:GetMoveType()==MOVETYPE_VPHYSICS then return IsValid(phys) and not phys:IsMotionEnabled() end
    return e:GetMoveType()==MOVETYPE_NONE or e:GetMoveType()==MOVETYPE_PUSH and e:GetClass()=='func_brush'
end
local function line(s,a,b)
    return util.TraceLine({start=a,endpos=b,filter=s.p,mask=MASK_PLAYERSOLID})
end
local function supported(s,pt,n)
    local x=A.Flat(Vector(1,0,0),n)*s.radius*.86
    local y=x:Cross(n)
    for _,v in ipairs({x,-x,y,-y}) do
        local tr=line(s,pt+v+n*2,pt+v-n*3)
        if not A.Stable(tr) or tr.HitNormal:Dot(n)<.97 then return false end
    end
    return true
end
-- Test the swept volume as well as both endpoints. Changing extents are
-- accounted for without extending the *old* hull through the new support.
function A.Sweep(s,a,b,e,f)
    local inner=Vector(math.min(e.x,f.x),math.min(e.y,f.y),math.min(e.z,f.z))
    if SERVER and util.IsInWorld and not util.IsInWorld(b) then return false end
    local tr=A.Trace(s,a,b,inner)
    if tr.StartSolid or tr.Hit then return false end
    return not A.Trace(s,b,b,f).StartSolid
end
-- Accelerate along the selected normal. The short tangential correction is
-- bounded by movement speed. No positional lerp of the actual player entity.
function A.Path(r,t)
    local dt=math.Clamp(t-r.start,0,r.travel)
    local u=dt/r.travel
    local normal=r.speed*dt+(r.distance-r.speed*r.travel)*u*u
    local side=r.side*u+r.inertia*(dt*(1-u))
    local center=r.origin-r.to*normal+side
    -- Close inside corner: keep the rotating shoulders off both planes.
    local up=A.Up(r.frame,t)
    local e=A.Box(r.frame,up,r.duck)
    local lift=e:Dot(positive(r.to))-(center-r.target):Dot(r.to)+A.skin
    if lift>0 then center=center+r.to*lift end
    if r.grounded then
        local clear=e:Dot(positive(r.from))-(center-r.feet):Dot(r.from)
        if clear>0 then center=center+r.from*clear end
    end
    return center,e
end
function A.Frame(s,r)
    r.frame={turn=r,hi=s.hi,dh=s.dh,radius=s.radius}
    r.side=A.Plane(r.target-r.origin,r.to)
end
local function route(s,hit,forward,t)
    if not A.Stable(hit) then return nil,'surface' end
    local n=hit.HitNormal:GetNormalized()
    if n:Dot(s.up)>.997 then return nil,'same' end
    local p=s.p
    local r=A.Turn(s.up,n,forward,t)
    r.duck=s.duck or p:Crouching()
    local e,c=A.Box(s,s.up,r.duck)
    local f,d=A.Box(s,n,r.duck)
    r.feet=p:GetPos()
    r.origin=r.feet+c
    r.grounded=p:OnGround()
    local vel=p:GetVelocity()
    local gap=(r.origin-hit.HitPos-d):Dot(n)-A.skin
    r.distance=gap
    r.speed=math.Clamp(-vel:Dot(n),0,math.max(0,gap)/r.duration)
    local g=A.Gravity(p)
    r.travel=math.max(r.duration,(math.sqrt(r.speed*r.speed+2*g*math.max(gap,0))-r.speed)/g)
    local pace=math.max(0,math.min(p:GetRunSpeed(),p:GetMaxSpeed()))
    local lateral=A.Limit(A.Plane(hit.HitPos-r.origin,n),pace*r.travel)
    local drift=lateral/r.travel
    r.inertia=A.Limit(A.Plane(vel,n)-drift,math.max(0,pace-drift:Length()))
    r.target=r.origin-n*gap+lateral-d-n*A.skin
    -- Aiming at the base of a wall must not put half the body below the floor.
    if r.grounded then
        local a=A.Plane(s.up,n)
        local extra=f:Dot(positive(s.up))+A.skin-(r.target+d-r.feet):Dot(s.up)
        if extra>0 and a:LengthSqr()>.01 then r.target=r.target+a*(extra/a:LengthSqr()) end
    end
    if (r.target-p:EyePos()):LengthSqr()>(A.range+1)^2 then return nil,'range' end
    local check=line(s,p:EyePos(),r.target-n*2)
    if not A.Stable(check) or check.HitPos:DistToSqr(r.target)>9 or check.HitNormal:Dot(n)<.98
        or not supported(s,r.target,n) then return nil,'support' end
    if not A.Fits(s,r.target+n*A.skin,n,r.duck) then return nil,'space' end
    local head=r.target+n*(r.duck and s.lowEye.z or s.eye.z)
    if A.Trace(s,r.target+d,head,Vector(2,2,2)).Hit then return nil,'head' end
    A.Frame(s,r)
    local a=r.origin
    for i=1,10 do
        local b,nextBox=A.Path(r,t+r.travel*i/10)
        if not A.Sweep(s,a,b,e,nextBox) then return nil,'path' end
        a,e=b,nextBox
    end
    return r
end
function A.Select(s,forward,t)
    local eye=s.p:EyePos()
    local x=A.Flat(s.up,forward)*.038
    local y=x:Cross(forward)
    local first,reason
    for i,v in ipairs({forward,forward+x,forward-x,forward+y,forward-y}) do
        local hit=line(s,eye,eye+v:GetNormalized()*A.range)
        local r,why=route(s,hit,forward,t)
        if r then return r,nil,hit end
        if i==1 then first,reason=hit,why end
        if why=='path' then break end
    end
    return nil,reason,first
end
