-- Use actual BZR server and client modules with deterministic engine doubles.
-- No Source physics, net transport, renderer or living Z-City organism here.
if os.getenv('BZ_FORM_I_ONLY') then return end
SERVER=true; CLIENT=false
BZ={}
local now=100
function CurTime() return now end
local function no() return false end
local function yes() return true end
local function noop() end
function ErrorNoHalt(s) error(s) end
function IsValid(v) return type(v)=='table' and v.valid==true end
function isstring(v) return type(v)=='string' end
function isnumber(v) return type(v)=='number' end
function isfunction(v) return type(v)=='function' end
function include(name) dofile('lua/'..name) end
function math.Clamp(x,l,h) return math.min(h,math.max(l,x)) end
function math.AngleDifference(a,b) return (a-b+180)%360-180 end
function math.Rand(a,b) return (a+b)/2 end
local mt={}
mt.__index=function(v,k) if k==1 then return v.x elseif k==2 then return v.y elseif k==3 then return v.z end return mt[k] end
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},mt) end
function isvector(v) return getmetatable(v)==mt end
function mt.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function mt.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function mt.__unm(a) return Vector(-a.x,-a.y,-a.z) end
function mt.__mul(a,n) if type(a)=="number" then a,n=n,a end return Vector(a.x*n,a.y*n,a.z*n) end
function mt.__div(a,n) return a*(1/n) end
function mt:Forward() return Vector(math.cos(math.rad(self.y)),math.sin(math.rad(self.y)),0) end
function mt:Right() return Vector(0,1,0) end
function mt:Up() return Vector(0,0,1) end
function mt:RotateAroundAxis() end
function mt:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
mt.DotProduct=mt.Dot
function mt:LengthSqr() return self:Dot(self) end
function mt:Length() return math.sqrt(self:LengthSqr()) end
function mt:Length2D() return math.sqrt(self.x^2+self.y^2) end
function mt:GetNormalized() return self*(1/math.max(self:Length(),1e-8)) end
function mt:DistToSqr(b) return (self-b):LengthSqr() end
function mt:Distance(b) return (self-b):Length() end
function mt:Angle() return Vector(0,math.deg(math.atan(self.y,self.x)),0) end
function Angle(x,y,z) local v=Vector(x,y,z); v.p=x or 0; return v end
vector_origin=Vector()
IN_RELOAD=8; IN_ATTACK=1; IN_ATTACK2=2; IN_USE=4
MASK_SHOT=1174421507; MOVETYPE_WALK=2; MOVETYPE_LADDER=9; MOVETYPE_NONE=0
DMG_BULLET=1; DMG_BUCKSHOT=2; DMG_CLUB=4; DMG_SLASH=8
local count=0
local function check(x,msg)
    assert(x,msg)
    count=count+1
end
function istable(v) return type(v)=='table' end
function math.Approach(x,y,d) return x+math.Clamp(y-x,-d,d) end
math.ApproachAngle=math.Approach
math.Round=function(x) return math.floor(x+.5) end
local hooks,cmd,receivers={}, {},{}
local step=0
hook={Add=function(k,id,fn) hooks[k]=fn end,Remove=function(k,id) hooks[k]=nil end}
engine={TickCount=function() return step end}
concommand={Add=function(k,f) cmd[k]=f end}
local function tick(dt)
    step=step+1; now=now+dt
    if hooks.Tick then hooks.Tick() end
