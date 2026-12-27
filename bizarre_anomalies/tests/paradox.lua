-- Use actual BZR server and client modules with deterministic engine doubles.
-- No Source physics, net transport, renderer or living Z-City organism here.
if os.getenv('BZ_FORM_I_ONLY') then return end
SERVER=true; CLIENT=false; HITGROUP_HEAD=1
BZ={}
dofile('tests/fixtures/locale.lua')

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
function mt:Cross(v) return Vector(self.y*v.z-self.z*v.y,self.z*v.x-self.x*v.z,self.x*v.y-self.y*v.x) end
function mt:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
mt.DotProduct=mt.Dot
function mt:LengthSqr() return self:Dot(self) end
function mt:Length() return math.sqrt(self:LengthSqr()) end
function mt:Length2D() return math.sqrt(self.x^2+self.y^2) end
function mt:GetNormalized() return self*(1/math.max(self:Length(),1e-8)) end
function mt:DistToSqr(b) return (self-b):LengthSqr() end
function mt:Distance(b) return (self-b):Length() end
function mt:Angle() return Angle(0,math.deg(math.atan(self.y,self.x)),0) end
function Angle(x,y,z) local v=Vector(x,y,z); v.p=x or 0; return v end
vector_origin=Vector()
IN_RELOAD=8; IN_ATTACK=1; IN_ATTACK2=2; IN_USE=4
MASK_SOLID_BRUSHONLY=16395; MASK_SHOT=1174421507; MOVETYPE_WALK=2; MOVETYPE_LADDER=9; MOVETYPE_NONE=0
DMG_FALL=32; DMG_CRUSH=64; DMG_PREVENT_PHYSICS_FORCE=128; DMG_BULLET=1; DMG_BUCKSHOT=2; DMG_CLUB=4; DMG_SLASH=8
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
local simulate
local function tick(dt)
    step=step+1; now=now+dt
    if hooks.Tick then hooks.Tick() end
    simulate(dt)
