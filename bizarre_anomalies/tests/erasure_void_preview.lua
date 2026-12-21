CLIENT=true; SERVER=false; BZ={}; local now=10
dofile('tests/fixtures/locale.lua')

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
local options={}
function CreateClientConVar(name,val)
    options[name]=tonumber(val)
    return {GetBool=function() return options[name]~=0 end,GetFloat=function() return options[name] end}
end
local hs={}; hook={Add=function(e,id,f) hs[e]=hs[e] or {}; hs[e][id]=f end,Remove=function(e,id) if hs[e] then hs[e][id]=nil end end}
local recv={}; net={Receive=function(n,f) recv[n]=f end}
local mats,meshes,clears,copies,polys,traces,quad,matDepth=0,0,0,0,0,0,nil,0
local created,destroyed=0,0
function Material(path) mats=mats+1; return {IsError=function() return false end,GetString=function() return 'concrete/concretefloor001a' end} end
function CreateMaterial(name,_,opts) local m=Material(); m.name,m.opts=name,opts; return m end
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

-- Exercise the actual submitted meshes and stencil operations. Project test
-- rays through each triangle past the visible surface to simulate Z-fail.
local beams,sky,edges,grades=0,0,0,0
local blending,stencil,ref,write,test,cmp,fail,zfail,pass,mat
local liveCopies,liveDraws,liveTargets=0,0,0
local liveFrame,offscreen,failGrade
local tri,remaining,verts,batches={},0,0,0
local submitted,opaque,vertices={},0,{}
local VOID,REAL=64,128
local eye=Vector(5,-20,64)
function EyePos() return eye end
function FrameNumber() return math.floor(now*1000) end
render.DrawBeam=function() beams=beams+1 end
render.ClearDepth=function() clears=clears+1 end
render.OverrideDepthEnable=render.ClearDepth
STENCIL_ZERO=1; STENCIL_KEEP=2; STENCIL_INVERT=3
STENCIL_NEVER=4; STENCIL_ALWAYS=5; STENCIL_EQUAL=6
render.SetStencilEnable=function(b) stencil=b end
render.SetStencilReferenceValue=function(n) ref=n end
render.SetStencilWriteMask=function(n) write=n end
render.SetStencilTestMask=function(n) test=n end
render.SetStencilCompareFunction=function(n) cmp=n end
render.SetStencilFailOperation=function(n) fail=n end
render.SetStencilZFailOperation=function(n) zfail=n end
render.SetStencilPassOperation=function(n) pass=n end
render.SetMaterial=function(m) mat=m end
render.GetRenderTarget=function() return offscreen end
cam.Start2D=function() assert(matDepth==0); matDepth=1 end
cam.End2D=function() assert(matDepth==1); matDepth=0 end
function DrawColorModify(t)
    assert(t['$pp_colour_colour']==0 and not stencil)
    if failGrade then error('simulated grade failure') end
    grades=grades+1
end
BLEND_ONE=1; BLEND_ZERO=0; BLEND_DST_COLOR=2; BLEND_SRC_COLOR=9
BLENDFUNC_MAX=4; BLENDFUNC_REVERSE_SUBTRACT=2; BLENDFUNC_ADD=0
render.GetScreenEffectTexture=function() return GetRenderTarget('screen') end
render.UpdateScreenEffectTexture=noop
render.OverrideBlend=function(enabled,src,dst,op,as,ad,af)
    if enabled then
        assert(as==0 and ad==1 and af==0)
        if stencil then assert(src==0 and dst==1,'shell must be invisible') end
        blending=op
    else blending=false end
end
render.DrawScreenQuadEx=function(x,y,w,h)
    assert(blending==4 and math.abs(x)+math.abs(y)==1 and w==ScrW() and h==ScrH())
    edges=edges+1
end
render.CopyRenderTargetToTexture=function(tex)
    if tex:GetName():find('live') then
        assert(liveFrame~=FrameNumber() and not stencil)
        liveFrame=FrameNumber(); liveCopies=liveCopies+1
        submitted={}; vertices={}
    else copies=copies+1 end
end
render.DrawScreenQuad=function()
    if mat.name:find('live') then
        assert(liveFrame==FrameNumber() and not blending and matDepth==1)
        if not failGrade then
            assert(stencil and cmp==STENCIL_EQUAL and test==REAL and ref==REAL)
            liveDraws=liveDraws+1
        else assert(not stencil) end
    elseif stencil then
        assert(cmp==STENCIL_NEVER and fail==STENCIL_ZERO and write==192)
    else assert(blending==2) end
