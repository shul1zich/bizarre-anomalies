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
local allowed={prop_physics=true,prop_physics_multiplayer=true,
    func_wall=true,func_brush=true}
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
local function supported(s,pt,n,along,curve)
    local x=(along or A.Flat(Vector(1,0,0),n))*math.min(12,s.radius*.86)
    local y=x:Cross(n)
    for _,v in ipairs({x,-x,y,-y}) do
        local tr=line(s,pt+v+n*(curve and 8 or 2),pt+v-n*(curve and 9 or 3))
        if not A.Stable(tr) or tr.HitNormal:Dot(n)<(curve and .80 or .97) then return false end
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

-- Signed distance from an AABB centre to a plane when the box touches it.
local function height(e,n) return e:Dot(positive(n))+A.skin end
local function clear(x,e,pt,n)
    local d=height(e,n)-(x-pt):Dot(n)
    return d>0 and x+n*d or x
end
-- All coordinates below are hull CENTRES. Feet rotate around the centre,
-- so changing an asymmetric Source hull cannot supply a velocity impulse.
function A.Path(s,r,t)
    local u=A.Phase(r,t)
    local a=math.rad(r.angle)*u
    local n=A.Rotate(r.from,r.axis,a)
    local e=A.Box(s,n,r.duck)
    local delta=A.Elapsed(r,t)
    local x
    if r.outer then
        -- Wrap a convex lip. The box need only clear one of its half-spaces.
        local old=n:Dot(r.from)
        local new=n:Dot(r.to)
        local radius=math.min(height(e,r.from)/math.max(.01,old),height(e,r.to)/math.max(.01,new))
        local radial=math.max(height(e,n),radius)
        x=r.edge+n*radial+r.drift*delta
    elseif r.catch then
        x=clear(r.origin+r.drift*delta,e,r.contact,r.to)
    else
        -- Tangential arc between the two offset planes. Its centre line
        -- can touch neither face with a shoulder, even on diagonal brushes.
        x=r.origin+r.drift*delta+(r.forward*math.sin(a)+r.from*(1-math.cos(a)))*r.radius
        if r.curve then
            -- A cylinder can touch the leading corner of the AABB before
            -- the centre crosses the seam. Refine clearance against the
            -- actual hull, including adjacent narrow facets.
            -- A longer arc needs more clearance at its far end.
            local lift=math.Clamp(4+r.radius*(1-r.from:Dot(r.to))+s.radius*math.sin(math.rad(r.angle)),9,36)
            local tr=A.Trace(s,x+n*lift,x-n*lift,e)
            if tr.Hit and not tr.StartSolid and tr.HitNormal:Dot(n)>.78 then
                x=tr.HitPos+n*A.skin
            end
        else
            x=clear(clear(x,e,r.origin-r.from*r.height,r.from),e,r.contact,r.to)
        end
    end
    return x,e
end
local function ready(s,r)
    local finish,e=A.Path(s,r,r.start+r.duration)
    local _,offset=A.Box(s,r.to,r.duck)
    local tr=A.Trace(s,finish,finish-r.to*2,e)
    if tr.StartSolid or not A.Stable(tr) or tr.HitNormal:Dot(r.to)<(r.curve and .8 or .98) then return nil,'space' end
    local target=finish-offset
    -- At an outside seam the feet land exactly at the edge. Require real
    -- support further around it, not just the end of a sill or a stair.
    if r.outer then target=target+r.exit*(r.curve and s.radius or math.max(19,s.p:GetStepSize()+3)) end
    if not supported(s,target,r.to,r.exit,r.curve) then return nil,'support' end
    local mid,half=A.Path(s,r,r.start+r.duration*.5)
    if not A.Sweep(s,r.origin,mid,A.Box(s,r.from,r.duck),half)
        or not A.Sweep(s,mid,finish,half,e) then return nil,'path' end
    return r
end
-- Recover facet width from the intersections of three contact planes.
-- End near the centre of the next facet even if the AABB touched a seam
-- early. Only store one plane from the prior turn, never a linked history.
local function curveTime(s,r,cross,dt)
    local prev=s.arc
    if not prev or not prev.plane or r.angle>32 or prev.duck~=r.duck or r.start-prev.start>prev.duration+.5
        or prev.to:Dot(r.from)<.999 or prev.axis:Dot(r.axis)<.995
        or math.abs(prev.angle-r.angle)>math.max(1,r.angle*.15) then return end
    local plane=prev.contact
    local front=(r.contact-plane):Dot(r.to)/r.forward:Dot(r.to)
    local back=(prev.plane-plane):Dot(prev.from)/r.forward:Dot(prev.from)
    local width=front-back
    local seam=plane+r.forward*front-r.origin
    if width<4 or width>160 or math.abs(r.from:Dot(plane-r.origin)+r.height)>5 then return end
    r.plane=plane
    local radians=math.rad(r.angle)
    local length=(seam:Dot(r.exit)+width*.5)*radians/math.sin(radians)
    if length<cross*dt*2 or length>cross*.6 then return end
    local ticks=math.floor(length/(cross*dt)+.5)
    return ticks*dt
