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
function IsFirstTimePredicted() return true end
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
IN_SPEED=512;IN_WALK=1024;KEY_H=18;KEY_O=25;KEY_LAST=159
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
function RecipientFilter() return {AddPVS=noop,AddPAS=noop,AddPlayer=noop} end
IN_FORWARD=16;IN_BACK=32;IN_MOVELEFT=64;IN_MOVERIGHT=128
FL_DUCKING=1; FL_ONGROUND=2; IN_DUCK=4; IN_JUMP=8; MOVETYPE_NOCLIP=8;MOVETYPE_LADDER=9;MOVETYPE_WALK=2; MOVETYPE_VPHYSICS=6
local P={IsPlayer=yes,InVehicle=no,IsFrozen=no,GetGravity=function() return 1 end,
    WaterLevel=function() return 0 end,GetMoveType=function() return MOVETYPE_WALK end,SetRenderAngles=noop,
    GetWalkSpeed=function() return 130 end,GetMaxSpeed=function() return 175 end,GetRunSpeed=function() return 230 end,
    SetGroundEntity=noop,GetJumpPower=function() return 200 end,GetStepSize=function() return 18 end,EmitSound=noop,
    SetCollisionBounds=noop,SetPoseParameter=noop,SetPlaybackRate=noop,IsBot=no}
function P:KeyDown(k) return self.keys and self.keys[k] or false end
function P:GetNW2Var() return self.forced end
function P:GetNWString(k,d) return self.custom or d end
function hg.KeyDown(p,k) return p.keydown and p.keydown[k] end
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
local function dormant()
    for _,event in ipairs({'StartCommand','Move','PlayerPostThink','CalcMainActivity','UpdateAnimation','Ragdoll_Create',
        'PreRender','PostRender','PrePlayerDraw','HUDPaint','CreateMove','PostHGCalcView','PostPostHGCalcView'}) do
        check(not (hooks[event] or {})['BZ.Axis'],'idle '..event)
    end
end
dormant()
local A=BZ.Axis
local function intent(p)
    start('bz_axis_intent')
    rx.bz_axis_intent(0,p)
end
local function tick(p)
    now=now+dt
    run('Tick')
    mv.x,mv.v=p.pos,p.vel
    if A.Move(p,mv) then p.pos,p.vel=mv.x,mv.v end
