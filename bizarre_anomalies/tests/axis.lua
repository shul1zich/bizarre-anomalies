-- Real OFF AXIS modules against a deterministic convex-room collision model.
-- Not a Source server, the Z-City gamemode, or an emulation of lag compensation.
if os.getenv('BZ_FORM_I_ONLY') then return end
SERVER=true; CLIENT=false; BZ={}
local now,dt=100,1/66
local checks=0
local function check(x,msg) checks=checks+1;assert(x,msg or debug.traceback()) end
local function close(a,b) return math.abs(a-b)<.001 end
local function noop() end
local function yes() return true end
local function no() return false end
function CurTime() return now end
function FrameTime() return dt end
function IsValid(x) return type(x)=='table' and x.valid==true end
function isnumber(x) return type(x)=='number' end
function include(n) return dofile('lua/'..n) end
function math.Clamp(x,l,h) return math.min(h,math.max(l,x)) end
function math.Round(x) return math.floor(x+.5) end
function math.AngleDifference(a,b) return (a-b+180)%360-180 end
math.atan2=math.atan2 or math.atan
unpack=unpack or table.unpack
local mt={}
mt.__index=function(v,k) if k==1 then return v.x elseif k==2 then return v.y elseif k==3 then return v.z end return mt[k] end
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},mt) end
function isvector(v) return getmetatable(v)==mt end
function mt.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function mt.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function mt.__unm(a) return Vector(-a.x,-a.y,-a.z) end
function mt.__mul(a,n) if type(a)=="number" then a,n=n,a end return Vector(a.x*n,a.y*n,a.z*n) end
function mt.__div(a,n) return a*(1/n) end
function mt:Cross(v) return Vector(self.y*v.z-self.z*v.y,self.z*v.x-self.x*v.z,self.x*v.y-self.y*v.x) end
function mt:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
mt.DotProduct=mt.Dot
function mt:LengthSqr() return self:Dot(self) end
function mt:Length() return math.sqrt(self:LengthSqr()) end
function mt:Length2D() return math.sqrt(self.x^2+self.y^2) end
function mt:GetNormalized() return self*(1/math.max(self:Length(),1e-8)) end
function mt:DistToSqr(b) return (self-b):LengthSqr() end
function mt:Distance(b) return (self-b):Length() end
local V=Vector
local X,Y,Z=V(1,0,0),V(0,1,0),V(0,0,1)
local zero=V()
vector_origin=zero; vector_up=Z
local function ang(f,n)
    local right=f:Cross(n):GetNormalized()
    return {Forward=function() return f end,Right=function() return right end,Up=function() return right:Cross(f) end,
        Normalize=noop,p=0,y=0,r=0}
end
function Angle() return ang(X,Z) end
function mt:AngleEx(n) return ang(self,n) end
local hooks,cmd,rx={}, {}, {}
local function run(name,...)
    for _,f in pairs(hooks[name] or {}) do
        local v=f(...)
        if v~=nil then return v end
    end
end
hook={Add=function(name,id,f) hooks[name]=hooks[name] or {}; hooks[name][id]=f end,
    Remove=function(name,id) if hooks[name] then hooks[name][id]=nil end end,Run=run}
concommand={Add=function(name,f) cmd[name]=f end}
local function cv() return {GetFloat=function() return 600 end,GetInt=function() return 18 end} end
GetConVar=cv; CreateClientConVar=cv
engine={TickInterval=function() return dt end}
local world={valid=true}
game={GetWorld=function() return world end}
physenv={GetGravity=function() return -Z*600 end}
hg={GetUpPos=function() return 123 end}
local getUp=hg.GetUpPos
local planes,traces={},0
local function room()
    planes={{Z,0},{-Z,-170},{-X,-140},{X,-140},{-Y,-140},{Y,-140}}
end
local function trace(q)
    traces=traces+1
    local h=q.maxs or zero
    local tr={Fraction=1,HitPos=q.endpos,HitNormal=zero,Hit=false}
    for _,plane in ipairs(planes) do
        local n,d=plane[1],plane[2]
        local dist=d+math.abs(h.x*n.x)+math.abs(h.y*n.y)+math.abs(h.z*n.z)
        local a=q.start:Dot(n)-dist
        local b=q.endpos:Dot(n)-dist
        if a<-.00001 or b<-.00001 then
            local t=a<0 and 0 or a/(a-b)
            if t<=tr.Fraction then
                tr={StartSolid=a<-.00001,Hit=true,HitWorld=true,Entity=world,HitNormal=n,
                    HitPos=q.start+(q.endpos-q.start)*t,Fraction=t}
            end
        end
    end
    return tr
