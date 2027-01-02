-- Only active walkers replace Source's world-Z movement. Shared by prediction and server.
if BZ.Axis and BZ.Axis.Reset then BZ.Axis.Reset() end
BZ.Axis={owners={},debounce=.12,jumpLock=.18,skin=.25}
local A=BZ.Axis
-- Registration and discovery stay available. Movement, animation, view
-- and weapon work exists only while this realm knows at least one owner.
local callbacks,attached={},false
function A.OnWalker(event,key,fn)
    callbacks[event]={key,fn}
    if attached then hook.Add(event,key,fn) end
end
function A.WalkersChanged()
    local needed=next(A.owners)~=nil
    if needed==attached then return end
    attached=needed
    for event,item in pairs(callbacks) do
        if needed then hook.Add(event,item[1],item[2]) else hook.Remove(event,item[1]) end
    end
end
local gravity=GetConVar('sv_gravity')
function A.Gravity(p)
    local scale=p:GetGravity()
    return math.max(1,gravity:GetFloat())*(scale>0 and scale or 1)
end
function A.Plane(v,n) return v-n*v:Dot(n) end
function A.Limit(v,l)
    return v:LengthSqr()>l*l and v:GetNormalized()*l or v
end
function A.Flat(v,n)
    local t=A.Plane(v,n)
    if t:LengthSqr()<.000001 then
        t=n:Cross(math.abs(n.z)<.95 and vector_up or Vector(0,1,0))
    end
    return t:GetNormalized()
end
function A.Angle(a,b) return math.deg(math.acos(math.Clamp(a:Dot(b),-1,1))) end
function A.Smooth(t)
    t=math.Clamp(t,0,1)
    return t*t*(3-2*t)
end
-- Rodrigues transport: no Euler interpolation and no undefined axis on a half turn.
function A.Rotate(v,k,rad)
    local c=math.cos(rad)
    return v*c+k:Cross(v)*math.sin(rad)+k*(k:Dot(v)*(1-c))
end
function A.Turn(from,to,forward,t,speed)
    local k=from:Cross(to)
    local angle=A.Angle(from,to)
    if k:LengthSqr()<.000001 then k=A.Flat(forward,from):Cross(from) end
    return {from=from,to=to,axis=k:GetNormalized(),angle=angle,start=t,
        duration=math.max(engine.TickInterval()*2,math.Clamp(.295-(speed or 130)*.00048,.18,.28)*angle/90)}
end
function A.Elapsed(r,t)
    local dt=math.Clamp((r.hold or t)-r.start,0,r.duration)
    return r.reverse and r.duration-dt or dt
end
function A.Phase(r,t)
    local k=A.Elapsed(r,t)/r.duration
    if r.free or r.catch then return A.Smooth(k) end
    if r.curve then return k end
    -- Facets share angular speed at the seam. Ease larger turns, without
    -- changing the tangential speed stored in CMoveData.
    return k+(A.Smooth(k)-k)*math.Clamp((r.angle-25)/100,0,.68)
end
function A.TurnUp(r,t)
    local k=A.Phase(r,t)
    if k>=1 then return r.to end
    if k<=0 then return r.from end
    return A.Rotate(r.from,r.axis,math.rad(r.angle)*k)
end
function A.Up(s,t)
    if not s.turn then return s.up end
    return A.TurnUp(s.turn,type(s.paused)=='number' and s.paused or t)
end
function A.Oriented(p)
    local s=A.owners[p]
    if s and s.active and not IsValid(p.FakeRagdoll) and not p:InVehicle() then return s end
end
function A.Active(p)
    local s=A.Oriented(p)
    if s and not s.paused then return s end
end
function A.New(p)
    local lo,hi=p:GetHull()
    local dl,dh=p:GetHullDuck()
    return {p=p,up=vector_up,lo=lo,hi=hi,dl=dl,dh=dh,eye=p:GetViewOffset(),lowEye=p:GetViewOffsetDucked(),
        radius=math.max(1,math.abs(lo.x),math.abs(lo.y),hi.x,hi.y)}
end
include('bizarre/axis/sh_geometry.lua')
include('bizarre/axis/sh_motion.lua')
include('bizarre/axis/sh_body.lua')
include('bizarre/axis/sh_weapon.lua')