end
local function tunnel(size,faces)
    planes={}
    for i=0,faces-1 do
        local a=math.pi*2*i/faces
        local n=V(-math.sin(a),0,math.cos(a))
        planes[#planes+1]={n,size*n.z-size}
    end
end
-- Convex solid instead of a room. Ray vs expanded slab intersection.
local function building(low,high)
    local function slab(q)
        traces=traces+1
        local h=q.maxs or zero
        local l,u=low-h,high+h
        local t,leave=-math.huge,math.huge
        local normal
        local tr={Fraction=1,HitPos=q.endpos,HitNormal=zero,Hit=false}
        for i,k in ipairs({X,Y,Z}) do
            local d=(q.endpos-q.start)[i]
            local start=q.start[i]
            if math.abs(d)<.000001 then
                if start<l[i] or start>u[i] then return tr end
            else
                local a,b=(l[i]-start)/d,(u[i]-start)/d
                local n=-k
                if a>b then a,b=b,a;n=k end
                if a>t then t=a; normal=n end
                leave=math.min(leave,b)
            end
        end
        if t>=leave or t>1 or leave<0 then return tr end
        return {HitWorld=true,Hit=true,HitNormal=normal,Entity=world,StartSolid=t<0,
            HitPos=q.start+(q.endpos-q.start)*math.max(t,0),Fraction=math.max(t,0)}
    end
    util.TraceLine=slab;util.TraceHull=slab
end
local function drive(p,s,axis)
    local tangent=axis:Cross(A.Up(s,now))
    if mv[IN_BACK] then mv.face=-tangent
    elseif mv[IN_MOVERIGHT] then mv.face=axis
    elseif mv[IN_MOVELEFT] then mv.face=-axis
    else mv.face=tangent end
    p.aim=mv.face
    tick(p)
end
local function moving(key,speed)
    for _,k in ipairs({IN_FORWARD,IN_BACK,IN_MOVERIGHT,IN_MOVELEFT}) do mv[k]=key==k end
    mv.forward=key==IN_FORWARD and speed or key==IN_BACK and -speed or 0
    mv.side=key==IN_MOVERIGHT and speed or key==IN_MOVELEFT and -speed or 0
    mv.speed=speed or 150
end
local function loop(label,key,speed,faces,sign)
    local p=spawn();p.pos=Z*1
    check(A.Apply(p) and not A.Apply(p))
    local s=A.owners[p]
    local log=traces
    tick(p);check(traces==log and not s.active,'inactive traces')
    intent(p);check(s.active and not s.turn)
    moving(key,speed)
    local angle,prev,count,peak=0,Z,0,0
    local samples,sum,sum2,travel,travel2=0,0,0,0,0
    for i=1,math.ceil(1400/speed/dt) do
        local lastCount=traces
        local old=p.pos
        drive(p,s,Y)
        peak=math.max(peak,traces-lastCount)
        local n=A.Up(s,now)
        local delta=math.deg(math.atan2(sign*prev:Cross(n).y,prev:Dot(n)))
        if label=='tube 66 24' and i>32 then
            local d=p.pos:Distance(old)
            samples=samples+1
            sum=sum+delta;sum2=sum2+delta*delta
            travel=travel+d;travel2=travel2+d*d
            assert(math.abs(p.vel:Length()-speed)<.01,'momentum lost in continuous arc')
        end
        if not s.active or delta<-.02 or delta>32 or p.vel:Length()>speed+.01 or old:Distance(p.pos)>26 then
            error(('%s tick %d speed %.2f angle %.1f progress %.1f step %.1f reason %s'):format(
                label,i,p.vel:Length(),delta,angle,old:Distance(p.pos),s.reason or '-'))
        end
        if (faces>4 or not s.turn) and n:Dot(Z)>.96 and angle+delta>359.99 then count=i;break end
        angle=angle+delta;prev=n
    end
    check(count>0,label..' unfinished at '..angle..' transitions '..tostring(s.transitions)..' reason '..tostring(s.reason))
    if label=='tube 66 24' then
        check(samples>150 and sum2/samples-(sum/samples)^2<.2^2,'uneven angular speed')
        check(travel2/samples-(travel/samples)^2<.2^2,'uneven distance between steps')
    end
    check(peak<=32 and (traces-log)/count<10,label..' trace budget '..peak..' / '..(traces-log)/count)
    check(s.transitions>=faces*.50 and p:OnGround() and p.vel:Length()>speed*.8,label..' contact '..s.transitions..' '..p.vel:Length()..' '..tostring(p:OnGround()))
    check(A.Fits(s,p.pos,A.Up(s,now),false),label..' hull')
    check((s.steps or 0)>0,'no steps on route')
    A.Remove(p)
end
for _,hz in ipairs({33,66,100}) do
    dt=1/hz
    room()
    for _,key in ipairs({IN_FORWARD,IN_BACK,IN_MOVERIGHT,IN_MOVELEFT}) do
        loop('room '..hz..' '..key,key,150,4,-1)
    end
    loop('sprint '..hz,IN_FORWARD,260,4,-1)
    for _,faces in ipairs({12,24,36,48}) do
        tunnel(156,faces)
        loop('tube '..hz..' '..faces,IN_FORWARD,150,faces,-1)
    end
    building(V(-100,-100,-170),V(100,100,0))
    loop('block '..hz,IN_FORWARD,150,4,1)
    util.TraceLine=trace;util.TraceHull=trace
end
-- Longer geometry matrix for release runs. The speed, tick interval and
-- number of faces are varied independently within each group.
if os.getenv('BZ_AXIS_STRESS')=='1' then
    local samples=0
    for _,hz in ipairs({33,66,100}) do
        dt=1/hz
        for _,group in ipairs({{{8,12,16,24,32,36,48},{90,180,270}},{{10,14,15,18,20,28,40},{125,230,320}}}) do
            for _,faces in ipairs(group[1]) do
                for _,speed in ipairs(group[2]) do
                    tunnel(156,faces)
                    loop('sweep '..hz..' '..faces..' '..speed,IN_FORWARD,speed,faces,-1)
                    samples=samples+1
                end
            end
        end
    end
    print('OFF AXIS: '..samples..' tube combinations')
    -- Ten minutes without resetting orientation, counters or the clock.
    dt=1/66
    tunnel(156,24)
    local runner=spawn(); runner.pos=Z
    A.Apply(runner); intent(runner); moving(IN_FORWARD,180)
    local st=A.owners[runner]
    local base=traces
    for i=1,39600 do
        drive(runner,st,Y)
        assert(st.active and not st.lastStop,'continuous session stopped at '..i)
    end
    local count=traces-base
    check(st.transitions>2000 and st.steps>800 and count<396000,'long session stalled or exceeded trace budget')
    print(('OFF AXIS: 600 s, %d transitions, %d steps, %.2f traces/tick'):format(st.transitions,st.steps,count/39600))
    A.Remove(runner)
end
dt=1/66
room();moving()
-- Put an already active walker on a specified plane for isolated tests.
local function place(p,n,distance)
    local s=A.owners[p]
    if not s.active then intent(p) end
    assert(s.active)
    A.Forget(s);s.up=n;s.turn=nil
    p.pos=-n*((distance or 140)-.25)+(math.abs(n.z)<.7 and Z*70 or zero)
    p.vel=zero;p.aim=A.Flat(X,n);p:AddFlags(FL_ONGROUND)
    mv.face=p.aim
    A.Hull(s,n,false)
    tick(p)
    return s
end
local function finish(p)
    local s=A.owners[p]
    for _=1,160 do
        if not s.turn then return end
        tick(p)
    end
    error('turn did not finish')
end
local p=spawn()
A.Apply(p)
local s=place(p,-X)
ACT_MP_JUMP=11;ACT_MP_CROUCHWALK=12;ACT_MP_CROUCH_IDLE=13
ACT_MP_STAND_IDLE=14;ACT_MP_RUN=15;ACT_MP_WALK=16
local pose={}
function P:SetPoseParameter(key,x) pose[key]=x end
function P:SetPlaybackRate(x) self.playback=x end
function P:SetRenderAngles(a) self.render=a end
p.aim=Z
check(run('CalcMainActivity',p,zero)==ACT_MP_STAND_IDLE)
check(run('CalcMainActivity',p,Z*95)==ACT_MP_WALK and close(pose.move_x,1),'wall walk pose')
check(run('CalcMainActivity',p,Z*190)==ACT_MP_WALK and p.render:Up():Dot(-X)>.99,'ordinary vertical walk')
check(run('TranslateActivity',p,ACT_MP_RUN)==ACT_MP_WALK,'native false run')
check(run('TranslateActivity',p,ACT_MP_STAND_IDLE)==ACT_MP_WALK,'native vertical idle')
check(run('TranslateActivity',p,ACT_MP_WALK)==nil,'unchanged walk translation')
p.keys={[IN_SPEED]=true,[IN_FORWARD]=true}
check(run('CalcMainActivity',p,Z*190)==ACT_MP_RUN,'real sprint')
check(run('TranslateActivity',p,ACT_MP_WALK)==ACT_MP_RUN,'native sprint translation')
run('UpdateAnimation',p,Z*190,160)
check(close(p.playback,190/160),'wall run cycle')
p.vel=Z*190
run('UpdateAnimation',p,zero,0)
check(close(p.playback,190/160) and close(pose.move_x,1),'lost vertical speed')
p.vel=zero
check(run('CalcMainActivity',p,Z*136)==ACT_MP_RUN,'run hysteresis')
check(run('CalcMainActivity',p,Z*125)==ACT_MP_WALK,'stop running')
check(run('CalcMainActivity',p,Z*136)==ACT_MP_WALK,'walk hysteresis')
p.keys={[IN_WALK]=true,[IN_FORWARD]=true}
check(run('CalcMainActivity',p,Z*60)==ACT_MP_WALK and s.gait=='slow','slow walk')
run('UpdateAnimation',p,Z*60,120)
check(close(p.playback,.5),'slow walk playback')
do
    local bend=A.Turn(Z,-X,X,now)
    bend.curve=true;bend.angle=15;bend.duration=.2
    local st={turn=bend,hi=V(10,10,72)}
    check(close(A.StrideSpeed(st,X*150,Z,150),150+36*math.rad(15)/.2),'inside stride')
    bend.hold=now
    check(A.StrideSpeed(st,zero,Z,0)==0,'steps while stopped on arc')
end
p.keys={[IN_SPEED]=true,[IN_BACK]=true}
check(run('CalcMainActivity',p,-Z*190)==ACT_MP_WALK,'backwards sprint')
p.keys=nil;p.custom='hg_gesture'
check(not run('CalcMainActivity',p,Z*170) and not run('UpdateAnimation',p,Z*170,130),'HG custom sequence')
p.custom=nil;p.forced=62
check(not run('CalcMainActivity',p,Z*170),'native forced sequence')
check(run('TranslateActivity',p,ACT_MP_RUN)==nil,'forced translation')
p.forced=nil
check(close(p.hi.x,0) and close(p.lo.x,-72) and close(p.eye.x,-64))
mv.face=Z;mv.forward=120
local z0=p.pos.z
for i=1,8 do tick(p) end
check(p.pos.z>z0+10 and p.vel.z<=120.01,'wall walk')
mv.forward=0;mv[IN_DUCK]=true;tick(p)
check(run('CalcMainActivity',p,Z*40)==ACT_MP_CROUCHWALK)
check(p:Crouching() and close(p.eye.x,-38) and close(p.dl.x,-36))
mv[IN_DUCK]=false;tick(p)
check(not p:Crouching())
mv[IN_JUMP]=true;tick(p);mv[IN_JUMP]=false
check(not p:OnGround() and mv.jump.x==-200 and p.vel.x<0)
check(run('CalcMainActivity',p,p.vel)==ACT_MP_JUMP)
check(run('TranslateActivity',p,ACT_MP_RUN)==ACT_MP_JUMP,'jump translation')
local takeoff=p.vel.z
mv.speed=600;mv.forward=600;tick(p)
check(close(takeoff,p.vel.z),'world XY inertia accelerated the falling player')
mv.speed=150;mv.forward=0
for i=1,56 do tick(p) end
check(p:OnGround() and close(p.pos.x,139.75),'wall jump return')
-- Active while looking down a wall. A jump with tangent momentum,
-- no mid-air steps, return to that wall, then release at height.
mv.face=Y;moving(IN_FORWARD,100)
for i=1,7 do tick(p) end
local momentum=p.vel.y;moving()
mv[IN_JUMP]=true;tick(p);mv[IN_JUMP]=false
local oldsteps=s.steps
check(not p:OnGround() and p.vel.y>99 and p.vel.x<0 and close(p.vel.y,momentum))
-- Z-City can reduce the command limit mid-jump even with W held.
moving(IN_FORWARD,20)
for i=1,12 do tick(p) end
check(close(p.vel.y,momentum),'air command slowed an existing jump')
moving()
check(not p:OnGround() and s.steps==oldsteps,'step in midair')
check(close(p.vel.y,momentum),'wall jump lost momentum')
for i=1,44 do tick(p) end
intent(p);check(s.turn and s.turn.free);finish(p)
check(not s.active and p.vel.z<0 and A.Fits(s,p.pos,Z,false),'reset did not fall')
A.Remove(p)
-- The jump can reach the opposite wall in a 96u shaft (24u gap
-- between opposing standing hulls). No selection or second button.
room();planes[3]={-X,-48};planes[4]={X,-48}
p=spawn();A.Apply(p);s=place(p,-X,48)
mv[IN_JUMP]=true;tick(p);mv[IN_JUMP]=false
for _=1,65 do tick(p) end
check(s.active and s.up.x>.999 and p:OnGround() and close(p.pos.x,-47.75),'wall catch')
A.Remove(p)
-- No input, strafe, or held W with a lower cap. No early ground snap.
do
    for _,n in ipairs({Z,-X,-Z,(X+Z):GetNormalized()}) do
        local walker=spawn()
        room();A.Apply(walker);intent(walker)
        local st=A.owners[walker]
        planes={{n,0}}
        walker.pos=n*.25;walker.vel=Y*150;walker.aim=Y
        st.up=n;st.turn=nil;mv.face=Y
        moving(IN_FORWARD,30)
        mv[IN_JUMP]=true;tick(walker);mv[IN_JUMP]=false
        check(close(walker.vel:Dot(n),200) and close(walker.vel.y,150),'takeoff')
        moving(IN_MOVERIGHT,100)
        for _=1,7 do tick(walker) end
        check(close(walker.vel.y,150) and walker.vel:Dot(Y:Cross(n))>0,'air strafe')
        moving()
        for _=1,12 do tick(walker) end
        check(close(walker.vel.y,150) and not walker:OnGround(),'coast')
        walker.pos=n*1.4;walker.vel=Y*150-n*10
        tick(walker)
        check(not walker:OnGround() and walker.pos:Dot(n)>1,'latched before sweep')
        for _=1,6 do tick(walker) end
        check(walker:OnGround() and not st.detach,'missing support after landing')
        A.Remove(walker)
    end
end
-- A vanishing platform doesn't reset the gravity vector.
room();p=spawn();A.Apply(p);s=place(p,-X);planes[3]={-X,-400}
for _=1,5 do tick(p) end
check(s.up.x<-.999 and not p:OnGround() and p.vel.x>0)
A.Remove(p)
for _,h in ipairs({{HitSky=true},{HitTexture='TOOLS/TOOLSNODRAW'},{HitNoDraw=true}}) do
    h.Hit=true;h.HitWorld=true;check(not A.Stable(h))
end
for _,class in ipairs({'prop_door_rotating','weapon_frag','npc_zombie','prop_ragdoll','player','trigger_once'}) do
    check(not A.Stable({Hit=true,Entity={valid=true,GetClass=function() return class end}}))
end
local n=V(-.8,0,.6)
room();planes[3]={n,-80};p=spawn();A.Apply(p);intent(p);s=A.owners[p]
moving(IN_FORWARD,150)
for _=1,53 do drive(p,s,Y) end
moving()
check(s.active and s.up:Dot(n)>.999,'incline')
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
room();p=spawn();A.Apply(p);s=place(p,-Z,170)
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
intent(p);finish(p);A.Remove(p)
room();planes[3]={-X,-32};planes[4]={X,-32}
p=spawn();A.Apply(p);s=A.owners[p]
intent(p)
moving(IN_FORWARD,150)
for i=1,35 do drive(p,s,Y) end
check(not s.turn and s.up==Z and A.Fits(s,p.pos,Z,false),'insufficient headroom')
moving();p.vel=zero;planes[2]={-Z,-43};tick(p)
check(p:Crouching() and A.Fits(s,p.pos,Z,true),'narrow duck fit')
planes[2]={-Z,-170};tick(p);check(not p:Crouching(),'headroom restored')
moving()
local prop={valid=true,GetParent=no,IsSolid=yes,GetNoDraw=no,GetVelocity=function() return zero end,
    GetMoveType=function() return MOVETYPE_VPHYSICS end,GetClass=function() return 'prop_physics' end}
local physics={valid=true,IsMotionEnabled=yes}
prop.GetPhysicsObject=function() return physics end
check(not A.Stable({Hit=true,Entity=prop}));physics.IsMotionEnabled=no
check(A.Stable({Hit=true,Entity=prop}))
run('PlayerSpawn',p);check(not A.owners[p])
room();p=spawn();A.Apply(p);place(p,-X);s=A.owners[p]
local other=spawn();A.Apply(other)
place(other,-Z,170)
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
local rag={valid=true,LookupBone=noop,GetPhysicsObjectCount=function() return 3 end,GetPhysicsObjectNum=function(_,i) return parts[i] end}
run('Ragdoll_Create',p,rag)
check(parts[0].pos:Distance(p.pos-X*36)<.01)
p.FakeRagdoll=rag;run('Fake',p,rag);tick(p)
for i=0,2 do
    local dv=parts[i].impulse/(dt*parts[i]:GetMass())-Z*600
    check(dv:Distance(X*600)<.01,'wrong centre impulse')
end
check(hg.GetUpPos(other,zero)==123)
do
    p.organism={stamina={subadd=3},canmove=true}
    p.keys={[IN_FORWARD]=true}
    rag.ConsLH={valid=true,Ent2=world}
    rag.ConsRH={valid=true,Ent2=world}
    rag.staminaRightModifyer=1.5
    A.RagTick(s)
    check(rag.staminaRightModifyer==0 and rag.staminaLeftModifyer==0 and p.organism.stamina.subadd==3)
    rag.ConsLH={valid=true,Ent2=other,choking=other}
    rag.staminaLeftModifyer=1.7
    A.RagTick(s)
    check(rag.staminaLeftModifyer==1.7 and rag.staminaRightModifyer==0,'other physical effort preserved')
    rag.ConsLH={valid=true,Ent2=world}
    rag.staminaLeftModifyer=2.5
    A.RagTick(s)
    p.organism.otrub=true
    A.RagTick(s)
    check(rag.staminaRightModifyer==1.5 and rag.staminaLeftModifyer==2.5,'grip replaced while crawling')
    p.organism.otrub=false
    A.RagTick(s)
    p.keys=nil
end
local get=hg.GetUpPos(p,parts[0].pos)
check(get and close(get.x,139.75),'local getup')
run('Fake Up',p);p.FakeRagdoll=nil
OverrideSpawn=true;run('PlayerSpawn',p);OverrideSpawn=nil
check(hg.GetUpPos==getUp and A.owners[p]==s)
check(not s.staminaLeftModifyer and not s.staminaRightModifyer and rag.staminaLeftModifyer==2.5,'wall crawl cost restored')
p.GetMoveType=function() return MOVETYPE_NOCLIP end
p.FakeRagdollOld=rag
tick(p)
check(s.active and s.up.x<-.999,'get-up noclip suppressed gravity')
p.GetMoveType=nil;p.FakeRagdollOld=nil
-- Unconscious ceiling ragdoll and a simulated get-up, without resurrection.
place(p,-Z,170)
for i=0,2 do parts[i].pos=p.pos+Z*(36+i) end
p.organism={otrub=true};run('Ragdoll_Create',p,rag)
p.FakeRagdoll=rag;run('Fake',p,rag);tick(p)
check(parts[0].impulse:Distance(Z*1200*dt*5)<.001 and p.organism.otrub,'ceiling force')
parts[1].IsGravityEnabled=no;parts[1].impulse=nil
tick(p);check(not parts[1].impulse,'gravity disabled by another system')
p.organism.otrub=false
local up=hg.GetUpPos(p,parts[0].pos)
check(up and close(up.z,169.75),'ceiling getup')
run('Fake Up',p);p.FakeRagdoll=nil
p:SetHull(V(-10,-10,0),V(10,10,72));tick(p)
check(p.lo.z==-72 and p:Alive(),'technical spawn overwrote hull')
p.FakeRagdoll=rag;run('Fake',p,rag);p.live=false;run('PlayerDeath',p)
local prior=parts[0].impulse
tick(other);check(parts[0].impulse==prior,'corpse still receiving impulses')
check(not A.owners[p] and A.owners[other] and hg.GetUpPos==getUp)
run('PlayerDisconnected',other);check(not next(A.owners) and not next(hooks.Tick))
room();p=spawn();A.Apply(p);s=A.owners[p]
intent(p);tick(p);A.Remove(p);check(not A.owners[p] and close(p.hi.z,72))
-- Pause on a convex lip without creeping, then back out using S. A
-- diagonal approach also has to preserve the velocity along the seam.
building(V(-100,-100,-170),V(100,100,0))
p=spawn();A.Apply(p);intent(p);s=A.owners[p]
moving(IN_FORWARD,90)
for i=1,130 do
    drive(p,s,Y)
    if s.turn and A.Phase(s.turn,now)>.38 then break end
end
check(s.turn and s.turn.outer,'missed convex edge')
moving()
local holdPos=p.pos
for _=1,80 do tick(p) end
check(s.turn and s.turn.hold and p.pos:Distance(holdPos)<.001 and p.vel:Length()<.01,'drifting after stop')
moving(IN_BACK,90)
for _=1,42 do mv.face=Y:Cross(A.Up(s,now));tick(p) end
check(not s.turn and s.up.z>.999 and p.vel.x<0 and p.pos.x<90,'back out of wrap')
A.Remove(p)
util.TraceLine=trace;util.TraceHull=trace
room();p=spawn();A.Apply(p);intent(p);s=A.owners[p]
moving(IN_FORWARD,190)
for _=1,62 do
    mv.face=(Y:Cross(A.Up(s,now))+Y*.3):GetNormalized()
    tick(p)
end
check(s.active and s.up.x<-.999 and p.vel.y>45 and p.vel:Length()<=190.001,'diagonal')
A.Remove(p);moving()
-- Walk around an upright column as well as over a roof.
building(V(-92,-92,-160),V(92,92,160))
p=spawn();A.Apply(p);s=place(p,X,-92)
moving(IN_FORWARD,180)
local passed=0
for _=1,450 do
    local prev=A.Up(s,now)
    drive(p,s,Z)
    local n=A.Up(s,now)
    passed=passed+math.deg(math.atan2(prev:Cross(n).z,prev:Dot(n)))
    if passed>=359.99 then break end
end
check(s.active and passed>=359.99 and math.abs(p.pos.z-70)<.01,'column orbit')
A.Remove(p)
util.TraceLine=trace;util.TraceHull=trace;moving()
-- Only genuine grounded motion should dispatch a native step. Test the
-- sound-script lookup, left/right variants and a failed lookup fallback.
room();planes[5]={-Y,-320};p=spawn();A.Apply(p);s=place(p,-X)
local paths={}
util.GetSurfaceData=function(id)
    assert(id==44)
    return {stepLeftSound='WoodLeft',stepRightSound='WoodRight'}
end
sound={GetProperties=function(name) return {sound={'player/footsteps/'..name..'.wav'}} end}
util.TraceLine=function(q) local tr=trace(q); tr.SurfaceProps=44;return tr end
hook.Add('PlayerFootstep','test',function(who,pos,foot,path,volume)
    assert(who==p and close(pos.x,140) and foot==#paths%2 and volume>0)
    paths[#paths+1]=path
end)
mv.face=Y;moving(IN_FORWARD,150)
for _=1,49 do tick(p) end
check(#paths==2 and paths[1]:find('WoodLeft') and paths[2]:find('WoodRight'),'step sequence')
moving();for _=1,45 do tick(p) end
check(#paths==2,'resting step')
s.stride=100;mv.v=-X*200;A.Step(s,mv,dt)
check(#paths==2,'normal velocity caused step')
p.lastStepTime=now+1
s.stride=100;mv.v=Y*75;A.Step(s,mv,dt)
check(#paths==2,'ignored native step cooldown')
p.lastStepTime=nil
hook.Remove('PlayerFootstep','test');util.TraceLine=trace
local fallback
hook.Add('PlayerFootstep','test',function(_,_,_,path) fallback=path end)
s.stride=100;mv.v=Y*75;mv.x=p.pos;A.Step(s,mv,dt)
check(fallback and fallback:find('player/footsteps/'),'missing step script')
hook.Remove('PlayerFootstep','test');A.Remove(p)
local grant,standby
local function firstTurn()
    room()
    local pl=spawn();A.Apply(pl);standby=packets.bz_axis_state;intent(pl)
    grant=packets.bz_axis_state
    local state=A.owners[pl]
    moving(IN_FORWARD,150)
    for _=1,60 do
        drive(pl,state,Y)
        if state.turn then
            check(state.turn.duration>=.18 and state.turn.duration<=.28)
            return pl,state
        end
    end
    error('no wall transition')
end
p,s=firstTurn()
for _=1,4 do drive(p,s,Y) end
local edgeNormal=A.Up(s,now)
mv[IN_JUMP]=true;tick(p);mv[IN_JUMP]=false
check(not s.turn and not p:OnGround() and close(mv.jump:Dot(edgeNormal),200),'jump at a seam')
A.Remove(p)
p,s=firstTurn()
s.turn.anchor={Hit=true,Entity={valid=false}}
tick(p)
check(s.active and not s.turn and s.event=='lost support' and not s.lastStop,'vanishing anchor')
A.Remove(p)
p,s=firstTurn()
planes[3]={-X,-108}
for _=1,8 do tick(p) end
check(s.active and not s.turn and s.event=='sweep obstructed','blocked turn lost ability')
check(A.Fits(s,p.pos,s.up,s.duck),'blocked turn entered solid')
planes[3]={-X,-10}
p.vel=zero
tick(p)
check(not s.active and A.owners[p]==s and s.lastStop=='emergency: occupied hull','trapped hull recovery')
room()
p.pos=zero
now=now+1;intent(p)
check(s.active and not s.debug,'re-enable after emergency')
p.GetMoveType=function() return MOVETYPE_NOCLIP end
tick(p)
check(not s.active and s.lastStop=='noclip','real noclip bypassed')
p.GetMoveType=nil
now=now+1;intent(p)
p.WaterLevel=function() return 2 end
tick(p)
check(not s.active and s.lastStop=='submerged','water stop')
p.WaterLevel=nil
do
    local oldPrint=print
    local line
    p.IsAdmin=no;p.PrintMessage=noop
    cmd.bz_axis_debug(p,nil,{'1'})
    check(not s.debug,'non-admin debug')
    p.IsAdmin=yes
    cmd.bz_axis_debug(p,nil,{'1'})
    print=function(msg) line=msg end
    now=now+1;intent(p)
    check(s.debug and s.lastStop=='submerged','stop lost on activation')
    BZ.Suppressed=yes
    tick(p);BZ.Suppressed=no
    print=oldPrint
    check(not s.active and line:find('FINAL REQUIEM',1,true),'missing stop log')
    cmd.bz_axis_debug(p,nil,{'0'})
    check(not s.debug,'log still running')
    p.IsAdmin=nil;p.PrintMessage=nil
end
A.Remove(p)
check(A.Apply(p) and not A.owners[p].active and not A.owners[p].lastStop,'grant leaked old state')
A.Remove(p)
-- Exercise the diagnostic's masks, orientation, hit group reporting and
-- ownership only. These synthetic boxes are not Source studio hitboxes.
do
    HITGROUP_GENERIC,HITGROUP_HEAD,HITGROUP_CHEST,HITGROUP_STOMACH=0,1,2,3
    HITGROUP_LEFTARM,HITGROUP_RIGHTARM,HITGROUP_LEFTLEG,HITGROUP_RIGHTLEG=4,5,6,7
    MASK_SHOT=117;MASK_SHOT_HULL=118
    local oldLine,oldHull=util.TraceLine,util.TraceHull
    local subject=spawn()
    A.Apply(subject)
    local st=A.owners[subject]
    st.active=true
    subject.aim=Y
    local heights={68,50,40,45,46,18,19}
    local line,occluded,rag,mismatch
    subject.PrintMessage=function(_,_,msg) line=msg end
    subject.IsAdmin=no
    cmd.bz_axis_probe(subject,nil,{})
    check(not line,'probe permission')
    subject.IsAdmin=yes
    subject.SetCollisionBounds=function(self,lo,hi) self.mins=lo;self.maxs=hi end
    subject.GetCollisionBounds=function(self) return self.mins,self.maxs end
    BZ.Body=function(who) return who.FakeRagdoll or who end
    LocalToWorld=function(pos,_,base) return base+pos end
    subject.GetHitBoxCount=function() return 7 end
    subject.GetHitBoxBone=function(_,i) return i+1 end
    subject.GetHitBoxHitGroup=subject.GetHitBoxBone
    subject.GetHitBoxBounds=function() return -X,X end
    subject.LookupBone=function(_,name) return name:find('Head1') and 1 or 3 end
    subject.IsRagdoll=function(self) return self==rag end
    subject.GetBoneMatrix=function(self,k)
        local center=self.pos+self.render:Up()*heights[k]
        return {GetAngles=Angle,GetTranslation=function() return center end}
    end
    util.TraceLine=function(q)
        assert(q.mask==MASK_SHOT)
        if occluded then return {Entity=world,Hit=true} end
        local body=BZ.Body(subject)
        local n=body==subject and A.Up(st,now) or X
        for g,h in ipairs(heights) do
            if (q.endpos-body.pos):Distance(n*h)<.01 then
                return {Hit=true,Entity=body,HitGroup=mismatch or g}
            end
        end
        return {Hit=false}
    end
    util.TraceHull=function(q)
        assert(q.mask==MASK_SHOT_HULL and q.maxs.x==3)
        return {Entity=BZ.Body(subject),Hit=true}
    end
    for _,up in ipairs({Z,-X,-Z,(X+Z):GetNormalized(),'turn','air'}) do
        st.up=isvector(up) and up or -X
        st.turn=up=='turn' and A.Turn(Z,-X,X,now-.1) or nil
        if up=='air' then subject:RemoveFlags(FL_ONGROUND) end
        A.Hull(st,A.Up(st,now),false)
        -- Stale upright broad phase with an unchanged movement hull.
        subject.mins=st.lo; subject.maxs=st.hi
        run('PlayerPostThink',subject)
        check(subject.mins:Distance(st.boxMin)<.001 and subject.maxs:Distance(st.boxMax)<.001,'shot bounds after posture reset')
        cmd.bz_axis_probe(subject,nil,{})
        local _,count=line:gsub('=hit','')
        check(count==8 and line:find('spine/up=0.0',1,true),'probe routing '..line)
        check(run('EntityTakeDamage',subject,{})==nil,'damage interception')
    end
    subject.render=ang(Y,Z)
    cmd.bz_axis_probe(subject,nil,{})
    check(line:find('axisError=90.0deg',1,true),'upside mismatch invisible to diagnostics')
    run('PlayerPostThink',subject)
    occluded=true;cmd.bz_axis_probe(subject,nil,{})
    check(line:find('head=blocked',1,true),'cover not reported')
    occluded=false;mismatch=2;cmd.bz_axis_probe(subject,nil,{})
    check(line:find('head=group-2',1,true),'wrong hit group not reported')
    mismatch=nil
    rag=setmetatable({valid=true,pos=X*100,render=ang(Y,X)},{__index=subject})
    subject.FakeRagdoll=rag
    cmd.bz_axis_probe(subject,nil,{})
    check(line:find('ragdoll') and line:find('head=hit'),'fake probe')
    rag.GetHitBoxCount=function() return 0 end
    cmd.bz_axis_probe(subject,nil,{})
    check(line:find('head=n/a',1,true),'absent boxes')
    subject.FakeRagdoll=nil
    util.TraceLine,util.TraceHull=oldLine,oldHull
    A.Remove(subject)
    BZ.Body=nil;LocalToWorld=nil
end
-- Capture real public packets for a chain of adjacent curved rotations.
local series={startTime=now}
do
    local walker=spawn()
    local st=A.New(walker)
    st.active=true
    for i=1,10 do
        local to=A.Rotate(st.up,-Y,math.rad(15))
        local r=A.Turn(st.up,to,X,now+(i-1)*.08)
        r.curve=true;r.duration=.08;r.origin=zero;r.contact=zero;r.carry=X*150
        r.drift=zero;r.exit=Y;r.forward=X;r.height=36;r.radius=45
        st.turn=r
        A.Sync(st)
        series[i]=packets.other
        st.up=to
    end
end
p,s=firstTurn()
check(#packets.other<#packets.bz_axis_state,'private path leaked')
local turnPacket=packets.bz_axis_state
rx.bz_axis_verify(0,p)
local forced=packets.bz_axis_state
packets.bz_axis_state=turnPacket
local contactPacket=packets.bz_axis_effect
local late,viewer=spawn(),spawn()
late.SetNW2Bool=function(self,k,v) self.marker=v end
late.GetNW2Bool=function(self) return self.marker end
A.Apply(late)
local st=place(late,-Z)
A.Sync(st)
check(late.marker,'missing late observer marker')
packets.bz_axis_effect=contactPacket
packets.bz_axis_state=turnPacket
local server=A.owners
A.owners={}
SERVER=false;CLIENT=true
local key,binding=false,nil
local custom=KEY_H
local saved={}
cookie={GetString=function(k) return saved[k] end,Set=function(k,v) saved[k]=v end}
CreateClientConVar=function(name,default,save)
    assert(name=='bz_axis_key' and default==tostring(KEY_O) and save)
    return {GetString=function() return tostring(custom) end,SetInt=function(_,x) custom=x end}
end
input={GetKeyName=function(k) return k==KEY_O and 'o' or 'h' end,
    GetKeyCode=function(x) return ({h=KEY_H,o=KEY_O})[x] or 0 end,IsKeyDown=function() return key end,
    LookupKeyBinding=function() return binding end}
chat={AddText=noop}
gui={IsGameUIVisible=no,IsConsoleVisible=no};vgui={CursorVisible=no,GetKeyboardFocus=no}
system={HasFocus=yes}
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
BZ.L=function(k) return k end
LocalPlayer=function() return p end;GetViewEntity=LocalPlayer
function EyeAngles() return p:EyeAngles() end
GetConVar=function(name)
    local v=({cl_interp=.1,cl_interp_ratio=2,cl_updaterate=66})[name]
    if v then return {GetFloat=function() return v end} end
    return cv()
end
FindMetaTable=function()
    return {SetRenderAngles=function(e,a) e.cosmetic=a end,GetRenderAngles=function(e) return e.cosmetic end}
end
include('bizarre/axis/sh_body.lua')
FindMetaTable=nil
GetConVar=cv
include('bizarre/cl_axis.lua')
packets.grab=packets.bz_axis_state;packets.bz_axis_state=grant;play('bz_axis_state',p);packets.bz_axis_state=packets.grab
play('bz_axis_state',p)
local client=A.owners[p]
check(client.turn and client.turn.to:Distance(s.turn.to)<.001)
check(custom==KEY_O and A.Key()=='O' and A.ClaimsKey(KEY_O),'old H migration')
local r=s.turn
for i=0,20 do
    local t=r.start+i*r.duration/20
    check(A.Path(s,r,t):Distance(A.Path(client,client.turn,t))<.001,'prediction parameters')
end
-- Repeat commands after crossing the end of the predicted turn.
local function replay()
    now=r.start;p.pos=r.origin-Z*36;p.vel=r.carry
    for _=1,18 do drive(p,client,Y) end
    return p.pos
end
local one=replay()
check(client.up.x<-.999 and not client.turn,'finish prediction')
check(replay():Distance(one)<.001,'repeat prediction')
play('bz_axis_state',p)
check(not client.turn and client.up.x<-.999,'late acknowledgment rewound camera')
packets.bz_axis_state=forced;play('bz_axis_state',p)
check(client.turn and not client.history and client.turn.origin,'ignored explicit server resync')
-- Full feedback from the actual client camera into Move. No test
-- helper rotates the heading at the four seams.
A.Forget(client);client.camera=Z;client.up=Z;client.turn=nil
p.pos=zero;p.vel=zero;p.aim=X
local angle=ang(X,Z)
local command={GetViewAngles=function() return angle end,SetViewAngles=function(_,a) angle=a end}
local accumulated=0
for i=1,340 do
    run('CreateMove',command)
    local prev=A.Up(client,now)
    mv.face=angle:Forward()
    tick(p)
    local n=A.Up(client,now)
    accumulated=accumulated+math.deg(math.atan2(-prev:Cross(n).y,prev:Dot(n)))
    if accumulated>359.99 then break end
end
check(accumulated>359.99 and client.active,'camera feedback loop')
A.Forget(client);client.turn=nil
-- Keep native weapon aim, view punch and FOV when on the ceiling.
local function frame(press,elapsed)
    now=now+elapsed;key=press;run('Think')
end
client.up=-Z;client.camera=-Z;p.pos=Z*169.75;p.eye=-Z*64
local mouse={angle=ang(X,-Z),x=50,y=-50}
run('HG.InputMouseApply',mouse)
local aim=mouse.angle:Forward()
check(mouse.override_angle and aim.z<0 and aim.y>0,'inverted ceiling controls')
local view={origin=p:EyePos()+X*4,angles=ang(X,-Z),fov=46}
run('PostHGCalcView',p,view)
check(close(view.fov,46) and close(view.origin.x,4),'overwrote weapon ADS')
local shot=ang(X,-Z)
run('StartCommand',p,{GetViewAngles=function() return shot end,SetViewAngles=function(_,a) shot=a end})
check(shot:Forward():Dot(view.angles:Forward())>.9999,'aim drift')
planes[#planes+1]={-X,-5}
local clipped={origin=p:EyePos()+X*10,angles=ang(X,-Z),fov=46}
run('PostPostHGCalcView',p,clipped)
check(clipped.origin.x<=2 and clipped.origin.x>0,'unsafe camera segment')
planes[#planes]=nil
local origin=clipped.origin
function EyePos() return origin end
function Matrix() return {Set=function(self,x) self.scale=x.scale end,
    Scale=function(self,v) self.scale=self.scale*v.x end} end
function P:GetModel() return 'humanoid' end
function P:LookupBone(name) return name:find('Head1') and 5 or name:find('Spine4') and 7 or nil end
function P:GetBoneName() return 'valid' end
local bones={[5]=1,[7]=1,[12]=1}
function P:GetBoneMatrix(i) return {scale=bones[i]} end
function P:SetBoneMatrix(i,m) bones[i]=m.scale end
run('CoolPostDrawAppearance',p,p)
check(bones[5]==1 and bones[7]==1 and bones[12]==1,'rescaled native TPIK pose')
run('PostDrawAppearance',p,p)
check(bones[5]==1 and bones[7]==1,'mask leaked')
origin=origin+X*50
run('CoolPostDrawAppearance',p,p)
check(bones[5]==1,'third person mask')
do
    local oldpos,oldeye,normal=p.pos,p.eye,client.up
    client.up=-X;p.pos=X*139.75+Z*70;p.eye=-X*64;p.aim=Z
    local down={origin=p:EyePos(),angles=ang((X+Z*.02):GetNormalized(),-X),fov=90}
    run('PostHGCalcView',p,down)
    local first=down.origin
    run('PostPostHGCalcView',p,down)
    check(close(first.z,76) and first:Distance(down.origin)<.001,'downward view offset compounded')
    p.KeyDown=yes;down.origin=p:EyePos()
    run('PostHGCalcView',p,down)
    check(close(down.origin.z,70),'ADS offset')
    p.KeyDown=nil;p.pos=oldpos;p.eye=oldeye;client.up=normal
end
do
    local backup=packets.bz_axis_state
    local walker=series[1][1]
    walker.aim=Y
    local old=now
    for i,packet in ipairs(series) do
        packets.bz_axis_state=packet
        play('bz_axis_state')
        now=series.startTime+(i-1)*.08+.06
        run('PrePlayerDraw',walker)
        local expected=A.Rotate(Z,-Y,math.rad(15)*math.max(0,i-1-.5))
        check(walker.render:Up():Dot(expected)>.99999 and walker.pos==zero,'remote interpolation '..i)
    end
    local remote=A.owners[walker]
    check(#remote.recent==6,'unbounded remote rotations')
    walker.keydown={[IN_FORWARD]=true}
    check(run('CalcMainActivity',walker,Y*180)==ACT_MP_WALK,'remote walk')
    walker.keydown[IN_SPEED]=true
    check(run('CalcMainActivity',walker,Y*180)==ACT_MP_RUN,'remote sprint')
    now=now+.2
    run('PrePlayerDraw',walker)
    check(not remote.turn and not remote.recent and walker.render:Up():Dot(A.Rotate(Z,-Y,math.rad(150)))>.999,'remote completion')
    run('EntityRemoved',walker)
    packets.bz_axis_state=backup
    now=old
end
do
    local savedPacket=packets.bz_axis_state
    run('EntityNetworkedVarChanged',late,'BZ.Axis.active',false,true)
    check(packets.bz_axis_observe and packets.bz_axis_observe[1]==late,'no observer recovery')
    A.owners=server
    buf=packets.bz_axis_observe;index=0;rx.bz_axis_observe(0,viewer)
    A.owners={[p]=client}
    play('bz_axis_state')
    check(A.owners[late].up:Dot(-Z)>.999,'late join lost ceiling')
    local invalidations,drawn=0,nil
    late.GetRenderBounds=function() return -X,Z*72 end
    late.SetRenderBounds=function(_,lo) drawn=lo end
    late.InvalidateBoneCache=function() invalidations=invalidations+1 end
    FrameNumber=function() return 500 end
    late.aim=Y;late.render=ang(Y,Z)
    local pivot=late.pos
    local original=ang(Y,Z)
    late.cosmetic=original
    run('PreRender')
    check(late.render:Up():Dot(-Z)>.999 and late.pos==pivot and drawn.z<=-72,'HG read upright body before draw')
    run('PrePlayerDraw',late)
    check(invalidations==1,'replaced HG TPIK after first draw')
    check(late.cosmetic:Up():Dot(-Z)>.999,'HG accessory pose')
    run('PostRender')
    check(late.cosmetic==original,'accessory override leaked beyond frame')
    late.FakeRagdoll={valid=true}
    run('PreRender')
    check(invalidations==1 and drawn.x==-1,'fake rag overwritten or bounds leaked')
    late.FakeRagdoll=nil
    run('NotifyShouldTransmit',late,true)
    run('EntityRemoved',late)
    FrameNumber=nil
    client.drawFrame=nil
    packets.bz_axis_state=savedPacket
    local observer=spawn()
    local remote=A.New(observer)
    remote.active=true
    A.owners[observer]=remote
    for _,normal in ipairs({Z,-X,-Z,n}) do
        remote.up=normal
        observer.aim=Y
        run('PrePlayerDraw',observer)
        check(observer.render:Up():Dot(normal)>.999,'remote pose')
        run('CoolPostDrawAppearance',observer,observer)
        check(bones[5]==1 and bones[7]==1 and bones[12]==1,'remote skeleton changed')
    end
    run('EntityRemoved',observer)
    check(not A.owners[observer] and A.owners[p]==client,'observer cleanup')
end
local drawCalls=0
local function drawn() drawCalls=drawCalls+1 end
render={SetColorMaterial=noop,DrawQuad=drawn,DrawLine=drawn,SetMaterial=noop,DrawSprite=drawn}
function Material() return {IsError=no} end
sound={Play=noop}
-- Dust around the old support, ephemeral FX hooks.
now=r.start+dt
play('bz_axis_effect',p)
run('PostDrawTranslucentRenderables',false,false,false)
check(drawCalls>0,'contact dust missing')
now=now+1;run('Think')
check(not hooks.Think['BZ.Axis.FX'],'expired effect hook')
client.verify=now
frame(false,.01)
check(packets.bz_axis_verify and not client.verify,'missing prediction reconciliation')
packets.bz_axis_verify=nil
frame(false,.09)
check(not packets.bz_axis_verify,'repeating verification')
packets.bz_axis_intent=nil
frame(true,0);check(packets.bz_axis_intent,'toggle on press')
packets.bz_axis_intent=nil
frame(true,.42);frame(false,.06);check(not packets.bz_axis_intent,'toggle repeated while held')
binding='other_action';frame(true,.1);frame(false,.1)
check(packets.bz_axis_intent and binding=='other_action','vetoed external bind')
packets.bz_axis_intent=nil
binding=' BZ_AXIS_TOGGLE; echo OK'
key=true;cmd.bz_axis_toggle()
check(packets.bz_axis_intent,'command missed')
packets.bz_axis_intent=nil
frame(true,.3);frame(false,.1)
check(not packets.bz_axis_intent,'duplicate keyboard intent')
frame(true,.2);packets.bz_axis_intent=nil;cmd.bz_axis_toggle()
check(not packets.bz_axis_intent,'duplicate command')
frame(false,.1);vgui.GetKeyboardFocus=function() return {valid=true,GetCaretPos=yes,GetText=yes} end
frame(true,.2);vgui.GetKeyboardFocus=no;frame(true,.2);frame(false,.2)
check(not packets.bz_axis_intent,'typing toggled')
custom='KEY_H';check(A.Key()=='H','symbolic code')
custom='o';check(A.Key()=='O','key name')
custom=0;check(A.Key()=='O','invalid fallback')
binding=nil;custom=18;check(A.Key()=='H' and not A.ClaimsKey(KEY_O),'custom key')
frame(true,.2);check(packets.bz_axis_intent,'toggle custom key')
-- Execute both localized HUD layouts. These assertions check geometry
-- bounds, not glyph rasterization, Source anti-aliasing or a live camera.
local width,height,captions=0,0,{}
ScrH=function() return height end;ScrW=function() return width end
local function point(x,y) assert(x>=0 and x<=width and y>=0 and y<=height,'HUD outside screen') end
surface={GetAlphaMultiplier=function() return 1 end,SetAlphaMultiplier=noop,CreateFont=noop,SetDrawColor=noop,DrawPoly=function(verts)
    if #verts==6 then
        local top=IsValid(hg.chat) and select(2,hg.chat:GetPos()) or height*.67
        assert(verts[4].y<top-5,'HUD overlaps zChatbox')
    end
    for _,v in ipairs(verts) do
        point(v.x,v.y)
        if v.u then
            assert(v.u>=0 and v.u<=1 and v.v>=0 and v.v<=1,'FX UV outside screen')
            assert(math.max(math.abs(v.x/width-.5),math.abs(v.y/height-.5))>.31,'distorted reticle')
        end
    end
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
        width,height=res[1],res[2]
        hg.chat=width==1280 and {valid=true,GetPos=function() return 30,height*.58 end} or nil
        run('OnScreenSizeChanged')
        client.active=false;client.up=Z
        run('HUDPaint')
        check(captions[words['axis.standby']] and captions['H  '..words['axis.activate']],'missing standby hint')
        client.active=true;p:RemoveFlags(FL_ONGROUND);run('HUDPaint')
        check(captions[words['axis.air']],'no airborne HUD')
        client.turn=A.Turn(Z,-X,X,now)
        now=now+client.turn.duration/2
        run('HUDPaint')
        check(captions[words['axis.shift']] and close(client.degrees,45),'transition failed')
        client.turn=nil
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
do
    local samples,tones=0,0
    p.EmitSound=function() tones=tones+1 end
    render.UpdateScreenEffectTexture=function() samples=samples+1 end
    render.GetScreenEffectTexture=function() return {GetName=function() return 'screen' end} end
    CreateMaterial=Material
    surface.SetMaterial=noop
    p.aim=X;client.up=Z
    packets.bz_axis_effect={p,4};play('bz_axis_effect',p)
    now=now+.2;run('HUDPaint')
    check(samples==1 and tones==1 and client.pulse.gain==1,'activation pulse')
    now=now+.23;run('HUDPaint')
    check(not client.pulse and samples==1,'persistent screen filter')
    now=now+.3
    packets.bz_axis_effect={p,1,origin,Z,12,now}
    play('bz_axis_effect',p)
    check(not client.pulse,'curve re-triggered pulse')
    packets.bz_axis_effect[5]=90;play('bz_axis_effect',p)
    local first=client.pulse
    now=now+.1;play('bz_axis_effect',p)
    check(client.pulse==first and first.gain<.3,'repeated/big corner pulse')
    packets.bz_axis_state=standby;play('bz_axis_state',p)
    check(not client.active and not client.pulse and not hooks.Think['BZ.Axis.FX'],'standby cleanup')
    for _=1,40 do run('HUDPaint') end
    check(math.abs(client.bank)<.01 and client.light<.01 and client.degrees<.01,'compass never settled')
    packets.bz_axis_state={p,false};play('bz_axis_state',p)
    check(not A.owners[p] and not hooks.Think['BZ.Axis'],'client grant leaked')
    packets.bz_axis_state=standby;play('bz_axis_state',p)
    check(A.Key()=='H','remigrated chosen H')
    saved={};binding=' BZ_AXIS_TOGGLE; echo OK'
    A.Reset();play('bz_axis_state',p)
    check(A.Key()=='H','explicit H command lost')
    saved={};binding='other_action';custom=KEY_H+1
    A.Reset();play('bz_axis_state',p)
    check(custom==KEY_H+1 and A.ClaimsKey(custom),'overwrote custom key')
    packets.bz_axis_intent=nil;key=false;cmd.bz_axis_toggle()
    check(packets.bz_axis_intent,'direct console command blocked')
end
A.Reset()
check(not next(A.owners))
A.owners=server;SERVER=true;CLIENT=false
run('ZB_EndRound')
check(not next(A.owners) and not next(hooks.Tick))
dormant()
local function contract(env,path,anchors)
    local root=os.getenv(env)
    if not root then return end
    local f=assert(io.open(root..path));local source=f:read('*a'); f:close()
    for _,anchor in ipairs(anchors) do
        check(source:find(anchor,1,true),path..' changed: '..anchor)
    end
end
local z='BZ_ZCITY_FULL_ROOT'
contract(z,'/lua/homigrad/phys_bullets/sh_plugin.lua',{'PLUGIN.Bullet_StandartMask = MASK_SHOT','trace.Entity:DispatchTraceAttack(dmg, trace, dir)'})
contract(z,'/lua/homigrad/organism/tier_0/sh_hitboxorgans.lua',{'ent:GetBoneMatrix(ent:GetHitBoxBone(i, 0))'})
contract(z,'/lua/homigrad/organism/tier_1/sv_input.lua',{'homigrad-damage','ent.FakeRagdoll:TakeDamageInfo(dmgInfo)','hg.organism.AddWound(ent, tr, bone, dmgInfo, dmgPos, hook_info.bleed','DMG_BLAST'})
contract(z,'/lua/homigrad/dynamic_anims_util/animations/legkick/sv_legkick.lua',{'util.TraceHull','DMG_CLUB','ent:TakeDamageInfo(dmginfo)'})
contract(z,'/lua/homigrad/explosives/sv_explosives.lua',{'util.BlastDamage(Ent, Owner, SelfPos'})
contract(z,'/lua/weapons/weapon_melee.lua',{'util.TraceLine(tr)','ent:TakeDamageInfo(dmginfo)'})
contract(z,'/lua/homigrad/sh_utility.lua',{'function hg.KeyDown(owner,key)','owner.keydown[key]'})
contract(z,'/lua/homigrad/fake/sv_tier_0.lua',{'function hg.GetUpPos(', 'hg.GetUpPos(ply, posit',
    'hook_Run("Fake Up", ply, ragdoll)','hook_Run("Fake", ply, ragdoll','hook_Run("Ragdoll_Create", ply, ragdoll)',
    'OverrideSpawn = true','vector_up * 36'})
contract(z,'/lua/homigrad/movement/sh_footsteps.lua',{'hook.Add("PlayerFootstep", "CustomFootstep2sad"', 'ply.lastStepTime', 'HG_PlayerFootstep_Notify','"zcitysnd/"..sound','EmitSound(snd, pos'})
contract(z,'/lua/homigrad/fake/sh_render.lua',{'ent:SetupBones()', 'hg.MainTPIKFunction(ent, ply, wep)', 'mat:SetScale(wawanted)'})
contract(z,'/lua/homigrad/movement/sh_anims.lua',{'"NormAnimki"','"RunningAnim"'})
contract(z,'/lua/homigrad/sh_utility.lua',{'hook_Run("CoolPostDrawAppearance", ent, self)','ent:DrawModel()', 'hook_Run("PostDrawAppearance", ent, self)'})
contract(z,'/lua/homigrad/movement/sh_inertia.lua',{'mv:SetMaxSpeed(inertia_len)','mv:SetForwardSpeed(', 'ply:SetJumpPower('})
contract(z,'/lua/homigrad/organism/tier_1/modules/sv_stamina.lua',{'move:GetFinalJumpVelocity()', 'owner:OnGround()'})
contract(z,'/lua/homigrad/fake/cl_fake.lua',{'hook.Run("HG.InputMouseApply", tbl)','if not tbl.override_angle'})
contract(z,'/lua/homigrad/cl_camera.lua',{'hook_Run("PostHGCalcView", ply, view)','hook_Run("PostPostHGCalcView", ply, view)'})
contract(z,'/lua/weapons/homigrad_base/sh_bullet.lua',{'self:WorldModel_Transform(true)','self:GetTrace(true)'})
contract(z,'/lua/weapons/homigrad_base/sv_worldmodel.lua',{'owner:GetAimVector():Angle()','owner:EyeAngles()[3]'})
contract(z,'/lua/weapons/homigrad_base/sh_spray.lua',{'sprayAng:RotateAroundAxis(angle_zero:Forward(), eyeang.roll)'})
contract('BZ_WFA_ROOT','/weapons/weapon_aa12.lua',{'SWEP.Base = "homigrad_base"'})
print(('OFF AXIS: %d checks, %d simulated traces. GMod not launched.'):format(checks,traces))