end
util={TraceHull=trace,TraceLine=trace,AddNetworkString=noop}
local last,buf,index,packets=nil,{},0,{}
local function write(v) assert(v~=nil); buf[#buf+1]=v end
local function read() index=index+1;return assert(index<=#buf) and buf[index] end
local function start(n) last=n;buf={};index=0 end
local function send() packets[last]=buf end
local function play(n,p)
    buf=packets[n];index=0;rx[n](0,p)
    assert(index==#buf,'packet read mismatch')
end
net={Receive=function(n,f) rx[n]=f end,Start=start,WriteBool=write,WriteFloat=write,WriteUInt=write,
    WriteVector=write,WriteNormal=write,WriteEntity=write,ReadBool=read,ReadFloat=read,ReadUInt=read,
    ReadVector=read,ReadNormal=read,ReadEntity=read,Broadcast=send,Send=send,SendToServer=send,SendOmit=function() packets.other=buf end}
function RecipientFilter() return {AddPVS=noop,AddPlayer=noop} end
IN_FORWARD=16;IN_BACK=32;IN_MOVELEFT=64;IN_MOVERIGHT=128
FL_DUCKING=1; FL_ONGROUND=2; IN_DUCK=4; IN_JUMP=8; MOVETYPE_WALK=2; MOVETYPE_VPHYSICS=6
local P={IsPlayer=yes,InVehicle=no,IsFrozen=no,GetGravity=function() return 1 end,
    WaterLevel=function() return 0 end,GetMoveType=function() return MOVETYPE_WALK end,SetRenderAngles=noop,
    GetWalkSpeed=function() return 130 end,GetMaxSpeed=function() return 175 end,GetRunSpeed=function() return 230 end,
    SetGroundEntity=noop,GetJumpPower=function() return 200 end,GetStepSize=function() return 18 end,EmitSound=noop,
    SetCollisionBounds=noop,SetPoseParameter=noop,SetPlaybackRate=noop,IsBot=no}
function P:Alive() return self.live end
function P:GetHull() return self.lo,self.hi end
function P:GetHullDuck() return self.dl,self.dh end
function P:SetHull(a,b) self.lo=a; self.hi=b end
function P:SetHullDuck(a,b) self.dl=a; self.dh=b end
function P:GetViewOffset() return self.view end
function P:GetViewOffsetDucked() return self.low end
function P:SetViewOffset(v) self.view=v end
function P:SetViewOffsetDucked(v) self.low=v end
function P:SetCurrentViewOffset(v) self.eye=v end
function P:EyeAngles() return ang(self.aim,Z) end
function P:SetEyeAngles(v) self.aim=v:Forward() end
function P:EyePos() return self.pos+self.eye end
function P:SetPos(x) self.pos=x end
function P:GetPos() return self.pos end
function P:GetVelocity() return self.vel end
function P:OnGround() return self[FL_ONGROUND] end
function P:Crouching() return self[FL_DUCKING]==true end
function P:AddFlags(k) self[k]=true end
function P:RemoveFlags(k) self[k]=false end
local function spawn()
    return setmetatable({pos=zero,vel=zero,lo=V(-10,-10,0),hi=V(10,10,72),dl=V(-10,-10,0),dh=V(10,10,36),
        eye=Z*64,view=Z*64,low=Z*38,valid=true,live=true,aim=X,[2]=true},{__index=P})
end
local mv={speed=150,forward=0,side=0}
function mv:GetOrigin() return self.x end
function mv:SetOrigin(x) self.x=x end
function mv:GetVelocity() return self.v end
function mv:SetVelocity(v) self.v=v end
function mv:KeyDown(k) return self[k]==true end
mv.KeyPressed=mv.KeyDown
function mv:GetMoveAngles() return ang(self.face or X,Z) end
function mv:GetMaxSpeed() return self.speed end
mv.GetMaxClientSpeed=mv.GetMaxSpeed
function mv:GetForwardSpeed() return self.forward end
function mv:GetSideSpeed() return self.side end
function mv:SetFinalJumpVelocity(x) self.jump=x end
local frozen=false
BZ.Schultz={Live=yes,Control=yes};BZ.SetAnomalyActive=noop; BZ.Suppressed=no
BZ.Mandom={IsProtected=no};BZ.TimeStop={Frozen=function() return frozen end};BZ.Erasure={IsActive=no,IsAffected=no}
BZ.Puppet={IsBusy=no};BZ.Evade={IsCaptured=no,IsLocked=no};BZ.HipBusy=no;BZ.Doors={Controls=no}
include('bizarre/sh_axis.lua');include('bizarre/sv_axis.lua')
local A=BZ.Axis
local function intent(p,reset)
    start('bz_axis_intent');write(reset or false)
    rx.bz_axis_intent(0,p)
end
local function tick(p)
    now=now+dt
    run('Tick')
    mv.x,mv.v=p.pos,p.vel
    if A.Move(p,mv) then p.pos,p.vel=mv.x,mv.v end
end
local function finish(p)
    local s=A.owners[p]
    for _=1,160 do
        if not s.turn then break end
        local x=p.pos
        tick(p)
        assert(x:Distance(p.pos)<25,'transfer step too large')
        assert(s.reason~='interrupted','obstructed clear path')
    end
    check(s.turn==nil,'transfer stalled')
end
local function shift(p,n)
    now=now+1
    p.aim=-n;intent(p)
    local s=A.owners[p]
    check(s.turn,'request refused '..tostring(s.reason))
    local duration=s.turn.duration
    check(duration>=.12 and duration<=.60)
    finish(p)
    check(s.up:Dot(n)>.9999 and A.Fits(s,p.pos,n,p:Crouching()),'invalid contact')
end
room()
local p=spawn()
check(A.Apply(p) and not A.Apply(p))
local s=A.owners[p]
for _,fps in ipairs({33,66,100}) do
    dt=1/fps
    for _,n in ipairs({-X,-Z,X,Y,Z}) do shift(p,n) end
    check(not s.active and p.eye:Distance(Z*64)<.001)
    p.pos=zero;p.vel=zero;p:AddFlags(FL_ONGROUND)
end
dt=1/66
shift(p,-X)
check(close(p.hi.x,0) and close(p.lo.x,-72) and close(p.eye.x,-64))
mv.face=Z;mv.forward=120
local z0=p.pos.z
for i=1,16 do tick(p) end
check(p.pos.z>z0+10 and p.vel.z<=120.01,'wall walk')
mv.forward=0;mv[IN_DUCK]=true;tick(p)
check(p:Crouching() and close(p.eye.x,-38) and close(p.dl.x,-36))
mv[IN_DUCK]=false;tick(p)
check(not p:Crouching())
mv[IN_JUMP]=true;tick(p);mv[IN_JUMP]=false
check(not p:OnGround() and mv.jump.x==-200 and p.vel.x<0)
local takeoff=p.vel.z
mv.speed=600;mv.forward=600;tick(p)
check(close(takeoff,p.vel.z),'world XY inertia accelerated the falling player')
mv.speed=150;mv.forward=0
for i=1,56 do tick(p) end
check(p:OnGround() and close(p.pos.x,139.75),'wall jump return')
shift(p,-Z)
mv[IN_JUMP]=true;tick(p);mv[IN_JUMP]=false
check(p.vel.z<0 and mv.jump.z==-200)
now=now+1;p.aim=-Y;intent(p);finish(p)
check(s.up.y>.99,'in-air transfer')
local t=s.next
p.aim=-Z;intent(p)
check(not s.turn and s.next==t,'cooldown bypass')
intent(p,true);check(s.turn and s.turn.free);finish(p)
check(not s.active and p.vel.z<0 and A.Fits(s,p.pos,Z,false),'reset did not fall')
room();p.pos=zero;p.vel=zero;p:AddFlags(FL_ONGROUND)
shift(p,-Z);shift(p,Z)
for _,h in ipairs({{HitSky=true},{HitTexture='TOOLS/TOOLSNODRAW'},{HitNoDraw=true}}) do
    h.Hit=true;h.HitWorld=true;check(not A.Stable(h))
end
for _,class in ipairs({'prop_door_rotating','weapon_frag','npc_zombie','prop_ragdoll','player','trigger_once'}) do
    check(not A.Stable({Hit=true,Entity={valid=true,GetClass=function() return class end}}))
end
local n=V(-.8,0,.6)
room();planes[3]={n,-35};p.pos=zero;p:AddFlags(FL_ONGROUND);p.vel=zero
shift(p,n)
local old=p.pos
frozen=true;tick(p);check(s.paused and p.pos==old)
frozen=false;tick(p);check(not s.paused)
local snap={};A.Snapshot(p,snap)
A.Suppress(p);check(not s.active and not s.hull);A.Rewind(p,snap)
check(s.active and s.up:Dot(n)>.999)
A.Remove(p)
-- Ground events consume relative impact speed. GetFallDamage supplies
-- the damage. Suppression by a gamemode hook is respected.
local hits,stun=0,0
function DamageInfo() return {SetDamageType=noop,SetDamage=function(d,v) d.amount=v end,
    SetAttacker=noop,SetInflictor=noop,SetDamagePosition=noop} end
DMG_FALL=32
function P:TakeDamageInfo(d) hits=hits+d.amount end
hook.Add('OnPlayerHitGround','test',function(_,_,_,speed) stun=speed end)
hook.Add('GetFallDamage','test',function(_,speed) check(speed==700);return 18 end)
A.Land(s,p.pos,Z,700);check(hits==18 and stun==700)
hook.Add('OnPlayerHitGround','test',yes)
A.Land(s,p.pos,Z,700);check(hits==18)
hook.Remove('GetFallDamage','test');hook.Remove('OnPlayerHitGround','test')
-- Close corner, parallel opposite walls, running while inverted, and a
-- technical spawn overwriting the hull after a successful get-up.
room();p=spawn();p.pos=X*129;A.Apply(p);s=A.owners[p]
shift(p,-X);shift(p,X);shift(p,-Z)
mv.face=X;mv.forward=225;mv.speed=225
local startX=p.pos.x
for i=1,15 do tick(p) end
check(p.pos.x>startX+10 and p.vel.x<=225.01 and p:OnGround(),'ceiling sprint')
mv.speed=40
for i=1,20 do tick(p) end
check(p.vel.x<41,'native slowdown')
mv.forward=0;mv.speed=150
p:SetHull(V(-10,-10,0),V(10,10,72));tick(p)
check(close(p.hi.z,0) and close(p.lo.z,-72),'late hull initializer')
intent(p,true);finish(p);A.Remove(p)
room();planes[3]={-X,-32};planes[4]={X,-32}
p=spawn();A.Apply(p);s=A.owners[p]
intent(p)
check(not s.turn and s.reason=='space','insufficient headroom')
planes[3]={-X,-300};intent(p);check(not s.turn)
now=now+1;intent(p);check(not s.turn,'out of range')
local prop={valid=true,GetParent=no,IsSolid=yes,GetNoDraw=no,GetVelocity=function() return zero end,
    GetMoveType=function() return MOVETYPE_VPHYSICS end,GetClass=function() return 'prop_physics' end}
local physics={valid=true,IsMotionEnabled=yes}
prop.GetPhysicsObject=function() return physics end
check(not A.Stable({Hit=true,Entity=prop}));physics.IsMotionEnabled=no
check(A.Stable({Hit=true,Entity=prop}))
run('PlayerSpawn',p);check(not A.owners[p])
room();p=spawn();A.Apply(p);shift(p,-X);s=A.owners[p]
local other=spawn();A.Apply(other)
shift(other,-Z)
check(s.up:Dot(-X)>.99 and A.owners[other].up:Dot(-Z)>.99)
local q={};A.Snapshot(other,q)
A.Remove(other);A.Rewind(other,q)
check(not A.owners[other] and other.hi.z==72,'rewind leaked gravity')
A.Apply(other)
local parts={}
for i=0,2 do
    local b={pos=p.pos+Z*(36+i),valid=true,IsMotionEnabled=yes,IsGravityEnabled=yes}
    function b:GetMass() return 5+i end
    function b:GetPos() return self.pos end
    function b:SetPos(v) self.pos=v end
    function b:ApplyForceCenter(v) self.impulse=v end
    parts[i]=b
end
local rag={valid=true,GetPhysicsObjectCount=function() return 3 end,GetPhysicsObjectNum=function(_,i) return parts[i] end}
run('Ragdoll_Create',p,rag)
check(parts[0].pos:Distance(p.pos-X*36)<.01)
p.FakeRagdoll=rag;run('Fake',p,rag);tick(p)
for i=0,2 do
    local dv=parts[i].impulse/(dt*parts[i]:GetMass())-Z*600
    check(dv:Distance(X*600)<.01,'wrong centre impulse')
end
check(hg.GetUpPos(other,zero)==123)
local get=hg.GetUpPos(p,parts[0].pos)
check(get and close(get.x,139.75),'local getup')
run('Fake Up',p);p.FakeRagdoll=nil
OverrideSpawn=true;run('PlayerSpawn',p);OverrideSpawn=nil
check(hg.GetUpPos==getUp and A.owners[p]==s)
p.FakeRagdoll=rag;run('Fake',p,rag);p.live=false;run('PlayerDeath',p)
local prior=parts[0].impulse
tick(other);check(parts[0].impulse==prior,'corpse still receiving impulses')
check(not A.owners[p] and A.owners[other] and hg.GetUpPos==getUp)
run('PlayerDisconnected',other);check(not next(A.owners) and not next(hooks.Tick))
room();p=spawn();A.Apply(p);s=A.owners[p]
intent(p);tick(p);A.Remove(p);check(not A.owners[p] and close(p.hi.z,72))
room();p=spawn();A.Apply(p);s=A.owners[p];intent(p)
planes[3]={-X,-56}
for i=1,55 do tick(p) end
check(not s.active and s.reason=='interrupted','dynamic obstruction')
room();p=spawn();A.Apply(p);s=A.owners[p]
intent(p)
check(#packets.other<#packets.bz_axis_state,'private path leaked')
local server=A.owners
A.owners={}
SERVER=false;CLIENT=true
local key=false
input={GetKeyName=function() return 'h' end,IsKeyDown=function() return key end}
gui={IsGameUIVisible=no,IsConsoleVisible=no};vgui={CursorVisible=no,GetKeyboardFocus=no}
system={HasFocus=yes}
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
BZ.L=function(k) return k end
LocalPlayer=function() return p end;GetViewEntity=LocalPlayer
function EyeAngles() return p:EyeAngles() end
include('bizarre/cl_axis.lua')
play('bz_axis_state',p)
local client=A.owners[p]
check(client.turn and client.turn.to:Distance(s.turn.to)<.001)
for i=0,20 do
    local t=s.turn.start+i*s.turn.travel/20
    check(A.Path(s.turn,t):Distance(A.Path(client.turn,t))<.001,'prediction parameters')
end
-- Replay the very same predicted command from a prior origin.
local first=client.turn.start
local saved=client.turn
now=first+4*dt
tick(p)
local one=p.pos
p.pos=zero;p.vel=zero;now=first+4*dt;tick(p)
check(one:Distance(p.pos)<.0001,'non-repeatable prediction')
now=first+saved.travel-dt*.3;p.pos=saved.target+saved.to*.25
tick(p)
check(client.turn==saved,'prediction discarded unacknowledged turn')
p.pos=zero;p.eye=Z*64;p.vel=zero;now=first
-- A Z-City camera hook should preserve the sight origin and weapon FOV.
local function frame(press,elapsed)
    now=now+elapsed;key=press;run('Think')
end
client.turn=nil;client.up=-Z;client.camera=-Z;client.next=0
local mouse={angle=ang(X,-Z),x=50,y=-50}
run('HG.InputMouseApply',mouse)
local aim=mouse.angle:Forward()
check(mouse.override_angle and aim.z<0 and aim.y>0,'inverted ceiling controls')
local view={origin=p:EyePos()+X*4,angles=ang(X,-Z),fov=46}
run('PostHGCalcView',p,view)
check(close(view.fov,46) and close(view.origin.x,4),'overwrote weapon ADS')
local drawCalls=0
local function drawn() drawCalls=drawCalls+1 end
render={SetColorMaterial=noop,DrawQuad=drawn,DrawLine=drawn,SetMaterial=noop,DrawSprite=drawn}
function Material() return {IsError=no} end
function EyePos() return p:EyePos() end
sound={Play=noop}
play('bz_axis_effect',p)
run('PostDrawTranslucentRenderables',false,false,false)
check(drawCalls>80,'shift geometry missing')
now=now+1;run('Think')
check(not hooks.Think['BZ.Axis.FX'],'expired effect hook')
packets.bz_axis_intent=nil
frame(true,0);frame(false,.06);frame(true,.11);frame(false,.04)
check(packets.bz_axis_intent[1]==true,'double H')
packets.bz_axis_intent=nil
frame(true,.8);frame(false,.06);check(not packets.bz_axis_intent)
frame(false,.23);check(packets.bz_axis_intent[1]==false,'tap H')
packets.bz_axis_intent=nil
frame(true,.5);frame(true,.37)
check(client.preview and not packets.bz_axis_intent,'hold H')
frame(false,.05);check(not client.preview and packets.bz_axis_intent[1]==false)
-- Execute both localized HUD layouts. These assertions check geometry
-- bounds, not glyph rasterization, Source anti-aliasing or a live camera.
local width,height,captions=0,0,{}
ScrH=function() return height end;ScrW=function() return width end
local function point(x,y) assert(x>=0 and x<=width and y>=0 and y<=height,'HUD outside screen') end
surface={CreateFont=noop,SetDrawColor=noop,DrawPoly=function(verts)
    for _,v in ipairs(verts) do point(v.x,v.y) end
end,DrawLine=function(x,y,u,v) point(x,y);point(u,v) end}
draw={NoTexture=noop}
TEXT_ALIGN_RIGHT=2;TEXT_ALIGN_LEFT=0;TEXT_ALIGN_CENTER=1
BZ.DrawLabel=function(w,str,font,x,y,c,align)
    point(x,y);point(x+(align==2 and -w or w),y);captions[str]=true
end
for _,lang in ipairs({'en','ru'}) do
    local words=include('bizarre/locale/'..lang..'.lua')
    BZ.L=function(key) return assert(words[key]) end
    for _,res in ipairs({{800,600},{1280,720},{1920,1080},{3440,1440}}) do
        width,height=res[1],res[2];run('OnScreenSizeChanged')
        for _,normal in ipairs({Z,-X,-Z,n}) do
            client.up=normal;p:AddFlags(FL_ONGROUND);run('HUDPaint')
        end
        client.block=now+1;run('HUDPaint');client.block=nil
        for _,key in ipairs({'ground','wall','ceiling','slope','blocked'}) do
            check(captions[words['axis.'..key]],'missing HUD caption '..key)
        end
        captions={}
    end
end
A.Reset()
check(not next(A.owners))
A.owners=server;SERVER=true;CLIENT=false
run('ZB_EndRound')
check(not next(A.owners) and not next(hooks.Tick))
local function contract(env,path,anchors)
    local root=os.getenv(env)
    if not root then return end
    local f=assert(io.open(root..path));local source=f:read('*a'); f:close()
    for _,anchor in ipairs(anchors) do
        check(source:find(anchor,1,true),path..' changed: '..anchor)
    end
end
local z='BZ_ZCITY_FULL_ROOT'
contract(z,'/lua/homigrad/fake/sv_tier_0.lua',{'function hg.GetUpPos(', 'hg.GetUpPos(ply, posit',
    'hook_Run("Fake Up", ply, ragdoll)','hook_Run("Fake", ply, ragdoll','hook_Run("Ragdoll_Create", ply, ragdoll)',
    'OverrideSpawn = true','vector_up * 36'})
contract(z,'/lua/homigrad/movement/sh_inertia.lua',{'mv:SetMaxSpeed(inertia_len)','mv:SetForwardSpeed(', 'ply:SetJumpPower('})
contract(z,'/lua/homigrad/organism/tier_1/modules/sv_stamina.lua',{'move:GetFinalJumpVelocity()', 'owner:OnGround()'})
contract(z,'/lua/homigrad/fake/cl_fake.lua',{'hook.Run("HG.InputMouseApply", tbl)','if not tbl.override_angle'})
contract(z,'/lua/homigrad/cl_camera.lua',{'hook_Run("PostHGCalcView", ply, view)','hook_Run("PostPostHGCalcView", ply, view)'})
contract(z,'/lua/weapons/homigrad_base/sh_bullet.lua',{'self:WorldModel_Transform(true)','self:GetTrace(true)'})
contract(z,'/lua/weapons/homigrad_base/sv_worldmodel.lua',{'owner:GetAimVector():Angle()','owner:EyeAngles()[3]'})
contract(z,'/lua/weapons/homigrad_base/sh_spray.lua',{'sprayAng:RotateAroundAxis(angle_zero:Forward(), eyeang.roll)'})
contract('BZ_WFA_ROOT','/weapons/weapon_aa12.lua',{'SWEP.Base = "homigrad_base"'})
print(('OFF AXIS: %d checks, %d simulated traces. GMod not launched.'):format(checks,traces))
