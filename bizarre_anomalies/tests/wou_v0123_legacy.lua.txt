-- Server regression harness. Real addon modules, mocked GMod and Z-City APIs.
SERVER=true; CLIENT=false
BZ={}
local now=100
function CurTime() return now end
local function no() return false end
local function yes() return true end
local function noop() end
function ErrorNoHalt(s) error(s) end
function IsValid(v) return type(v)=='table' and v.valid==true end
function isnumber(v) return type(v)=='number' end
function isfunction(v) return type(v)=='function' end
function include(name) dofile('lua/'..name) end
function math.Clamp(x,l,h) return math.min(h,math.max(l,x)) end
function math.AngleDifference(a,b) return (a-b+180)%360-180 end
function math.Rand(a,b) return (a+b)/2 end
local mt={}
mt.__index=mt
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},mt) end
function isvector(v) return getmetatable(v)==mt end
function mt.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function mt.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function mt.__unm(a) return Vector(-a.x,-a.y,-a.z) end
function mt.__mul(a,n) return Vector(a.x*n,a.y*n,a.z*n) end
function mt:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function mt:LengthSqr() return self:Dot(self) end
function mt:Length() return math.sqrt(self:LengthSqr()) end
function mt:Length2D() return math.sqrt(self.x^2+self.y^2) end
function mt:GetNormalized() return self*(1/math.max(self:Length(),1e-8)) end
function mt:DistToSqr(b) return (self-b):LengthSqr() end
function mt:Angle() return {y=math.deg(math.atan(self.y,self.x))} end
function Angle(x,y,z) return Vector(x,y,z) end
vector_origin=Vector()
IN_ATTACK=1; IN_ATTACK2=2; IN_USE=4
MASK_SHOT=1174421507; MOVETYPE_WALK=2; MOVETYPE_LADDER=9; MOVETYPE_NONE=0
DMG_BULLET=1; DMG_BUCKSHOT=2; DMG_CLUB=4; DMG_SLASH=8
DMG_CRUSH=16; DMG_BLAST=32; DMG_BURN=64; DMG_FALL=128
local hooks,timers,cmds={},{},{}
hook={GetTable=function() return hooks end,Add=function(k,id,fn) hooks[k]=hooks[k] or {}; hooks[k][id]=fn end,
    Remove=function(k,id) if hooks[k] then hooks[k][id]=nil end end}
function hook.Run(k,...)
    for _,f in pairs(hooks[k] or {}) do local ret=f(...); if ret~=nil then return ret end end
end
local hits=0
local function nativeDamage(body,d)
    hits=hits+1
    hook.Run('HomigradDamage',body,d,0,body)
end
hook.Add('EntityTakeDamage','homigrad-damage',nativeDamage)
timer={Create=function(id,_,_,f) timers[id]=f end,Remove=function(id) timers[id]=nil end,
    Exists=function(id) return timers[id]~=nil end,Simple=function(_,fn) fn() end}