end
local function turn(s,x,n,v,tr,t,dt,outer)
    if not A.Stable(tr) then return end
    local h=tr.HitNormal:GetNormalized()
    local dot=n:Dot(h)
    if dot>.9994 or dot<-.25 then return end
    local forward=A.Flat(outer and h or -h,n)
    local cross=v:Dot(forward)
    if cross<math.max(4,v:Length()*.10) then return end
    if s.previous and t<s.untilTurn and h:Dot(s.previous)>.999 and v:Dot(s.depart)>0 then return end
    local r=A.Turn(n,h,forward,t-dt,cross)
    local angle=math.rad(r.angle)
    local sine=math.sin(angle)
    local d=(x-tr.HitPos):Dot(h)
    local e=A.Box(s,n,s.duck)
    r.height=height(e,n)
    if not outer and r.angle<=32 then r.plane=x-n*r.height end
    r.exit=A.Rotate(forward,r.axis,angle)
    r.origin=x; r.contact=tr.HitPos; r.duck=s.duck
    if not tr.HitWorld then r.anchor=tr end
    r.forward=forward; r.drift=r.axis*r.axis:Dot(v)
    r.outer=outer; r.curve=dot>.90
    if outer then
        local foot=x-n*r.height
        local offset=(foot-tr.HitPos):Dot(h)/sine
        if offset < -cross*dt or offset > s.radius then return end
        r.edge=foot-forward*offset
        -- A convex arc is longer than an inside turn. Never accelerate to
        -- meet a purely visual time target at walking or crouching speed.
        r.duration=math.max(r.duration,angle*r.height/cross)
    else
        local endHeight=height(A.Box(s,h,r.duck),h)
        local distance=(d-endHeight)/sine
        local radius=cross*r.duration/angle
        local lead=radius*math.tan(angle*.5)
        local span=curveTime(s,r,cross,dt)
        if r.curve or span then
            local gap=(d-height(e,h))/sine
            if span then
                local original=r.duration
                r.curve=true; r.duration=span; r.radius=cross*span/angle
                if ready(s,r) then return r end
                r.duration=original; r.curve=dot>.90
            end
            if gap>lead+cross*dt then return end
            if r.curve then
                r.duration=math.Clamp(85*angle/cross,.065,.22)
                r.radius=cross*r.duration/angle
                return ready(s,r)
            end
        end
        if distance>lead+.35 then return end
        -- The trace may start a tick early or the player may be standing
        -- against the face already. Compensate only for hull clearance.
        r.radius=math.Clamp(distance/math.tan(angle*.5),0,radius)
    end
    return ready(s,r)
end
-- Cheap probes on the current tangent, independent of eye direction. A
-- nearby change of normal gets a width, headroom and swept-volume test.
function A.FindTurn(s,x,n,v,t,dt)
    local speed=v:Length()
    if speed<4 or t<(s.retry or 0) then return end
    local dir=v/speed
    local _,c=A.Box(s,n,s.duck)
    local foot=x-c
    local lead=math.min(118,c:Length()+speed*(.19+dt)+6)
    local start=foot+n*.6
    local front=line(s,start,start+dir*lead)
    local r,reason=turn(s,x,n,v,front,t,dt,false)
    if r then return r end
    local probe=foot+dir*math.min(lead,math.max(8,speed*(.09+dt)))
    local below=line(s,probe+n*8,probe-n*10)
    if below.Hit and not below.StartSolid and below.HitNormal:Dot(n)>.8 and below.HitNormal:Dot(dir)<-.035 then
        -- The leading corner of the AABB can be on the next facet while
        -- a low tangent ray already starts inside its brush.
        r,reason=turn(s,x,n,v,below,t,dt,false)
        if r then return r end
    elseif below.Hit and not below.StartSolid and below.HitNormal:Dot(n)>.8 and below.HitNormal:Dot(dir)>.035 then
        -- A shallow convex facet may never intersect the reverse ray.
        -- Its top must join our plane at the feet, not across a gap.
        r,reason=turn(s,x,n,v,below,t,dt,true)
        if r then return r end
    elseif not below.Hit or not below.StartSolid and below.HitNormal:Dot(n)<.9994 then
        -- Look back under the lip. A reverse hit is required, so crossing
        -- a gap in a floor never attaches to a remote platform.
        local back=line(s,probe-n*2,foot-dir*(s.radius+2)-n*2)
        r,reason=turn(s,x,n,v,back,t,dt,true)
        if r then return r end
    end
    if reason then s.reason=reason; s.retry=t+.075 end
end
function A.Catch(s,x,n,v,tr,t,dt)
    if tr.HitNormal:Dot(n)>.68 then return end
    local h=tr.HitNormal:GetNormalized()
    local r=A.Turn(n,h,v,t-dt,v:Length())
    r.duck=s.duck; r.catch=true; r.origin=x; r.drift=A.Plane(v,h)
    if not tr.HitWorld then r.anchor=tr end
    local e=A.Box(s,n,s.duck)
    r.contact=x-h*e:Dot(positive(h))
    r.exit=A.Flat(r.drift,h)
    return ready(s,r)
end