end
local packet,frames,channel={},{}
local function write(v) packet[#packet+1]=v end
local function read() return table.remove(packet,1) end
net={Receive=function(k,f) receivers[k]=f end,Start=function(k) channel=k; packet={} end,
    WriteUInt=write,WriteFloat=write,WriteBool=write,WriteString=write,WriteEntity=write,WriteVector=write,
    ReadUInt=read,ReadFloat=read,ReadBool=read,ReadString=read,ReadEntity=read,ReadVector=read,
    Send=function(p) frames[#frames+1]={channel,packet,p} end}
function RecipientFilter() return {AddPlayer=noop,AddPAS=noop} end
local cls={}
scripted_ents={Register=function(c,name) cls[name]=c end}
local wall,grounded,aim,mesh=false,true
local function trace(t)
    local a,b=t.start,t.endpos
    if a.z>b.z and a.x==b.x and a.y==b.y and grounded then
        return {Hit=true,HitPos=Vector(a.x,a.y,0),HitNormal=Vector(0,0,1)}
    end
    if wall then return {Hit=true,HitPos=a,StartSolid=t.mins~=nil} end
    if (b-a):Length()>2000 and aim then return {Hit=true,Entity=aim} end
    return {Hit=false,HitPos=b}
end
util={TraceHull=trace,TraceLine=trace,IsInWorld=yes,AddNetworkString=noop}
navmesh={IsLoaded=function() return mesh end}
constraint={HasConstraints=no}
local shots=0
local proto={valid=true,IsPlayer=no,IsRagdoll=no,IsWorld=no,IsBot=no,IsAdmin=no,InVehicle=no,Crouching=no,
    IsBerserk=no,HasGodMode=no,SetOwner=noop,SetLagCompensated=noop,SetSolid=noop,SetMoveType=noop,SetCollisionBounds=noop,
    SetModel=noop,SetSkin=noop,SetMaterial=noop,SetColor=noop,SetPoseParameter=noop,SetNoDraw=noop,
    SetModelScale=noop,GetModelScale=noop,GetSkin=noop,GetMaterial=noop,GetColor=noop,GetPlayerColor=noop,
    GetBodyGroups=function() return {} end,GetMaterials=function() return {} end,SetMaxHealth=noop,
    GetModel=function() return 'dummy' end,GetSequence=function() return 7 end,
    GetCycle=function() return .45 end,GetPlaybackRate=function() return 1 end,GetRunSpeed=function() return 240 end,
    ResetSequence=function(self,s) self.seq=s end,LookupSequence=function() return 3 end,SetCycle=noop,
    GetHull=function() return Vector(-16,-16,0),Vector(16,16,72) end,SetPlaybackRate=noop,TestPVS=no}
proto.SetSequence=proto.ResetSequence
proto.GetPoseParameter=noop
function proto:Alive() return not self.killed end
function proto:Kill() self.killed=true end
function proto:EntIndex() return self.id end
function proto:GetClass() return self.class end
function proto:GetPos() return self.pos end
function proto:EyePos() return self.pos+Vector(0,0,58) end
function proto:WorldSpaceCenter() return self.pos+Vector(0,0,36) end
function proto:NearestPoint(v) return self:WorldSpaceCenter() end
function proto:SetPos(v) self.pos=v end
function proto:SetAngles(v) self.view=v end
function proto:EyeAngles() return self.view end
proto.GetAngles=proto.EyeAngles
function proto:KeyDown() return self.alt end
function proto:Health() return self.hp end
function proto:SetHealth(v) self.hp=v end
function proto:Remove() self.valid=false; if self.OnRemove then self:OnRemove() end end
function proto:Spawn() if self.Initialize then self:Initialize() end end
function proto:Explode() self.Exploded=true; shots=shots+1; self:Remove() end
for _,tag in ipairs({'Vector','Float','Entity','Int','String'}) do
    proto['SetNW'..tag]=function(self,k,v) self[k]=v end
    proto['GetNW'..tag]=function(self,k,d) return self[k] or d end
end
local objects={}
function Entity(i) return objects[i] end
function Player(i) return objects[i] end
ents={Create=function(name)
    local obj=setmetatable({class=name,id=#objects+1,pos=Vector(),view=Angle(),hp=63},
        {__index=function(_,k) return cls[name] and cls[name][k] or proto[k] end})
    objects[obj.id]=obj
    return obj
end}
local function person(pos)
    local p=ents.Create('player'); p.IsPlayer=yes; p:SetPos(pos)
    p.organism={owner=p,alive=true,blood=4200,brain=.2,wounds={{bleed=2}}}
    return p
end
local p,q,r=person(Vector()),person(Vector(660,0,0)),person(Vector(360,0,0))
local function damage(d)
    return {n=d,GetDamage=function(self) return self.n end,SetDamage=function(self,n) self.n=n end,SetDamageForce=noop}
end
function DamageInfo() return damage(0) end
include('bizarre/sh_config.lua')
include('bizarre/sh_schultz.lua')
local S=BZ.Schultz
S.owners={}; S.Control=function(u) return not u.organism.otrub end
S.Held=noop; S.Eyes=function(u) return BZ.Body(u):EyePos() end
local function blocked(u) return u.blocked end
local amputated
local nativeDamage
local function native(e,d) return nativeDamage(e,d) end
hooks.EntityTakeDamage=native
hook.GetTable=function() return {EntityTakeDamage={['homigrad-damage']=hooks.EntityTakeDamage}} end
local timers={}
timer={Exists=function(k) return timers[k]~=nil end,Create=function(k,_,_,fn) timers[k]=fn end,Remove=function(k) timers[k]=nil end}
BZ.Suppressed=function(u) return u.lock or false end
include('bizarre/sv_damage.lua')
BZ.SetAnomalyActive=function(u,_,v) u.active=v end
BZ.Revenant={owners={}}; BZ.TimeStop={Frozen=no}; BZ.Mandom={IsProtected=no,TemporalBusy=no}
BZ.HipBusy=no; BZ.Doors={Controls=no}; BZ.Puppet={IsBusy=blocked}
BZ.Evade={IsLocked=no,IsCaptured=no}; BZ.Erasure={IsActive=no,IsAffected=no}
BZ.ZCity={Amputate=function(u,list) amputated=u; assert(#list==4) end}
include('bizarre/sh_paradox.lua')
include('bizarre/sv_paradox.lua')
local P=BZ.Paradox
S.owners[p]={}; check(not P.Apply(p),'Schultz I'); S.owners[p]=nil
BZ.Revenant.owners[p]={}; check(not P.Apply(p),'Schultz II'); BZ.Revenant.owners[p]=nil
check(P.Apply(p) and P.Apply(r) and not P.Apply(p) and hooks.EntityTakeDamage~=native,'independent grants')
local s=P.owners[p]
packet={false}; receivers.bz_pp_cycle(1,p)
check(s.choice==2,'wheel')
hooks.KeyPress(p,IN_USE); hooks.PlayerUse(p,ents.Create('prop_door_rotating')); tick(.06)
check(not s.slots[1] and s.charges[1]==0,'native door priority')
local rag=ents.Create('prop_ragdoll'); rag.IsRagdoll=yes; p.FakeRagdoll=rag
hooks.KeyPress(p,IN_USE); tick(.18)
check(not s.slots[1],'one tap in fake')
hooks.KeyPress(p,IN_USE); tick(.06)
local x=s.slots[1]
check(x and x.hp==60 and not x.target and s.charges[1]==now+20,'two taps one charge')
local firstReady=s.charges[1]
tick(.5); check(not s.slots[2] and x.seq=='idle','no repeat from holding, idle mimic')
hooks.KeyPress(p,IN_USE); tick(.35); hooks.KeyPress(p,IN_USE); tick(.06)
check(not s.slots[2],'tap expired')
p.organism.otrub=true; tick(.06); check(not s.tap and not P.Use(s,now),'lost consciousness')
p.organism.otrub=false; p.FakeRagdoll=nil
p.view=Angle(0,60,0)
check(P.Use(s,now) and not P.Use(s,now),'two charges only')
local y=s.slots[2]
check(s.charges[2]>firstReady and s.charges[2]==now+20,'parallel cooldowns')
check(P.Select(s.slots,p:EyePos(),p.view:Forward())==2,'closest by angle')
p.view=Angle()
check(P.Use(s,now,true) and s.focus==1,'select first')
local ends=x.ends
aim=q
check(P.Use(s,now,true) and x.target==q and x.ends==ends and x.hp==60,'redirect without renewal')
tick(.05); check(x.e.pos.x>72 and x.seq=='run','no navmesh movement')
aim=nil; p.view=Angle(0,177,0)
check(P.Use(s,now,true) and not x.target,'recall')
p.view=Angle(); s.choice=3
local a,b=p.pos,x.e.pos
wall=true
check(not P.Use(s,now) and s.swap==0 and p.pos==a,'blocked hull')
wall=false; grounded=false
check(not P.Use(s,now) and s.swap==0,'no floor')
grounded=true
check(P.Use(s,now) and p.pos==b and x.e.pos==a and x.identity==now+1.5 and x.e.seq==7,'exchange + identity')
check(p.hp==63 and p.organism.blood==4200 and s.swap==now+8 and not P.Use(s,now),'state and cooldown')
y.e:OnTakeDamage(damage(19)); check(y.hp==41,'real actor damage')
y.e:OnTakeDamage(damage(41)); check(not s.slots[2] and shots==0,'no blast on destruction')
tick(firstReady-now+.01)
check(not s.slots[1] and shots==0 and P.Charge(s,now)==1 and now<s.charges[2],'expiry, first refill')
s.choice=2; aim=q; check(P.Use(s,now),'use restored slot')
x=s.slots[1]; q.pos=x.e.pos; tick(.06)
check(x.warn and shots==0,'warning before detonation')
q.pos=Vector(810,0,0); tick(.5)
check(shots==1 and not s.slots[1],'one native blast on location, target can escape')
tick(1); s.choice=1
check(P.Use(s,now),'invasion')
local inv=s.slots[3]
check(inv.hp==100 and inv.ends==now+25 and inv.speed==204 and s.invasion==now+45,'invasion stats')
local prev=inv.e.pos
wall=true; tick(.1)
check(inv.nav=='steer' and inv.e.pos==prev and P.traces>=0,'no wall traversal')
-- A route is a hint only. Even a mesh route cannot bypass the sweep.
local function area(v)
    return {IsValid=yes,IsBlocked=no,GetCenter=function() return v end,GetClosestPointOnArea=function() return v end}
end
local start,corner,finish=area(prev),area(prev+Vector(64,125,0)),area(q.pos)
start.GetAdjacentAreas=function() return {corner} end
corner.GetAdjacentAreas=function() return {start,finish} end
navmesh.GetNearestNavArea=function(v) if v==prev then return start end; return finish end
mesh=true; inv.repath=0; tick(.1)
check(inv.nav=='mesh' and #inv.route==2 and P.nodes==P.C.navBudget-3 and inv.e.pos==prev,'bounded mesh search')
mesh=false; wall=false; inv.check=0; tick(.1)
check(math.abs(inv.e.pos.x-prev.x-20.4)<.001,'85 percent')
q.pos=inv.e.pos; tick(.06)
check(inv.warn and not q.killed,'contact warning')
q.pos=q.pos+Vector(200,0,0); tick(.2)
check(not inv.warn and not q.killed,'contact broken')
q.blocked=true; q.pos=inv.e.pos; tick(.1)
check(not inv.warn,'puppet control blocks merge')
q.blocked=nil
q.pos=inv.e.pos; tick(.06)
BZ.TimeStop.world={}; tick(2)
check(inv.frozen and inv.ends==s.invasion-18 and not inv.warn,'time stop suspends')
BZ.TimeStop.world=nil; tick(.1); tick(.65)
check(not q.killed and inv.warn,'no early merge')
tick(.06); check(q.killed and amputated==q and not s.slots[3],'native amputation and death')
s.choice=2; aim=nil; check(P.Use(s,now),'spare for rescue')
local function hit(brain,n,engineDamage)
    local d=damage(n)
    nativeDamage=function(e,info)
        if engineDamage then return end
        p.organism.brain=brain; p.organism.wounds[1].bleed=8; p.organism.wounds[2]={}
        p.organism.blood=p.organism.blood-50
        hooks.HomigradDamage(p,info)
        return true
    end
    local result=hooks.EntityTakeDamage(p,d)
    return result,d.n
end
local w=p.organism.wounds
BZ.Damage.Acquire('evade',function() return true end)
hit(1,600)
check(not P.spent[p] and p.organism.brain==.2,'earlier router gate protects rescue')
BZ.Damage.Release('evade')
hit(.69,600)
check(not P.spent[p] and p.organism.blood==4150,'large nonfatal hit')
local pre=p.pos
local saved,dmg=hit(.7,12)
check(saved and dmg==0 and p.pos~=pre and P.spent[p] and not s.slots[2],'confirmed native rescue')
check(p.hp==63 and p.organism.wounds==w and p.organism.blood==4150 and p.organism.brain==.69,'old injuries kept')
tick(20); check(P.Use(s,now) and not P.CanSave(s),'second rescue not allowed')
P.Remove(p); check(P.Apply(p) and P.spent[p],'regrant does not renew rescue')
OverrideSpawn=true; hooks.PlayerSpawn(p); OverrideSpawn=nil
check(P.spent[p] and P.owners[p],'technical respawn')
hooks.PlayerSpawn(p); check(not P.spent[p] and not P.owners[p] and P.owners[r],'real respawn')
P.Apply(p); s=P.owners[p]; s.choice=2; P.Use(s,now)
p.lock=true; check(not P.CanSave(s) and not P.Use(s,now),'FINAL REQUIEM')
P.Suppress(p); check(not next(s.slots),'suppression clears clones')
p.lock=nil; check(P.Use(s,now),'next available charge')
P.C.secondChance=false; check(not P.CanSave(s),'configuration'); P.C.secondChance=true
wall=true; hit(nil,90,true); check(not P.spent[p],'no rescue into blocked volume')
wall=false; hit(nil,63,true); check(P.spent[p],'unblocked lethal HP path')
-- A fake body's native hand proxy is displaced without issuing a new SWEP.
local other=P.owners[r]; other.choice=2
local weapon=ents.Create('weapon'); local hand=ents.Create('prop_physics')
weapon.fakeGun=hand; hand.fakeOwner=weapon; hand.GetMoveType=function() return MOVETYPE_NONE end
hand.OBBMins=function() return Vector(-2,-2,-2) end; hand.OBBMaxs=function() return Vector(2,2,2) end
rag.pos=r.pos+Vector(0,0,9); rag.fakeGun=hand; r.FakeRagdoll=rag; hand.pos=rag.pos+Vector(3,0,8)
local part={valid=true,IsMotionEnabled=yes,SetPos=proto.SetPos,Wake=noop}
BZ.Erasure.RagParts=function() return {{ph=part,pos=rag.pos,mins=Vector(-1,-1,-1),maxs=Vector(1,1,1)}} end
check(P.Use(other,now),'second owner fake charge')
other.choice=3
constraint.HasConstraints=yes
check(not P.Use(other,now) and other.swap==0,'no moving attached foreign bodies')
constraint.HasConstraints=no
check(P.Use(other,now) and r.FakeRagdoll==rag and part.pos:DistToSqr(r.pos)<.001 and hand.pos.x==r.pos.x+3 and weapon.fakeGun==hand,'safe fake exchange')
hooks.PlayerDeath(p); hooks.PlayerDisconnected(p)
check(not P.owners[p] and not P.spent[p] and P.owners[r],'independent cleanup')
hooks.ZB_EndRound()
check(not next(P.owners) and not hooks.Tick and hooks.EntityTakeDamage==native and not next(timers),'all inactive')
print('PARALLEL PARADOX server:',count,'checks with engine doubles')

-- Decode real packets in actual client handlers, exercise scales/selection and
-- hook lifetimes. Does not check fonts, shader output or PVS replication.
local serverChecks=count
SERVER=false; CLIENT=true
local enabled,n,language=false,0,'ru'
function LocalPlayer() return p end
function Color(...) return {...} end
function Material(path) return path end
function GetConVar() return {GetString=function() return language end} end
local width,height
function ScrW() return width end
function ScrH() return height end
local labels={}
surface={SetMaterial=noop,SetDrawColor=noop,CreateFont=noop,DrawPoly=noop,DrawTexturedRectUV=noop,DrawRect=noop}
draw={NoTexture=noop,SimpleTextOutlined=function(text,_,x,y)
    assert(text and x>0 and x<width and y>0 and y<height)
    labels[text]=true
end}
halo={Add=function(entities,_,_,_,passes,_,ignore)
    assert(entities[1].owner==p and ignore)
    n=n+passes
end}
local function play(frame)
    packet={table.unpack(frame[2])}
    receivers[frame[1]]()
    assert(#packet==0,'unread data')
end
local function lastOwnerFrame()
    for i=#frames,1,-1 do
        if frames[i][1]=='bz_pp_state' and frames[i][3]==p then return frames[i] end
    end
end
S.NewWheel=function(_,id) assert(id=='bz_pp_cycle'); return function(v) enabled=v end end
local function drawHUD()
    labels={}
    hooks.HUDPaint()
end
-- Preserve server entities until after the client reads their indices.
P.Apply(p); s=P.owners[p]; s.choice=2; p.view=Angle()
P.Use(s,now); p.view=Angle(0,60,0); P.Use(s,now); P.Sync(s)
local one,two=s.slots[1].e,s.slots[2].e
one.owner=p; two.owner=p
include('bizarre/cl_paradox.lua')
play(lastOwnerFrame()); hooks.PreDrawHalos()
check(enabled and n==4,'selected + normal owner halos')
one['BZ.PP.Master']=r; n=0; hooks.PreDrawHalos()
check(n==3,'do not outline other players doubles on entity index reuse')
one['BZ.PP.Master']=p
for _,resolution in ipairs({{800,600},{1280,720},{1920,1080},{3440,1440}}) do
    width,height=table.unpack(resolution)
    for i=1,3 do
        s.choice=i; P.Sync(s); play(lastOwnerFrame())
        for _,lang in ipairs({'en','ru'}) do
            language=lang; drawHUD()
            check(labels[P.names[i]],'translated labels on screen')
        end
    end
end
p.lock=true; P.Suppress(p); play(lastOwnerFrame()); drawHUD()
check(not enabled and labels[P.locale.ru.lock],'suppression stops input')
p.lock=nil; P.Remove(p); play(lastOwnerFrame())
check(not hooks.PreDrawHalos and not hooks.HUDPaint and not enabled,'remove client hooks')
print('PARALLEL PARADOX client:',count-serverChecks,'checks with net/renderer doubles')
