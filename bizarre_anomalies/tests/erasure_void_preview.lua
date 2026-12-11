CLIENT=true; SERVER=false; BZ={}; local now=10
local function noop() end
function CurTime() return now end; RealTime=CurTime
function FrameTime() return .016 end
function math.Clamp(n,a,b) return math.max(a,math.min(b,n)) end
function math.Rand(a,b) return a+(b-a)*math.random() end
local V={}; V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__mul(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
function V:Length() return math.sqrt(self.x^2+self.y^2+self.z^2) end
function V:DistToSqr(b) return (self.x-b.x)^2+(self.y-b.y)^2+(self.z-b.z)^2 end
function V:Normalize() local n=self:Length(); if n>0 then self.x,self.y,self.z=self.x/n,self.y/n,self.z/n end end
Angle=Vector; function AngleRand() return Angle(10,20,30) end
function LerpVector(f,a,b) return a+(b-a)*f end
function Color(...) return {...} end
function IsValid(v) return type(v)=='table' and not v.removed end
function isfunction(v) return type(v)=='function' end
function CreateClientConVar() return {GetBool=function() return true end} end
local hs={}; hook={Add=function(e,id,f) hs[e]=hs[e] or {}; hs[e][id]=f end,Remove=function(e,id) if hs[e] then hs[e][id]=nil end end}
local recv={}; net={Receive=function(n,f) recv[n]=f end}
local mats,meshes,clears,copies,polys,traces,quad,matDepth=0,0,0,0,0,0,nil,0
local created,destroyed=0,0
function Material(path) mats=mats+1; return {IsError=function() return false end,GetString=function() return 'concrete/concretefloor001a' end} end
function CreateMaterial(...) return Material() end
function GetRenderTarget(n) return {GetName=function() return n end} end
function Mesh() created=created+1; meshes=meshes+1; return {Draw=noop,Destroy=function(self) assert(not self.dead); self.dead=true; destroyed=destroyed+1; meshes=meshes-1 end} end
mesh={Begin=noop,End=noop,Position=noop,TexCoord=noop,Color=noop,AdvanceVertex=noop}
function Matrix() return {Translate=noop,Rotate=noop,Scale=noop} end
cam={PushModelMatrix=function() matDepth=matDepth+1 end,PopModelMatrix=function() matDepth=matDepth-1; assert(matDepth>=0) end}
render={SetMaterial=noop,Clear=function() clears=clears+1 end,ClearDepth=noop,OverrideDepthEnable=noop,CopyRenderTargetToTexture=function() copies=copies+1 end,
DrawQuadEasy=function(pos) quad=pos end,DrawSprite=noop}
surface={SetMaterial=noop,SetDrawColor=noop,DrawPoly=function() polys=polys+1 end,DrawLine=noop}
function ScrW() return 1920 end; function ScrH() return 1080 end
MATERIAL_TRIANGLES=1; MASK_SOLID_BRUSHONLY=2; MASK_SOLID=3; MASK_PLAYERSOLID=4; MOVETYPE_WALK=2; IN_ATTACK2=2
local p={pos=Vector(0,0,0),velocity=Vector(0,0,0),aim=Vector(1,0,0),held=false,nw={},alive=true}
function p:GetPos() return self.pos end; function p:Alive() return self.alive end; function p:IsPlayer() return true end
function p:GetVelocity() return self.velocity end; function p:GetWalkSpeed() return 85 end; function p:EyePos() return self.pos+Vector(0,0,64) end
function p:EyeAngles() return {Forward=function() return self.aim end} end; function p:GetNWBool(k,d) return self.nw[k] or d end
function p:GetNWFloat(k,d) return self.nw[k] or d end; function p:GetMoveType() return MOVETYPE_WALK end
function p:IsOnGround() return true end; function p:InVehicle() return false end; function p:Crouching() return false end
function p:GetHull() return Vector(-16,-16,0),Vector(16,16,72) end; p.GetHullDuck=p.GetHull
function p:KeyDown() return self.held end; function p:GetActiveWeapon() return self.w end
local w={GetOwner=function() return p end}; p.w=w
function LocalPlayer() return p end; function EyePos() return p:EyePos() end
BZ.Body=function(e) return e end
local world={IsWorld=function() return true end}
util={IsInWorld=function() return true end,TraceHull=function(q)
    traces=traces+1
    if q.start.z>q.endpos.z then return {Hit=true,HitPos=Vector(q.endpos.x,q.endpos.y,0),HitNormal=Vector(0,0,1),Entity=world} end
    return {Hit=false}
end,TraceLine=function(q)
    traces=traces+1
    if q.mask==MASK_SOLID_BRUSHONLY then return {Hit=true,HitPos=Vector(q.endpos.x,q.endpos.y,0),HitNormal=Vector(0,0,1),HitTexture='concrete/concretefloor001a'} end
    return {Hit=false,HitPos=q.endpos,Fraction=1}
end}
dofile('lua/bizarre/sh_erasure.lua'); dofile('lua/bizarre/cl_erasure_void.lua'); dofile('lua/bizarre/cl_erasure.lua')
local E=BZ.Erasure; local pid='BZ.Erasure.Client.Preview'; local vid='BZ.Erasure.Void'
assert(mats==0 and meshes==0 and traces==0 and not next(hs))
for i=1,20 do E.PreviewThink(w) end; assert(traces==0 and not next(hs))
p.held=true; E.PreviewThink(w); now=10.1; E.PreviewThink(w); assert(traces==0)
now=10.3; E.PreviewThink(w); local draw=hs.PostDrawTranslucentRenderables[pid]; assert(draw)
draw(false,false,false); assert(math.abs(quad.x-510)<.01 and math.abs(quad.y)<.01)
local old=quad; p.aim=Vector(0,1,0); now=10.4; E.PreviewThink(w); draw(false,false,false)
assert(quad.x>0 and quad.x<old.x and quad.y>0 and quad.y<510,'marker must interpolate rather than jump')
local cached=traces; now=10.49; E.PreviewThink(w); assert(traces==cached,'unchanged aim should not retrace before refresh')
p.held=false; E.PreviewThink(w); assert(not hs.PostDrawTranslucentRenderables[pid])
-- World FX: private, lazy, bounded chunks; actual geometry mocks exercise the code.
E.KCStart({targets={}}); assert(hs.PostDrawOpaqueRenderables[vid] and meshes==0)
now=11.2; E.KCCapture(); assert(copies==1 and E.KCIsVoid() and meshes==16)
E.KCCapture(); assert(copies==1)
local drawWorld=hs.PostDrawOpaqueRenderables[vid]; drawWorld(false,false,false)
assert(clears==1 and meshes<=83 and matDepth==0)
E.KCDrawHUD(); assert(polys==70)
local before=traces; drawWorld(false,false,false); assert(traces==before)
for i=1,12 do now=now+.2; p.pos=Vector(i*90,0,0); drawWorld(false,false,false); assert(meshes<=83 and matDepth==0) end
E.KCStop(); assert(meshes==0 and created==destroyed and not hs.PostDrawOpaqueRenderables[vid] and not E.KCIsVoid())
local done=traces; E.KCCapture(); E.KCDrawHUD(); assert(traces==done)
print('KC: client-only interpolated preview, no idle traces, lazy world capture, 70 shards, bounded mesh pool, balanced matrices and complete cleanup OK')

-- Exercise the full-resolution capture and real detail pass, including the
-- early cracks, a wall at 60 units and a second activation after cleanup.
local beams,facets=0,0
render.DrawBeam=function() beams=beams+1 end
render.DrawQuad=function() facets=facets+1 end
local orig=util.TraceLine
util.TraceLine=function(q)
    if q.mask==MASK_PLAYERSOLID then
        local v=q.endpos-q.start
        if v.x>60 then
            return {Hit=true,HitPos=q.start+v*(60/v.x),HitNormal=Vector(-1,0,0)}
        end
    end
    return orig(q)
end
bit={bor=function(a,b) return a+b end}
RT_SIZE_NO_CHANGE=8; MATERIAL_RT_DEPTH_NONE=2; IMAGE_FORMAT_BGRX8888=16
function ScrW() return 1280 end
function ScrH() return 720 end
function GetRenderTargetEx(n,w,h,size,depth,flags,rtflags,format)
    assert(w==1280 and h==720 and size==8 and depth==2 and format==16)
    return GetRenderTarget(n)
end
E.KCStart({targets={}})
now=now+0.2; E.KCDetails(); assert(beams>0)
local cache=traces; E.KCDetails(); assert(traces==cache)
now=now+0.2; E.KCCapture(); assert(copies==2 and E.KCIsVoid())
local pass=hs.PostDrawOpaqueRenderables[vid]
pass(false,false,false); E.KCDetails(); assert(facets>0 and facets<=24)
local built=created
p.pos=p.pos+Vector(0,0,24); now=now+.2
pass(false,false,false); assert(created==built,'jump rebuilt a flat floor')
now=now+1; local count=polys; E.KCDrawHUD(); assert(polys==count)
E.KCStop(); assert(created==destroyed and meshes==0 and matDepth==0)
print('Cracks, nearby collision facets, full frame capture, vertical continuity and cleanup OK')
