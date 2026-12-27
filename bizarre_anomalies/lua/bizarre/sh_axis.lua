-- Only active walkers replace Source's world-Z movement. Shared by prediction and server.
if BZ.Axis and BZ.Axis.Reset then BZ.Axis.Reset() end
BZ.Axis={owners={},range=256,interval=.8,hold=.35,double=.20,skin=.25}
local A=BZ.Axis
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
function A.Turn(from,to,forward,t)
    local k=from:Cross(to)
    local angle=A.Angle(from,to)
    if k:LengthSqr()<.000001 then k=A.Flat(forward,from):Cross(from) end
    return {from=from,to=to,axis=k:GetNormalized(),angle=angle,start=t,
        duration=angle<=30 and (.12+angle*.002) or angle<=90 and (.18+(angle-30)*.00285) or (.351+(angle-90)*.002)}
end
function A.Phase(r,t) return A.Smooth((t-r.start)/r.duration) end
function A.Up(s,t)
    local r=s.turn
    if s.paused and type(s.paused)=='number' then t=s.paused end
    if not r then return s.up end
    if t>=r.start+r.duration then return r.to end
    return A.Rotate(r.from,r.axis,math.rad(r.angle)*A.Phase(r,t))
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
        radius=math.max(1,math.abs(lo.x),math.abs(lo.y),hi.x,hi.y),next=0}
end
include('bizarre/axis/sh_geometry.lua')
include('bizarre/axis/sh_motion.lua')
include('bizarre/axis/sh_body.lua')