end
local packet,frames,channel={},{}
local function write(v) packet[#packet+1]=v end
local function read() return table.remove(packet,1) end
net={Receive=function(k,f) receivers[k]=f end,Start=function(k) channel=k; packet={} end,
    WriteUInt=write,WriteFloat=write,WriteBool=write,WriteString=write,WriteEntity=write,WriteVector=write,
    ReadUInt=read,ReadFloat=read,ReadBool=read,ReadString=read,ReadEntity=read,ReadVector=read,
    Send=function(p) frames[#frames+1]={channel,packet,p} end}
net.SendPAS=net.Send
function RecipientFilter() return {AddPlayer=noop,
    AddPAS=function(s,point) s.pas=point end,AddPVS=function(s,point) s.pvs=point end} end
local cls={}
scripted_ents={Register=function(c,name) cls[name]=c end}
local wall,grounded,aim,mesh=false,true
local function trace(t)
    local a,b=t.start,t.endpos
    if a.z>b.z and b.z<=0 and a.x==b.x and a.y==b.y and grounded then
        return {Hit=true,HitPos=Vector(a.x,a.y,0),HitNormal=Vector(0,0,1)}
    end
    if wall then return {Hit=true,HitPos=a,StartSolid=t.mins~=nil} end
    if (b-a):Length()>2000 and aim then return {Hit=true,Entity=aim} end
    return {Hit=false,HitPos=b}
end
util={TraceHull=trace,TraceLine=trace,IsInWorld=yes,AddNetworkString=noop}
local area={IsValid=yes,IsBlocked=no,GetClosestPointOnArea=function(_,p) return p end,GetAdjacentAreas=function() return {} end}
navmesh={IsLoaded=function() return mesh end,IsGenerating=no,GetNavAreaCount=function() return mesh and 5 or 0 end,
    GetNearestNavArea=function() if mesh then return area end end}
local computes,updates,partial=0,0,false
-- Deliberately model Compute returning false with a valid partial path.
-- Physical motion here only simulates the native NextBot engine.
function Path(kind)
    assert(kind=='Follow')
    return {GetCurrentGoal=function(self) return {pos=self.goal} end,SetMinLookAheadDistance=noop,SetGoalTolerance=function(self,n) self.stop=n end,
        Invalidate=function(self) self.goal=nil end,IsValid=function(self) return self.goal~=nil end,
        Compute=function(self,e,v) computes=computes+1; self.goal=v; return not partial end,
        Update=function(self,e)
            assert(self.goal and not partial)
            updates=updates+1
            local delta=self.goal-e.pos
            if delta:Length2D()<=self.stop then self:Invalidate(); return end
            e.loco.direction=delta:GetNormalized()
        end}
end
constraint={HasConstraints=no}
local shots=0
util.IsValidModel=yes
angle_zero=Angle()
local proto={valid=true,IsPlayer=no,IsRagdoll=no,IsWorld=no,IsBot=no,IsAdmin=no,InVehicle=no,Crouching=no,
    IsBerserk=no,HasGodMode=no,SetOwner=noop,SetLagCompensated=noop,SetSolid=noop,SetMoveType=noop,SetCollisionBounds=noop,
    SetNotSolid=noop,SetModel=noop,SetSkin=noop,SetMaterial=noop,SetColor=noop,SetPoseParameter=noop,SetNoDraw=noop,
    SetModelScale=noop,GetModelScale=noop,GetSkin=noop,GetMaterial=noop,GetColor=noop,GetPlayerColor=noop,
    GetBodyGroups=function() return {} end,GetMaterials=function() return {} end,SetMaxHealth=noop,
    GetModel=function() return 'dummy' end,GetSequence=function() return 7 end,
    GetCycle=function() return .45 end,GetPlaybackRate=function() return 1 end,GetRunSpeed=function() return 240 end,
    ResetSequence=function(self,s) self.seq=s end,LookupSequence=function() return 3 end,SetCycle=noop,
    GetHull=function() return Vector(-16,-16,0),Vector(16,16,72) end,SetPlaybackRate=noop,TestPVS=no}
proto.GetWalkSpeed=function() return 150 end
proto.Team=function() return 1 end; proto.SteamID=function() return 'TEST' end
proto.GetFOV=function() return 90 end
proto.GetForward=function(self) return self.view:Forward() end
proto.IsDormant=no; proto.IsWeapon=no; proto.GetKeyValues=noop; proto.GetActiveWeapon=noop
proto.IsOnFire=no; proto.EmitSound=noop; proto.StopSound=noop; proto.SetCustomCollisionCheck=noop; proto.DrawShadow=noop; proto.GetNoDraw=no
proto.SetSequence=proto.ResetSequence
proto.GetSequenceGroundSpeed=function() return 0 end
proto.SetVelocity=noop
proto.GetVelocity=function(self) return self.velocity or vector_origin end
COLLISION_GROUP_PASSABLE_DOOR=15
proto.GetCollisionGroup=function(e) return e.collision or 0 end
proto.SetCollisionGroup=function(e,v) e.collision=v end
proto.SetRenderMode=noop; proto.SetupBones=noop
proto.GetPhysicsObjectCount=function() return 0 end
proto.GetColor=function() return {a=255} end
proto.UserID=function(self) return 120+self.id end
proto.SetEyeAngles=function(self,view) self.view=view end
proto.SetNWAngle=noop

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
function proto:GetSlowWalkSpeed() return 94 end
function proto:GetMaxHealth() return 100 end
function proto:FrameAdvance() self.animation=((self.animation or 0)+.03*(self.rate or 1))%1 end
function proto:SetPlaybackRate(rate) self.rate=rate end
function proto:ResetSequence(seq) self.seq=seq; self.resets=(self.resets or 0)+1 end
function proto:Health() return self.hp end
function proto:SetHealth(v) self.hp=v end
function proto:Remove() self.valid=false; if self.OnRemove then self:OnRemove() end end
function proto:Spawn() if self.Initialize then self:Initialize() end end
function proto:Explode() self.Exploded=true; shots=shots+1; self:Remove() end
for _,tag in ipairs({'Vector','Float','Entity','Int','String','Bool'}) do
    proto['SetNW'..tag]=function(self,k,v) self[k]=v end
    proto['GetNW'..tag]=function(self,k,d) return self[k] or d end
end
-- Optionally drive exactly the upstream base_nextbot BehaveStart and
-- BehaveUpdate with the addon's coroutine. The engine Path remains a double.
local baseFile=os.getenv('BZ_NEXTBOT_SOURCE')
local base={}
if baseFile then
    local f=assert(io.open(baseFile))
    local code=f:read('*a'):gsub('\r',''); f:close()
    for _,name in ipairs({'BehaveStart','BehaveUpdate'}) do
        local method=assert(code:match('(function ENT:'..name..'%b().-\nend)'))
        assert(load(method:gsub('!', 'not '),'@'..name,'t',setmetatable({ENT=base},{__index=_G})))()
    end
end
local objects={}
function Entity(i) return objects[i] end
function Player(i) return objects[i] end
ents={FindAlongRay=function() return {} end,FindInSphere=function() return {} end,Create=function(name)
    local obj=setmetatable({class=name,id=#objects+1,pos=Vector(),view=Angle(),hp=63},
        {__index=function(_,k) return cls[name] and cls[name][k] or proto[k] end})
    if cls[name] then
        obj.loco={SetStepHeight=noop,SetAcceleration=noop,SetDeceleration=noop,SetMaxYawRate=noop,
            SetDeathDropHeight=noop,SetJumpGapsAllowed=noop,IsUsingLadder=no,IsOnGround=yes,IsStuck=function(l) return l.stuck end,
            ClearStuck=function(l) l.stuck=false end,SetVelocity=function(l,v) l.v=v end,
            GetVelocity=function(l) return l.v or vector_origin end,FaceTowards=function(_,v) obj.view=(v-obj.pos):Angle() end,
            SetDesiredSpeed=function(l,v) l.speed=v end,GetDesiredSpeed=function(l) return l.speed end}
        if baseFile then base.BehaveStart(obj)
        else obj.BehaveThread=coroutine.create(function() obj:RunBehaviour() end) end
    end
    objects[obj.id]=obj
    return obj
end}
simulate=function(dt)
    for _,obj in ipairs(objects) do
        if obj.valid and obj.BehaveThread then
            local l=obj.loco
            l.direction=nil
            if baseFile then base.BehaveUpdate(obj,dt) else assert(coroutine.resume(obj.BehaveThread)) end
            if l.direction then
                local speed=math.Approach(l:GetVelocity():Length2D(),l.speed,810*math.min(dt,.1))
                l.v=l.direction*speed
                obj.view=l.direction:Angle()
                obj.pos=obj.pos+l.v*math.min(dt,.1)
            else l.v=vector_origin end
            obj:BodyUpdate()
        end
    end
end
local function person(pos)
    local p=ents.Create('player'); p.IsPlayer=yes; p:SetPos(pos)
    p.organism={owner=p,alive=true,blood=4200,brain=.2,wounds={{bleed=2}}}
    return p
end
local p,q,r=person(Vector()),person(Vector(660,0,0)),person(Vector(360,0,0))
local function damage(d)
    return {n=d,GetDamageType=function() return DMG_BULLET end,IsBulletDamage=no,GetInflictor=noop,GetAttacker=noop,GetDamage=function(self) return self.n end,SetDamage=function(self,n) self.n=n end,SetDamageForce=noop}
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
BZ.Mirror={IsRedirecting=no}; BZ.HipBusy=no; BZ.Doors={Controls=no,Manages=no}; BZ.Puppet={IsBusy=blocked}
BZ.Evade={IsLocked=no,IsCaptured=no}; BZ.Erasure={IsActive=no,IsAffected=no}
BZ.ZCity={Amputate=function(u,list) amputated=u; assert(#list==4) end}
include('bizarre/sh_paradox.lua')
include('bizarre/sv_paradox.lua')
local P=BZ.Paradox
check(cls[P.class].Type=='nextbot' and cls[P.class].Base=='base_nextbot','native NextBot')
check(not P.Apply(p) and not hooks.Tick,'no mesh no grant')
mesh=true; navmesh.IsGenerating=yes
check(not P.Apply(p) and not hooks.Tick,'no grant while generating')
navmesh.IsGenerating=no
mesh=true
S.owners[p]={}; check(not P.Apply(p),'Schultz I'); S.owners[p]=nil
BZ.Revenant.owners[p]={}; check(not P.Apply(p),'Schultz II'); BZ.Revenant.owners[p]=nil
check(P.Apply(p) and P.Apply(r) and not P.Apply(p) and hooks.EntityTakeDamage~=native,'independent grants')
local s=P.owners[p]
packet={false}; receivers.bz_pp_cycle(1,p)
check(s.choice==2,'wheel')
hooks.KeyPress(p,IN_USE); hooks.PlayerUse(p,ents.Create('prop_door_rotating')); tick(.06)
check(not s.slots[1],'native door priority')
local rag=ents.Create('prop_ragdoll'); rag.IsRagdoll=yes; p.FakeRagdoll=rag
hooks.KeyPress(p,IN_USE); tick(.18)
check(not s.slots[1],'one tap in fake')
hooks.KeyPress(p,IN_USE); tick(.06)
local x=s.slots[1]
check(x and x.hp==60 and not x.target and not x.ends,'two taps first slot')
tick(.5); check(not s.slots[2] and x.seq=='idle','no repeat from holding, idle mimic')
hooks.KeyPress(p,IN_USE); tick(.35); hooks.KeyPress(p,IN_USE); tick(.06)
check(not s.slots[2],'tap expired')
p.organism.otrub=true; tick(.06); check(not s.tap and not P.Use(s,now),'lost consciousness')
p.organism.otrub=false; p.FakeRagdoll=nil
p.view=Angle(0,60,0)
check(P.Use(s,now) and not P.Use(s,now),'two slots only')
local y=s.slots[2]
check(not y.ends and not s.charges,'no lifetimes or charge timers')
check(P.Select(s.slots,p:EyePos(),p.view:Forward())==2,'closest by angle')
p.view=Angle()
check(P.Use(s,now,true) and s.focus==1,'select first')
do
    local old1,old2=x.e.pos,y.e.pos
    x.e.pos=Vector(100,5,0); y.e.pos=Vector(550,0,0)
    check(P.Candidates(s,false)[1]==x and P.Candidates(s,true)[1]==y,'nearest and farthest ordinary choices')
    aim=x.e
    check(P.Select(s.slots,p:EyePos(),p.view:Forward())==1,'actual ray over slightly more centred distant outline')
    aim=nil; x.inv=true
    check(P.Candidates(s,false)[1]==y and P.Candidates(s,true)[1]==y,'ignore nearer immortal')
    x.inv=false; y.e.IsMarkedForDeletion=yes
    check(#P.Candidates(s,true)==1,'do not use pending removal')
    y.e.IsMarkedForDeletion=nil; x.e.pos,y.e.pos=old1,old2
end
local ends=x.ends
aim=q
check(P.Use(s,now,true) and x.target==q and x.ends==ends and x.hp==60,'redirect without renewal')
tick(.1); check(x.e.pos.x>72 and x.seq=='walk','walk through native follower')
local builds,resets,cycle=computes,x.e.resets,x.e.animation
for _=1,3 do tick(.01) end
check(computes==builds and updates>=4 and x.e.resets==resets and cycle~=x.e.animation,'cycle advances without resetting gait or replanning')
aim=nil; p.view=Angle(0,177,0)
check(P.Use(s,now,true) and not x.target,'recall')
p.view=Angle(); s.choice=3
local a,b=p.pos,x.e.pos
wall=true
check(not P.Use(s,now) and s.swap==0 and p.pos==a,'blocked hull')
wall=false; grounded=false
check(not P.Use(s,now) and s.swap==0,'no floor')
grounded=true
check(P.Use(s,now) and p.pos:DistToSqr(b)<.01 and x.e.pos:DistToSqr(a)<2 and x.identity==now+2.5 and not x.gun,'exchange + identity')
check(p.hp==63 and p.organism.blood==4200 and s.swap==now+8 and not P.Use(s,now),'state and cooldown')
local function issue(x,op,serial)
    tick(.14)
    packet={x.slot,x.e.id,serial or x.serial,op}
    receivers.bz_pp_order(38,x.s.p)
end
issue(y,P.dismiss,y.serial+1)
check(s.slots[2]==y,'stale generation ignored')
wall=true; issue(y,P.replace); wall=false
check(s.slots[2]==y and not y.dead,'failed replacement preserves original')
for i=1,50 do
    issue(y,P.replace)
    assert(y.dead and not y.e.valid and s.slots[2]~=y and s.slots[1]==x)
    y=s.slots[2]
end
local function liveActors()
    local n=0
    for _,e in ipairs(objects) do if e.valid and e.class==P.class then n=n+1 end end
    return n
end
check(liveActors()==2 and not next(s.falls),'bounded rapid replace')
check(y.e.collision==COLLISION_GROUP_PASSABLE_DOOR and y.forming==now+.82,'passable until the closing transient')
do
    local tr=util.TraceHull
    util.TraceHull=function(v)
        if v.ignoreworld then return {Hit=v.filter(q),StartSolid=true} end
        return tr(v)
    end
    tick(.84)
    check(y.forming and y.e.collision==COLLISION_GROUP_PASSABLE_DOOR,'do not trap a player during reconstruction')
    util.TraceHull=tr
    tick(.26)
    check(not y.forming and y.e.collision==0,'previous collisions restored when clear')
end
tick(360); check(s.slots[1]==x and s.slots[2]==y,'no timeout')
hooks.EntityTakeDamage(y.e,damage(19)); check(y.hp==41,'one damage debit')
hooks.EntityTakeDamage(y.e,damage(41)); check(not s.slots[2] and shots==0,'no blast on destruction')
local falling=next(s.falls)
check(IsValid(falling) and falling.class=='prop_ragdoll','uses server bones without SetupBones')
s.choice=2; aim=q; check(P.Use(s,now),'immediate reuse')
local bomb=s.slots[2]; q.pos=bomb.e.pos+Vector(40,0,0); bomb.e.view=Angle(); tick(.1)
check(bomb.kick and not bomb.grenade and not bomb.warn,'unarmed close HUNT kicks without automatic grenade')
q.pos=Vector(810,0,0); tick(.5)
check(shots==0 and s.slots[2]==bomb,'no explosion on evasion')
-- Order/physics boundary. Supply is debited before the launch. The engine
-- double reports a collision and expiry; it does not simulate VPhysics.
do
    local oldHg=hg
    local tackled=0
    hg={Fake=function(target) assert(target==q); tackled=tackled+1 end}
    local function grenade(class,projectile,n)
        local g=ents.Create(class)
        g.ENT=projectile; g.WorldModel='models/test.mdl'; g.count=n
        g.GetOwner=function() return p end; g.GetShowGrenade=yes; g.GetShowPin=yes
        return g
    end
    local frag=grenade('weapon_hg_grenade_tpik','ent_hg_grenade_m67',2)
    local flash=grenade('weapon_hg_flashbang_tpik','ent_hg_grenade_flashbang',1)
    scripted_ents.GetStored=yes
    p.GetWeapons=function() return {frag,flash} end
    p.GetActiveWeapon=noop
    p.inventory={Weapons={[flash.class]=flash}}
    local sync=0
    p.SetNetVar=function(_,key) if key=='Inventory' then sync=sync+1 end end
    frag.ReadyToThrow=true
    issue(bomb,P.frag)
    check(frag.count==2 and not bomb.grenade,'refuse pulled pin')
    frag.ReadyToThrow=false
    issue(bomb,P.frag)
    check(frag.count==1 and bomb.grenade.kind==1,'one debit from owner stack')
    issue(bomb,P.flash)
    check(flash.count==1 and bomb.grenade.kind==1,'single cargo slot')
    P.Dress(bomb)
    check(bomb.e['BZ.PP.Model']==frag.WorldModel,'grenade proxy in pursuit')
    proto.LookupBone=noop
    proto.GetPhysicsObject=function(e) return {valid=true,SetVelocity=function(_,v) e.impulse=v end,
        GetVelocity=function() return e.impulse or vector_origin end} end
    proto.AddCallback=function(e,k,f) e[k]=f; return k end
    proto.RemoveCallback=function(e,_,k) e[k]=nil end
    proto.Arm=function(e,t) e.armed=(e.armed or 0)+1; e.timer=t end
    proto.timeToBoom=3
    q.SetVelocity=function(u,v) u.velocity=v end
    local function launch(t)
        P.Retarget(bomb,q)
        bomb.e.view=Angle()
        q.pos=bomb.e.pos+Vector(158,0,0)
        bomb.e.loco.v=Vector(197,0,0); bomb.runup=t-.2
        P.traces=8; P.paths=2
        P.Hunt(bomb,t,.08,q)
        return bomb.dive and bomb.dive.rag
    end
    local t=now+5
    q.pos=bomb.e.pos+Vector(42,0,0)
    P.Retarget(bomb,q); bomb.e.view=Angle(); bomb.e.loco.v=vector_origin
    local prevHull=util.TraceHull
    util.TraceHull=function() return {StartSolid=true} end
    P.traces=32; local count=#objects
    P.Hunt(bomb,t-.4,.08,q)
    check(#objects==count and bomb.grenade and not bomb.kick,'no point loses neither cargo nor priority')
    util.TraceHull=prevHull
    P.Hunt(bomb,t,.08,q)
    check(not bomb.kick and not bomb.grenade and objects[#objects].class==frag.ENT,'point blank carrier uses grenade before kick')
    check(objects[#objects].impulse:LengthSqr()==0,'stationary carrier imparts no artificial throw')
    check(bomb.e:GetNWString('BZ.PP.Model')=='','release clears hand immediately')
    local classes={grenade='m67',f1='',rgd='rgd5',type59='type59',hl2nade='hl2grenade',flashbang='flashbang',
        pipebomb='pipebomb',flaszarya='zarya',rgogr='impactrgo',mk2='mk2gren',stilya='steilhandgren',
        eihandgranat='eihandgren',gebalteladung='gebalteladun',rpg40='rpg40'}
    local wfa={flaszarya=true,rgogr=true,mk2=true,stilya=true,eihandgranat=true,gebalteladung=true,rpg40=true}
    for name,suffix in pairs(classes) do
        local class='weapon_hg_'..name..(name=='rpg40' and '' or '_tpik')
        local ent='ent_hg_grenade'..(suffix=='' and '' or '_'..suffix)
        local full=os.getenv('BZ_ZCITY_FULL_ROOT')
        local path=full and full..'/lua'
        if wfa[name] then path=os.getenv('BZ_WFA_ROOT') end
        if path then
            local f=assert(io.open(path..'/weapons/'..class..'.lua'))
            local declared=f:read('*a'):match('SWEP%.ENT%s*=%s*"([^"]+)"')
            f:close()
            check(declared==ent,'Z-City declares '..class..' -> '..ent)
        end
        local active=grenade(class,ent,2)
        active.Thrower=p -- after a successful ResetThrow
        local kind=(name=='flashbang' or name=='flaszarya') and 2 or 1
        p.GetActiveWeapon=function() return active end
        p.GetWeapons=function() return {frag,flash,active} end
        P.Retarget(bomb,q)
        bomb.kickAt=0; P.Kick(bomb,q,t-1)
        check(P.GiveGrenade(bomb,kind) and active.count==1 and not bomb.kick,'prioritize held class over other stacks '..name)
        bomb.e.loco.v=Vector(103,-39,7)
        P.traces=24
        P.Hunt(bomb,t,.08,q)
        local launched=objects[#objects]
        check(not bomb.grenade and launched.class==ent and launched.impulse:DistToSqr(bomb.e.loco.v)==0,'exact carrier velocity '..name)
        check(launched.team==1 and launched.steamid=='TEST' and launched.timer,'native attribution '..name)
        active:Remove()
    end
    p.GetWeapons=function() return {frag,flash} end
    p.GetActiveWeapon=noop
    frag.count=2
    check(P.GiveGrenade(bomb,1),'reload after committed release')
    P.Retarget(bomb,q)
    wall=true; check(not launch(t),'blocked dive')
    wall=false
    local rag=launch(t)
    check(IsValid(rag) and bomb.diveAt>=t+12 and bomb.diveAt<=t+15,'run-up creates one physical rag with cooldown')
    local world=ents.Create('worldspawn')
    world.IsWorld=yes
    local collision=damage(150)
    collision.GetDamageType=function() return DMG_CRUSH end
    collision.GetInflictor=function() return q end
    hooks.EntityTakeDamage(rag,collision)
    check(bomb.hp==60 and collision.n==0 and bomb.dive,'tackle ignores own contact')
    local shot=damage(13)
    shot.IsBulletDamage=yes
    hooks.EntityTakeDamage(rag,shot)
    check(bomb.hp==47 and bomb.dive,'live weapon damage during flight')
    rag:PhysicsCollide({Speed=210,HitEntity=q,OurOldVelocity=Vector(199,27,-16)})
    P.StepDive(bomb,t+.12)
    local first=objects[#objects]
    check(tackled==1 and q.velocity.x==150 and first.class==frag.ENT and first.owner==p,'contact knockdown and correct native projectile')
    check(first.impulse:DistToSqr(Vector(199,27,-16))==0,'use pre-collision velocity at contact')
    check(not bomb.grenade and math.abs(first.timer+first.timeToBoom-t-.60)<.001,'one short native fuse')
    local landing=damage(220)
    landing.GetDamageType=function() return DMG_FALL end
    landing.GetInflictor=function() return world end
    hooks.EntityTakeDamage(rag,landing)
    check(bomb.hp==47 and not bomb.dead,'landing preserves remaining HP')
    P.StepDive(bomb,t+.85)
    check(tackled==1 and first==objects[#objects],'no second grenade or hit during recovery')
    P.StepDive(bomb,t+1.4)
    check(not IsValid(rag) and not bomb.dive and bomb.target==q,'stand and retain hunt')
    check(not launch(t+2),'dive cooldown')
    check(P.GiveGrenade(bomb,2) and sync==1 and not IsValid(flash) and not p.inventory.Weapons[flash.class],'last flashbang removed from inventory')
    P.Dress(bomb)
    check(bomb.e['BZ.PP.Model']==flash.WorldModel,'correct M84 proxy')
    local full=os.getenv('BZ_ZCITY_FULL_ROOT')
    local nativeFlash=full and dofile('tests/fixtures/paradox_flash.lua')(full,q,check)
    t=t+16; rag=launch(t)
    rag.impulse=Vector(137,8,-58)
    P.StepDive(bomb,t+.69)
    local released=objects[#objects]
    check(released.class==flash.ENT and not bomb.grenade and tackled==1,'miss releases real flashbang without knockdown')
    check(released.impulse:DistToSqr(rag.impulse)==0,'M84 inherits rag movement on miss')
    check(released.armed==1 and released.Owner==p and released.pos.z>rag:WorldSpaceCenter().z,'M84 armed once in free space')
    if nativeFlash then nativeFlash(t+.69) end
    P.StepDive(bomb,t+1.5)
    check(P.GiveGrenade(bomb,1) and not IsValid(frag),'final frag in stack spent once')
    t=t+16; rag=launch(t)
    P.Retarget(bomb,nil,P.O.HOLD)
    P.StepDive(bomb,t+.7)
    check(bomb.grenade and objects[#objects]==rag,'order change cancels pending use')
    check(not rag:GetNWBool('BZ.PP.Grin'),'rag leaves HUNT expression on new order')
    local onMesh=P.OnMesh
    P.OnMesh=no
    P.StepDive(bomb,t+2.4)
    check(IsValid(rag) and bomb.dive and not bomb.dead,'no support keeps the vulnerable rag in place')
    P.OnMesh=onMesh
    P.StepDive(bomb,t+4.1)
    check(not IsValid(rag) and bomb.order==P.O.HOLD,'new order survives get-up')
    local cargo,prior=bomb.grenade,bomb.e.pos
    check(P.Spawn(s,2,nil,t,false,bomb),'recreate loaded clone')
    check(not bomb.grenade and s.slots[2].grenade==cargo,'recreation transfers the one cargo slot')
    bomb=s.slots[2]
    P.Retarget(bomb,q); q.pos=bomb.e.pos+Vector(37,0,0)
    bomb.e.view=Angle(); P.traces=32; P.Hunt(bomb,t+4.3,.08,q)
    check(not bomb.grenade,'retargeted carrier can still deliver after getup and recreation')
    bomb.e.pos=prior
    P.Retarget(bomb,q)
    bomb.kickAt=0
    q.velocity=nil
    P.Kick(bomb,q,t+3)
    wall=true; P.StepKick(bomb,t+3.36); wall=false
    check(not q.velocity,'obstruction at impact cancels kick')
    P.StepKick(bomb,t+4); P.Kick(bomb,q,t+5)
    check(not bomb.kick,'five-second cooldown applies after miss')
    local traceKick=util.TraceHull
    util.TraceHull=function() return {Hit=true,Entity=q} end
    P.Kick(bomb,q,t+8)
    P.StepKick(bomb,t+8.34)
    check(q.velocity and q.velocity.x==150,'native kick impulse on first hit')
    util.TraceHull=traceKick
    P.StepKick(bomb,t+9)
    check(not bomb.laugh,'kick without knockdown does not taunt')
    local victim=ents.Create('prop_ragdoll')
    victim.IsRagdoll=yes; victim.GetPhysicsObject=noop; victim.pos=q.pos
    local rand=math.random
    math.random=function(n,...) if n==5 then return 5 end return rand(n,...) end
    hg.Fake=function(u) u.FakeRagdoll=victim end
    util.TraceHull=function() return {Hit=true,Entity=q} end
    local voiced,muted={},{}
    bomb.e.EmitSound=function(_,path) if path:find('paradox/') then voiced[#voiced+1]=path end end
    bomb.e.StopSound=function(_,path) muted[#muted+1]=path end
    bomb.e.SequenceDuration=function() return 2.8 end
    P.Kick(bomb,q,t+14); P.StepKick(bomb,t+14.35)
    P.Update(bomb,t+14.75)
    check(bomb.laugh and not bomb.drive and bomb.e.rate==1.4 and bomb.laugh.ends==t+16.75,'confirmed knockdown pauses for accelerated native taunt')
    check(#voiced==1 and voiced[1]:find('/kick_'),'one short laugh at taunt start')
    P.Update(bomb,t+16.8)
    check(not bomb.laugh and bomb.target==q,'pursuit resumes after native laugh')
    bomb.e.LookupSequence=function() return -1 end
    P.Laugh(bomb,victim,t+18)
    check(not bomb.laugh.animated and bomb.laugh.ends==t+18.8,'missing laugh sequence uses brief rest')
    P.Retarget(bomb,nil)
    check(not bomb.laugh and #muted==1,'new order cancels pause and voice')
    bomb.s.quietUntil=nil
    bomb.talkAt=t+40
    P.Chatter(bomb,t+39); P.Chatter(bomb,t+40); P.Chatter(bomb,t+41)
    check(#voiced==3 and voiced[3]:find('/laugh_'),'idle speech starts once after delay')
    BZ.TimeStop.world={}; P.Update(bomb,t+41); BZ.TimeStop.world=nil
    check(#muted==2 and bomb.frozen,'stop active speech during time stop')
    P.Update(bomb,t+41.1)
    P.Retarget(bomb,q); bomb.talkAt=0; bomb.drive=true
    P.Chatter(bomb,t+60)
    check(#voiced==4 and voiced[4]:find('/hunt_'),'pursuit lines only during chase')
    local second={s={},e=ents.Create(P.class),order=P.O.HUNT,target=q}
    second.e.pos=bomb.e.pos
    second.e.EmitSound=bomb.e.EmitSound
    P.Voice(second,'hunt',t+60)
    check(#voiced==4,'nearby owners do not talk over one another')
    second.e:Remove()
    BZ.Mandom.TemporalBusy=yes; P.Update(bomb,t+60); BZ.Mandom.TemporalBusy=no
    check(#muted==3,'rewind stops the current line')
    P.Retarget(bomb,nil); bomb.frozen=nil; bomb.last=now
    bomb.e.EmitSound=nil; bomb.e.StopSound=nil
    bomb.e.LookupSequence=nil; q.FakeRagdoll=nil; math.random=rand; util.TraceHull=traceKick
    -- Kill the actual server actor via each entry point, including in
    -- flight. Expired/dismissed/sacrificed actors are not combat deaths.
    do
        local standin={p=p,slots={},debris={},falls={},clearing=true}
        local nativeStrip=0
        for name,suffix in pairs(classes) do
            local class='weapon_hg_'..name..(name=='rpg40' and '' or '_tpik')
            local ent='ent_hg_grenade'..(suffix=='' and '' or '_'..suffix)
            for _,cause in ipairs({'hurt','killed','rest','dive','dismiss','sacrifice','expired','lost'}) do
                local clone=P.Spawn(standin,1,nil,now,false)
                local g=grenade(class,ent,1)
                p.inventory.Weapons[class]=g
                p.GetActiveWeapon=function() return g end
                p.GetWeapons=function() return {g} end
                p.GetWeapon=function(_,c) if c==class then return g end end
                p.SelectWeapon=function(_,c) assert(c==S.C.hands) end
                p.StripWeapon=function(_,c) assert(c==class); nativeStrip=nativeStrip+1; g:Remove() end
                local kind=(name=='flashbang' or name=='flaszarya') and 2 or 1
                check(P.GiveGrenade(clone,kind) and not IsValid(g) and g.count==0
                    and not p.inventory.Weapons[class] and not P.GiveGrenade(clone,kind),'remove last '..class..' once')
                local last=Vector(175,-57,14)
                clone.e.loco.v=last
                clone.releaseRetry=now+2
                P.traces=0
                local hit=clone.e
                local hand=clone.e:WorldSpaceCenter()+Vector(12,7,-10)
                clone.e.LookupBone=function() return 1 end
                clone.e.GetBoneMatrix=function() return {GetTranslation=function() return hand end} end
                local firstIndex=#objects+1
                local flashTest
                if cause=='hurt' then
                    if kind==2 and full and (name=='flashbang' or os.getenv('BZ_WFA_ROOT')) then
                        flashTest=dofile('tests/fixtures/paradox_flash.lua')(full,q,check,
                            name=='flaszarya' and os.getenv('BZ_WFA_ROOT'))
                    end
                    hooks.EntityTakeDamage(hit,damage(70))
                    if flashTest then flashTest(now) end
                elseif cause=='killed' then
                    clone.velocity=last; clone.animationTime=now; hit.hp=0; hit.loco.v=vector_origin
                    hit:OnKilled(damage(100))
                elseif cause=='rest' then
                    last=vector_origin; hit.loco.v=last
                    hit:OnTakeDamage(damage(61))
                elseif cause=='dive' then
                    hit=ents.Create('prop_ragdoll'); hit.pos=clone.e.pos+Vector(121,20,0)
                    last=Vector(340,-19,-107)
                    hit.impulse=last; hit.BZParallel=clone
                    hand=hit:WorldSpaceCenter()+Vector(15,2,-4)
                    clone.dive={rag=hit,dir=Vector(1,0,0),hand={valid=true,GetPos=function() return hand end}}
                    hooks.EntityTakeDamage(hit,damage(100))
                else
                    P.Destroy(clone,cause)
                end
                P.Broken(clone,damage(75))
                local spawned=0
                for i=firstIndex,#objects do
                    local v=objects[i]
                    if v.class==ent then
                        spawned=spawned+1
                        assert(v.timer and v.owner==p and (kind==1 or v.armed==1))
                        assert(v.impulse:DistToSqr(last)<.001 and v.pos:DistToSqr(hand)<.001)
                        v:Remove()
                    end
                end
                local combat=cause=='hurt' or cause=='killed' or cause=='rest' or cause=='dive'
                check(clone.dead and spawned==(combat and 1 or 0) and not clone.grenade,
                    'native death release '..class..' '..cause)
                if IsValid(hit) and not combat then hit:Remove() end
                P.CleanFalls(standin,now+5)
            end
        end
        check(nativeStrip==14*8,'issued one native strip per consumed final item')
        p.SelectWeapon=nil; p.StripWeapon=nil; p.GetWeapon=nil; p.GetActiveWeapon=noop
    end
    hg=oldHg; proto.AddCallback=nil; proto.RemoveCallback=nil; proto.GetPhysicsObject=nil
    proto.LookupBone=nil; proto.timeToBoom=nil; proto.Arm=nil
    p.GetWeapons=nil; p.GetActiveWeapon=nil; p.SetNetVar=nil; p.inventory=nil
    q.velocity=nil; q.SetVelocity=nil; q.pos=Vector(810,0,0)
    first:Remove()
end
do
    local find,held=ents.FindInSphere,S.Held
    local gun=ents.Create('weapon_test')
    gun.GetHoldType=function() return 'pistol' end
    ents.FindInSphere=function() return {q} end
    S.Held=function(u) if u==q then return gun end end
    local old,view,priorAim=q.pos,q.view,aim
    aim=nil
    q.pos=bomb.e.pos+Vector(245,0,0); q.view=Angle()
    P.Retarget(bomb,nil,P.O.MIMIC)
    P.traces=40; P.paths=10
    P.Behave(bomb,now,.08)
    local m=bomb.roam
    check(m.look==q and not m.react and m.attend>=now+1 and m.attend<=now+3,'STANDARD glances at an armed passer-by')
    P.Behave(bomb,now+1.5,.08)
    check(m.look==q and m.dest and bomb.drive,'glancing does not interrupt a route')
    local dest=m.dest
    for i=1,11 do
        bomb.e.pos=bomb.e.pos+Vector(3,0,0)
        P.Behave(bomb,now+1.5+i*.25,.08)
    end
    check(not m.look and not m.react and m.dest==dest,'one glance then resume even if passer-by stays')
    local barrel=0
    P.traces=24; P.paths=3
    isangle=isvector
    gun.cache_trace={}
    local cache=gun.cache_trace
    gun.GetTrace=function(w)
        w.cache_trace={}; return q:EyePos(),Angle(0,barrel,0)
    end
    q.view=Angle(0,180,0)
    P.Behave(bomb,now+4.55,.08)
    check(not m.react and gun.cache_trace==cache,'barrel wins over eye angle, shot cache restored')
    barrel=180
    wall=true; P.Behave(bomb,now+4.8,.08); wall=false
    check(not m.react,'no threat through a wall')
    P.Behave(bomb,now+5.05,.08)
    check(m.react=='flee' and m.person==q and m.fast and m.dest~=dest,'STANDARD immediately runs on muzzle threat')
    P.Command(bomb,11)
    P.traces=60; P.paths=10
    P.Behave(bomb,now+6,.08)
    m=bomb.roam
    check(m.pressure>now+6 and m.weave and (m.weave-bomb.e.pos):Dot(m.dest-bomb.e.pos)>0,'aimed SHY seeks a diagonal exit')
    local dodge=m.weave
    P.Behave(bomb,now+6.27,.08)
    check(m.weave==dodge,'SHY commits to first side step')
    local oldpos=bomb.e.pos
    bomb.e.pos=dodge
    P.Behave(bomb,now+7.18,.08)
    check(m.weave and m.weave~=dodge and m.weave.x<dodge.x,'second leg still gains distance')
    bomb.e.pos=oldpos
    local hull=util.TraceHull
    util.TraceHull=function() return {Hit=true} end
    P.Command(bomb,11); P.Behave(bomb,now+8,.08)
    check(not bomb.roam.weave and bomb.roam.dest,'no forced lateral move in a narrow passage')
    -- A post clips the right shoulder in a tight passage. First local
    -- bypass fails. The other shoulder and its forward run are clear.
    local built,path,goal=computes,bomb.path,bomb.goal
    local probes=0
    util.TraceHull=function(t)
        probes=probes+1
        return {Hit=probes==1}
    end
    local e=bomb.e
    local nudge
    e.loco.IsStuck=yes
    e.loco.Approach=function(_,point) nudge=point end
    P.Drive(bomb,now+8.1)
    e.loco.IsStuck=no
    P.Drive(bomb,now+8.2)
    check(probes==3 and nudge==bomb.roam.bypass and bomb.drive,'post blocked one shoulder, took the clear side')
    e.pos=nudge
    local exit=bomb.roam.exit
    P.Drive(bomb,now+8.3)
    check(nudge==exit,'forward clearance past post')
    e.pos=exit; P.Drive(bomb,now+8.4)
    check(not bomb.roam.bypass and path==bomb.path and bomb.goal==goal and computes==built,'rejoin same path without rebuild')
    e.pos=oldpos; e.loco.Approach=nil
    util.TraceHull=hull
    q.pos,q.view,aim=old,view,priorAim
    ents.FindInSphere=find; S.Held=held
    P.Retarget(bomb,nil,P.O.MIMIC)
    P.Behave(bomb,now,.08)
    P.Behave(bomb,now+2,.08)
    check(bomb.roam.dest and bomb.drive,'unarmed MIMIC leaves idle via navmesh')
    local first=bomb.e.pos
    for i=1,12 do
        local goal=bomb.roam.dest
        assert(goal)
        bomb.e.pos=goal
        P.Behave(bomb,now+3*i,.08)
        P.paths=3; P.traces=24
        P.Behave(bomb,now+3*i+2.89,.08)
        assert(bomb.roam.dest and bomb.roam.dest:DistToSqr(first)>400^2)
    end
    check(#bomb.roam.recent==10 and bomb.e.pos:Distance(first)>1000,'bounded STANDARD exploration trail')
    bomb.e.pos=first
end
do
    local find=ents.FindInSphere
    local oldq,oldr=q.pos,r.pos
    local pos=bomb.e.pos
    q.pos=pos+Vector(240,0,0); r.pos=pos+Vector(-40,0,0)
    P.paths=20; P.traces=80
    for _,command in ipairs({6,11,12}) do
        P.Command(bomb,command)
        ents.FindInSphere=function() return {p} end
        P.Behave(bomb,now,.08)
        check(not bomb.roam.person and not bomb.roam.look,'ignore own master in mode '..command)
    end
    ents.FindInSphere=function() return {p,q} end
    wall=true; P.Behave(bomb,now+.5,.08); wall=false
    check(not bomb.scout and not bomb.roam.person,'CURIOUS cannot acquire through a wall')
    P.Command(bomb,12)
    P.Behave(bomb,now+.5,.08)
    check(bomb.mode==P.curious and bomb.roam.person==q and bomb.drive,'CURIOUS approaches unarmed stranger')
    check(bomb.scout==q and s.dirty,'positive line of sight starts scouting')
    P.Sync(s)
    local frame=frames[#frames]
    check(frame[3]==p and frame[1]=='bz_pp_state','contact goes only to owner')
    local adds=0
    AddOriginToPVS=function(pos) if pos:DistToSqr(q:WorldSpaceCenter())<1 then adds=adds+1 end end
    hooks.SetupPlayerVisibility(r)
    check(adds==0,'no scouting for other owner')
    hooks.SetupPlayerVisibility(p)
    check(adds==1,'scouted target in owner PVS')
    P.Behave(bomb,now+.91,.08)
    check(not s.dirty,'no repeat packet when tracking the same person')
    q.pos=pos+Vector(70,0,0)
    ents.FindInSphere=function() return {q,r} end
    P.Behave(bomb,now+1,.08)
    check(bomb.roam.person==q and not bomb.drive and bomb.roam.rest,'CURIOUS stops and stays with the first player')
    q.pos=pos+Vector(99,0,0)
    P.Behave(bomb,now+1.15,.08)
    check(not bomb.drive,'comfortable following distance has hysteresis')
    q.pos=pos+Vector(160,0,0)
    P.Behave(bomb,now+1.5,.08)
    check(bomb.drive and bomb.roam.pace>0 and bomb.roam.pace<40,'accelerate into a walk on departure')
    wall=true; P.Behave(bomb,now+2.01,.08)
    check(not bomb.scout and s.dirty and bomb.roam.person==q,'no live scouting while moving to last seen spot')
    adds=0; hooks.SetupPlayerVisibility(p)
    check(adds==0,'visibility origin released on occlusion')
    P.Behave(bomb,now+2.9,.08); wall=false
    AddOriginToPVS=nil
    check(not bomb.roam.person,'CURIOUS loses occluded subject')
    ents.FindInSphere=function() return {q} end -- keep the second owner alive for the respawn suite
    P.Command(bomb,12); P.Behave(bomb,now+3.1,.08)
    local observed=bomb.scout
    P.traces=0; P.Behave(bomb,now+4.1,.08)
    check(observed and not bomb.scout,'no scout mark when sight checks starve')
    P.traces=80; P.Behave(bomb,now+4.6,.08)
    check(bomb.scout==observed,'sight recovers only after a new observation')
    hooks.PlayerSpawn(observed)
    check(not bomb.scout and not bomb.roam and bomb.mode==P.curious,'respawn clears sight and retains profile')
    do
        local oldPos,oldVelocity=q.pos,q.velocity
        local origin=bomb.e.pos
        P.Command(bomb,12)
        local pace,paths,previous=0,computes,0
        local idle=false
        q.pos=origin+Vector(142,0,0)
        for i=1,55 do
            q.velocity=Vector(i<30 and 194 or 94,0,0)
            q.pos=q.pos+q.velocity*.08
            P.paths=3; P.traces=30
            P.Behave(bomb,now+i*.08,.08)
            pace=bomb.e.loco.speed
            assert(pace>0 and pace-previous<=28 and previous-pace<=43)
            previous=pace
            P.Motion(bomb,Vector(pace,0,0),0,0,.08)
            if bomb.seq=='idle' or bomb.roam.rest then idle=true end
            bomb.e.pos=bomb.e.pos+Vector(pace*.08,0,0)
        end
        check(not idle and bomb.seq=='walk' and computes-paths<20,'continuous CURIOUS stride across speed changes')
        check(q.pos:Distance(bomb.e.pos)>78 and q.pos:Distance(bomb.e.pos)<130,'stable following gap')
        q.pos,q.velocity=oldPos,oldVelocity
        bomb.e.pos=origin; P.traces=80; P.paths=12
    end
    P.Command(bomb,11)
    ents.FindInSphere=find
    P.Behave(bomb,now,.08); P.Behave(bomb,now+2,.08)
    check(bomb.drive and bomb.e.loco.speed<=p:GetSlowWalkSpeed(),'SHY uses slow gait before a sighting')
    ents.FindInSphere=function() return {p,q} end
    P.Behave(bomb,now+2.35,.08)
    check(bomb.roam.person==q and bomb.roam.react=='flee' and bomb.roam.fast,'SHY runs from unarmed stranger')
    local start,seen=bomb.e.pos,q.pos
    local oldVelocity=q.velocity
    local originalPlan=bomb.roam.dest
    q.velocity=(start-seen):GetNormalized()*170
    q.pos=seen+q.velocity*.75
    P.Behave(bomb,now+2.7,.08)
    check(bomb.roam.dest==originalPlan,'pressure does not replan every scan')
    q.pos=seen+q.velocity*1.1
    bomb.e.pos=start+(originalPlan-start):GetNormalized()*140
    P.Behave(bomb,now+3.55,.08)
    check(bomb.roam.dest==originalPlan and bomb.roam.danger.at==q.pos and bomb.roam.danger.lead:Length2D()>100,'pursuer behind updates snapshot without discarding route')
    q.velocity=oldVelocity; q.pos=seen
    P.Behave(bomb,now+3.85,.08)
    check(bomb.roam.dest:Distance(start)>1200,'SHY long escape on broad nav')
    q.pos=seen+Vector(300,0,0); wall=true; P.Behave(bomb,now+4.4,.08)
    check(not bomb.roam.hide and bomb.drive and bomb.roam.danger.at==seen,'SHY continues unseen, no tracking through walls')
    bomb.e.pos=bomb.roam.dest
    P.Behave(bomb,now+4.5,.08)
    check(bomb.roam.reason=='extend' and bomb.roam.routes==2,'SHY already planned next leg')
    bomb.e.pos=bomb.roam.dest
    check(not bomb.roam.hide and bomb.roam.react=='flee','SHY remains alert after contact is lost')
    P.Behave(bomb,now+10.2,.08)
    check(bomb.roam.hide and not bomb.drive and bomb.low,'SHY holds cover out of sight')
    P.Behave(bomb,now+16.2,.08); wall=false
    check(not bomb.roam.person and not bomb.roam.hide,'SHY returns to roaming')
    check(P.Risk(bomb.roam,seen,now+20)==1 and P.Risk(bomb.roam,seen,now+64)==0,'SHY memory expires')
    bomb.e.pos=start; q.pos=seen
    P.Behave(bomb,now+16.6,.08)
    wall=true; P.Behave(bomb,now+17.1,.08); wall=false
    local org=q.organism
    q.organism=nil
    P.Behave(bomb,now+17.6,.08)
    check(not bomb.roam.hide and not bomb.roam.person,'SHY releases a lost subject during escape')
    q.organism=org
    q.pos,r.pos=oldq,oldr; ents.FindInSphere=find
end
do
    local src=Vector(0,0,58)
    local dir=Angle():Forward()
    local oldq,oldr,oldAim=q.pos,r.pos,aim
    local find=ents.FindAlongRay
    local function pick() return P.Pick(p,src,dir,{p},true) end
    q.pos=Vector(400,29,0); r.pos=Vector(600,-25,0)
    ents.FindAlongRay=function() return {p,q,r} end
    aim=q; check(pick()==q,'direct player hit has priority')
    aim=nil; check(pick()==r,'best angle beats first candidate')
    wall=true; check(not pick(),'no soft lock through wall'); wall=false
    util.TraceLine=function(ray)
        if ray.endpos.x==600 then return {Hit=true} end
        return trace(ray)
    end
    check(pick()==q,'nearer visible alternative when center candidate occluded')
    util.TraceLine=trace
    check(not P.Pick(p,src,dir,{p},false),'exact MOVE trace ignores soft selection')
    q.pos=Vector(-130,0,0); r.pos=Vector(40,40,0)
    check(not pick(),'side and rear excluded')
    q.pos=Vector(2410,0,0)
    check(not pick(),'range preserved')
    q.pos,r.pos,aim=oldq,oldr,oldAim
    ents.FindAlongRay=find
end
do
    local door=ents.Create('prop_door_rotating')
    local opens,blasts=0,0
    door.GetParent=noop; door.GetName=function() return '' end
    door.GetInternalVariable=function(_,name) if name=='m_eDoorState' then return 0 end end
    bomb.e.SetName=function(e,name) e.doorName=name end
    door.Fire=function(_,name,value,_,activator) assert(name=='OpenAwayFrom' and value==activator.doorName); opens=opens+1 end
    door.pos=bomb.e.pos+Vector(46,0,0)
    local old=hook.Run
    util.IsValidProp=yes; hgIsDoor=yes; hgBlastThatDoor=function(e) assert(e==door); blasts=blasts+1 end
    local contact={Entity=door,Hit=true,HitPos=door.pos,MatType=0}
    util.TraceLine=function() return contact end
    P.Retarget(bomb,nil,P.O.MOVE,door.pos+Vector(140,0,20))
    P.paths=2; P.traces=8; bomb.kickAt=0; bomb.inspect=nil
    hook.Run=noop
    P.Travel(bomb,bomb.point,now,.08,150,13)
    check(opens==1 and not door.HP and bomb.stairs,'stair lookahead and attempt opening first')
    P.Travel(bomb,bomb.point,now+1.1,.08,150,13)
    check(bomb.kick and bomb.kick.target==door,'blocked door schedules kick')
    util.TraceHull=function() return contact end
    P.StepKick(bomb,now+1.5)
    check(door.HP==180 and blasts==0,'one physical contact')
    P.StrikeDoor(bomb,contact,now+2)
    check(door.HP==180,'shared door cooldown')
    door.HP=10; door.LockedDoor=true
    P.StrikeDoor(bomb,contact,now+8); door.LockedDoor=nil
    hook.Run=no
    P.StrikeDoor(bomb,contact,now+8)
    check(door.HP==10 and blasts==0,'lock and native veto')
    hook.Run=noop
    P.StrikeDoor(bomb,contact,now+8)
    check(blasts==1,'native door break when eligible')
    local key=true
    door.GetInternalVariable=function(_,name)
        if name=='m_eDoorState' then return 0 end
        if name=='m_bLocked' then return key end
    end
    door.OBBMins=function() return Vector(-2,-30,0) end
    door.OBBMaxs=function() return Vector(2,30,80) end
    local knocks=0
    door.EmitSound=function() knocks=knocks+1 end
    local start=bomb.e.pos
    contact.HitPos=door.pos+Vector(0,0,36)
    q.pos=start+Vector(210,0,0); bomb.e.view=Angle()
    P.Retarget(bomb,q)
    local testAt=now+120
    P.traces=50; P.paths=20
    P.Travel(bomb,q.pos,testAt,.08,240,18)
    check(bomb.avoid==door and not bomb.drive,'HUNT requests bypass for key lock')
    local direct=util.IntersectRayWithOBB
    util.IntersectRayWithOBB=function(src,delta,pos)
        if src.x<=pos.x and src.x+delta.x>=pos.x and math.abs(src.y-pos.y)<31 then return pos end
    end
    local detour=false
    bomb.path.GetAllSegments=function()
        if detour then return {{pos=start+Vector(0,80,0)},{pos=q.pos+Vector(0,80,0)}} end
        return {{pos=q.pos}}
    end
    P.Travel(bomb,q.pos,testAt+.25,.08,240,18)
    check(not bomb.drive and bomb.retry and not bomb.kick and not bomb.entry,'locked HUNT waits on unreachable route')
    local before=computes
    P.Travel(bomb,q.pos,testAt+.8,.08,240,18)
    check(computes==before and bomb.e.pos==start,'retry throttle and no displacement')
    detour=true
    P.Travel(bomb,q.pos,testAt+2,.08,240,18)
    check(bomb.drive and bomb.nav=='mesh' and opens==1,'locked HUNT uses alternate segments')
    key=false; P.Retarget(bomb,q)
    P.Travel(bomb,q.pos,testAt+4,.08,240,18)
    check(bomb.entry and not bomb.drive and not bomb.kick,'closed ordinary panel stops HUNT')
    P.Passage(bomb,testAt+4.1,.08)
    P.StepKick(bomb,testAt+4.46)
    check(blasts==2 and not bomb.entry and not bomb.laugh and opens==1,'confirmed foot contact breaks unlocked door with no laugh')
    P.Command(bomb,12)
    P.Travel(bomb,q.pos,testAt+6,.08,150,18)
    check(bomb.avoid==door and not bomb.kick and opens==1,'CURIOUS never opens an unlocked door')
    key=true; P.Retarget(bomb,q)
    bomb.inv=true; bomb.order=0
    P.Travel(bomb,q.pos,testAt+10,.08,150,18)
    P.Travel(bomb,q.pos,testAt+10.3,.08,150,18)
    check(bomb.drive and not bomb.entry and knocks==1,'immortal takes real detour before breaching')
    local function blocked(t)
        detour=false; P.ClearPath(bomb)
        bomb.avoid=nil; bomb.inspect=nil
        P.Travel(bomb,q.pos,t,.08,150,18)
        P.Travel(bomb,q.pos,t+.25,.08,150,18)
    end
    blocked(testAt+12)
    check(bomb.entry and not bomb.drive,'immortal recognizes sealed route')
    knocks=0
    for _,stepTime in ipairs({.3,.6,1.12,2.1,2.65}) do P.Passage(bomb,testAt+12+stepTime,.08) end
    check(knocks==3 and blasts==2 and bomb.entry and not bomb.drive,'three spaced knocks with a final pause')
    hook.Run=no
    P.Passage(bomb,testAt+15,.08)
    check(blasts==2 and not bomb.entry,'late native protection vetoes breach')
    hook.Run=noop
    blocked(testAt+16)
    for _,stepTime in ipairs({.3,1.11,2.1,2.9}) do P.Passage(bomb,testAt+16+stepTime,.08) end
    check(knocks==6 and blasts==3 and not bomb.entry and not bomb.kick,'immortal tears key-locked door off its hinges')
    door.Indestructible=true
    blocked(testAt+21)
    check(not bomb.entry and not bomb.drive and blasts==3,'indestructible door left intact')
    door.Indestructible=nil; BZ.Doors.Manages=yes
    blocked(testAt+24)
    check(not bomb.entry and not bomb.drive,'anomaly-controlled door left intact')
    BZ.Doors.Manages=no; door.GetName=function() return 'mission_door' end
    blocked(testAt+27)
    check(not bomb.entry and not bomb.drive,'map-named door left intact')
    -- The unlocked panel is opened rather than knocked off by the invader.
    door.GetName=function() return '' end
    local status=0
    key=false
    door.GetInternalVariable=function(_,name)
        if name=='m_eDoorState' then return status end
        if name=='m_bLocked' then return key end
    end
    P.ClearPath(bomb); bomb.avoid=nil; bomb.inspect=nil
    P.paths=20; P.traces=48
    util.TraceHull=trace
    P.Travel(bomb,q.pos,testAt+31,.08,150,18)
    check(opens==2 and blasts==3 and not bomb.entry,'immortal opens an unlocked door')
    status=1
    P.Travel(bomb,q.pos,testAt+31.1,.08,150,18)
    check(bomb.yielding==door and bomb.retreat.x<start.x and not bomb.drive,'yield and back away on clear mesh')
    status=2; util.TraceLine=trace
    P.Travel(bomb,q.pos,testAt+31.2,.08,150,18)
    check(bomb.drive and not bomb.retreat and not bomb.yielding,'resume on first decision after open')
    bomb.inv=false; P.Retarget(bomb,q)
    door.pos=start+Vector(408,0,0); contact.HitPos=door:WorldSpaceCenter()
    q.pos=start+Vector(726,0,0); status=0; key=true
    util.TraceLine=function(ray)
        if status==0 and ray.endpos.x>=door.pos.x then return contact end
        return trace(ray)
    end
    partial=true
    P.Travel(bomb,q.pos,testAt+33,.08,240,18)
    check(bomb.front and not bomb.drive and not bomb.path:IsValid(),'partial path locates remote door, never drives partial')
    partial=false
    P.Travel(bomb,q.pos,testAt+33.1,.08,240,18)
    check(bomb.drive and bomb.goal.x==door.pos.x-36 and bomb.e.pos==start,'fresh path to the near side')
    bomb.e.pos=bomb.goal
    P.Travel(bomb,q.pos,testAt+34,.08,240,18)
    P.Travel(bomb,q.pos,testAt+34.25,.08,240,18)
    check(bomb.retry and not bomb.entry and not bomb.drive,'HUNT waits at remote lock')
    status=2
    P.Travel(bomb,q.pos,testAt+34.33,.08,240,18)
    check(bomb.drive and not bomb.avoid and not bomb.retry,'opening bypasses blocked retry delay')
    local find,slab=ents.FindInSphere,nil
    local other=ents.Create('prop_physics')
    other.pos=door.pos+Vector(0,0,1); other.GetModelScale=function() return .9 end
    ents.FindInSphere=function() return {door,other,slab} end
    hgBlastThatDoor=function()
        slab=ents.Create('prop_physics')
        slab.pos=other.pos; slab.GetModelScale=other.GetModelScale
        slab.CollisionRulesChanged=function(self) self.changed=true end
    end
    status=0; key=false
    P.StrikeDoor(bomb,contact,testAt+40)
    check(slab.changed and P.DoorCollision(bomb.e,slab)==false and P.DoorCollision(slab,bomb.e)==false,'native slab ignored both ways')
    check(P.DoorCollision(other,bomb.e)==nil and P.DoorCollision(door,bomb.e)==nil and P.DoorCollision(p,slab)==nil,'similar props, solid doors and players untouched')
    check(not P.PanelFilter(bomb)(slab) and P.PanelFilter(bomb)(door),'solid door remains in obstacle traces')
    ents.FindInSphere=find; bomb.e.pos=start
    util.IntersectRayWithOBB=direct
    bomb.inv=false; P.Retarget(bomb,nil)
    q.pos=Vector(810,0,0)
    hook.Run=old; util.TraceLine=trace; util.TraceHull=trace
end
issue(bomb,P.dismiss)
check(not bomb.grenade,'no cargo on dismissed copy')
q.view=Angle(0,180,0)
tick(1.9); s.choice=1
check(not IsValid(falling) and not next(s.falls),'ragdoll cleanup')
do
    local bullet=damage(7)
    bullet.IsBulletDamage=yes
    bullet.GetAttacker=function() return p end
    P.Confirm(r,bullet,nil,r,0)
    check(not P.LastHit(s),'no fallback from zero harm')
    bullet.GetInflictor=function() return {valid=true,ishggrenade=true} end
    P.Confirm(q,bullet,nil,q,3)
    check(not P.LastHit(s),'ignore grenade shrapnel')
    bullet.GetInflictor=noop
    P.Confirm(r,bullet,nil,r,4)
    P.Confirm(q,bullet,nil,q,3)
    check(P.LastHit(s)==q,'latest confirmed bullet')
    q.killed=true; check(P.LastHit(s)==r,'last living victim'); q.killed=false
    aim=nil; check(P.Use(s,now) and s.hunter.target==q,'E with no aim uses hit history')
    check(s.hunter.speed==q:GetWalkSpeed(),'walk until first observation')
    local arrival=frames[#frames]
    check(arrival[1]=='bz_pp_fx' and arrival[2][1]==P.events.arrival and arrival[3].pas==arrival[3].pvs
        and arrival[3].pas==s.hunter.e.pos,'spatial birth sent to PAS and PVS')
    P.Confirm(r,bullet,nil,r,2)
    check(s.hunter.target==q,'later shots do not redirect')
    aim=q
    local h=s.hunter
    h.e.EmitSound=function() error('immortal must never speak') end
    for _,kind in ipairs({'laugh','hunt','kick'}) do P.Voice(h,kind,now+90) end
    P.Chatter(h,now+100); check(not h.talkAt,'immortal has no speech scheduler')
    h.e.EmitSound=nil
    P.traces=20
    P.Watch(h,now)
    check(h.seen and h.speed==94,'gaze slows hunter')
    wall=true; P.Watch(h,now+.16); P.Watch(h,now+.32)
    check(h.seen and h.speed==94,'brief obstruction debounced')
    P.Watch(h,now+.48)
    check(not h.seen and h.speed==150,'sustained wall restores walk')
    wall=false; q.view=Angle()
    P.Watch(h,now+.7); P.Watch(h,now+1.1)
    check(not h.seen and h.speed==150,'looking away')
    q.view=Angle(0,180,0); P.Watch(h,now+1.3); P.Watch(h,now+1.7)
    check(h.seen and h.speed==94,'reacquired after hysteresis')
    P.Proximity(now,true)
    local msg=frames[#frames]
    check(msg[1]=='bz_pp_proximity' and msg[3]==q and #msg[2]==1 and msg[2][1]>0,'victim alone receives amplitude')
    local delivered=#frames; P.Proximity(now,true)
    check(#frames==delivered,'stable distance sends nothing')
    local ally=person(q.pos-Vector(320,0,0))
    check(P.Apply(ally),'independent second owner')
    local second=P.owners[ally]; second.choice=1; second.hits={[r]=3}
    check(P.Use(second,now) and second.hunter.target==q,'manual aim wins over fallback')
    P.Proximity(now,true)
    check(frames[#frames][1]=='bz_pp_proximity' and frames[#frames][2][1]>msg[2][1],'closest of two pursuers')
    local at=#frames
    P.Remove(ally)
    local gain
    for i=at+1,#frames do if frames[i][1]=='bz_pp_proximity' then gain=frames[i][2][1] end end
    check(gain==msg[2][1] and s.hunter==h,'remaining hunt stays audible')
    local effects={}
    EffectData=function() return {SetOrigin=noop,SetNormal=noop,SetStart=noop,SetRadius=noop,SetMagnitude=noop,SetScale=noop} end
    util.Effect=function(name) effects[#effects+1]=name end
    bullet.GetDamagePosition=function() return h.e:WorldSpaceCenter() end
    bullet.GetDamageForce=function() return Vector(10,0,0) end
    hooks.EntityTakeDamage(h.e,bullet)
    check(bullet.n==0 and effects[1]=='MetalSpark' and effects[2]=='Tracer' and h.e:Health()==60,'cosmetic deflection with no damage')
    EffectData=nil; util.Effect=nil
end

local inv=s.hunter
check(inv==s.slots[2] and inv.inv and not inv.ends and inv.speed==q:GetSlowWalkSpeed() and s.invasion==now+45,'shared immortal slot and observed speed')
check(not P.SwapPlan(s,inv) and not P.FreeSlot(s),'invasion cannot swap or exceed slots')
issue(inv,P.replace); check(s.hunter==inv,'cannot turn invader into ordinary double')
issue(x,P.dismiss)
check(not P.CanSave(s) and not P.Spawn(s,1,q,now+46,true),'hunter cannot save or be duplicated')
local d=damage(100000)
hooks.EntityTakeDamage(inv.e,d)
check(d.n==0 and s.hunter==inv and inv.e:Health()>0,'explosion immunity before engine')
P.ClearPath(inv)
local prev=inv.e.pos
do
    local old=q.pos
    q.pos=prev+Vector(12,0,0)
    local before=computes
    local messages=#frames
    tick(inv.wake-now-.75)
    tick(.72)
    local opening=0
    for i=messages+1,#frames do
        local packet=frames[i]
        if packet[1]=='bz_pp_fx' and packet[2][1]==P.events.fracture then
            assert(packet[2][8]==q.id)
            opening=opening+1
        end
    end
    check(opening==1,'one cancellable prelude while still immobilised')
    check(not inv.warn and not inv.drive and not hooks.SetupMove and inv.e.pos==prev and not q.killed
        and computes==before,'no pursuit, contact or path during 5s arrival')
    q.pos=old
end
partial=true; tick(.1)
local blockedAt=computes
check(inv.nav=='blocked' and inv.e.pos==prev and not inv.path:IsValid(),'partial path rejected')
tick(.6); check(computes==blockedAt and inv.e.pos==prev,'no retry every frame')
partial=false; tick(1.1); tick(.1)
check(inv.nav=='mesh' and computes==blockedAt+1 and math.abs(inv.velocity:Length()-94)<.001 and inv.e.loco.speed==94,'retry and slow walk speed')
inv.e.loco:SetVelocity(Vector(317,0,25))
P.Drive(inv,now)
check(inv.e.loco.v.x==94 and inv.e.loco.v.z==25,'clamp horizontal pursuit speed only')
q.pos=Vector(1310,0,81)
tick(.1); check(computes==blockedAt+1,'replan throttle')
tick(.6); check(computes==blockedAt+2 and inv.goal.z==81,'recompute for moved target on another floor')
inv.e.loco.stuck=true; tick(.1)
check(not inv.drive and inv.nav=='blocked' and not inv.e.loco.stuck,'stuck stops without teleporting')
q.pos=inv.e.pos+Vector(31,0,0)
wall=true; tick(.1)
check(not inv.warn,'no pull through wall')
wall=false; tick(.1); check(inv.warn and not q.killed,'contact warning')
wall=true; tick(.8); check(not inv.warn and not q.killed and not hooks.SetupMove,'wall aborts before collapse')
wall=false
q.blocked=true; tick(.1)
check(not inv.warn,'puppet control blocks merge')
q.blocked=nil
tick(.1)
BZ.TimeStop.world={}; tick(2)
check(inv.frozen and not inv.drive and not inv.warn,'time stop suspends')
BZ.TimeStop.world=nil; BZ.Mandom.TemporalBusy=yes; tick(.2)
check(inv.frozen and not inv.warn,'MANDOM suspends')
BZ.Mandom.TemporalBusy=no; tick(.1); tick(.65)
check(not q.killed and inv.warn,'no early merge')
q.Kill=function(self)
    self.killed=true; self.RagdollDeath=ents.Create('prop_ragdoll'); self.RagdollDeath.IsRagdoll=yes
    hooks.PlayerDeath(self)
end
tick(.1); check(q.killed and not amputated and not s.hunter and not s.slots[2] and not IsValid(q.RagdollDeath),'native death, corpse removed, no amputation')
do
    local last
    for _,v in ipairs(frames) do
        if v[1]=='bz_pp_proximity' and v[3]==q then last=v[2][1] end
    end
    check(last==0 and not s.hits[q],'death stops warning and clears hit record')
end
s.choice=2; aim=nil; check(P.Use(s,now),'spare for rescue')
p.organism.larmamputated=true
local source=os.getenv('BZ_ZCITY_FULL_ROOT') or os.getenv('BZ_ZCITY_ROOT')
local brainCheck
if source then
    local f=assert(io.open(source..'/lua/homigrad/organism/tier_1/modules/sv_lungs.lua'))
    local data=f:read('*a'); f:close()
    local rule=assert(data:match('(local death_from_braindamage = false.-org.alive = false%s+end)'))
    brainCheck=assert(load('return function(org) '..rule..' return death_from_braindamage end'))()
end
local function hit(brain,n,engineDamage,group)
    local d=damage(n)
    nativeDamage=function(e,info)
        if engineDamage then hooks.HomigradDamage(p,info,group or HITGROUP_HEAD,p); return end
        p.organism.brain=brain; p.organism.wounds[1].bleed=8; p.organism.wounds[2]={}
        p.organism.blood=p.organism.blood-50
        hooks.HomigradDamage(p,info,group or HITGROUP_HEAD,p)
        if brainCheck then assert(not brainCheck(p.organism),'missed native death gate') end
        return true
    end
    local result=hooks.EntityTakeDamage(p,d)
    return result,d.n
end
local w=p.organism.wounds
BZ.Damage.Acquire('evade',function() return true end)
hit(1,600)
check(not P.cooldown[p] and p.organism.brain==.2,'earlier router gate protects rescue')
BZ.Damage.Release('evade')
hit(nil,110,true)
check(not P.cooldown[p],'head hit outside third slot')
s.choice=3
hit(nil,110,true,2)
check(not P.cooldown[p],'non-head lethal hit not intercepted')
hit(.69,600)
check(not P.cooldown[p] and p.organism.blood==4150,'large nonfatal hit')
local pre=p.pos
-- Slot one is closer. A fatal headshot must bypass it even when aimed.
local close=s.slots[1]
close.e.pos=pre+Vector(100,0,0)
local remote=P.Spawn(s,2,nil,now,false)
remote.e.pos=pre+Vector(555,0,0)
local function rescueSignal(u,first)
    local cues=0
    for i=first,#frames do
        local f=frames[i]
        if f[1]=='bz_pp_state' and f[3]==u and f[2][8] then
            assert(f[2][4]==P.cooldown[u] and f[2][9]:DistToSqr(u:GetPos())<1)
            cues=cues+1
        end
    end
    check(cues==1,'one private rescue packet with final exit and deadline')
end
local beforeFatal=#frames+1
local saved,dmg=hit(.7,12)
rescueSignal(p,beforeFatal)
check(saved and dmg==0 and p.pos~=pre and P.cooldown[p]==now+400 and s.slots[1]==close and not s.slots[2] and p.pos.x==remote.e.pos.x,'fatal headshot consumes farthest once')
check(p.hp==100 and p.organism.wounds==w and p.organism.blood==2150 and p.organism.brain==.69 and p.organism.larmamputated,'old injuries kept and charged once')
s.choice=2; tick(20); check(P.Use(s,now) and not P.CanSave(s),'second rescue not allowed')
P.Remove(p); check(P.Apply(p) and P.cooldown[p],'regrant does not renew rescue')
OverrideSpawn=true; hooks.PlayerSpawn(p); OverrideSpawn=nil
check(P.cooldown[p] and P.owners[p],'technical respawn')
hooks.PlayerSpawn(p); check(P.cooldown[p] and not P.owners[p] and P.owners[r],'real respawn')
P.Apply(p); s=P.owners[p]; s.choice=2; P.Use(s,now)
p.lock=true; check(not P.CanSave(s) and not P.Use(s,now),'FINAL REQUIEM')
P.Suppress(p); check(not next(s.slots),'suppression clears clones')
p.lock=nil; check(P.Use(s,now),'next available charge')
local deadline=P.cooldown[p]
s.choice=3; tick(379.99); check(not P.CanSave(s),'check 399.99')
tick(.02); check(P.CanSave(s),'available after 400 seconds')
wall=true; hit(nil,110,true); check(P.cooldown[p]==deadline,'no rescue into blocked volume')
wall=false; hit(nil,110,true); check(P.cooldown[p]==now+400 and p.organism.blood==150 and p.hp==100,'unblocked lethal HP path')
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
local debugPlan=P.SwapPlan(other,other.slots[1])
check(debugPlan and P.Exchange(other,other.slots[1],debugPlan,now,false) and r.FakeRagdoll==rag and part.pos:DistToSqr(r.pos)<.001 and hand.pos.x==r.pos.x+3 and weapon.fakeGun==hand,'safe fake exchange')
hooks.PlayerDeath(p); hooks.PlayerDisconnected(p)
check(not P.owners[p] and not P.cooldown[p] and P.owners[r],'independent cleanup')
hooks.ZB_EndRound()
check(not next(P.owners) and not hooks.Tick and hooks.EntityTakeDamage==native and not next(timers),'all inactive')
-- Local placement policies and independent selection for ordinary copies.
do
    local u=person(Vector())
    P.Apply(u)
    local owner=P.owners[u]
    owner.choice=2; aim=nil
    local a=P.Spawn(owner,1,nil,now,false)
    local b=P.Spawn(owner,2,nil,now,false)
    a.e.pos=Vector(600,0,1); b.e.pos=Vector(220,0,1)
    u.view=Angle(0,180,0); owner.choice=3
    check(P.Use(owner,now) and u.pos.x==220 and owner.focus==2 and not b.dead,'no aim standing swaps nearest without consumption')
    local hull,line=util.TraceHull,util.TraceLine
    local mode
    util.TraceHull=function(v)
        local pos=v.start
        if mode=='ceiling' or mode=='far blocked' and pos.x>450 then return {StartSolid=true} end
        if mode=='door' or mode=='partition' then
            if (v.endpos-pos):Length2D()>0 then return {Hit=mode=='partition'} end
            return {StartSolid=math.abs(pos.x-600)<17}
        end
        if mode=='slope' then
            if v.endpos.z<pos.z then return {Hit=true,HitPos=Vector(pos.x,pos.y,7),HitNormal=Vector(.5,0,.86)} end
            return {StartSolid=pos.z<7}
        end
        if mode=='narrow' then return {StartSolid=math.abs(pos.y)+v.maxs.y>16.5} end
        if not mode then assert(v.filter[1]==u and v.filter[3]==a.e) end
        return {Hit=false}
    end
    check(P.SwapPlan(owner,a,true).to.x==600,'open exit excludes self and consumed carrier')
    mode='narrow'; check(P.SwapPlan(owner,a,true).to.y==0,'actual standing hull fits narrow corridor')
    mode='slope'; check(P.SwapPlan(owner,a,true).to.z>7,'sloping support lifts hull')
    mode='door'; check(P.SwapPlan(owner,a,true).to.x==618,'free pad at door')
    mode='partition'; check(not P.SwapPlan(owner,a,true) and owner.spaceReason:find('partition'),'never hop through partition')
    mode='ceiling'; check(not P.SwapPlan(owner,a,true) and owner.spaceReason:find('headroom'),'real low ceiling veto')
    util.TraceLine=function() return {Hit=true,HitPos=Vector(600,0,41),HitNormal=Vector(0,0,1)} end
    check(not P.SwapPlan(owner,a,true) and owner.spaceReason:find('step'),'floor above rejected')
    util.TraceLine=line
    local oldHg=hg
    local fake=ents.Create('prop_ragdoll')
    fake.IsRagdoll=yes; fake.pos=u.pos; u.FakeRagdoll=fake; u.view=Angle()
    hg={FakeUp=function(p) p.FakeRagdoll=nil; return true end}
    check(not P.Use(owner,now) and not P.cooldown[u] and not a.dead and not b.dead,'no exit costs nothing')
    mode='far blocked'
    local first=#frames+1
    hooks.KeyPress(u,IN_USE); tick(.04)
    rescueSignal(u,first)
    check(b.dead and not a.dead and P.cooldown[u] and u.pos.x<50,'single conscious E tries next copy on blocked aimed exit')
    util.TraceHull=hull; hg=oldHg; P.Remove(u)
end
-- Optional execution of the actual hg.FakeUp from the supplied source.
-- Source physics, hook arbitration, commands and network remain simulated.
local nativeRise=false
do
    local u=person(Vector(20,0,0))
    local fake=ents.Create('prop_ragdoll')
    fake.IsRagdoll=yes; fake.pos=Vector(20,0,12)
    u.FakeRagdoll=fake; u.organism.larmamputated=true
    u.organism.blood=3512
    P.Apply(u)
    local owner=P.owners[u]
    owner.choice=2; aim=nil; P.Use(owner,now)
    local actor=owner.slots[1]
    local dest=actor.e.pos
    local untilTime=actor.ends
    owner.choice=3
    hg={FakeUp=no}
    hook.Run=noop
    check(not P.Use(owner,now) and owner.swap==0 and u.FakeRagdoll==fake,'failed getup aborts before relocation')
    if source then
        local f=assert(io.open(source..'/lua/homigrad/fake/sv_tier_0.lua'))
        local text=f:read('*a'); f:close()
        local code=assert(text:match('(function hg%.FakeUp%b().-\nend)'))
        code=code:gsub('//[^\n]*',''):gsub('!=','~='):gsub('!','not ')
        u.Armor=function() return 5 end
        u.SetArmor=function(_,v) assert(v==5) end
        u.GetActiveWeapon=noop
        u.ConCommand=noop; u.SetRenderMode=noop; u.DrawWorldModel=noop
        u.SelectWeapon=noop; u.DrawShadow=noop; u.SetVelocity=noop
        u.Spawn=function(self) assert(OverrideSpawn); self.hp=100; hooks.PlayerSpawn(self) end
        fake.LookupBone=function() return 0 end
        fake.GetBoneMatrix=function() return {GetTranslation=function() return fake.pos end} end
        fake.IsOnFire=no; fake.GetPhysicsObject=noop
        timer.Simple=noop
        hg.ragdollFake={[u]=fake}
        hg.OverrideSpawn=function() assert(OverrideSpawn) end
        hg.GetUpPos=function() return nil end
        local env=setmetatable({hg=hg,vecZero=Vector(),hook_Run=noop,NET_Up=noop},{__index=_G,
            __newindex=function(_,k,v) _G[k]=v end})
        assert(load(code,'@hg.FakeUp','t',env))()
        nativeRise=true
    else
        hg.FakeUp=function(w,force,instant)
            assert(force and instant and w==u)
            OverrideSpawn=true; hooks.PlayerSpawn(w); OverrideSpawn=nil
            w.FakeRagdoll=nil; fake:Remove(); return true
        end
    end
    fake.GetPhysicsObjectCount=function() return 1 end
    fake.TranslatePhysBoneToBone=function() return 0 end
    fake.GetBoneMatrix=function() return {GetTranslation=function() return fake.pos end,GetAngles=function() return Angle(10,30,20) end} end
    actor.e.SetNetVar=function(e,key,v) e[key]=v end
    EF_NOINTERP=8
    proto.IsEffectActive=function(e) return e.effect~=nil end
    proto.AddEffects=function(e,v) e.effect=v end
    proto.RemoveEffects=function(e,v) assert(e.effect==v); e.effect=nil end
    local before=#frames
    local manual=P.SwapPlan(owner,actor)
    check(manual and P.Exchange(owner,actor,manual,now,false) and not u.FakeRagdoll and not OverrideSpawn,'native immediate getup')
    check(u.hp==63 and u.organism.blood==3512 and u.organism.larmamputated and P.owners[u]==owner,'unchanged injury and ownership')
    check(u.pos:DistToSqr(dest)<.01 and actor.ends==untilTime and before==#frames,'no FX or lifetime extension')
    local down=actor.e['BZ.PP.Down']
    check(down and down[0][1].z==11 and down[0][2].y==30 and actor.e.effect==8,'relative rag pose and interpolation cut')
    tick(.15); check(not actor.e.effect and actor.e['BZ.PP.DownEnd']>now,'interpolation restored before pose ends')
    tick(2.4); check(not actor.e['BZ.PP.Down'] and actor.e['BZ.PP.DownEnd']==0,'prone animation released')
    -- One physical key can arrive both via the early bind message and
    -- native KeyPress. Simulate an unconscious fall into a constrained rag.
    fake.valid=true; u.FakeRagdoll=fake; u.organism.otrub=true
    u.organism.canmove=false; u.organism.needotrub=true; u.organism.fake=true
    u.organism.blood=5000; u.hp=12
    local far=P.Spawn(owner,2,nil,now,false)
    actor.e.pos=Vector(100,0,1); far.e.pos=Vector(610,0,1)
    u.view=Angle()
    local sent=0
    hg.send_organism=function(o,to) assert(o==u.organism and to==u and not o.otrub); sent=sent+1 end
    constraint.HasConstraints=yes
    local first=#frames+1
    packet={fake.id+1}; receivers.bz_pp_rescue(16,u)
    check(not owner.action and not P.cooldown[u],'reject stale body on rescue')
    packet={fake.id}; receivers.bz_pp_rescue(16,u)
    check(owner.action and owner.action.rescue and not P.cooldown[u],'client bind alone queues rescue in blackout')
    hooks.KeyPress(u,IN_USE); hooks.PlayerUse(u,ents.Create('prop_door_rotating'))
    tick(.04)
    check(not u.FakeRagdoll and owner.slots[1]==actor and far.dead and u.pos.x==610,'unconscious single E consumes far clone')
    check(u.hp==100 and u.organism.canmove and not u.organism.otrub and u.organism.blood==3000 and sent==1,'wake, price and targeted snapshot')
    hooks.KeyPress(u,IN_USE); tick(.04)
    rescueSignal(u,first)
    check(P.cooldown[u]==now-.04+400 and not owner.action and owner.swap==0 and sent==1,'same input does not swap back')
    hg.send_organism=nil; constraint.HasConstraints=no
    P.Remove(u)
end
do
    local u=person(Vector())
    local target=person(Vector(390,0,0))
    local gun=ents.Create('weapon_gun')
    gun.ishgweapon=true; gun.WorldModel='models/test.mdl'
    gun.GetHoldType=function() return 'ar2' end
    gun.Primary={ClipSize=3,Wait=.11,Sound={'weapons/example.wav'}}
    gun.clip=3
    gun.FireBullet=function() error('real shot') end
    gun.Shoot=gun.FireBullet; gun.Reload=gun.FireBullet; gun.TakePrimaryAmmo=gun.FireBullet
    S.Held=function(v) if v==u then return gun end end
    P.Apply(u); local owner=P.owners[u]
    owner.choice=2; aim=nil; P.Use(owner,now)
    local actor=owner.slots[1]; local expiry=actor.ends
    local function order(which)
        tick(.14)
        packet={1,actor.e.id,actor.serial,which}
        receivers.bz_pp_order(38,u)
        check(actor.order==which and actor.ends==expiry,'order '..which)
    end
    packet={1,actor.e.id+3,actor.serial,4}; receivers.bz_pp_order(38,u)
    check(actor.order==6,'stale order rejected')
    order(2)
    local pos=actor.e.pos
    tick(.3); check(actor.e.pos==pos and actor.seq=='idle','HOLD')
    u.pos=Vector(380,0,0); u.velocity=Vector(150,0,0)
    order(1); tick(.1); tick(.1)
    check(actor.e.pos.x>pos.x and actor.velocity:Length2D()<=240,'FOLLOW')
    local traceLine=util.TraceLine
    util.TraceLine=function(tr)
        if tr.mask==MASK_SHOT then return {Hit=true,HitPos=Vector(240,0,0),HitNormal=Vector(0,0,1)} end
        return traceLine(tr)
    end
    order(3); util.TraceLine=traceLine
    for _=1,16 do tick(.08) end
    check(actor.order==2 and math.abs(actor.e.pos.x-240)<17,'MOVE arrival automatically holds')
    aim=target
    tick(.14)
    packet={1,actor.e.id,actor.serial,5}; receivers.bz_pp_order(38,u)
    check(actor.order==2 and not actor.gun and not P.Command(actor,5),'ENGAGE disabled even for a stale client')
    local startFrame=#frames
    for _=1,28 do tick(.11) end
    local emitted,loading=0,0
    for i=startFrame+1,#frames do
        if frames[i][1]=='bz_pp_fire' then
            if frames[i][2][2] then loading=loading+1 else emitted=emitted+1 end
        end
    end
    check(emitted==0 and loading==0 and gun.clip==3 and target.hp==63 and shots==0,'no weapon echo or reload')
    order(4); check(actor.target==target and not actor.warn,'HUNT target')
    do
        local find,old=ents.FindInSphere,target.pos
        local bystander=person(actor.e.pos+Vector(160,0,0))
        P.Shot(bystander,{Src=bystander:EyePos()})
        check(not actor.search and actor.target==target,'manual order overrides nearby shots')
        ents.FindInSphere=function() return {u} end
        aim=nil
        order(4)
        check(actor.search and not actor.target,'HUNT confirmed without a target')
        local t=now+.2
        P.paths=6; P.traces=50
        P.Update(actor,t)
        check(actor.drive and actor.search.dest,'explore like STANDARD while nobody is visible')
        wall=true
        target.pos=actor.e.pos+Vector(286,0,0)
        local heard=target.pos
        hooks['HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]']({Shooter=target,Pos=target:EyePos()})
        target.pos=target.pos+Vector(80,0,0)
        ents.FindInSphere=function() return {u,target} end
        P.Update(actor,t+.25)
        check(not actor.target and actor.search.place:DistToSqr(heard)<.01,'adjacent room: investigate shot origin only')
        wall=false
        P.Update(actor,t+.51)
        check(actor.target==target and actor.search.place==target.pos,'acquire on real LOS')
        local seen=target.pos
        wall=true; target.pos=target.pos+Vector(120,0,0)
        P.Update(actor,t+.75)
        check(not actor.target and actor.search.place==seen,'lost LOS keeps last observed position')
        wall=false; actor.e.pos=seen; ents.FindInSphere=function() return {} end
        P.Update(actor,t+1)
        check(not actor.search.place,'investigation completed')
        actor.e.pos=heard-Vector(286,0,0)
        ents.FindInSphere=find; target.pos=old; aim=target
    end
    order(6); tick(.08); check(not actor.target and (actor.seq=='idle' or actor.seq=='crouch'),'MIMIC')
    u.pos=actor.e.pos-Vector(180,0,0); u.velocity=Vector(165,0,0)
    u.KeyDown=function(_,key) return key==IN_ATTACK end
    owner.choice=3; aim=nil
    check(P.Use(owner,now),'moving silent swap')
    local origin=actor.e.pos
    tick(.08)
    check(actor.velocity.x>160 and actor.e.pos.x>origin.x and not actor.carry.shooting,'motion without trigger echo')
    for _=1,26 do tick(.1) end
    check(not actor.identity and actor.escape and actor.point and actor.ends==expiry,'autonomous cover')
    util.TraceLine=function(tr)
        if tr.mask==MASK_SOLID_BRUSHONLY then return {Hit=tr.endpos.y<actor.e.pos.y-290} end
        return traceLine(tr)
    end
    local left=P.traces
    local cover=P.Cover(actor,false)
    check(cover.y<actor.e.pos.y-290 and left-P.traces==10,'prefer corner out of view with bounded search')
    util.TraceLine=traceLine
    local d=damage(60); d.GetAttacker=function() return target end
    actor.e:OnTakeDamage(d)
    check(owner.marks[target]==now+5 and frames[#frames-1][1]=='bz_pp_fx' and not actor.e.valid,'five second reveal on destroy')
    local private=frames[#frames-2]
    check(private[1]=='bz_pp_reveal' and private[3]==u,'owner only mark')
    tick(5.01); check(not next(owner.marks),'reveal expires')
    owner.choice=1; aim=target
    check(P.Use(owner,now),'new invasion')
    local hunter=owner.hunter
    target.pos=hunter.e.pos+Vector(40,0,0)
    tick(4.98); check(not hunter.warn and not hooks.SetupMove,'point blank remains safe until wake')
    local sent=#frames
    tick(.1); check(hunter.warn and hooks.SetupMove,'pull after wake')
    local latch
    for i=sent+1,#frames do
        if frames[i][1]=='bz_pp_fx' and frames[i][2][1]==P.events.fusion then latch=frames[i][2] end
    end
    check(latch and #latch==9 and latch[8]==target.id and latch[9]==hunter.warn,'victim identity and deadline shared in one event')
    local mv={GetOrigin=function() return target.pos end,GetVelocity=function() return Vector(130,0,-15) end,
        SetVelocity=function(self,v) self.v=v end,SetForwardSpeed=noop,SetSideSpeed=noop,SetUpSpeed=noop}
    hooks.SetupMove(target,mv)
    check(mv.v.x<0 and mv.v.z==-15,'pull cancels walking but not gravity')
    hunter.e:OnTakeDamage(damage(100))
    check(hooks.SetupMove and not hunter.dead,'invader survives during pull')
    issue(hunter,P.dismiss)
    check(not hooks.SetupMove and not target.killed and not owner.hunter,'cancel releases immediately')
    P.Remove(u)
    S.Held=noop; aim=nil
end

do
    local v=person(Vector())
    local t=person(Vector(1200,0,0))
    local u=person(Vector())
    P.Apply(v); P.Apply(u)
    local f,g=P.owners[v],P.owners[u]
    aim=t
    check(P.Use(f,now) and P.Use(g,now),'two different pursuers of one player')
    t.pos=f.hunter.e.pos+Vector(28,0,0); tick(.13)
    check(not f.hunter.warn and not g.hunter.warn,'both hunters wait independently'); tick(5)
    check((f.hunter.warn~=nil)~=(g.hunter.warn~=nil),'single pull per target')
    P.Suppress(f.p); P.Suppress(g.p)
    check(not hooks.SetupMove and not f.hunter and not g.hunter,'suppression breaks pulls')
    tick(46); t.pos=Vector(2000,0,0)
    check(P.Use(f,now),'invasion after cooldown')
    hooks.PlayerSpawn(t)
    check(not f.hunter,'no pursuit across real respawn')
    tick(46)
    check(P.Use(f,now) and P.Use(f,now) and not f.hunter,'E cancels active hunter')
    aim=nil; g.choice=2; P.Use(g,now)
    local old=proto.GetPhysicsObjectCount
    proto.GetPhysicsObjectCount=function() return 1 end
    proto.GetPhysicsObjectNum=function() return {valid=true} end
    proto.TranslatePhysBoneToBone=function() return 1 end
    local echo=g.slots[1]
    echo.e.GetBoneMatrix=noop
    echo.e:OnTakeDamage(damage(80))
    check(not echo.e.valid and not g.slots[1] and next(g.falls),'missing server pose still frees slot')
    proto.GetPhysicsObjectCount=old
    for _=1,6 do P.Use(g,now); g.slots[1].e:OnTakeDamage(damage(80)) end
    local n=0
    for _ in pairs(g.falls) do n=n+1 end
    check(n==1,'one temporary rag per slot')
    P.Use(g,now)
    local down=ents.Create('prop_ragdoll')
    down.IsRagdoll=yes; down.BZParallel=g.slots[1]
    down.pos=g.slots[1].e.pos+Vector(260,5,20)
    g.slots[1].dive={rag=down,target=t}
    hooks.EntityTakeDamage(down,damage(80))
    check(not g.slots[1] and not down.BZParallel and g.falls[down],'lethal bullet kills diving double once and reuses body')
    local fx=frames[#frames-1]
    check(fx[1]=='bz_pp_fx' and fx[2][7].x==down:WorldSpaceCenter().x,'destruction FX originate at the dive body, not the hidden actor')
    P.Use(g,now)
    local vbody=ents.Create('prop_ragdoll')
    vbody.IsRagdoll=yes; vbody.pos=u.pos+Vector(0,0,7); u.FakeRagdoll=vbody
    hg.RagdollOwner=function(b) if b==vbody then return u end end
    local blood=u.organism.blood
    BZ.Erasure.RagParts=function() return {{ph=part,pos=vbody.pos,mins=Vector(-1,-1,-1),maxs=Vector(1,1,1)}} end
    nativeDamage=function(_,info)
        u.organism.brain=.8; hooks.HomigradDamage(u,info,HITGROUP_HEAD,vbody)
        -- Native callbacks can still mutate the organism after the event.
        u.organism.blood=u.organism.blood-50
        return true
    end
    g.choice=3
    hooks.EntityTakeDamage(vbody,damage(100))
    check(not P.cooldown[u] and u.FakeRagdoll==vbody and u.organism.blood==blood-50,'already down: damage alone cannot spend a copy')
    P.Remove(v); hooks.PlayerDisconnected(u)
    check(not next(g.falls) and not P.cooldown[u] and liveActors()==0,'no leaked actor or debris after disconnect')
end
-- Feed the real MOVE receiver a client preview. The marker is on the
-- summoner's side and the double starts on the opposite side.
do
    local u=person(Vector())
    assert(P.Apply(u))
    local owner=P.owners[u]
    local bot=assert(P.Spawn(owner,1,nil,now,false))
    local e=bot.e
    e.pos=Vector(243,0,0); e.view=Angle(0,180,0)
    local leaf=ents.Create('prop_door_rotating')
    leaf.pos=Vector(200,0,0); leaf.GetParent=noop
    leaf.OBBMins=function() return Vector(-2,-24,0) end
    leaf.OBBMaxs=function() return Vector(2,24,80) end
    local state,locked,opens,thuds=0,false,0,0
    leaf.GetInternalVariable=function(d,k)
        if k=='m_bLocked' then return locked end
        if d.class=='prop_door_rotating' and k=='m_eDoorState' then return state end
        if d.class~='prop_door_rotating' and k=='m_toggle_state' then return state==0 and 1 or 0 end
    end
    e.SetName=function(obj,name) obj.name=name end
    leaf.Fire=function(d,action,name,_,actor)
        assert(not locked and actor==e)
        if d.class=='prop_door_rotating' then assert(action=='OpenAwayFrom' and name==e.name)
        else assert(action=='Open') end
        opens=opens+1
    end
    leaf.EmitSound=function() thuds=thuds+1 end
    local line,hull=util.TraceLine,util.TraceHull
    local hint=Vector(198,0,u:EyePos().z)
    local function contact(src)
        local side=src.x<200 and -1 or 1
        return {Hit=true,HitPos=Vector(200+side*2,0,src.z),HitNormal=Vector(side,0,0),Entity=leaf}
    end
    util.TraceLine=function(ray)
        if ray.mask==MASK_SHOT then return contact(ray.start) end
        return trace(ray)
    end
    util.TraceHull=function(ray)
        if ray.mask==MASK_SHOT then return contact(ray.start) end
        return trace(ray)
    end
    local function request(idx,delta)
        now=now+.15
        packet={1,e.id,bot.serial,3,hint.x+(delta or 0),hint.y,hint.z,idx}
        receivers.bz_pp_order(150,u)
    end
    request(leaf.id+1); request(leaf.id,-36)
    check(not bot.doorOrder,'replaced or occluded MOVE panel refused')
    P.traces=80; P.paths=10
    for _,kind in ipairs({'prop_door_rotating','func_door','func_door_rotating','prop_door'}) do
        leaf.class=kind
        for _,lock in ipairs({true,false}) do
            now=now+6; locked=lock
            local prior,hits=opens,thuds
            request(leaf.id)
            check(bot.order==3 and bot.doorOrder and bot.point.x==243,'approach actor side of '..kind)
            e.view=Angle()
            P.Behave(bot,now,.08)
            check(not bot.kick and math.abs(bot.face)==180,'face door before attempting a kick')
            e.view=Angle(0,180,0)
            P.Behave(bot,now+.12,.08)
            check(bot.kick and bot.kick.target==leaf,'single MOVE kick scheduled')
            P.StepKick(bot,now+.49); P.StepKick(bot,now+.53)
            P.StepKick(bot,now+.9); P.Behave(bot,now+.9,.08); P.Behave(bot,now+5.8,.08)
            check(thuds==hits+1 and opens==prior+(lock and 0 or 1) and not leaf.HP and not bot.doorOrder
                and not bot.kick and bot.order==P.O.HOLD,'one contact then HOLD, no lock damage '..kind)
        end
    end
    leaf.class='prop_door_rotating'; locked=true
    e.pos=Vector(153,0,0)
    local dest=Vector(400,0,0)
    local approach,oldApproach=nil,e.loco.Approach
    e.loco.Approach=function(_,point) approach=point end
    local obstacle=contact(e:WorldSpaceCenter())
    local shut=false
    util.TraceHull=function(ray)
        if ray.endpos.x>200 and (shut or ray.endpos.y<40) then return obstacle end
        return trace(ray)
    end
    local n=computes
    for _,pair in ipairs({{1},{3},{4},{6,P.shy},{6,P.standard},{6,P.curious},{0}}) do
        bot.inv=false; P.Retarget(bot,nil,pair[1],nil,pair[2])
        bot.inv=pair[1]==0
        bot.stairs=nil; bot.drive=true; P.traces=20
        e.pos=Vector(153,0,0)
        check(P.Obstacle(bot,obstacle,now,dest) and bot.lane and not bot.kick and not bot.entry,
            'free half of the doorway takes priority in order '..pair[1])
        P.Drive(bot,now); assert(approach.y>40 and approach.x<200)
        e.pos=approach
        P.Travel(bot,dest,now+.1,.08,150,10)
        P.Drive(bot,now+.1); assert(approach.y>40 and approach.x>200)
        e.pos=approach
        check(not P.Crossing(bot,dest,now+.4,150) and not bot.lane and not bot.drive,
            'clears the jamb and hands back to path follower')
    end
    check(n==computes,'no path builds in the short door corridor')
    bot.inv=false; P.Retarget(bot,nil,P.O.HOLD)
    P.Behave(bot,now,.08)
    check(not bot.drive and not bot.lane and not bot.kick,'HOLD never probes or opens')
    e.pos=Vector(153,0,0)
    P.Retarget(bot,nil,P.O.FOLLOW)
    P.Obstacle(bot,obstacle,now,dest)
    shut=true; e.pos=bot.lane.at
    check(not P.Crossing(bot,dest,now+.2,150) and not bot.drive,'closing second leaf cancels crossing')
    P.Obstacle(bot,obstacle,now+.3,dest)
    check(bot.avoid==leaf and not bot.kick,'FOLLOW requests an alternate route when locked')
    state=1; P.YieldDoor(bot,now+.4)
    check(bot.yielding and not bot.drive,'wait for swinging prop')
    state=2
    check(not P.YieldDoor(bot,now+1) and not bot.avoid and not bot.retreat,'clear swing resets avoidance')
    e.loco.Approach=oldApproach
    util.TraceHull=hull; util.TraceLine=line
    P.Remove(u); leaf:Remove()
end
-- Real damage route and real server packets. No synthetic owner tags,
-- no artificial kill counters, and no restart between the two owners.
do
    local u,v,k=person(Vector()),person(Vector(80,0,0)),person(Vector(500,400,0))
    local id='BZ.Parallel.Shock'
    assert(P.Apply(u) and P.Apply(v))
    local a,b=P.owners[u],P.owners[v]
    local o=k.organism
    o.avgpain=8; o.pain=8; o.painadd=0
    local function kill(s,order)
        local x=assert(P.Spawn(s,1,nil,now,false))
        P.Retarget(x,nil,order)
        local d=damage(59)
        d.GetAttacker=function() return k end
        local n=#frames
        hooks.EntityTakeDamage(x.e,d)
        assert(not x.dead and n==#frames)
        d.n=1
        hooks.EntityTakeDamage(x.e,d)
        local final=#frames
        P.Broken(x,d)
        check(final==#frames and x.dead and frames[n+1][1]=='bz_pp_shock' and frames[n+1][3]==k
            and frames[n+1][2][1]==now+7 and frames[n+2][1]=='bz_pp_reveal' and frames[n+2][3]==s.p
            and s.marks[k]==now+5,'one private shock + owner-only trace per lethal hit')
    end
    for _,reason in ipairs({'dismiss','replace','lost','sacrifice','expired'}) do
        local x=assert(P.Spawn(a,1,nil,now,false))
        local n=#frames
        if reason=='lost' then x.e:Remove() else P.Destroy(x,reason) end
        for i=n+1,#frames do assert(frames[i][1]~='bz_pp_shock' and frames[i][1]~='bz_pp_reveal') end
    end
    local selfHit=damage(60)
    selfHit.GetAttacker=function() return u end
    hooks.EntityTakeDamage(assert(P.Spawn(a,1,nil,now,false)).e,selfHit)
    check(not a.hits and not next(a.marks) and not timers[id],'self and technical removals have no side effects')
    local shot=damage(7)
    shot.IsBulletDamage=yes
    shot.GetAttacker=function() return u end
    P.Confirm(v,shot,nil,v,7)
    kill(a,P.O.HOLD)
    check(P.LastHit(a)==k and not timers[id] and o.avgpain==8,'killer supersedes shot, first visual only')
    aim=nil; a.choice=1
    check(P.Use(a,now) and a.hunter.target==k,'automatic killer target')
    P.Destroy(a.hunter,'dismiss')
    P.Confirm(v,shot,nil,v,7)
    check(P.LastHit(a)==v,'later confirmed shot wins in same tick')
    kill(b,P.O.FOLLOW)
    now=now+1; kill(a,P.O.MOVE)
    check(not timers[id] and o.avgpain==8 and a.marks[k]==now+5,'two for A, one for B, no pain')
    a.invasion=0; aim=v
    check(P.Use(a,now) and a.hunter.target==v and P.LastHit(a)==k,'manual selection overrides killer')
    P.Destroy(a.hunter,'dismiss'); aim=nil
    kill(a,P.O.MIMIC)
    local function pass(dt) now=now+dt; assert(timers[id])() end
    pass(.26)
    check(o.avgpain>8 and o.avgpain<60,'gradual pain onset')
    pass(.45)
    check(o.avgpain==76 and o.painadd==0 and o.blood==4200 and k.hp==63,'strong bounded native pain only')
    o.avgpain=o.avgpain+12
    pass(1)
    check(o.avgpain==76,'limit applies to the contribution, preserves a new injury')
    local snap={avgpain=o.avgpain,pain=76}
    P.ShockSnapshot(k,snap)
    check(snap.avgpain==20 and snap.pain==20,'rewind records the new wound without the overlay')
    BZ.Mandom.IsProtected=yes
    o.avgpain=snap.avgpain; P.ShockRestored(k); pass(1)
    check(o.avgpain==20,'no overwrite of protected rewind')
    BZ.Mandom.IsProtected=no
    pass(4.2)
    check(o.avgpain==76,'restore exactly once, hold through seven seconds')
    pass(1.7)
    local tail=o.avgpain
    check(tail>20 and tail<76,'three second release')
    kill(a,P.O.HUNT); pass(0)
    check(o.avgpain==tail,'fourth kill renews from current intensity')
    pass(.8); check(o.avgpain==76,'refresh does not stack pain')
    BZ.TimeStop.Frozen=yes
    pass(10); check(o.avgpain==76,'no frozen physiology writes')
    BZ.TimeStop.Frozen=no
    pass(.1); check(not timers[id] and o.avgpain==20,'natural pain survives expiry')
    kill(a,P.O.HOLD); pass(1)
    hooks.PlayerDeath(k)
    check(not timers[id] and o.avgpain==20 and not a.marks[k] and P.LastHit(a)==v,'killer death clears timer and both histories')
    kill(a,P.O.HOLD); kill(a,P.O.HOLD)
    check(not timers[id],'fresh life has a fresh count')
    kill(a,P.O.HOLD)
    local full=os.getenv('BZ_ZCITY_FULL_ROOT')
    if full then
        local path=full..'/lua/homigrad/organism/tier_1/modules/sv_pain.lua'
        local file=assert(io.open(path))
        local code=file:read('*a'):gsub('//','--'):gsub('!=','~='):gsub('!','not ')
        file:close()
        local organism={module={},fake_spine2=1,fake_spine3=1}
        local env=setmetatable({hg={organism=organism}},{__index=_G})
        assert(load(code,'@'..path,'t',env))()
        local pain=organism.module.pain
        pain[1](o)
        o.spine2,o.spine3,o.consciousness,o.disorientation=0,0,1,0
        o.adrenaline,o.adrenalineAdd,o.lleg,o.rleg,o.larm,o.rarm=0,0,0,0,0,0
        local peak=0
        for i=1,101 do
            now=now+.1
            if timers[id] then timers[id]() end
            pain[2](k,o,.1)
            peak=math.max(peak,o.pain)
            assert(not o.needotrub and o.shock==0 and o.pain<80)
        end
        check(not timers[id] and peak>60 and o.pain==0 and o.avgpain==0,'native sv_pain onset, release, no standalone blackout')
    end
    hooks.PlayerDisconnected(k)
    check(not timers[id] and not a.marks[k],'disconnect clears shock resources')
    kill(a,P.O.HOLD); kill(a,P.O.HOLD); kill(a,P.O.HOLD)
    hooks.ZB_EndRound()
    check(not timers[id] and not next(P.owners) and liveActors()==0,'round cleanup during shock')
end
print('PARALLEL PARADOX server:',count,'checks with engine doubles',nativeRise and 'native hg.FakeUp + sv_lungs death gate' or '',baseFile and 'Facepunch behaviour driver' or '')

-- Decode real packets in actual client handlers, exercise scales/selection and
-- hook lifetimes. Does not check fonts, shader output or PVS replication.
local serverChecks=count
SERVER=false; CLIENT=true
local enabled,n,language=false,0,'ru'
function LocalPlayer() return p end
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
function Material(path) return path end
function GetConVar() return {GetString=function() return language end} end
local width,height
function ScrW() return width end
function ScrH() return height end
local labels={}
local soundsPlayed,soundsOff={},{}
CreateSound=function(who,file)
    assert(who==p)
    return {PlayEx=function() soundsPlayed[file]=(soundsPlayed[file] or 0)+1 end,Stop=function() soundsOff[file]=true end}
end
local ownerAudio=CreateSound
surface={DrawTexturedRectRotated=noop,SetMaterial=noop,SetDrawColor=noop,CreateFont=noop,DrawPoly=noop,DrawTexturedRectUV=noop,DrawRect=noop}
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
dofile('lua/bizarre/paradox/cl_actor.lua')({})
include('bizarre/cl_paradox.lua')
play(lastOwnerFrame()); hooks.PreDrawHalos()
check(n==0,'no outline until assembly')
now=now+1; hooks.PreDrawHalos()
check(enabled and n==4 and not next(soundsPlayed),'selected + normal owner halos, silent initial state')
do
    local select,swap='schultz/mori/select.wav','bizarre_anomalies/paradox/swap.wav'
    s.choice=3; s.swap=now+8; P.Sync(s); play(lastOwnerFrame()); play(lastOwnerFrame())
    width,height=1280,720
    drawHUD(); check(hooks.RenderScreenspaceEffects,'owner-only transit on swap')
    check(labels['DIMENSIONAL SWAP'] and not labels['LAST CHANCE'],'standing slot')
    local fake=ents.Create('prop_ragdoll')
    p.FakeRagdoll=fake; p.organism.otrub=true
    local sent=0
    net.SendToServer=function() assert(channel=='bz_pp_rescue' and packet[1]==fake.id); sent=sent+1 end
    hooks.PlayerBindPress(p,'+use',true)
    hooks.PlayerBindPress(p,'+use',false)
    drawHUD(); hooks.DrawOverlay()
    check(sent==1 and labels['LAST CHANCE'] and not labels['DIMENSIONAL SWAP'],'blackout single bind and overlay')
    p.FakeRagdoll=nil; p.organism.otrub=false; fake:Remove()
    net.SendToServer=nil
    now=now+.36; hooks.RenderScreenspaceEffects(); check(not hooks.RenderScreenspaceEffects,'no persistent screen overlay')
    check(soundsPlayed[select]==1 and soundsPlayed[swap]==1,'selection and swap once on local state edge')
    s.swap=0; P.Sync(s); play(lastOwnerFrame())
end
one['BZ.PP.Master']=r; n=0; hooks.PreDrawHalos()
check(n==3,'do not outline other players doubles on entity index reuse')
one['BZ.PP.Master']=p
for _,resolution in ipairs({{800,600},{1280,720},{1920,1080},{3440,1440}}) do
    width,height=table.unpack(resolution)
    for i=1,3 do
        s.choice=i; P.Sync(s); play(lastOwnerFrame())
        for _,lang in ipairs({'en','ru'}) do
            BZ.SetLanguage(lang); drawHUD()
            check(labels[P.names[i]],'translated labels on screen')
        end
    end
end
do
    MOUSE_LEFT,MOUSE_MIDDLE,MOUSE_RIGHT=1,2,3
    local btn,panel,mouseX,mouseY
    local sent={}
    RealTime=CurTime
    math.atan2=math.atan2 or math.atan
    p.IsTyping=no
    draw.RoundedBox=noop; draw.SimpleText=noop
    input={IsMouseDown=function(k) return k==btn end,SetCursorPos=function(a,b) mouseX,mouseY=a,b end}
    gui={IsGameUIVisible=no,MouseX=function() return mouseX end,MouseY=function() return mouseY end}
    vgui={CursorVisible=no,Create=function()
        panel={valid=true,SetSize=noop,SetKeyboardInputEnabled=noop,MakePopup=noop,SetAlpha=noop,Remove=function(v) v.valid=false end}
        return panel
    end}
    net.SendToServer=function() sent[#sent+1]=packet end
    local function activate()
        hooks.PreDrawHalos()
        btn=MOUSE_MIDDLE; hooks.Think()
        assert(IsValid(panel) and P.OrdersOpen())
        btn=nil; hooks.Think()
        now=now+.2
    end
    local function hover(x,y,dt)
        local k=math.min(width/990,height/766,1.65)
        mouseX=width*.5+x*k; mouseY=math.floor(height*.5-12*k)+y*k
        now=now+(dt or .05)
        panel:Paint()
    end
    local function press(x,y,expected)
        local n=#sent
        hover(x,y); panel:OnMousePressed(MOUSE_LEFT)
        if expected>=3 and expected<=5 then
            check(#sent==n and not IsValid(panel),'go back to world before confirming a point or person')
            local original=util.TraceLine
            if expected==3 then
                local goal=p:EyePos()+p:GetForward()*400-Vector(0,0,50)
                util.TraceLine=function() return {Hit=true,HitPos=goal,HitNormal=Vector(0,0,1)} end
                hooks.Think()
                check(hooks.PostDrawTranslucentRenderables,'MOVE marker starts on a surface')
                now=now+.06
                goal=goal+Vector(1,0,0)
            end
            btn=MOUSE_MIDDLE; hooks.Think(); hooks.Think()
            btn=nil; hooks.Think()
            util.TraceLine=original
            if expected==3 then
                local m=sent[n+1]
                check(m and #m==8 and m[8]==0 and m[5]>(p:EyePos()+p:GetForward()*400).x and m[5]<(p:EyePos()+p:GetForward()*400).x+1,
                    'MOVE transmits the interpolated position once')
                now=now+.45; hooks.PostDrawTranslucentRenderables()
                check(not hooks.PostDrawTranslucentRenderables,'confirmed marker expires')
            end
        end
        local msg=sent[n+1]
        check(not P.OrdersOpen() and #sent==n+1 and msg[1]==2 and msg[2]==two.id
            and msg[3]==s.slots[2].serial and msg[4]==expected,'exactly one validated menu order '..expected)
    end
    local icons,tex={},nil
    surface.SetMaterial=function(m) tex=m end
    surface.DrawTexturedRectUV=function(x,y,w,h,u,v)
        if not P.OrdersOpen() then return end
        assert(x>=0 and y>=0 and x+w<=width and y+h<=height,'menu art outside screen')
        if tex:find('orders_glyphs') then icons[1+u*4+v*16]=true end
    end
    local text=draw.SimpleText
    draw.SimpleText=function(str,_,x,y)
        assert(str and x>=0 and y>=0 and x<=width and y<=height)
        labels[str]=true
    end
    for _,res in ipairs({{800,600},{1280,720},{1920,1080},{3440,1440}}) do
        width,height=table.unpack(res)
        for _,language in ipairs({'en','ru'}) do
            BZ.SetLanguage(language)
            local lang=BZ.Words('pp')
            for i,op in ipairs({4,3,1}) do
                activate()
                local angle=math.rad(i*90)
                press(165*math.cos(angle),165*math.sin(angle),op)
            end
            for i,op in ipairs({2,11,6,12}) do
                activate()
                labels={}; hover(163,0); hover(181,0,.1)
                check(labels[lang.order2] and labels.STANDARD and labels.SHY and labels.CURIOUS,'all four profiles on hover')
                local y=(i-2.5)*67
                hover(236,y*.5,.31)
                press(350,y,op)
            end
            activate(); press(-105,-268,P.frag)
            activate(); press(105,-268,P.flash)
            activate(); press(-105,268,P.replace)
            activate(); press(105,268,P.dismiss)
        end
    end
    for i=1,13 do check((i==5)==(not icons[i]),'unexpected order glyph state '..i) end
    local before=#sent
    do
        local old,mat,line=render,CreateMaterial,util.TraceLine
        local panelDoor=ents.Create('func_door')
        local at=p:EyePos()+p:GetForward()*180
        local alpha,n=0,0
        CreateMaterial=function(_,_,params)
            assert(params['$ignorez']=='0' and params['$nocull']=='1'); return {}
        end
        render={SetMaterial=noop,DrawQuad=function(a,b,c,d,col)
            for _,pt in ipairs({a,b,c,d}) do assert(math.abs((pt-at).x+.6)<.07) end
            n=n+1; alpha=col.a
        end}
        activate(); hover(-165,0); panel:OnMousePressed(MOUSE_LEFT)
        util.TraceLine=function() return {Hit=true,HitPos=at,Entity=panelDoor,HitNormal=Vector(-1,0,0)} end
        hooks.Think()
        now=now+.12; hooks.PostDrawTranslucentRenderables(false,false,false)
        check(n==6 and alpha==255,'chevron is anchored and depth tested on the door face')
        btn=MOUSE_RIGHT; hooks.Think(); btn=nil; hooks.Think()
        now=now+.12; hooks.PostDrawTranslucentRenderables(false,false,false)
        check(alpha>0 and alpha<255 and #sent==before,'RMB fades in place without issuing MOVE')
        now=now+.08; hooks.PostDrawTranslucentRenderables(false,false,false)
        check(not hooks.PostDrawTranslucentRenderables,'cancelled marker releases world hook')
        render,CreateMaterial,util.TraceLine=old,mat,line
        panelDoor:Remove()
    end
    activate(); hover(165,0); panel:OnMousePressed(MOUSE_LEFT)
    panel:OnMousePressed(MOUSE_RIGHT)
    check(IsValid(panel) and #sent==before,'RMB leaves branch before closing')
    hover(0,0,.3); panel:OnMousePressed(MOUSE_RIGHT)
    check(not P.OrdersOpen() and #sent==before,'cancel without order')
    activate(); hover(169,0); hover(0,0,.3); hover(0,0,.3)
    labels={}; hover(0,0,.2)
    check(not labels.CURIOUS,'submenu closes on leaving hover region')
    BZ.SetLanguage('en'); labels={}; hover(165,0,.2)
    check(labels.FOLLOW and labels.HOLD,'switch language in open wheel')
    panel:OnMousePressed(MOUSE_RIGHT); panel:OnMousePressed(MOUSE_RIGHT)
    s.slots[2].grenade={kind=2}; P.Sync(s); play(lastOwnerFrame()); drawHUD()
    activate(); hover(-110,-268); panel:OnMousePressed(MOUSE_LEFT)
    check(#sent==before,'occupied supply bar is read-only')
    if IsValid(panel) then panel:OnMousePressed(MOUSE_RIGHT) end
    s.slots[2].grenade=nil
    s.slots[2].inv=true; s.slots[2].order=0
    P.Sync(s); play(lastOwnerFrame()); drawHUD()
    check(labels[BZ.Words('pp').immortal],'immortal HUD')
    activate(); press(0,146,P.dismiss)
    s.slots[2].inv=false; s.slots[2].order=P.O.MIMIC
    P.Sync(s); play(lastOwnerFrame())
    -- Replacing the same slot must invalidate an open menu.
    activate(); local serial=s.slots[2].serial
    s.slots[2].serial=serial+1; P.Sync(s); play(lastOwnerFrame())
    hover(166,0)
    check(not IsValid(panel) and #sent==before+1,'stale panel released')
    s.slots[2].serial=serial; P.Sync(s); play(lastOwnerFrame())
    draw.SimpleText=text; surface.SetMaterial=noop; surface.DrawTexturedRectUV=noop
    local old=halo.Add
    local other=person(Vector(900,0,0))
    local function sample(dt,body)
        now=now+dt
        local c=0
        halo.Add=function(list,col,_,_,_,_,through)
            if list[1]==(body or other) then
                assert(through and c==0,'one outline even with two observers')
                c=col.b
            end
        end
        hooks.PreDrawHalos()
        return c
    end
    local function sync()
        P.Sync(s); play(lastOwnerFrame())
    end
    local a,b=s.slots[1],s.slots[2]
    P.Command(a,12); a.scout=other; sync()
    local first=sample(.08)
    local peak=sample(.18)
    check(first>0 and first<peak and peak==242,'smooth owner-only CURIOUS acquisition')
    drawHUD(); check(labels[BZ.Words('pp').tracking],'HUD contact status')
    P.Command(b,12); b.scout=other; sync()
    check(sample(.1)==peak,'overlapping scouts do not stack')
    P.Command(a,2); sync()
    check(sample(.35)==peak,'one scout remains')
    local body=ents.Create('prop_ragdoll')
    other.FakeRagdoll=body
    check(sample(.04,body)==peak,'uses the actual physical body')
    body.IsDormant=yes
    check(sample(.04,body)==0,'no outline of stale dormant pose')
    other.FakeRagdoll=nil
    other.UserID=function() return 70001 end
    check(sample(.05)==0,'user identity checked against entity reuse')
    other.UserID=nil
    b.scout=nil; sync()
    local mid=sample(.14)
    check(mid>0 and mid<peak and sample(.16)==0,'loss fades out and releases contact')
    b.scout=other; sync(); sample(.25)
    P.Command(b,1); sync()
    check(sample(.32)==0,'changing order stops tracking')
    P.Command(b,12); b.scout=other; sync(); sample(.25)
    s.slots[2]=nil; sync()
    check(sample(.31)==0,'slot destruction retires the outline')
    s.slots[2]=b; b.scout=nil; sync()
    other:Remove(); body:Remove()
    local seen=0
    local red={}
    halo.Add=function(list,col,_,_,_,_,through)
        if list[1]==BZ.Body(r) and through then seen=seen+1; red[seen]=col.r end
    end
    play({'bz_pp_reveal',{r.id,r:UserID(),now+5}})
    hooks.PreDrawHalos(); now=now+2; hooks.PreDrawHalos()
    now=now+2.8; hooks.PreDrawHalos()
    play({'bz_pp_reveal',{r.id,r:UserID(),now+5}})
    hooks.PreDrawHalos(); now=now+.3; hooks.PreDrawHalos()
    now=now+4.71; hooks.PreDrawHalos()
    check(seen==5 and red[1]==0 and red[2]==255 and red[3]>0 and red[3]<255 and math.abs(red[4]-red[3])<=1 and red[5]==255,
        'five second through-wall trace fades and refreshes continuously')
    halo.Add=old
end
p.lock=true; P.Suppress(p); play(lastOwnerFrame()); drawHUD()
check(not enabled and labels[BZ.Words('pp').lock],'suppression stops input')
check(soundsOff['bizarre_anomalies/paradox/swap.wav'] and soundsOff['schultz/mori/select.wav'],'stop private sounds on suppression')
p.lock=nil; P.Remove(p); play(lastOwnerFrame())
check(not hooks.PreDrawHalos and not hooks.HUDPaint and not enabled,'remove client hooks')
-- Invoke the real client callbacks with a one-bone model. Exercise late
-- arrival of the rag pose, cosmetic fire, repeated Draw passes and teardown.
do
    local actor={}
    dofile('lua/bizarre/paradox/cl_actor.lua')(actor)
    local cues,effects,gun={},{}
    sound={Play=function(path) cues[#cues+1]=path end}
    util.Effect=function(key) effects[#effects+1]=key end
    EffectData=function()
        return {SetOrigin=noop,SetAngles=noop,SetFlags=noop,SetScale=noop,SetEntity=noop,SetAttachment=noop}
    end
    ClientsideModel=function(path)
        gun=ents.Create(path)
        gun.SetBodyGroups=noop; gun.DrawModel=noop
        gun.LookupAttachment=function() return 0 end
        gun.GetAttachment=function(_,i) return {Pos=Vector(i,0,0),Ang=Angle()} end
        return gun
    end
    local body=ents.Create(P.class)
    body.pos=Vector(100,50,5)
    body.GetBoneCount=function() return 1 end
    body.GetBoneParent=function() return -1 end
    body.LookupBone=function(_,name) if name:find('R_Hand') then return 0 end end
    local root={pos=body.pos,GetTranslation=function(m) return m.pos end,GetAngles=function() return Angle() end,
        SetTranslation=function(m,v) m.pos=v end,SetAngles=noop}
    body.GetBoneMatrix=function() return root end
    body.SetBoneMatrix=noop
    body.AddCallback=function(self,_,f) self.cb=f; return 4 end
    body.RemoveCallback=function(self,_,id) assert(id==4); self.cb=nil end
    body.InvalidateBoneCache=noop
    body.DrawModel=function(self) if self.cb then self:cb(1) end end
    body.GetNetVar=function(_,key) if key=='BZ.PP.Down' then return {[0]={Vector(7,5,10),Angle()}} end end
    body.GetNWAngle=function() return Angle() end
    LerpVector=function(k,a,b) return a+(b-a)*k end
    LerpAngle=LerpVector
    LocalToWorld=function(_,_,pos,ang) return pos,ang end
    actor.Draw(body)
    check(not body.ppHook and not body.shouldTransmit,'no full model before network clock')
    body:SetNWFloat('BZ.PP.Assembled',now+.8)
    body.effect=EF_NOINTERP
    actor.Draw(body)
    check(not body.shouldTransmit,'first snapshot cannot bypass assembly with EF_NOINTERP')
    body.effect=nil
    actor.Draw(body)
    check(not body.shouldTransmit,'no full model while the ghost is unavailable')
    body:SetNWFloat('BZ.PP.Assembled',now-1)
    body:SetNWFloat('BZ.PP.DownEnd',now+2.5)
    actor.Draw(body)
    check(root.pos:DistToSqr(Vector(107,55,15))==0,'rag pose in clone space')
    body:SetNWFloat('BZ.PP.DownEnd',0)
    body:SetNWString('BZ.PP.Model','models/dummy.mdl')
    body:SetNWString('BZ.PP.Muzzle','1')
    body:SetNWString('BZ.PP.Eject','2')
    body:SetNWBool('BZ.PP.Rifle',true)
    body:SetNWInt('BZ.PP.Serial',7)
    play({'bz_pp_fire',{body,false,.12,7,'ignored.wav'}})
    actor.Draw(body)
    check(#cues==0 and not body.ppGun and not body.ppFlash,'no local imitation for late packet')
    P.weaponEcho=true -- retain coverage of the dormant renderer
    play({'bz_pp_fire',{body,false,.12,6,'old.wav'}})
    check(#cues==0 and not body.ppFlash,'ignore late fire from a replaced actor')
    play({'bz_pp_fire',{body,false,.12,7,'gun.wav'}})
    actor.Draw(body); actor.Draw(body)
    check(#effects==2 and effects[1]=='MuzzleFlash' and effects[2]=='RifleShellEject' and #cues==1 and cues[1]=='gun.wav','exactly one flash, shell and report across render passes')
    play({'bz_pp_fire',{body,true,1.8,7}})
    actor.Draw(body)
    check(#effects==2 and #cues==2 and body.ppReload==now and body.ppDuration==1.8,'reload without shots')
    local dropped=gun
    dropped:Remove(); actor.Draw(body)
    check(gun~=dropped and IsValid(gun),'independently culled hand model recreated')
    P.weaponEcho=false
    body.ppFlash=true; body.ppAim=.8
    body:SetNWBool('BZ.PP.Cargo',true)
    body:SetNWString('BZ.PP.Model','models/weapons/w_m84.mdl')
    play({'bz_pp_fire',{body,false,.12,7,'late.wav'}})
    actor.Draw(body)
    check(not body.ppFlash and not body.ppReload and body.ppAim==0 and #effects==2 and #cues==2,'no gun effect on grenade')
    actor.OnRemove(body)
    check(not body.cb and not IsValid(gun),'actor cleanup')

    EyePos=function() return Vector() end
    Material=function() return {GetTexture=noop} end
    CreateMaterial=function() return {} end
    local stopped=0
    CreateSound=function() return {PlayEx=noop,Stop=function() stopped=stopped+1 end} end
    local victim=person(Vector(110,50,5))
    for _,ent in ipairs({victim,body}) do
        ent.GetBoneCount=body.GetBoneCount
        ent.GetBoneName=function() return 'ValveBiped.Bip01_R_Hand' end
        ent.AddCallback=body.AddCallback; ent.RemoveCallback=body.RemoveCallback
        ent.InvalidateBoneCache=noop
    end
    local function stage(event)
        local payload={event,1,p,body.id,7,victim.id,body.pos,victim.id}
        if event==P.events.fusion then payload[9]=now+.7 end
        play({'bz_pp_fx',payload})
        hooks.Think()
    end
    body:SetNWFloat('BZ.PP.Fuse',now+.7)
    stage(P.events.fusion)
    check(body.cb and victim.cb and hooks.SetupMove,'both meshes and local pull bound')
    body:SetNWFloat('BZ.PP.Fuse',0)
    now=now+.2; hooks.Think()
    check(not victim.cb and not body.cb and stopped==1 and not hooks.SetupMove and not IsValid(gun),'release both meshes, prediction, snapshot and sound on interrupt')
    body:SetNWFloat('BZ.PP.Fuse',now+.7)
    stage(P.events.fusion)
    now=now+.73; hooks.Think()
    check(body.cb and victim.cb and stopped==1,'no release or collapse sound before authoritative merge')
    stage(P.events.merge)
    check(not victim.cb and not body.cb and stopped==2 and hooks.PostDrawTranslucentRenderables,'collapse retires pull before afterimage')
    now=now+.94; hooks.Think()
    check(not hooks.Think and not hooks.SetupMove and not hooks.PostDrawTranslucentRenderables,'afterimage ends without hooks')
end
-- Real flex selection, per-model caching, smoothing and cleanup.
do
    local reads=0
    local function face(model,n)
        local e=ents.Create(P.class)
        local names={'left_smile','right_smile','jaw_drop','blink','unknown'}
        e.GetModel=function() return model end
        e.GetFlexNum=function() return n end
        e.GetFlexName=function(_,i) reads=reads+1; return names[i+1] end
        e.GetFlexBounds=function() return 0,.83 end
        e.GetFlexWeight=function(u,i) return u[i] or .1 end
        e.SetFlexWeight=function(u,i,v) assert(v>=0 and v<=.83); u[i]=v end
        e.SetEyeTarget=function(u,pos) u.gaze=pos end
        return e
    end
    local a,b=face('face',5),face('face',5)
    a:SetNWBool('BZ.PP.Grin',true)
    P.Face(a); now=now+.1; P.Face(a)
    check(a[0]>.1 and a[0]<.83 and a[2]>.1 and a[3]<.1 and a[4]==nil,'graded smile, exposed teeth and open eyes')
    a:SetNWBool('BZ.PP.Grin',false)
    now=now+.1; P.Face(a); now=now+.1; P.Face(a)
    check(a[0]==.1 and not a.ppNeutral,'expression returns to original weights')
    b:SetNWBool('BZ.PP.Immortal',true)
    b:SetNWEntity('BZ.PP.Prey',q); q.IsDormant=no
    LerpVector=function(f,u,v) return u+(v-u)*f end
    P.Face(b)
    check(reads==5 and b.gaze:Distance(q:EyePos())==0 and b[0]==.83,'cached rig, clamped permanent smile and gaze')
    local c=face('noFlex',0); c:SetNWBool('BZ.PP.Grin',true)
    P.Face(c); check(reads==5 and not c[0],'unsupported rig still draws')
    local rig={'left_smile','right_smile','jaw_drop','left_part','right_part','left_lid_raiser','right_lid_raiser','left_outer_raiser','right_outer_raiser'}
    local full=face('citizen',#rig)
    full.GetFlexName=function(_,i) return rig[i+1] end
    full.GetFlexBounds=function() return 0,1 end
    full.SetFlexWeight=function(u,i,v) u[i]=v end
    full:SetNWBool('BZ.PP.Immortal',true)
    P.Face(full)
    check(full[0]>1 and full[1]>1 and full[0]~=full[1] and full[2]>.85 and full[3]>.85
        and full[5]>=1 and full[6]>=1 and full[7]~=full[8],'asymmetric grin and widened eyes on compatible rig')
end
do
    local starts,stops,gain=0,0,0
    file={Exists=no}; FrameTime=function() return .1 end
    CreateSound=function(u) assert(u==p); return {
        PlayEx=function() starts=starts+1 end,ChangeVolume=function(_,v) gain=v end,
        Stop=function() stops=stops+1 end} end
    local function send(v) play({'bz_pp_proximity',{v}}) end
    send(12); hooks.Think()
    local far=gain
    send(255); hooks.Think()
    check(gain>far and gain<.43 and starts==1,'one smooth local channel')
    send(0); check(stops==1 and not hooks.Think,'explicit proximity stop')
    local pending
    file.Exists=yes; sound.PlayFile=function(_,_,cb) pending=cb end
    send(170); send(0); pending({valid=true,Stop=function() stops=stops+1 end})
    check(stops==2 and not hooks.Think,'late audio callback discarded')
    local loop
    send(88); pending({valid=true,EnableLooping=function(_,v) loop=v end,SetVolume=noop,
        Play=function() starts=starts+1 end,Stop=function() stops=stops+1 end})
    P.Reset()
    check(loop and starts==2 and stops==3 and not hooks.Think,'custom loop cleanup')
end
-- Instrument geometry submission and postprocess bounds. No shader output.
do
    local builds,draws,depth,vertices,negatives,freed=0,0,0,0,0,0
    local frame=1
    FrameNumber=function() return frame end
    Matrix=function() return {Translate=noop,Rotate=noop,Scale=noop} end
    function mt:ToScreen() return {x=width/2,y=height/2,visible=true} end
    math.atan2=math.atan2 or math.atan
    function mt:Up() return Vector(0,0,1) end
    EyePos=function() return Vector() end; EyeAngles=function() return Angle() end
    CreateMaterial=function() return {SetTexture=noop} end
    Mesh=function() return {BuildFromTriangles=function(_,list)
        assert(#list==72*6 or #list==1056*6,#list); builds=builds+1
    end,Draw=function() draws=draws+1 end,Destroy=function() freed=freed+1 end} end
    local function push() depth=depth+1 end
    local function pop() depth=depth-1 end
    cam={PushModelMatrix=push,PopModelMatrix=pop,Start2D=push,End2D=pop,Start3D=push,End3D=pop}
    render={SetMaterial=noop,GetBlend=function() return 1 end,SetBlend=noop,
        StartBeam=push,AddBeam=noop,EndBeam=pop,UpdateScreenEffectTexture=noop,
        GetScreenEffectTexture=function() return {GetName=function() return 'scene' end} end,
        OverrideBlend=function(v) if v then push(); negatives=negatives+1 else pop() end end}
    _G.mesh={Begin=push,End=pop,Position=noop,Color=noop,TexCoord=function(_,u,v)
        assert(u>=0 and u<=1 and v>=0 and v<=1)
    end,AdvanceVertex=function() vertices=vertices+1 end}
    local pos=Vector(100,0,0)
    local axes={axis=Vector(0,1,0),across=Vector(1,0,0),rise=Vector(0,0,1),width=22}
    for i=1,5 do P.Fold(pos,.575,i,'glint',axes) end
    check(builds==2 and draws==44 and depth==0,'mesh cache, per-frame cap and balanced stacks')
    local radius=0
    Matrix=function() return {Translate=function(_,v) radius=math.max(radius,v:Distance(pos)) end,Rotate=noop,Scale=noop} end
    frame=3; P.Fold(pos,.32,1,'glint',axes)
    check(radius>24,'paired streams span both bodies')
    radius=0; frame=4; P.Fold(pos,.97,1,'glint',axes)
    check(radius<1 and depth==0,'fragments converge to the same point')
    local fx={{merge=true,start=now,center=pos}}
    wall=true; P.ScreenFold(fx); wall=false
    P.ScreenFold({{merge=true,start=now,center=Vector(1100,0,0)}})
    check(vertices==0 and negatives==0,'wall and distance suppress lens and negative')
    now=now+.07; P.ScreenFold(fx)
    check(vertices==28*28*4 and negatives==1 and depth==0,'one bounded lens and brief near inversion')
    now=now+.09; P.ScreenFold(fx)
    check(vertices==28*28*8 and negatives==1 and depth==0,'tail after inversion restores blending')
    now=now+.9; P.ScreenFold(fx); P.Reset()
    check(vertices==28*28*8 and freed==2,'lens expires and mesh released')
    P.ScreenFold({{merge=true,start=now,center=Vector(421,0,0)}})
    check(negatives==1 and depth==0,'distant passers-by see no negative')
    local mesh=_G.mesh
    local maxRadius,blurTaps,iris,drawsAt=0,0,false,0
    local function travel(t)
        maxRadius=0; blurTaps=0; iris=false; drawsAt=0
        mesh.Begin=function(_,n)
            push()
            iris=(n==52*6)
            if iris then drawsAt=drawsAt+1 else blurTaps=blurTaps+1 end
        end
        mesh.Position=function(v)
            if iris then maxRadius=math.max(maxRadius,(v-Vector(width/2,height/2,0)):Length2D()) end
        end
        now=t; hooks.RenderScreenspaceEffects()
        return maxRadius
    end
    for _,size in ipairs({{1024,768},{1920,1080},{3440,1440}}) do
        width,height=size[1],size[2]
        local start=now
        P.StartSwap(now)
        local initial=travel(start)
        check(initial<height*.19 and blurTaps==3 and depth==0,'tunnel starts at depth with a peripheral shutter')
        local mid=travel(start+.085)
        check(drawsAt==6 and mid>initial*2 and depth==0,'three projected depths')
        check(travel(start+.15)>math.sqrt(width^2+height^2)/2 and depth==0,'sections pass beyond the viewport')
        travel(start+.225)
        check(not hooks.RenderScreenspaceEffects,'transit expires at 224ms')
    end
    do
        local old=p.pos
        local exit=old+Vector(300,0,0)
        local cues=0
        P.StartSwap(now,exit,function() cues=cues+1 end)
        check(travel(now)==0 and cues==0,'swap packet before updated position stays silent')
        p.pos=exit
        check(travel(now+.05)>0 and cues==1,'swap sound and first ring on destination frame')
        travel(now+.07); check(cues==1,'one local cue')
        p.pos=old
    end
    -- Real server encoder / client decoder, including a duplicate state
    -- packet after the sacrificed slot has already been removed.
    do
        local audio=CreateSound; CreateSound=ownerAudio
        local sample='bizarre_anomalies/paradox/swap.wav'
        local heard=soundsPlayed[sample] or 0
        local s={p=p,choice=3,swap=0,invasion=0,slots={}}
        P.cooldown[p]=nil
        P.Sync(s); play(lastOwnerFrame())
        P.cooldown[p]=now+400; s.transit=p:GetPos()
        P.Sync(s); play(lastOwnerFrame()); play(lastOwnerFrame())
        local start=now
        local radius=travel(start+.086)
        CreateSound=audio
        check(radius>0 and drawsAt==8 and depth==0 and soundsPlayed[sample]==heard+1,
            'rescue has split rims and one private cue on server confirmation')
        travel(start+.26)
        check(hooks.RenderScreenspaceEffects and blurTaps==3 and drawsAt==0,'emergency shutter settles after the rings')
        travel(start+.34); check(not hooks.RenderScreenspaceEffects,'rescue leaves no persistent effect')
        P.cooldown[p]=nil
        play({'bz_pp_state',{false}})
    end
    mesh.Begin=push; mesh.Position=noop
    do
        local saturation
        DrawColorModify=function(grade)
            saturation=grade['$pp_colour_colour']
            assert(grade['$pp_colour_brightness']==0 and grade['$pp_colour_contrast']==1)
        end
        local before=vertices
        play({'bz_pp_shock',{now+7}})
        now=now+.2; hooks.RenderScreenspaceEffects()
        check(saturation>.68 and saturation<1 and depth==0 and vertices-before==12*18*4*2,'fading non-darkening bounded shock')
        now=now+.4; hooks.RenderScreenspaceEffects()
        check(math.abs(saturation-.68)<.001,'moderate saturation floor')
        now=now+5.9; hooks.RenderScreenspaceEffects()
        local tail=saturation
        play({'bz_pp_shock',{now+7}}); hooks.RenderScreenspaceEffects()
        check(tail>.68 and math.abs(saturation-tail)<.00001,'shock refresh does not flash')
        now=now+.9; hooks.RenderScreenspaceEffects()
        check(math.abs(saturation-.68)<.001,'renewed duration, same peak')
        now=now+6.11; hooks.RenderScreenspaceEffects()
        check(not hooks.RenderScreenspaceEffects and depth==0,'seven second shock releases renderer')
        play({'bz_pp_shock',{now+7}}); play({'bz_pp_shock',{0}})
        check(not hooks.RenderScreenspaceEffects,'death/round signal clears effect')
        DrawColorModify=nil
    end
    P.StartSwap(now); P.Reset()
    check(not hooks.RenderScreenspaceEffects,'transit cleared on reset')

    local image,patches,slices=0,0,0
    render.SetColorModulation=noop; render.GetColorModulation=function() return 1,1,1 end
    render.PushCustomClipPlane=push; render.PopCustomClipPlane=pop
    render.EnableClipping=function(on) if on then push() else pop() end; return false end
    render.MaterialOverride=noop; render.DrawSprite=noop; render.UpdateRefractTexture=noop
    ClientsideModel=function(path)
        image=ents.Create(path)
        image.DrawModel=function() slices=slices+1 end
        image.InvalidateBoneCache=noop
        return image
    end
    CreateSound=function() return {Stop=function() patches=patches+1 end,PlayEx=noop} end
    local actor=ents.Create(P.class)
    actor.pos=pos; actor:SetNWInt('BZ.PP.Serial',93)
    actor.GetNumPoseParameters=function() return 0 end
    P.Effect(P.events.birth,p,actor.id,p.id,pos,nil,93,nil,nil,now-1)
    check(not actor.ppBirth and not hooks.Think,'late PVS never replays materialisation')
    P.Effect(P.events.birth,p,actor.id,p.id,pos,nil,93)
    hooks.Think()
    check(actor.ppBirth and IsValid(image),'only matched actor substitutes its private skin')
    frame=4; hooks.PostDrawTranslucentRenderables()
    check(slices>0 and slices<10,'sound onset shows only selected horizontal slices')
    slices=0
    now=now+.405; frame=5; hooks.PostDrawTranslucentRenderables()
    check(slices==12 and depth==0,'horizontal registers, two echoes, balanced clipping')
    hooks.PostDrawTranslucentRenderables(true)
    check(slices==12,'no reconstruction in depth passes')
    now=now+.42; hooks.Think()
    check(not IsValid(image) and not actor.ppBirth and hooks.Think,'skin handoff on snap before tail ends')
    now=now+.41; hooks.Think()
    check(not hooks.Think and patches==1,'rift tail and channels end')
    P.Effect(P.events.birth,p,actor.id,p.id,pos,nil,93)
    hooks.Think()
    actor.pos=Vector(300,0,0); hooks.Think()
    check(not actor.ppBirth and not hooks.Think and not IsValid(image) and patches==2,'swap never drags the birth image along')
    actor:Remove()
    P.Effect(P.events.dismiss,p,actor.id,p.id,pos,{path='dummy',skin=0,yaw=0,seq=1,cycle=.22},93)
    hooks.Think(); frame=6; now=now+.96; hooks.PostDrawTranslucentRenderables()
    check(slices>12 and depth==0 and IsValid(image),'reverse register split after actor removal')
    P.ClearFX(p)
    check(not IsValid(image) and not hooks.PostDrawTranslucentRenderables,'per-owner image cleanup')
    -- Drive both bone callbacks, not only the net receiver. Use a fresh
    -- source matrix per sample, as the engine would after rebuilding bones.
    local function rig(e)
        e.GetBoneCount=function() return 1 end
        e.GetBoneName=function() return 'ValveBiped.Bip01_R_Hand' end
        e.InvalidateBoneCache=noop
        e.AddCallback=function(v,_,cb) v.build=cb; return 123 end
        e.RemoveCallback=function(v,_,key) assert(key==123); v.build=nil end
        e.DrawModel=function(v) v.drawn=true end
        e.GetBoneMatrix=function(v)
            local m={GetTranslation=function() return v.pos+Vector(8,4,45) end,GetAngles=Angle,SetAngles=noop}
            m.SetTranslation=function(_,at) v.deformed=at end
            m.Scale=function(_,s) v.shrink=s end
            return m
        end
        e.SetBoneMatrix=noop
        return e
    end
    local skins={}
    ClientsideModel=function(path)
        local ghost=rig(ents.Create(path))
        skins[#skins+1]=ghost
        ghost.SetupBones=function(self) self:build(1) end
        ghost.DrawModel=function(self)
            self.drawn=(self.drawn or 0)+1
            if self.drawn==1 then self.initial=self.deformed end
        end
        return ghost
    end
    local hunter,prey=rig(ents.Create(P.class)),rig(person(pos+Vector(42,0,0)))
    hunter.pos=pos
    hunter:SetNWInt('BZ.PP.Serial',94)
    hunter:SetNWFloat('BZ.PP.Fuse',now+.7)
    P.Effect(P.events.fusion,p,hunter.id,prey.id,pos,nil,94)
    hooks.Think()
    now=now+.325; frame=7; hooks.Think()
    hunter:build(1); prey:build(1)
    hooks.PostDrawTranslucentRenderables()
    check(hunter.drawn and prey.drawn and depth==0 and hunter.deformed:Distance(prey.deformed)<41,
        'both real bone callbacks converge with clipped reflections')
    check(#skins==2 and skins[1].drawn==2 and skins[2].drawn==2
        and skins[1].initial:Distance(skins[1].deformed)>3 and skins[2].initial:Distance(skins[2].deformed)>3,
        'two distinct offsets per pose on two reused client skins')
    now=now+.37; hooks.Think()
    hunter:build(1); prey:build(1)
    check(hunter.deformed:Distance(prey.deformed)<1 and prey.shrink.z<.02,'one final point')
    local before=draws
    P.Effect(P.events.merge,p,hunter.id,prey.id,pos,nil,94)
    now=now+.025; hooks.Think(); frame=8; hooks.PostDrawTranslucentRenderables()
    check(not hunter.build and not prey.build and not hooks.SetupMove and draws==before and depth==0,'no expanding debris after merge')
    check(not IsValid(skins[1]) and not IsValid(skins[2]) and not skins[1].build and not skins[2].build,
        'both client models and bone callbacks released at snap')
    local rag=rig(ents.Create('prop_ragdoll')); rag.pos=pos; rag.IsRagdoll=yes
    rag:SetNWFloat('BZ.PP.Fall',now)
    P.Effect(P.events.fall,p,hunter.id,rag.id,pos,nil,94)
    now=now+1.52; hooks.Think(); rag:build(1)
    check(rag.shrink.x<.5 and rag.pos==pos,'debris deconstructs without moving physics')
    now=now+.76; hooks.Think()
    check(not rag.build and not hooks.Think and not hooks.RenderScreenspaceEffects,'rag callbacks and lens released')
    -- First-person death camera can point completely away from the
    -- contact. Only the confirmed event can invert the frame.
    local oldPlay,cue=sound.Play
    sound.Play=function(file,at,level) cue={file,at,level} end
    P.Effect(P.events.arrival,p,0,0,pos,nil,98)
    check(cue and cue[1]:find('rift.wav',1,true) and cue[2]:Distance(pos)==35 and cue[3]==90,
        'positional arrival without a replicated NextBot')
    P.ClearFX(p)
    sound.Play=oldPlay
    hunter.pos=Vector(-50,0,-35); prey.pos=Vector(-24,0,-35)
    local behind=Vector(-37,0,-35)
    local countBefore=vertices
    P.ScreenFold({{merge=true,start=now,pos=behind}})
    check(vertices==countBefore and negatives==1,'no inversion behind observer')
    P.Effect(P.events.fracture,p,hunter.id,prey.id,behind,nil,94,p.id)
    now=now+.34; frame=9; hooks.Think()
    hooks.RenderScreenspaceEffects(); hooks.PostDrawTranslucentRenderables()
    check(not hooks.SetupMove and vertices>countBefore and negatives==1 and not hunter.build,
        'victim sees approaching fracture when turned away, no early pull')
    hunter:SetNWFloat('BZ.PP.Fuse',now+.7)
    P.Effect(P.events.fusion,p,hunter.id,prey.id,behind,nil,94,p.id,now+.7)
    now=now+.29; frame=10; hooks.Think()
    hunter:build(1); hooks.PostDrawTranslucentRenderables()
    check(not prey.build and #skins==4 and skins[3].drawn==2 and skins[4].drawn==2 and skins[4].pos.x>0,
        'victim sees both poses ahead, camera bones untouched')
    hunter:SetNWFloat('BZ.PP.Fuse',0)
    now=now+.02; hooks.Think()
    check(not hooks.SetupMove and not hooks.Think and not hunter.build and not IsValid(skins[4]) and negatives==1,
        'aborted pull leaves no inversion, ghost, control hook or bone override')
    P.Effect(P.events.merge,p,hunter.id,prey.id,behind,nil,94,p.id)
    now=now+.03; hooks.RenderScreenspaceEffects()
    check(negatives==2 and depth==0,'confirmed collapse reaches victim after body removal')
    P.Reset()
end
print('PARALLEL PARADOX client:',count-serverChecks,'checks with net/renderer doubles')
