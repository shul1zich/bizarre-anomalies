-- Exercise the real event and HITMAN observer predicate against deterministic
-- GMod substitutes. No map collision, native rag physics or real networking.
local function noop() end
local function no() return false end
local humans,rx,hooks,commands,jobs={},{},{},{},{}
local time,tick,reply,public=0,0,{},false
local writes,reads={},{}
local traces,eyes,kills,tears,gains=0,0,0,0,0
local obstruction
local function put(x) writes[#writes+1]=x end
local function read() return table.remove(reads,1) end
function IsValid(q) return type(q)=='table' and not q.invalid end
function CurTime() return time end
function math.Clamp(x,a,b) return math.min(b,math.max(a,x)) end
function math.Round(x) return math.floor(x+.5) end
function table.Count(t) local i=0; for _ in pairs(t) do i=i+1 end; return i end
local V={};V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function isvector(v) return getmetatable(v)==V end
function V:__add(b) return Vector(self.x+b.x,self.y+b.y,self.z+b.z) end
function V:__sub(b) return Vector(self.x-b.x,self.y-b.y,self.z-b.z) end
function V:__unm() return Vector(-self.x,-self.y,-self.z) end
function V:__mul(k) return Vector(self.x*k,self.y*k,self.z*k) end
function V:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function V:Cross(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function V:LengthSqr() return self:Dot(self) end
function V:Length() return math.sqrt(self:LengthSqr()) end
function V:GetNormalized() return self*(1/self:Length()) end
function V:DistToSqr(b) return (self-b):LengthSqr() end
local forward,up,left=Vector(1),Vector(0,0,1),Vector(0,1)
vector_origin=Vector()
function Angle(_,y)
    return {Forward=function() return forward*math.cos(math.rad(y))+left*math.sin(math.rad(y)) end,
        RotateAroundAxis=function(_,axis,a) if axis==up then y=y+a end end,
        Up=function() return up end,Right=function() return -left end}
end
function SetGlobalBool(id,value) assert(id=='BZ.Event.cheap_trick');public=value end
OBS_MODE_NONE=0; MASK_VISIBLE=123
player={GetHumans=function() return humans end}
hg={eye=function(q) eyes=eyes+1;return q.camera or q.pos end}
util={AddNetworkString=noop,TraceLine=function(ray)
    assert(ray.mask==MASK_VISIBLE and ray.filter[1]~=ray.filter[3])
    traces=traces+1
    return {Hit=obstruction=='door',StartSolid=obstruction=='wall',AllSolid=obstruction=='solid'}
end}
local function bind(t) return function(k,_,fn) t[k]=fn end end
hook={Add=bind(hooks),Remove=function(k) hooks[k]=nil end}
timer={Create=function(k,dt,n,fn) assert(dt==.1 and n==0); jobs[k]=fn end,Remove=function(k) jobs[k]=nil end}
concommand={Add=function(k,fn) commands[k]=fn end}
net={Receive=function(k,f) rx[k]=f end,ReadBool=read,ReadInt=read,WriteUInt=put,WriteFloat=put,
    Start=function(k) assert(k=='bz_trick'); writes={} end,
    Broadcast=function() assert(#writes==1 and writes[1]<=1) end,
    Send=function(p)
        if writes[1]==2 then gains=gains+1 end
        if writes[1]==6 then tears=tears+1 end
        p.op=writes[1]
    end}
ErrorNoHalt=error
local P={};P.__index=P
function P:Alive() return not self.dead end
function P:UserID() return self.uid end
function P:Nick() return tostring(self.uid) end
function P:GetObserverMode() return self.spec or 0 end
function P:GetViewEntity() return self.view or self end
function P:GetFOV() return 90 end
function P:GetAimVector() return self.aim or forward end
function P:EyeAngles() return Angle(0,0) end
function P:GetAngles() return Angle(0,180) end -- deliberately not the torso
function P:WorldSpaceCenter() return self.pos end
function P:Kill()
    self.dead=true; kills=kills+1
    hooks.PlayerDeath(self)
    hooks.PlayerSilentDeath(self)
end
P.GetNWBool=no;P.GetNWEntity=no;P.IsBot=no;P.GetActiveWeapon=no;P.ViewPunch=noop;P.IsAdmin=no;P.IsListenServerHost=no
local function new(i,x)
    local p=setmetatable({uid=i,pos=Vector(x),organism={}},P)
    humans[#humans+1]=p
    return p
end
dofile('lua/bizarre/sh_config.lua')
BZ.Schultz={Eyes=function(q) return q.pos end,Hidden=function(p) return p.hidden end,
    BonePoint=function(e,n)
        return e.pos+({Spine2=vector_origin,Pelvis=up*(-20),L_UpperArm=left*7,R_UpperArm=left*(-7)})[n]
    end}
BZ.Dimension={members={}}; BZ.Hitman={owners={}}; BZ.Axis={Hits={targets={}}}
BZ.Mandom={IsProtected=function(q) return q.rewind end}
BZ.Erasure={IsActive=no}
BZ.Console=function(_,...) reply={...} end
dofile('lua/bizarre/hitman/sv_sight.lua')
dofile('lua/bizarre/sv_trick.lua')
local T=BZ.Trick
local function idle() assert(not public and not next(hooks) and not next(jobs)) end
local function step(n)
    for _=1,n do
        tick=tick+1;time=tick/10
        jobs['BZ.CheapTrick']()
    end
end
local function admin(name,arg,who)
    reply={}
    commands['bz_trick_'..name](who,nil,{arg})
    return reply[1]
end
local function status(uid,n)
    assert(admin('status')=='ct.status')
    assert(reply[3]==uid and reply[7]==n,table.concat({time,reply[3],reply[7]},','))
end
local function vision(p,blind,x)
    reads={blind,x or 0,0}
    rx.bz_trick_view(19,p)
end
idle()
assert(admin('start')=='ct.empty'); idle()
local a=new(1,0)
assert(not admin('start',nil,a));idle()
assert(admin('start')=='ct.started' and public)
local b,c=new(2,-100),new(3,-120)
hooks.PlayerInitialSpawn(b);hooks.SetupMove(b,nil,{IsForced=no});assert(b.op==T.ON and not hooks.SetupMove)
step(99);status(1,0);assert(traces==0 and eyes==0)
step(1);status(1,2)
step(14);assert(kills==0)
b.aim=-forward;c.pos=Vector(-1300)
step(1);status(1,0)
traces,eyes=0,0;step(15);assert(traces==0 and eyes==0)
b.pos=Vector(140);step(1);status(1,0)
b.aim=forward;b.pos=Vector(-100);b.camera=Vector(-100,55);step(1);status(1,0)
b.camera=nil
b.pos=Vector(-1000,70);step(17);status(1,0)
b.pos=Vector(-1000);step(5);status(1,1)
b.pos=Vector(-100)
-- Apply a 180 degree server hitbox transform to both shoulders.
local H=BZ.Axis.Hits
H.Frame=function() return {} end
H.Map=function(_,v) return Vector(-v.x,-v.y,v.z) end
H.targets[a]={};step(17);status(1,0);H.targets[a]=nil
for _,k in ipairs({'door','wall','solid'}) do obstruction=k;step(18);status(1,0) end
obstruction=nil
for _,k in ipairs({'otrub','needotrub','blindness','consciousness'}) do
    b.organism[k]=k=='consciousness' and 0 or true;step(17);status(1,0);b.organism[k]=nil
end
b.view=c;step(17);status(1,0);b.view=nil
b.spec=4;step(17);status(1,0);b.spec=nil
b.dead=true;step(17);status(1,0);b.dead=nil
vision(b,true);step(10);status(1,0)
vision(b,false,180);step(10);status(1,0)
vision(b,false);step(14);status(1,1)
vision(b,true);step(2);status(1,0)
vision(b,false);b.BZPocket=5;step(16);status(1,0)
assert(admin('give','2')=='ct.invalid')
b.BZPocket=nil;step(11);status(1,1)
BZ.Dimension.members[a]={};step(25);status(1,0);assert(a.op==T.CLEAR)
hooks.PlayerDeath(a);BZ.Dimension.members[a]=nil;step(1);status(1,1)
BZ.Hitman.owners[a]={vanish=100};step(19);status(1,0);BZ.Hitman.owners[a]=nil
a.rewind=true;step(20);status(1,0);a.rewind=nil
a.FakeRagdoll={pos=Vector(0)};step(8);status(1,1)
tick=tick+10;step(10);status(1,1);assert(kills==0)
-- Earlier onset wins, even when a lower ID starts a little later.
b.aim=-forward;c.pos=Vector(-120);step(5);b.aim=forward;step(10);status(1,2)
step(1);status(3,0);assert(kills==1 and tears==1 and gains==2)
a.dead=false;a.FakeRagdoll=nil;step(98);status(3,0)
assert(admin('give','1')=='ct.given')
humans={c,b,a};step(115);status(2,0);assert(kills==2 and gains==4)
-- Only one eligible replacement remains, then nobody, then a respawn.
b:Kill();status(3,0)
c.invalid=true;hooks.PlayerDisconnected(c)
assert(admin('status')=='ct.wait')
a.dead=false;step(6);status(1,0)
assert(admin('stop')=='ct.stopped');idle()
for _,ev in ipairs({'ZB_EndRound','ZB_PreRoundStart','OnReloaded','ShutDown','PreCleanupMap'}) do
    T.Start();hooks[ev]();idle()
end
for i=1,50 do T.Start();T.Start();T.Stop();idle() end
T.Start();step(2999);assert(public);step(1);idle()
print('CHEAP TRICK server: gates, line of sight, reset, ties, isolation, death, disconnect, lifetime and cleanup OK')