end
surface.DrawRect=function() assert(blending==0) end
surface.DrawTexturedRect=function() assert(blending==0) end
draw={NoTexture=noop}
mesh.Begin=function(kind,n)
    assert(kind==MATERIAL_TRIANGLES and remaining==0 and n<=4096)
    assert(stencil and mat.opts['$ignorez']=='0' and mat.opts['$nocull']=='1' and mat.opts['$translucent']=='1')
    if cmp==STENCIL_EQUAL then
        assert(not blending and ref==VOID and test==192 and pass==STENCIL_ZERO)
    else assert(cmp==STENCIL_ALWAYS and zfail==STENCIL_INVERT and blending==0) end
    remaining=n*3; batches=batches+1
end
mesh.Position=function(v)
    tri[#tri+1]=v
    if #tri==3 then
        local a,b,c=tri[1],tri[2],tri[3]
        if cmp==STENCIL_EQUAL then
            assert((b-a):Cross(c-a).z>0)
            local k=string.format('%.3f %.3f %.3f',a.x+b.x+c.x,a.y+b.y+c.y,a.z+b.z+c.z)
            assert(not submitted[k],'duplicate exterior triangle')
            submitted[k]=true; opaque=opaque+1
        else
            tri.bit=write
            vertices[#vertices+1]=tri
        end
        tri={}
    end
end
mesh.TexCoord=function(_,u,v) assert(u>=0 and u<=1 and v>=0 and v<=1) end
mesh.AdvanceVertex=function() verts=verts+1; remaining=remaining-1; assert(remaining>=0) end
mesh.End=function() assert(remaining==0 and #tri==0) end
render.DrawSphere=function(_,r) assert(r<0); sky=sky+1 end
local skyID='BZ.Erasure.VoidSky'
bit={bor=function(a,b) return a+b end}
RT_SIZE_NO_CHANGE=8; MATERIAL_RT_DEPTH_NONE=2; IMAGE_FORMAT_BGRX8888=16
local captures=0
function GetRenderTargetEx(n,w,h,size,depth,flags,rtflags,format)
    assert(w==ScrW() and h==ScrH() and size==8 and depth==2 and format==16)
    if n:find('live') then liveTargets=liveTargets+1 else captures=captures+1 end
    return GetRenderTarget(n)
end
local function mask(point,origin)
    local dir=point-(origin or eye)
    local parity={}
    for _,t in ipairs(vertices) do
        local a,b,c=t[1],t[2],t[3]
        local e1,e2=b-a,c-a
        local h=dir:Cross(e2)
        local det=e1:Dot(h)
        if math.abs(det)>1e-8 then
            local v=point-a
            local u=v:Dot(h)/det
            local q=v:Cross(e1)
            local w=dir:Dot(q)/det
            if u>=0 and w>=0 and u+w<=1 and e2:Dot(q)/det>0 then parity[t.bit]=not parity[t.bit] end
        end
    end
    if parity[REAL] then return REAL end
    if parity[VOID] then return VOID end
    return 0
end
local function frame(dt)
    now=now+dt
    local before,old=traces,liveCopies
    E.KCDetails(); E.KCDetails()
    assert(traces-before<=48 and liveCopies==old+1 and remaining==0)
    assert(not stencil and not blending and matDepth==0 and test==255 and write==255)
    local n=grades
    E.KCGrade()
    assert(grades==n and edges==4*grades and liveCopies==liveDraws)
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
    for j=1,12 do frame(.05) end
    assert(traces-cache==289 and remaining==0 and liveTargets==captures)
    local done,old=traces,verts
    frame(.15); assert(traces==done and verts>old+90)
    p.pos=p.pos+Vector(48,0,0); frame(.18)
    assert(traces==done+17,'one cell should only sample one new column')
    E.KCDrawHUD(); E.KCDrawHUD()
    assert(polys==70*i and clears==0 and created==0 and sky==i)
    local full=opaque
    frame(start+5.99-now); assert(opaque==full,'exterior fades before timeout')
    cache=traces
    local g=grades
    E.KCStop(); E.KCCapture(); E.KCDetails(); E.KCGrade(); E.KCDrawHUD()
    assert(not E.KCIsVoid() and traces==cache and copies==i and grades==g and not hs.PostDraw2DSkyBox[skyID])
end
p.pos=Vector()
local function begin()
    E.KCStart({targets={}})
    now=now+.4; E.KCCapture()
    for j=1,12 do frame(.05) end
end
begin()
local centre=Vector(7.4,9.3,0)
local far=Vector(245.3,-11.5,0)
assert(mask(centre)==REAL and mask(far)==VOID and mask(Vector(643.5,10.7,0))==VOID)
local edge=Vector(150.8,9.3,0)
options.bz_erasure_floor_radius=72; options.bz_erasure_floor_transition=40
frame(.01); assert(mask(edge)==VOID,'narrow setting')
options.bz_erasure_floor_radius=172
frame(.01); assert(mask(edge)==REAL,'radius adjustment')
options.bz_erasure_floor_radius=112; options.bz_erasure_floor_transition=88
frame(.01)
assert(mask(Vector(12.7,15.9,32))==0,'foreground prop')
assert(mask(Vector(12.7,15.9,-42))==0,'missing floor, visible downstairs')
assert(mask(Vector(122.7,15.9,18))==0,'vertical wall')
local samples={}
for x=112,197,5 do samples[x]=mask(Vector(x,1.37,0)) end
-- A reflection must not consume this frame. Turning the camera must not move the mask.
local saved=liveCopies
offscreen={}; now=now+.02; E.KCDetails(); E.KCGrade()
assert(liveCopies==saved)
offscreen=nil; eye=Vector(-62,8,72); frame(0)
assert(mask(centre,centre+Vector(0,0,64))==REAL)
for x,v in pairs(samples) do assert(mask(Vector(x,1.37,0))==v) end
local mixed=false
for x=120,185,5 do
    for j=1,6 do
        if mask(Vector(x,j*4.7,0))~=samples[x] then mixed=true; break end
    end
    if mixed then break end
end
assert(mixed,'edge should contain growing fragments')
for j=1,10 do p.pos=Vector(25*j,0,0); frame(.06) end
assert(mask(centre)==VOID and mask(far)==REAL,'run forward and close behind')
p.pos=Vector(250,0,34); frame(.05); assert(mask(far)==REAL,'height band refresh')
p.pos=Vector(); E.KCStop()
local function ground(f)
    util.TraceLine=function(q)
        traces=traces+1
        local x,y=q.start.x,q.start.y
        local h,n=f(x,y)
        if not h or h>q.start.z or h<q.endpos.z then return {Hit=false} end
        return {Hit=true,HitWorld=true,HitPos=Vector(x,y,h),HitNormal=n or Vector(0,0,1),
            HitTexture=x<0 and 'wood' or 'tile'}
    end
end
ground(function(x) return .25*x,Vector(-1,0,4)*(1/math.sqrt(17)) end)
begin()
for _,x in ipairs({-52.7,41.3}) do
    assert(mask(Vector(x,13.7,x*.25))==REAL,'two materials on a slope')
    assert(mask(Vector(x,13.7,0))==0,'no flat copy above or below slope')
end
E.KCStop()
ground(function(x) return math.floor(x/14)*7 end)
begin()
for i=-4,4 do
    local x=i*14+5.2
    assert(mask(Vector(x,3.9,i*7))==REAL,'stair '..i)
    assert(mask(Vector(x,3.9,i*7+3))==0,'no ramp bridging stairs')
end
E.KCStop()
-- No eligible brush plane. Fallback contour pass runs once, no live copy.
ground(function() return nil end)
E.KCStart({targets={}}); now=now+.4; E.KCCapture()
local previous,g=liveCopies,grades
now=now+.1; E.KCDetails(); E.KCGrade(); E.KCGrade()
assert(liveCopies==previous and grades==g+1)
E.KCStop()
-- Drive the real owner receiver and the actual cleanup hooks.
ground(function() return 0 end)
surface.PlaySound=noop
local id='BZ.Erasure.Client'
local function message(role)
    local packet={11,role,now+6,0}
    net.ReadUInt=function() return table.remove(packet,1) end
    net.ReadFloat=net.ReadUInt
    recv.bz_erasure_fx()
end
for _,reason in ipairs({'end','death','map','timeout'}) do
    message(1)
    now=now+.4; E.KCCapture()
    now=now+.2; hs.PostDrawTranslucentRenderables[id](false,false,false)
    assert(E.KCIsVoid() and liveFrame==FrameNumber())
    if reason=='death' then p.alive=false; hs.Think[id](); p.alive=true
    elseif reason=='map' then hs.PostCleanupMap[id]()
    elseif reason=='end' then message(0)
    else now=now+9; hs.Think[id]() end
    assert(not E.KCIsVoid() and not hs.PostDrawTranslucentRenderables[id] and not hs.PostDraw2DSkyBox[skyID])
    if hs.Think[id] then now=now+1; hs.Think[id]() end
    assert(not hs.HUDPaintBackground[id] and not hs.Think[id] and not hs.RenderScreenspaceEffects[id])
end
options.bz_erasure_void=0; E.KCStart({}); now=now+.5; E.KCCapture()
assert(not E.KCIsVoid()); options.bz_erasure_void=1
begin()
-- A failed colour pass restores the frame, then leaves stencil and camera balanced.
local log,reported=print,false
print=function(_,err) reported=string.find(err,'simulated grade failure',1,true)~=nil end
failGrade=true; now=now+.02; E.KCDetails()
print=log; assert(reported)
assert(not blending and not stencil and matDepth==0 and write==255 and test==255)
failGrade=false; E.KCStop()
print('KC: precise preview, shatter, live scene, depth parity, mixed materials, stairs, slope, turns, movement, RT reuse and cleanup OK')