concommand={Add=function(k,f) cmds[k]=f end}
local debugOn=false
function CreateConVar() return {GetBool=function() return debugOn end} end
function GetConVar() return {GetBool=yes} end
function GetGlobalBool() return false end
function RecipientFilter() return {AddPVS=noop,AddPlayer=noop} end
local sent,packet={},{}
net={Start=function(name) packet={name=name} end,Send=function(p) packet.to=p; sent[#sent+1]=packet end}
for _,k in ipairs({'Bool','UInt','Float','Entity','String','Int'}) do
    net['Write'..k]=function(v) packet[#packet+1]=v end
end
file={Exists=no}
resource={AddFile=function() error('missing resource submitted') end}
local trace
physenv={GetGravity=function() return Vector(0,0,-600) end}
function mt:Rotate() end
COLLISION_GROUP_NONE=0
util={TraceLine=function(x)
    return trace and trace(x) or {Hit=false,HitPos=x.endpos}
end,TraceHull=function() return {Hit=false} end,AddNetworkString=noop,IsValidProp=yes,IsValidModel=yes}
local list,objects={},{}
local scans=0
player={GetAll=function() return list end}
ents={FindInSphere=function() scans=scans+1; return objects end}
constraint={HasConstraints=no}
scripted_ents={IsBasedOn=yes}
local P={}; P.__index=P
function P:Alive() return self.alive end
function P:UserID() return self.id end
function P:GetClass() return 'player' end
P.IsPlayer=yes; P.IsWeapon=no; P.IsBot=no; P.IsFrozen=no; P.IsAdmin=no
function P:PrintMessage(_,s) self.msg=s end
P.IsBerserk=no; P.ViewPunch=noop; P.GetMaterial=function() return '' end
P.IsOnGround=function(self) return not self.air end
function P:InVehicle() return self.vehicle~=nil end
function P:GetVehicle() return self.vehicle end
function P:GetMoveType() return MOVETYPE_WALK end
function P:WaterLevel() return 0 end
function P:GetActiveWeapon() return self.active end
function P:GetWeapon(k) return self.inventory.Weapons[k] end
P.HasWeapon=yes
function P:GetPos() return self.pos end
function P:GetVelocity() return self.vel end
function P:EyeAngles() return self.look:Angle() end
function P:GetAimVector() return self.look end
function P:WorldSpaceCenter() return self.pos+Vector(0,0,40) end
P.GetShootPos=P.WorldSpaceCenter; P.EyePos=P.WorldSpaceCenter
function P:KeyDown(k) return self.keys[k] end
function P:GetNetVar(k,d) return self[k] or d end
P.GetNWFloat=P.GetNetVar; P.GetNW2Bool=P.GetNetVar
function P:SetNetVar(k,v) self[k]=v end
function P:GetAmmoCount() return 54 end
function P:TakeDamageInfo(d) hook.Run('EntityTakeDamage',self,d) end
local function make(id,x)
    local p=setmetatable({valid=true,id=id,alive=true,vel=Vector(),pos=Vector(x,0,0),
        look=Vector(1,0,0),inventory={Weapons={}},keys={}},P)
    p.organism={owner=p,disorientation=0,shock=0,shock_turn=10,analgesia=0,blood=5000,pain=0}
    list[#list+1]=p
    return p
end
local base={IsPlayer=no,IsWeapon=yes,CanUse=yes,CanPrimaryAttack=yes,GetTable=function(w) return w end,
    GetOwner=function(w) return w.owner end,GetClass=function(w) return w.class end,
    GetNextPrimaryFire=function() return 0 end,Clip1=function(w) return w.clip end,
    GetPrimaryAmmoType=function() return 1 end,IsZoom=function(w) return w.zoom end,
    PrimaryShootEmpty=function(w) w.click=true end,Reload=noop,ReloadEnd=noop}
function base:Remove() self.valid=false end
function base:GetTrace() return {},self.owner:GetShootPos(),{Forward=function() return self.owner.look end} end
function base:FireBullet() self.bullets=(self.bullets or 0)+1 end
function base:PrimaryShoot() self:FireBullet(); self.clip=self.clip-1 end
function base:Shoot() self:PrimaryShoot() end
function base:PrimaryAttack() return self:Shoot() end
weapons={GetStored=function() return base end}
function P:Give(class)
    local w=setmetatable({owner=self,valid=true,class=class,clip=8,drawBullet=true,
        ishgweapon=class=='gun',Primary={Wait=0.1,Ammo='mock'}},{__index=base})
    self.inventory.Weapons[class]=w
    self.active=w
    if class=='weapon_bz_wou' then BZ.WOU.Equip(w,self) end
    return w
end
local p=make(1,400)
local q=make(2,0)
local other=make(3,700)
local gun=q:Give('gun')
local forced,redirect=false,false
BZ.Mandom={IsProtected=no}; BZ.Mirror={IsRedirecting=function() return redirect end}
BZ.Puppet={IsBusy=function(a) return forced and a==q end}; BZ.HipBusy=no; BZ.Debt={IsLocked=no}
BZ.Evade={IsLocked=no,IsCaptured=no,SetErasureKickGuard=noop}
BZ.Erasure={IsActive=no,IsAffected=no}
BZ.Rage={ServerLevel=function() return 0 end}
BZ.Doors={Controls=no,Manages=no}
function BZ.Body(a) return a.FakeRagdoll or a end
function BZ.PlayerOfBody(e) return IsValid(e) and (e.player or (e:IsPlayer() and e)) or nil end
local drop,cough
hg={GetCurrentCharacter=BZ.Body,ammotypeshuy={mock={BulletSettings={}}},organism={
    paincheck=function(o) return o.shock>40 end,
    module={random_events={TriggerRandomEvent=function(_,name) cough=name end}}}}
function hg.drop(a,w) drop=w; a.active=nil end
function hg.Fake(a)
    a.FakeRagdoll={valid=true,player=a,GetClass=function() return 'prop_ragdoll' end,GetVelocity=function() return a.vel end,WorldSpaceCenter=function() return a:WorldSpaceCenter() end}
    hook.Run('Fake',a)
end
include('bizarre/sh_wou.lua'); include('bizarre/sv_damage.lua'); include('bizarre/sv_wou.lua')
local W,C=BZ.WOU,BZ.WOUConfig
local n=0
local function check(x,s) assert(x,s); n=n+1 end
local function eq(x,y) return math.abs(x-y)<0.00001 end
local function tick()
    now=now+C.Scan
    timers['BZ.WOU']()
end
check(not next(timers) and scans==0,'runtime is lazy')
check(#W.events==35 and not W.registry.magazine_drop,'registry')
check(W.Give(p) and W.Give(p),'grant')
local s=W.owners[p]
local w=s.w
check(W.Activate(w,'omen') and s.strength==0 and s.sector==0,'empty omen')
check(not W.Activate(w,'fate') and not W.FateLocked(p) and s.fateCD==0,'empty fate is free')
trace=function() return {Hit=true,Entity=other,HitPos=other:WorldSpaceCenter()} end
check(W.Activate(w,'fate') and W.FateLocked(p) and s.fateCD==now+50,'targeted fate')
check(s.mark==s.pairs[other] and s.mark.score==35 and s.mark.markUntil==now+30,'personal mark')
trace=nil
check(hook.Run('PlayerCanLegAttack',p)==false and hook.Run('PlayerSwitchWeapon',p,w,gun)==true,'fate restriction')
local cmd={keys={[1]=true,[2]=true},RemoveKey=function(self,k) self.keys[k]=nil end,
    SetImpulse=noop,SelectWeapon=function(self,val) self.w=val end}
hook.Run('StartCommand',p,cmd)
check(not next(cmd.keys) and cmd.w==w,'locked commands')
W.CancelActive(p)
check(not W.FateLocked(p) and not W.Activate(w,'fate'),'cancel ends lock and keeps cooldown')
check(W.Marked(s.pairs[other],now) and not W.Boosted(s.pairs[other],now),'mark independent of fate')
W.Unmark(s); s.pairs[other]=nil
for i=1,10 do tick() end
check(not s.pairs[q] and scans==0,'proximity alone')
gun.zoom=true
for i=1,3 do tick() end
local a=s.pairs[q]
check(a.score==0,'brief aim')
for i=1,10 do tick() end
check(eq(a.score,5.7),'timed aim')
trace=function() return {Hit=true} end
tick()
check(a.active and eq(a.score,5.7),'short sight gap')
tick(); check(not a.active and a.score<5.7,'wall breaks aim')
trace=nil; gun.zoom=false
p.vel=Vector(120,0,0); q.vel=Vector(120,0,0)
for i=1,22 do p.pos=p.pos+p.vel*0.2; q.pos=q.pos+q.vel*0.2; tick() end
check(not a.active and a.score==0,'parallel corridor')
p.vel=Vector(); q.vel=Vector()
for i=1,4 do tick() end
q.vel=Vector(90,0,0)
for i=1,20 do q.pos=q.pos+q.vel*0.2; tick() end
a=s.pairs[q]
check(a.active and eq(a.score,12.5),'confirmed closing pursuit')
q.vel=Vector(-100,0,0); q.pos=q.pos+q.vel*C.Scan; tick()
check(not a.active and eq(a.score,11.7),'retreat')
q.vel=Vector()
local function freshPair()
    if s.pairs[q] then W.Cancel(s.pairs[q],'new test') end
    s.pairs[q]=nil
    a=W.Pair(s,q)
end
freshPair()
local function damage(attacker,weapon,dtype)
    return {GetAttacker=function() return attacker end,GetInflictor=function() return weapon end,
        GetDamage=function() return 20 end,IsDamageType=function(_,mask) return math.floor(mask/dtype)%2==1 end,
        SetDamage=noop,SetDamageForce=noop}
end
q.keys[1]=true
local b={Src=q:GetShootPos(),Dir=q.look,Attacker=q}
local dmg=damage(q,gun,DMG_BULLET)
for i=1,12 do
    hook.Run('EntityFireBullets',q,b)
    hook.Run('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',b)
    hook.Run('EntityTakeDamage',p,dmg)
end
check(a.score==40 and hits==12,'pellets credited once, damage untouched')
now=now+0.9; hook.Run('EntityTakeDamage',p,dmg)
check(a.score==40,'automatic gate')
now=now+0.11; hook.Run('EntityFireBullets',q,b); hook.Run('EntityTakeDamage',p,dmg)
check(a.score==80,'new window')
now=now+1.1; redirect=true; hook.Run('EntityTakeDamage',p,dmg); redirect=false
check(a.score==80,'mirror')
check(BZ.Damage.Replay(p,dmg) and a.score==80,'replay')
forced=true; hook.Run('EntityTakeDamage',p,dmg); forced=false
hook.Run('EntityTakeDamage',p,damage(q,gun,DMG_BLAST))
check(a.score==80,'forced and area damage')
hook.Run('EntityTakeDamage',p,dmg)
check(a.score==100 and q:Alive(),'maximum is not a kill')
p.active=p:Give('gun')
hook.Run('PlayerSwitchWeapon',p,w,p.active); tick()
check(W.owners[p]==s and a.score==100,'passive through holster')
hg.Fake(p); p.organism.otrub=true
now=now+1.1
freshPair()
hook.Run('EntityTakeDamage',p.FakeRagdoll,dmg)
check(a.score==40 and W.owners[p]==s,'unconscious ragdoll owner')
OverrideSpawn=true; hook.Run('PlayerSpawn',p); OverrideSpawn=nil
check(W.owners[p]==s,'technical spawn')
p.FakeRagdoll=nil; p.organism.otrub=nil; p.active=w
freshPair()
W.Aggression(a,true,'shot',now); W.Aggression(a,false,'shotHit',now)
check(a.score==0 and a.defense==now+8,'self defense')
now=now+7; W.Aggression(a,true,'hit',now)
now=now+7; W.Aggression(a,false,'shotHit',now)
check(a.score==0,'renewed protection')
now=now+1.2; W.Aggression(a,false,'shotHit',now)
check(a.score==40,'new aggression')
now=now+55
check(not W.Activate(w,'fate') and not W.Boosted(a,now),'untargeted threshold 45')
W.CancelActive(p); now=now+41
W.Aggression(a,false,'shotHit',now)
check(W.Activate(w,'fate') and W.Boosted(a,now),'existing pursuer boosted')
local a2=W.Pair(s,other)
W.Aggression(a2,false,'shotHit',now); a2.score=100
check(not W.Boosted(a2,now),'new pursuer excluded')
W.StopPursuit(a,'retreat'); W.Aggression(a,false,'shot',now)
check(not W.Boosted(a,now),'no re-entry')
W.CancelActive(p)
check(W.Activate(w,'omen') and s.strength==3 and s.sector>=1 and s.sector<=4,'coarse omen')
for _,packet in ipairs(sent) do
    if packet.name=='bz_wou_state' then
        check(packet.to==p and #packet==8 and type(packet[8])=='number' and type(packet[6])=='number','private single-sector message')
    end
end
W.CancelActive(p)
local v=W.Victim(q)
local function setup()
    now=now+70
    W.scans=0; v.cache=nil; W.PhysicsTick()
    a.active=true; a.score=100; a.attack=now+1
    q.active=gun; q.air=false; q.vel=Vector(120,0,0); q.keys[1]=true
    W.StepVictim(v,now)
end
local function attempt(id) return W.Attempt(a,v,now,id) end
setup()
check(attempt('misfire') and v.pending and gun.Shoot~=base.Shoot,'conditional shot')
local count=gun.clip
check(gun:PrimaryAttack()==false and gun.clip==count and not gun.bullets and gun.click,'no shot emitted')
check(gun.Shoot==base.Shoot and not v.pending,'adapter restored')
check(not attempt('stumble'),'shared gap')
now=now+3.9; W.StepVictim(v,now)
check(not attempt('misfire'),'per-type cooldown')
check(attempt('loss_of_balance') and IsValid(q.FakeRagdoll),'native ragdoll')
now=now+12
check(not attempt('cough'),'no stun lock')
q.FakeRagdoll=nil; hook.Run('Fake Up',q); a.active=true
check(not attempt('cough'),'recovery grace')
now=now+4.1
check(attempt('cough') and cough=='Cough','native cough')
setup()
check(attempt('weapon_jam'),'arm jam')
now=now+6.1; W.StepVictim(v,now)
check(not v.pending and gun.Shoot==base.Shoot,'timeout')
setup()
check(attempt('weapon_failure'),'arm failure')
hook.Run('HGReloading',gun)
check(not v.pending and gun.Shoot==base.Shoot,'reload invalidation')
gun.reload=now+2; gun.LastReload=now
check(attempt('reload_failure') and not gun.reload and gun.clip==count,'reload aborted without ammo mutation')
setup()
check(attempt('weapon_drop') and drop==gun and gun.clip==count,'drop exact entity')
setup()
check(not attempt('wound_reopening') and not attempt('blackout'),'healthy physiology')
q.organism.wounds={{1.5,0,0,'leg'}}
check(attempt('wound_reopening') and #q.organism.wounds==1 and q.organism.wounds[1][1]>1.5,'existing wound')
setup()
q.organism.blood=2750; q.organism.shock=38
check(attempt('blackout') and hg.organism.paincheck(q.organism),'native critical shock threshold')
now=now+4
check(not attempt('blackout') and v.critical>now,'critical cooldown')
setup()
check(not attempt('bad_landing'),'no fake landing')
q.air=true
check(attempt('bad_landing') and v.pending~=nil,'conditional landing')
hook.Run('OnPlayerHitGround',q,false,false,220)
check(IsValid(q.FakeRagdoll) and not v.pending,'real landing')
q.FakeRagdoll=nil; hook.Run('Fake Up',q)
setup()
check(W.Give(other),'second owner')
local second=W.Pair(W.owners[other],q)
second.score=99; second.active=true
check(attempt('misfire') and not W.Attempt(second,v,now,'cough'),'only one reservation')
W.StopPursuit(a,'left')
check(not v.pending and gun.Shoot==base.Shoot,'cancel on disengagement')
check(W.Attempt(second,v,now,'cough'),'independent state')
a.active=true
check(not attempt('dizziness'),'common victim cooldown')
p.alive=false; hook.Run('PlayerDeath',p)
check(not W.owners[p] and W.owners[other] and second.score==99,'isolated owner death')
now=now+40; W.scans=0
check(W.Attempt(second,v,now,'misfire'),'queued before disconnect')
hook.Run('PlayerDisconnected',q)
check(not W.owners[other].pairs[q] and not W.victims[q] and gun.Shoot==base.Shoot,'disconnect cleanup')
hook.Run('PreCleanupMap')
check(not next(W.owners) and not next(W.victims) and not next(timers),'map reset')
check(hooks.EntityTakeDamage['homigrad-damage']==nativeDamage,'native handler restored')
-- Fixture for contextual events. Native physics and Source I/O are deliberately mocked.
p.alive=true
check(W.Give(p),'fresh grant')
s=W.owners[p]; w=s.w
a=W.Pair(s,q); v=W.Victim(q)
check(a.score==0 and not a.active,'new life')
local function obj(class,x,z)
    local e={valid=true,owned=false,pos=q.pos+Vector(x or 35,0,z or 40),mass=3,model='props/ball.mdl',
        state=2,mag=0,commands={},IsSolid=yes,IsPlayer=no,IsPlayerHolding=no,GetPhysicsAttacker=noop,
        GetNoDraw=no,GetParent=noop,GetOwner=noop,GetCreator=noop,CreatedByMap=yes,
        GetName=function() return '' end,GetClass=function() return class end,
        GetModel=function(self) return self.model end,GetPhysicsObjectCount=function() return 1 end,
        GetVelocity=function() return Vector() end,IsMotionEnabled=yes,IsGravityEnabled=yes,
        Wake=noop,GetMass=function(self) return self.mass end,GetPhysicsObject=function(self) return self end,
        NearestPoint=function(self) return self.pos end,BoundingRadius=function() return 10 end,
        WorldSpaceCenter=function(self) return self.pos end,Health=function() return 10 end,
        GetKeyValues=function(self) return {material='0',explodemagnitude=self.mag} end}
    function e:GetInternalVariable(k) if k=='m_eDoorState' then return self.state end end
    function e:Fire(action) self.commands[#self.commands+1]=action end
    function e:SetVelocity(vel) self.push=vel end
    function e:AddCallback(_,fn) self.callback=fn; return 1 end
    function e:RemoveCallback() self.callback=nil end
    function e:ApplyForceCenter(force) self.push=force end
    return e
end
function hgIsDoor(e) return e:GetClass()=='prop_door_rotating' end
function DoorIsOpen2(e) return e.state~=0 end
function hgBlastThatDoor(e) e.fell=true end
local door=obj('prop_door_rotating')
objects={door}
setup()
BZ.Doors.Manages=yes
check(not attempt('door_slam'),'paradox exclusion')
BZ.Doors.Manages=no; v.cache=nil
check(attempt('door_slam') and door.commands[1]=='Close','slam native input')
setup()
door.state=0
check(attempt('door_impact') and door.commands[2]=='Open','impact native input')
setup()
check(attempt('door_collapse') and door.fell,'eligible detached door')
local glass=obj('func_breakable')
objects={glass}
setup()
check(attempt('breaking_glass') and glass.commands[1]=='Break','real glass')
setup()
glass.mag=10
check(not attempt('explosive_accident'),'no environmental trigger')
W.Struck(glass,dmg)
objects={glass,other}
check(not attempt('explosive_accident'),'bystander exclusion')
objects={glass}
check(attempt('explosive_accident') and glass.commands[2]=='Break','isolated real map trigger')
local prop=obj('prop_physics',25,8)
objects={prop}
setup()
prop.GetOwner=function() return other end
check(not attempt('tripping_object'),'owned object protected')
prop.GetOwner=noop; v.cache=nil
check(attempt('tripping_object') and prop.push.x>0,'small object in path')
setup()
trace=function(x)
    if x.start==prop.pos then return {Hit=true,HitNormal=Vector(0,0,1)} end
    return {Hit=false}
end
prop.pos=q.pos+Vector(35,0,102)
check(not attempt('falling_object'),'owner in path')
p.pos=q.pos+Vector(650,0,0)
check(attempt('falling_object') and math.abs(prop.push.z)<0.01,'gravity fall from real source')
setup()
prop.mass=40
a.score=99
check(not attempt('heavy_object_fall'),'heavy limited to 100')
a.score=100
check(attempt('heavy_object_fall'),'heavy ledge')
setup()
prop.mass=5; prop.pos=q.pos+Vector(45,0,8)
trace=function(x)
    if x.start==prop.pos then return {Hit=true,HitNormal=Vector(-0.2,0,0.98)} end
    return {Hit=false}
end
check(attempt('rolling_object') and prop.push.x<0,'downhill')
objects={}; trace=nil
setup()
check(attempt('stumble') and v.slow,'stumble')
local mul={1}; hook.Run('HG_MovementCalc_2',mul,q)
check(mul[1]<1 and mul[1]>0,'movement remains enabled')
setup()
check(attempt('leg_failure') and v.slow and not q.FakeRagdoll,'flat leg failure')
setup()
q.organism.disorientation=0
check(attempt('dizziness') and q.organism.disorientation>0,'physiology signal')
setup()
gun.zoom=true
check(attempt('hand_spasm'),'aimed spasm')
setup()
gun.GetCarrying=function() return prop end
gun.SetCarrying=function(self) self.released=true end
check(attempt('loss_of_grip') and gun.released,'native hand release')
gun.GetCarrying=nil
setup()
q.keys[1]=false
local oldTrace=gun.GetTrace
check(attempt('accidental_discharge') and gun.clip==count-1 and gun.GetTrace==oldTrace and not W.artificial[q],
    'one native action and scoped restoration')
setup()
check(attempt('weapon_jam') and gun:Shoot()==false and v.jam.ends==now+C.Jam,'jam blocks actual attempt')
setup()
check(attempt('weapon_failure') and gun:Shoot()==false and v.jam.ends==now+C.Failure,'temporary failure')
setup()
local car={valid=true,GetDriver=function() return q end,forwardSpeed=190,UpdateSteering=noop,GetClass=function() return 'glide_test' end}
q.vehicle={valid=true,GetParent=function() return car end}
check(attempt('steering_slip') and car.steeringNeedNoise==now+C.Steer,'Glide driver')
q.vehicle=nil; setup()
check(car.steeringNeedNoise==nil,'steering restoration')
check(not attempt('breaking_glass'),'empty room')
check(attempt('misfire'),'before rewind')
W.Displaced(q)
check(not v.pending and gun.Shoot==base.Shoot and not a.active,'skip cancels pending')
setup()
check(attempt('misfire'),'prepare swap')
hook.Run('PlayerSwitchWeapon',q,gun,w)
check(not v.pending and gun.Shoot==base.Shoot,'swap cancels pending')
setup()
check(attempt('misfire'),'prepare removal')
hook.Run('EntityRemoved',gun)
check(not v.pending and gun.Shoot==base.Shoot,'entity removal')
setup()
cmds.bz_wou_test(nil,nil,{'1','2','cough'})
check(not v.pending and v.last<now,'debug disabled')
debugOn=true
cmds.bz_wou_test(q,nil,{'1','2','cough'})
check(v.last<now,'ordinary player cannot test')
cmds.bz_wou_test(nil,nil,{'1','2','cough'})
check(v.last==now and a.options,'authorized debug')
-- v0.12.2. Drive the registered commands with score zero and no pursuit.
-- Keep all previous normal-path assertions above, including their cooldowns.
do
    local done={}
    local admin=other
    admin.IsAdmin=yes
    local function force(id,refused)
        local args={'1','2',id}
        a.active=false; a.score=0; a.attack=0
        v.gap=now+3; v.critical=now+25; v.cool[id]=now+15
        admin.msg=nil
        cmds.bz_wou_force(admin,nil,args)
        check(admin.msg and admin.msg:find(id,1,true),'force feedback '..id)
        if refused then check(admin.msg:find('refused'),admin.msg); return end
        check(admin.msg:find('executed') or admin.msg:find('armed'),admin.msg)
        if not W.registry[id].trigger then check(a.chosen==id,'executed '..id) end
        done[id]=true
    end
    local lines={}
    admin.PrintMessage=function(_,_,text) lines[#lines+1]=text; admin.msg=text end
    cmds.bz_wou_list(admin,nil,{})
    check(#lines==36,'list of registered events')
    cmds.bz_wou_setscore(admin,nil,{'1','2','144'})
    check(a.score==100,'clamped score')
    cmds.bz_wou_setscore(q,nil,{'1','2','0'})
    check(a.score==100 and q.msg,'non-admin denied')
    cmds.bz_wou_setscore(admin,nil,{'1','2','-1'})
    check(a.score==0,'clamped low score')
    q.organism.disorientation=0; q.organism.shock=38; q.organism.wounds={{1.5,0,0,'leg'}}
    setup(); forced=true; force('cough',true); forced=false
    setup(); force('cough'); force('cough')
    for _,id in ipairs({'stumble','leg_failure','dizziness','hand_spasm','wound_reopening','blackout'}) do
        setup(); force(id)
    end
    setup(); gun.GetCarrying=function() return prop end; force('loss_of_grip'); gun.GetCarrying=nil
    setup(); force('loss_of_balance')
    check(q.FakeRagdoll,'real event used in force')
    force('cough',true)
    q.FakeRagdoll=nil; hook.Run('Fake Up',q)
    setup(); q.air=true; force('bad_landing')
    hook.Run('OnPlayerHitGround',q,false,false,220)
    check(a.chosen=='bad_landing' and q.FakeRagdoll,'forced landing')
    q.FakeRagdoll=nil; hook.Run('Fake Up',q)
    setup(); q.vehicle={valid=true,GetParent=function() return car end}
    force('steering_slip'); q.vehicle=nil
    for _,id in ipairs({'weapon_jam','weapon_failure','misfire'}) do
        setup(); local clip=gun.clip
        force(id)
        check(v.pending.force and admin.msg:find('ожидается'),'armed '..id)
        W.Scan(now,C.Scan); W.StepVictim(v,now)
        check(gun:Shoot()==false and not v.pending and gun.clip==clip and a.chosen==id,'trigger '..id)
    end
    setup(); force('misfire'); debugOn=false; W.StepVictim(v,now)
    check(not v.pending and gun.Shoot==base.Shoot,'debug exit disarms pending')
    debugOn=true
    setup(); force('reload_failure',true); gun.reload=now+2; gun.LastReload=now; force('reload_failure')
    setup(); force('weapon_drop'); check(drop==gun and not q.active,'real drop')
    setup(); q.keys[1]=false; force('accidental_discharge')
    setup(); objects={door}; door.state=2; force('door_slam')
    setup(); door.state=0; force('door_impact')
    setup(); force('door_collapse')
    setup(); objects={glass}; glass.mag=0; force('breaking_glass')
    setup(); glass.mag=10; W.Struck(glass,dmg); force('explosive_accident')
    setup(); objects={prop}; prop.pos=q.pos+Vector(25,0,8); force('tripping_object')
    trace=function(x)
        if x.start==prop.pos then return {Hit=true,HitNormal=Vector(-0.2,0,0.98)} end
        return {Hit=false}
    end
    setup(); prop.pos=q.pos+Vector(45,0,8); force('rolling_object')
    setup(); prop.pos=q.pos+Vector(35,0,102); force('falling_object')
    setup(); prop.mass=40; force('heavy_object_fall')
    trace=nil; objects={}
    -- All physics here is stubbed. An impulse is observable; Source contacts
    -- are delivered explicitly and are not evidence of an in-game collision.
    local creations={}
    local function physical(e)
        e.SetModel=function(self,path) self.model=path end
        e.SetAngles=noop; e.SetPos=function(self,vv) self.pos=vv end
        e.GetModelBounds=function(self)
            local h=self.model:find('car00') and Vector(100,42,32) or Vector(6,6,6)
            return -h,h
        end
        e.WorldSpaceAABB=function(self) local lo,hi=self:GetModelBounds(); return self.pos+lo,self.pos+hi end
        e.Spawn=function(self)
            if self.model:find('car00') then self.mass=1100
            elseif self.model:find('fridge') or self.model:find('washer') or self.model:find('washingmachine')
                or self.model:find('cabinet') then self.mass=65 end
        end
        e.Activate=noop; e.EmitSound=noop; e.StopSound=noop; e.Remove=function(self) self.valid=false end
        e.GetCollisionGroup=function(self) return self.group or 11 end
        e.SetCollisionGroup=function(self,g) self.group=g end
        e.AddAngleVelocity=function(self,vv) self.spin=vv end
        return e
    end
    function ents.Create(cls)
        check(cls=='prop_physics','only plain temporary props')
        local e=physical(obj(cls)); creations[#creations+1]=e; return e
    end
    local indoor=false
    local function sky(x)
        if x.endpos.z>x.start.z then return {Hit=true,HitSky=not indoor} end
        return {Hit=true,HitWorld=true,HitNormal=Vector(0,0,1),HitPos=Vector(x.start.x,x.start.y,0)}
    end
    trace=sky
    other.pos=Vector(-1100,0,0)
    setup(); force('road_accident')
    local car=creations[#creations]
    check(car.push:Length()>600 and W.CountFlights()==1,'car launched once')
    force('road_accident',true)
    car.callback(car,{HitEntity=q,Speed=300})
    check(not q.FakeRagdoll,'impact deferred outside VPhysics')
    W.PhysicsTick()
    check(q.FakeRagdoll and a.contacts==1,'actual hit enables fall')
    q.FakeRagdoll=nil; hook.Run('Fake Up',q)
    setup(); indoor=true; force('road_accident',true); indoor=false
    check(not car.valid and W.CountFlights()==0,'temporary lifetime')
    setup(); force('chain_reaction')
    local chain=W.flights[1]
    check(#chain.bodies==2 and chain.bodies[1].ent.push and not chain.bodies[2].ent.push,'one impulse chain')
    force('flying_disaster')
    check(W.CountFlights()==3,'three owner slots')
    force('flying_disaster',true)
    W.CleanupFlights(p)
    check(W.CountFlights()==0 and prop.valid,'cleanup preserves map objects')
    setup(); force('falling_object'); check(a.source=='temporary','light fallback')
    setup(); force('heavy_object_fall'); check(a.source=='temporary','heavy fallback')
    setup(); local hull=util.TraceHull
    util.TraceHull=function() return {StartSolid=true} end
    force('flying_disaster',true)
    check(W.CountFlights()==0,'blocked no spawn')
    util.TraceHull=hull
    W.paths=C.MaxPaths; W.pathReset=now+.2; force('falling_object',true)
    setup(); local ammo=gun.clip
    force('unfortunate_discharge')
    check(drop==gun and gun.clip==ammo,'real drop only')
    setup()
    local bat=physical(obj('weapon_bat'))
    bat.owner=q; bat.GetOwner=function(self) return self.owner end
    bat.ismelee2=true; bat.GetInAttack=yes; bat.SetInAttack=function(self,value) self.attack=value end
    bat.GetLastAttack=function(self) return self.stamp end
    q.inventory.Weapons.weapon_bat=bat; q.active=bat
    force('betrayal_of_weapon')
    check(drop==bat and bat.attack==false,'melee dropped and interrupted')
    bat.owner=nil; W.PhysicsTick(); W.PhysicsTick()
    check(bat.spin and bat.push and bat.group==0,'physical return of same item')
    W.CleanupFlights(q); check(bat.valid and bat.group==11 and not bat.callback,'real item retained')
    setup()
    local med=q:Give('weapon_medkit_sh')
    med.Heal=noop; med.ScrappersSlot='Medicine'; med.modeValues={0.6,1}
    force('medicine_drop')
    check(drop==med and med.modeValues[1]==0.6,'medicine identity and amount')
    local roll=math.random
    math.random=function(n) return n and 1 or 0.01 end
    local function input(t,pressed)
        local key=pressed
        local command={KeyDown=function(_,k) return key and k==IN_ATTACK end,
            RemoveKey=function(_,k) if k==IN_ATTACK then key=false end end}
        hook.Run('StartCommand',t,command)
        return key
    end
    setup(); q.active=med; drop=nil
    check(not input(q,true) and drop==med and v.cool.medicine_drop==now+12,'wounded use interrupted before Heal')
    setup(); q.active=med; drop=nil; med.modeValues={0}
    check(input(q,true) and not drop,'spent medicine ignored')
    setup(); trace=nil
    local third=other:Give('gun')
    other.pos=q.pos+Vector(200,0,0); other.look=Vector(-1,0,0)
    force('friendly_fire')
    check(v.pending.expires==now+5 and W.assists[other] and admin.msg:find('наведение'),'five-second window')
    now=now+5.01; W.StepVictim(v,now)
    check(not v.pending and not W.assists[other] and third.clip==8,'no natural aim')
    setup()
    W.Conflict(q,other,now); force('friendly_fire',true)
    setup()
    local raw=third.GetTrace
    third.GetTrace=function(self) return {Entity=q},other:EyePos(),{Forward=function() return other.look end} end
    trace=function(x)
        if x.start:DistToSqr(x.endpos)<1 then return {Hit=false} end
        return {Hit=true,Entity=q}
    end
    cmds.bz_wou_force(admin,nil,{'1','2','friendly_fire','3'})
    check(v.pending and v.pending.obj.p==other,'optional explicit participant')
    local beforeClip=third.clip
    input(other,false); input(other,false)
    check(third.clip==beforeClip-1 and third.bullets==1 and not W.assists[other],'one natural shot')
    check(v.friendUntil==now+35 and W.victims[other].friendUntil==now+35 and not W.artificial[other],'dual cooldown')
    setup()
    hook.Run('WeaponEquip',third,other); input(other,false)
    check(third.bullets==2,'normal equip path')
    setup(); trace=nil
    other.active=nil; input(other,false); other.active=third
    hook.Run('PlayerSwitchWeapon',other,nil,third); input(other,false)
    check(v.pending and third.bullets==2,'blocked sight')
    W.Conflict(other,q,now); now=now+.1; input(other,false)
    check(not W.assists[other] and third.bullets==2,'late conflict cancels')
    setup(); other.active=nil; input(other,false)
    other.active=third; third.deploy=now+1.4
    hook.Run('PlayerSwitchWeapon',other,nil,third); input(other,false)
    local drawn=now
    now=now+1.5; third.deploy=nil; input(other,false)
    check(v.pending and v.pending.expires==drawn+5,'slow deploy keeps original five-second window')
    W.Cancel(a,'test'); third.GetTrace=raw; other.pos=Vector(-1100,0,0)
    local thrown
    base.Throw=function(self,mul)
        local e=obj(self.ENT)
        hook.Run('OnEntityCreated',e)
        e.owner=q; e.owner2=q; e.timer=now; e.pos=q:EyePos()
        e.GetVelocity=function() return Vector(mul,0,0) end
        thrown=e
    end
    local grenade=q:Give('grenade')
    grenade.ENT='ent_hg_grenade_m67'; grenade.InThrowing=true
    p.pos=q.pos+Vector(300,0,0)
    trace=function(x)
        if math.abs(x.start.x-x.endpos.x)<0.1 and x.start.z>x.endpos.z then return sky(x) end
        return {Hit=false}
    end
    setup(); q.active=grenade; input(q,false)
    force('grenade_slip')
    grenade:Throw(800)
    check(thrown.push and thrown.push:Length()<20 and thrown.owner==q and thrown.timer==now and not v.pending,'initial velocity only')
    setup(); q.active=grenade; force('return_to_sender')
    grenade:Throw(800)
    check(not thrown.push and W.CountFlights()==1 and W.flights[1].grenade==thrown,'physical interception only')
    setup(); q.active=grenade
    grenade:Throw(800)
    check(thrown.push and W.CountFlights()==0 and a.chosen=='grenade_slip','normal slip, no simultaneous return')
    check(W.SlipChance(44)==0 and W.SlipChance(45)==.2 and W.SlipChance(60)==.35 and W.SlipChance(75)==.5 and W.SlipChance(100)==.7,'slip thresholds')
    setup(); trace=function() return {Hit=true,Entity=p} end
    bat.owner=q; q.active=bat; bat.stamp=now+.27; drop=nil
    local tries=s.attempts
    hook.Run('PlayerPostThink',q); hook.Run('PlayerPostThink',q)
    check(drop==bat and s.attempts==tries+1 and a.chosen=='betrayal_of_weapon','one defense per bat swing')
    W.CleanupFlights(q)
    setup(); a.score=0; a.nextShot=nil
    local clip=gun.clip
    input(q,true)
    check(gun:PrimaryAttack()==false and a.score==15 and gun.clip==clip and a.chosen=='misfire','reactive shot before launch')
    check(v.cool.misfire==now+4 and s.defenseReady==now+2.5,'actual short cooldown')
    now=now+4; W.StepVictim(v,now)
    check(attempt('misfire') and gun:Shoot()==false,'repeat at exactly 4 seconds')
    setup()
    for _,row in ipairs({{15,'misfire',4},{30,'weapon_jam',8},{55,'weapon_failure',15}}) do
        a.score=row[1]
        check(attempt(row[2]) and gun:Shoot()==false and v.cool[row[2]]==now+row[3],'threshold '..row[2])
        setup()
    end
    for _,row in ipairs({{0,.1},{20,.3},{45,.5},{75,.7},{100,.9}}) do
        a.score=row[1]; check(eq(W.DefenseChance(a,now),row[2]),'defense probability')
    end
    a.boost=now+2
    check(W.DefenseChance(a,now)==.95,'FATE cap')
    a.defense=now+5
    input(q,true); gun:PrimaryAttack()
    check(gun.clip==clip-1 and not v.jam,'self-defense shot allowed')
    setup(); input(q,true); hook.Run('PlayerSwitchWeapon',q,gun,bat)
    check(gun.Shoot==base.Shoot and not W.guards[q],'guard detaches')
    -- Actual launch permitted while a native light stun is still recorded.
    setup(); a.score=0; a.nextShot=nil; q.organism.lightstun=now+.2
    local beforeAttempts=s.attempts
    hook.Run('EntityFireBullets',gun,{Src=q:EyePos(),Dir=q.look,Attacker=q,Inflictor=gun})
    check(a.score==15 and s.attempts==beforeAttempts and not v.jam,'native transient stun credits launch, protects victim')
    q.organism.lightstun=nil
    setup()
    local targetPos=p.pos
    p.pos=q.pos+Vector(36,0,0)
    gun.GetTrace=function() return {},q:EyePos()+q.look*65,{Forward=function() return q.look end} end
    trace=function(x)
        if x.start.x==q:EyePos().x then return {Hit=true,Entity=p} end
        return {StartSolid=true,Hit=true}
    end
    input(q,true)
    check(gun:PrimaryAttack()==false and v.jam,'point blank muzzle beyond body uses unobstructed eye hit')
    setup()
    trace=function() return {StartSolid=true,Hit=true} end
    input(q,true); clip=gun.clip; gun:PrimaryAttack()
    check(gun.clip==clip-1 and not v.jam,'no pre-shot protection through a solid')
    gun.GetTrace=oldTrace
    setup()
    trace=function() return {Hit=true,Entity=p} end
    local hands=q:Give('weapon_hands_sh')
    hands.attacked=now+.2; a.score=0
    hook.Run('PlayerPostThink',q)
    check(q.FakeRagdoll and a.chosen=='loss_of_balance','real fist stamp can trigger low-score defense')
    q.FakeRagdoll=nil; hook.Run('Fake Up',q)
    setup(); q.InLegKick=now+.3
    hook.Run('PlayerPostThink',q)
    check(q.FakeRagdoll and a.chosen=='loss_of_balance','native kick timing')
    q.FakeRagdoll=nil; q.InLegKick=nil; hook.Run('Fake Up',q)
    setup()
    p.pos=targetPos; trace=sky
    local one=physical(obj('prop_physics',0,74))
    one.pos=q.pos+Vector(0,140,74)
    local loose=physical(obj('prop_physics',0,74))
    loose.pos=q.pos+Vector(0,100,74); loose.CreatedByMap=no
    objects={loose,one}
    force('flying_disaster')
    check(one.push and not loose.push and a.source=='map','map prop preferred')
    setup(); one.IsMotionEnabled=no
    force('flying_disaster')
    check(loose.push and a.source=='loose','frozen prop excluded')
    setup(); q.carryent2=loose
    force('flying_disaster')
    check(a.source=='temporary','HG-held prop excluded')
    q.carryent2=nil; objects={}
    local position=creations[#creations]
    local firstVector=position.push
    q.vel=Vector(0,390,0); now=now+.02; W.PhysicsTick()
    check(position.push==firstVector,'course unchanged after dodge')
    local ownerLimit=C.TempOwner
    C.TempOwner=12
    local global=C.TempGlobal
    C.TempGlobal=1
    force('flying_disaster',true)
    C.TempGlobal=global; C.TempOwner=ownerLimit
    local limit=C.MaxFlights; C.MaxFlights=1
    force('flying_disaster',true)
    C.MaxFlights=limit
    W.CleanupFlights(q)
    check(not position.valid and one.valid and loose.valid,'participant removal keeps borrowed props')
    trace=nil; math.random=roll
    for _,e in ipairs(W.events) do check(done[e.id],'missing force test '..e.id) end
    print('WOU forced incident commands with matching fixtures',#W.events)
    admin.PrintMessage=nil; admin.IsAdmin=nil
end
debugOn=false
setup()
check(attempt('misfire'),'armed before Lua reload')
hook.Run('OnReloaded')
check(not next(timers) and gun.Shoot==base.Shoot,'Lua reload')
check(W.Give(p),'new owner')
local lost=W.owners[p].w
lost.owner=other
W.OwnerChanged(lost)
check(not next(timers) and not W.owners[other],'no automatic transfer')
-- Replay the report with authoritative traces and the native Z-City hook
-- signatures, not a direct assignment to a.active or a.due.
do
    local function reset(distance,armed)
        W.Reset()
        trace=nil; forced=false
        p.pos=Vector(distance,0,0); q.pos=Vector(); q.vel=Vector(); p.vel=Vector()
        p.look=Vector(-1,0,0); q.look=Vector(1,0,0)
        q.active=armed and gun or nil; gun.zoom=false; gun.reload=nil; gun.owner=q
        q.keys={}; q.FakeRagdoll=nil; q.organism.disorientation=0
        now=now+60
        check(W.Give(p),'grant for mark')
        s=W.owners[p]; w=s.w
    end
    local function mark()
        trace=function(ray)
            check(ray.mask==MASK_SHOT and ray.filter[1]==p and ray.filter[3]==w,'server aim trace')
            return {Hit=true,Entity=q,HitPos=q:WorldSpaceCenter()}
        end
        local ok=W.Activate(w,'fate')
        trace=nil
        return ok
    end
    reset(1001)
    check(not mark() and s.fateCD==0,'range')
    trace=function() return {Hit=true,HitWorld=true} end
    check(not W.Activate(w,'fate') and s.fateCD==0,'blocked')
    forced=true; check(not mark() and s.fateCD==0,'forced target'); forced=false
    reset(250)
    check(mark() and s.mark==s.pairs[q] and s.mark.score==35 and not mark(),'single mark')
    local marked=s.mark
    local due=marked.due
    check(due>=now+0.5 and due<=now+1.5 and W.Boosted(marked,now),'early marked window')
    -- Isolate scoring from an early random disarm. Release before testing the first draw.
    W.Victim(q).safe=now+1.1
    check(sent[#sent].to==p and sent[#sent][8]==now+30 and #sent[#sent]==8,'private expiration')
    debugOn=true; other.IsAdmin=yes
    local status={}
    other.PrintMessage=function(_,_,line) status[#status+1]=line end
    cmds.bz_wou_status(other,nil,{'1','2'})
    local report=table.concat(status)
    check(report:find('marked=true') and report:find('distance=250') and report:find('due=') and report:find('shots=0 hits=0'),'status fields')
    other.PrintMessage=nil; other.IsAdmin=nil; debugOn=false
    tick(); check(eq(marked.score,35.4),'near only')
    q.pos=Vector(141,0,0); q.look=Vector(-1,0,0)
    tick(); check(eq(marked.score,36.4) and marked.active and marked.due==due,'close instead of near')
    hook.Run('PlayerSwitchWeapon',q,nil,gun)
    tick(); check(eq(marked.score,37.4),'cancelled switch not scored')
    q.active=gun; tick()
    check(eq(marked.score,60) and marked.due==due,'actual draw +20 and armed +8/s')
    -- Rate limiting and no duplicate bonus for Z-City's synthetic switch.
    hook.Run('WeaponEquip',gun,q); hook.Run('PlayerSwitchInFake',q,nil,gun)
    tick(); check(eq(marked.score,62.6),'duplicate hook')
    W.Victim(q).safe=0
    repeat tick() until now>=due
    check(marked.chosen or W.Victim(q).pending,'100 percent first opportunity')
    now=s.fate+.01; tick()
    check(not W.FateLocked(p) and W.Marked(marked,now) and not W.Boosted(marked,now),'mark remains after boost')
    now=marked.markUntil; tick(); check(not s.mark and not W.Marked(marked,now) and s.fateCD>now,'separate expiry')
    reset(180); check(mark(),'grant test')
    local fresh=q:Give('gun')
    q.active=nil
    hook.Run('WeaponEquip',fresh,q); hook.Run('PlayerSwitchWeapon',q,nil,fresh); hook.Run('PlayerSwitchInFake',q,nil,fresh)
    q.active=fresh; hook.Run('StartCommand',q,cmd)
    check(s.mark.score==55 and not W.equipChecks[q],'confirmation between scans')
    tick()
    check(eq(s.mark.score,57),'menu grant auto equip counted once')
    W.Victim(q).safe=now+1
    q.active=nil; tick(); q.active=fresh; tick()
    check(eq(s.mark.score,59.4),'draw anti spam')
    q.inventory.Weapons.gun=gun
    reset(450,true); check(mark() and not s.mark.active,'no distant aura')
    tick(); check(s.mark.score==35 and not s.mark.due,'no remote automatic incident')
    q.vel=Vector(170,0,0); q.pos=Vector(34,0,0); tick()
    check(s.mark.active and s.mark.reason=='approach' and s.mark.due,'marked approach')
    W.Victim(q).safe=now+1.5
    q.pos=Vector(230,0,0); gun.zoom=true
    for i=1,5 do q.pos=q.pos+Vector(10,0,0); tick() end
    local before=s.mark.score; q.pos=q.pos+Vector(10,0,0); tick()
    check(eq(s.mark.score-before,5),'continuous cap 25/s')
    reset(160,true); check(mark() and s.mark.score==35,'already equipped at mark')
    marked=s.mark; due=marked.due
    local function fire()
        hook.Run('EntityFireBullets',gun,{Src=q:GetShootPos(),Dir=Vector(1,0,0),Inflictor=gun,Attacker=q})
        hook.Run('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',{Shooter=q,Pos=q:GetShootPos(),Vel=Vector(1500,0,0),DistanceTraveled=0})
    end
    fire()
    q.look=Vector(-1,0,0)
    hook.Run('HomigradDamage',p,damage(q,gun,DMG_BULLET),2,p,25,{},{{}})
    check(marked.score==75 and marked.shots==1 and marked.hits==1,'release + turn before damage')
    W.Victim(q).safe=now+1
    gun.reload=now+2; for i=1,4 do tick() end
    check(marked.active and marked.due==due,'reload preserves first window')
    gun.reload=nil; now=now+.25; fire()
    hook.Run('HomigradDamage',p,damage(q,gun,DMG_BULLET),2,p,20,{},{{}})
    check(marked.score==100 and marked.shots==2 and marked.hits==2,'two attacks')
    q.vel=Vector(-140,0,0)
    for i=1,3 do q.pos=q.pos+q.vel*C.Scan; tick() end
    check(not marked.active and not marked.due and marked.score<100,'real retreat while marked')
    reset(400,true)
    hook.Run('EntityFireBullets',gun,{Src=q:GetShootPos(),Dir=Vector(0,1,0),Attacker=q})
    check(not s.pairs[q],'off-axis engine ray gives no evidence')
    hook.Run('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',{Shooter=q,Pos=q:GetShootPos(),Vel=Vector(5000,0,0)})
    local attack=s.pairs[q]
    check(attack.score==15,'valid PhysBullet after missed engine ray without held key')
    q.active=nil; q.look=Vector(-1,0,0); now=now+1.2
    hook.Run('HomigradDamage',p,damage(q,q,DMG_BULLET),0,p,20,{},{{}})
    hook.Run('HomigradDamage',p,damage(q,q,DMG_BULLET),0,p,20,{},{{}})
    check(attack.score==40 and attack.hits==1 and attack.shots==1,'late impact credited once')
    W.Victim(q).safe=now+4
    for i=1,18 do tick() end
    check(attack.active and attack.attack>now,'memory while switched away')
    q.vel=Vector(-170,0,0); q.pos=Vector(-35,0,0); tick()
    check(not attack.active and attack.attack==0,'retreat before memory expires')
    reset(400,true)
    fire(); now=now+1.1; fire(); now=now+1.1
    for i=1,2 do
        hook.Run('HomigradDamage',p,damage(q,gun,DMG_BULLET),0,p,20,{},{{}})
        now=now+1.1
    end
    check(s.pairs[q].score==80 and s.pairs[q].shots==2 and s.pairs[q].hits==2,'two overlapping launch associations')
    reset(175,true)
    q.look=Vector(-1,0,0)
    hook.Run('HomigradDamage',p,damage(gun,gun,DMG_BULLET),0,p,10,{},{{}})
    check(s.pairs[q].score==40,'weapon attacker, hit without launch')
    reset(140,true)
    W.artificial[q]=true
    fire(); hook.Run('HomigradDamage',p,damage(q,gun,DMG_BULLET),0,p,20,{},{{}})
    W.artificial[q]=nil
    check(not s.pairs[q],'no artificial hostility')
    reset(140); check(W.Give(q) and mark(),'two owners')
    p.active=p:Give('gun'); now=now+10.1
    hook.Run('HomigradDamage',q,damage(p,p.active,DMG_BULLET),0,q,25,{},{{}})
    local defense=s.pairs[q]
    check(not s.mark and defense.defense>now and not defense.active,'owner started combat, mark revoked')
    local protection=W.owners[q].pairs[p]
    check(protection.active and protection.score==40,'second owner passive')
    q.active=gun
    local old=defense.score
    hook.Run('HomigradDamage',p,damage(q,gun,DMG_BULLET),0,p,20,{},{{}})
    check(defense.score==old and not defense.active and protection.active,'defensive response')
    reset(140)
    local attacker=p:Give('gun')
    hook.Run('HomigradDamage',q,damage(p,attacker,DMG_BULLET),0,q,20,{},{{}})
    p.active=w
    check(not mark() and s.fateCD==0,'cannot mark own victim')
    reset(160); check(mark(),'mark before respawn')
    hook.Run('PlayerDeath',q); hook.Run('PlayerSpawn',q)
    check(not s.mark and not s.pairs[q] and sent[#sent][8]==0,'target death, HUD reset')
    reset(160); check(mark(),'mark before owner death')
    hook.Run('PlayerDeath',p)
    check(not next(W.owners) and not next(timers),'owner cleanup')
    reset(160); check(mark(),'mark before map cleanup'); hook.Run('PostCleanupMap')
    check(not next(W.owners) and not next(W.victims),'map cleanup')
    q.vel=Vector(); q.active=gun; q.look=Vector(1,0,0); p.pos=Vector(400,0,0)
end
-- Validate time integration at server sampling rates unrelated to frame rate.
for _,hz in ipairs({4,5,20,66}) do
    local f=W.Pair({p=p,pairs={}},q)
    for i=1,5*hz do W.StepIntent(f,{visible=true,aim=true},now+i/hz,1/hz) end
    check(eq(f.score,12.9),'time normalization '..hz)
end
for _,band in ipairs(C.Bands) do
    check(W.Band(band.min)==band,'band boundary')
end
check(not W.Band(14.999) and W.Band(15).min==15,'early misfire band')
local orig=W.events
W.events={}
for i=1,13 do
    W.events[i]={id='synthetic'..i,tier=i<=12 and 1 or 2,min=20,weight=1,check=yes}
end
math.randomseed(7381)
local xx={v={history={},cool={},critical=0},a={score=20,cool={},history={}},now=now}
local minor=0
for i=1,6000 do if W.Choose(xx).e.tier==1 then minor=minor+1 end end
check(minor>4900 and minor<5300,'tier probabilities independent of category count')
for i=1,12 do W.events[i].check=no end
check(W.Choose(xx).e.tier==2,'normalized over remaining tier')
W.events[13].check=no
check(not W.Choose(xx),'no fallback damage')
W.events=orig
-- 64 players and 512 objects in a synthetic dense room.
for i=4,64 do make(i,100-i) end
for i=1,512 do objects[i]=obj('prop_physics',30,8) end
check(W.Give(p),'load grant')
s=W.owners[p]
for _,t in ipairs(list) do
    if t~=p then
        local pair=W.Pair(s,t)
        pair.active=true; pair.score=80; pair.attack=now+3; pair.due=now; pair.waitBand=W.Band(80)
    end
end
local before=scans
tick()
check(scans-before<=C.MaxWorldScans,'bounded scene scans')
for _,victim in pairs(W.victims) do
    check(not victim.cache or #victim.cache.list<=C.MaxProps,'bounded object cache')
end
hook.Run('ZB_EndRound')
check(not next(timers) and not next(W.owners) and not next(W.victims),'round end')
print('WOU server checks',n,'/ draws MINOR',minor,'of 6000 / players',#list,'props',#objects,'queries',scans-before)
