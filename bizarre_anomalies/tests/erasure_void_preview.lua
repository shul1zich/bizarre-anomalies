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
function V:Cross(v) return Vector(self.y*v.z-self.z*v.y,self.z*v.x-self.x*v.z,self.x*v.y-self.y*v.x) end
function V:Dot(v) return self.x*v.x+self.y*v.y+self.z*v.z end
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
now=10.3; E.PreviewThink(w); local preview=hs.PostDrawTranslucentRenderables[pid]; assert(preview)
preview(false,false,false); assert(math.abs(quad.x-255)<.01 and math.abs(quad.y)<.01)
p.aim=Vector(0,1,0); now=10.4; E.PreviewThink(w); preview(false,false,false)
assert(math.abs(quad.x)<.01 and math.abs(quad.y-255)<.01,'ring must follow exact solution after a flick')
local cached=traces; now=10.49; E.PreviewThink(w); assert(traces==cached,'unchanged aim should not retrace before refresh')
local floorTrace,hullTrace=util.TraceLine,util.TraceHull
local pin
render.DrawBeam=function(a,b) pin=b end
util.TraceHull=function(q)
    if q.endpos.x>=82 and q.endpos.x>q.start.x then return {Hit=true} end
    return hullTrace(q)
end
p.aim=Vector(1,0,0); now=10.51; E.PreviewThink(w); preview(false,false,false)
assert(quad.x<82 and quad.x>81 and pin.x==quad.x and pin.z>20 and E.AimedRoute(p).x==quad.x)
util.TraceHull=hullTrace
util.TraceLine=function() return {Hit=true,HitPos=Vector(120,0,0),HitNormal=Vector(0,0,1),Entity=world} end
p.aim=Vector(.88,0,-.47); now=10.53; E.PreviewThink(w); preview(false,false,false)
assert(quad.x==120 and E.AimedRoute(p).x==quad.x)
util.TraceLine=floorTrace
p.held=false; E.PreviewThink(w); assert(not hs.PostDrawTranslucentRenderables[pid])

-- Keep Source's real map and depth intact. Count submitted triangles, verify
-- winding and reject duplicate geometry across render calls in the same frame.
local beams,sky,edges,grades=0,0,0,0
local blending=false
function FrameNumber() return math.floor(now*1000) end
render.DrawBeam=function() beams=beams+1 end
render.ClearDepth=function() clears=clears+1 end
render.OverrideDepthEnable=render.ClearDepth
function DrawColorModify(t) assert(t['$pp_colour_colour']==0); grades=grades+1 end
BLEND_ONE=1; BLEND_ZERO=0; BLEND_DST_COLOR=2; BLEND_SRC_COLOR=9
BLENDFUNC_MAX=4; BLENDFUNC_REVERSE_SUBTRACT=2; BLENDFUNC_ADD=0
render.GetScreenEffectTexture=function() return GetRenderTarget('screen') end
render.UpdateScreenEffectTexture=noop
render.OverrideBlend=function(enabled,src,dst,op,as,ad,af)
    if enabled then
        assert(as==0 and ad==1 and af==0)
        blending=op
    else blending=false end
end
render.DrawScreenQuadEx=function(x,y,w,h)
    assert(blending==4 and math.abs(x)+math.abs(y)==1 and w==ScrW() and h==ScrH())
    edges=edges+1
end
render.DrawScreenQuad=function() assert(blending==2) end
surface.DrawRect=function() assert(blending==0) end
surface.DrawTexturedRect=function() assert(blending==0) end
draw={NoTexture=noop}
local batches,verts,remaining=0,0,0
local submitted,tri={},{}
mesh.Begin=function(kind,n)
    assert(kind==MATERIAL_TRIANGLES and remaining==0 and n<=200)
    remaining=n*3; batches=batches+1; submitted={}
end
mesh.Position=function(v)
    assert(v.z>0 and v.z<1)
    tri[#tri+1]=v
    if #tri==3 then
        local a,b,c=tri[1],tri[2],tri[3]
        assert((b-a):Cross(c-a).z>0)
        local k=string.format('%.3f %.3f',a.x+b.x+c.x,a.y+b.y+c.y)
        assert(not submitted[k],'duplicate triangle')
        submitted[k]=true; tri={}
    end
end
mesh.TexCoord=function(_,u,v) assert(u>=0 and u<=1 and v>=0 and v<=1) end
mesh.AdvanceVertex=function() verts=verts+1; remaining=remaining-1; assert(remaining>=0) end
mesh.End=function() assert(remaining==0) end
render.DrawSphere=function(_,r) assert(r<0); sky=sky+1 end
local skyID='BZ.Erasure.VoidSky'
bit={bor=function(a,b) return a+b end}
RT_SIZE_NO_CHANGE=8; MATERIAL_RT_DEPTH_NONE=2; IMAGE_FORMAT_BGRX8888=16
local captures=0
function GetRenderTargetEx(n,w,h,size,depth,flags,rtflags,format)
    assert(w==ScrW() and h==ScrH() and size==8 and depth==2 and format==16)
    captures=captures+1
    return GetRenderTarget(n)
end
for i=1,3 do
    if i==3 then ScrW=function() return 1280 end; ScrH=function() return 720 end end
    local start=now
    E.KCStart({targets={}})
    assert(not hs.PostDrawOpaqueRenderables and meshes==0)
    now=now+.2; E.KCDetails(); assert(beams>0)
    local cache=traces; E.KCDetails(); assert(traces==cache)
    now=now+.2; E.KCCapture(); E.KCCapture()
    assert(copies==i and E.KCIsVoid() and captures==(i==3 and 2 or 1))
    E.KCDrawHUD(); E.KCDrawHUD(); assert(polys==70*i)
    hs.PostDraw2DSkyBox[skyID](); hs.PostDraw2DSkyBox[skyID]()
    for j=1,20 do
        now=now+.05; local before,old=traces,batches
        E.KCDetails(); E.KCDetails()
        assert(traces-before<=25 and batches<=old+1)
    end
    assert(traces-cache==121 and remaining==0)
    local done,old=traces,verts
    now=now+.15; E.KCDetails(); assert(traces==done and verts>old+90)
    p.pos=p.pos+Vector(50,0,0); now=now+.18; E.KCDetails()
    assert(traces==done+11,'moving one cell should only sample one new column')
    E.KCGrade(); E.KCDrawHUD(); E.KCDrawHUD()
    assert(polys==70*i and clears==0 and created==0)
    assert(not blending and sky==i and edges==4*i and grades==i)
    local full=verts
    now=start+5.99; E.KCDetails(); assert(verts==full,'floor restored before timeout')
    cache=traces
    E.KCStop(); E.KCCapture(); E.KCDetails(); E.KCGrade(); E.KCDrawHUD()
    assert(not E.KCIsVoid() and traces==cache and copies==i and grades==i and sky==i and not hs.PostDraw2DSkyBox[skyID])
end
print('KC: precise preview, single fracture, bounded floor sampling and batching, restore, one contour pass and cleanup OK')
