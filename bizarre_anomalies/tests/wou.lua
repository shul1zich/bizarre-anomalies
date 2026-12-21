-- Server regression harness. Real addon modules, mocked GMod and Z-City APIs.
SERVER=true; CLIENT=false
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
function mt:Forward() return Vector(1,0,0) end
function mt:Right() return Vector(0,1,0) end
function mt:Up() return Vector(0,0,1) end
function mt:RotateAroundAxis() end
function mt:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function mt:LengthSqr() return self:Dot(self) end
function mt:Length() return math.sqrt(self:LengthSqr()) end
function mt:Length2D() return math.sqrt(self.x^2+self.y^2) end
function mt:GetNormalized() return self*(1/math.max(self:Length(),1e-8)) end
function mt:DistToSqr(b) return (self-b):LengthSqr() end
function mt:Angle() return Vector(0,math.deg(math.atan(self.y,self.x)),0) end
function Angle(x,y,z) return Vector(x,y,z) end
vector_origin=Vector()
IN_RELOAD=8; IN_ATTACK=1; IN_ATTACK2=2; IN_USE=4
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
function CreateConVar() return {GetBool=function() return debugOn end,SetBool=function(_,v) debugOn=v end} end
function GetConVar() return {GetBool=yes} end
function GetGlobalBool() return false end
function RecipientFilter() return {AddPVS=noop,AddPAS=noop,AddPlayer=noop,RemovePlayer=function(self,t) self.excluded=t end} end
local sent,packet={},{}
net={Start=function(name) packet={name=name} end,Send=function(p) packet.to=p; sent[#sent+1]=packet end}
for _,k in ipairs({'Bool','UInt','Float','Entity','String','Int'}) do
    net['Write'..k]=function(v) packet[#packet+1]=v end
end
file={Exists=function(path) return path:find('sound/bizarre_anomalies/wou/',1,true)~=nil end}
resource={AddFile=noop}
net.WriteVector=net.WriteString
function DamageInfo()
    local d={}
    for _,k in ipairs({'DamageType','Damage','DamagePosition','Attacker','Inflictor','ReportedPosition','DamageForce'}) do
        d['Set'..k]=function(_,v) d[k]=v end
        d['Get'..k]=function() return d[k] end
    end
    d.IsDamageType=function(_,mask) return d.DamageType==DMG_BULLET and mask==DMG_BULLET+DMG_BUCKSHOT end
    return d
end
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
P.IsPlayer=yes; P.IsNPC=no; P.IsWeapon=no; P.IsBot=no; P.IsFrozen=no; P.IsAdmin=no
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
function P:GetAmmoCount() return self.reserve or 54 end
function P:SetAmmo(n) self.reserve=n end
function P:GiveAmmo(n) self.reserve=(self.reserve or 0)+n end
function P:LookupBone() return 1 end
function P:GetBonePosition() return self.pos+Vector(0,0,14) end
function P:TakeDamageInfo(d) self.lastDamage=d; hook.Run('EntityTakeDamage',self,d) end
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
function base:SetClip1(n) self.clip=n end
function base:SetNWInt(k,n) self[k..'_nw']=n end
function base:TakePrimaryAmmo(n) self.clip=self.clip-n end
function base:KeyDown(k) return self.owner:KeyDown(k) end
base.PrimaryShootPre=noop; base.PrimaryShootPost=noop; base.EmitShoot=noop; base.PrimarySpread=noop
base.PlaySnd=noop; base.AutomaticDraw=true; base.ShootAnimMul=2; base.shot2=0; base.shot=0
base.Primary={Automatic=false}
function base:Remove() self.valid=false end
function base:GetTrace() return {},self.owner:GetShootPos(),{Forward=function() return self.owner.look end} end
function base:FireBullet()
    self.bullets=(self.bullets or 0)+1
    if self.UsePhysBullets then
        self.lastPhys={Shooter=self.owner,Pos=self.owner:GetShootPos(),Vel=self.owner.look*900,Inflictor=self}
        hook.Run('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',self.lastPhys)
    else
        hook.Run('PostEntityFireBullets',self,{Attacker=self.owner})
    end
end
function base:PrimaryShoot() self:FireBullet(); self.clip=self.clip-1 end
function base:Shoot() self:PrimaryShoot() end
function base:PrimaryAttack() return self:Shoot() end
weapons={GetStored=function() return base end}
weapons_Get=weapons.GetStored
net.Broadcast=noop; net.SendOmit=function(p) packet.omit=p; sent[#sent+1]=packet end
CHAN_AUTO=0; CHAN_ITEM=1
local nativeFixture=os.getenv('BZ_ZCITY_FIXTURE')
if nativeFixture then
    SWEP=base; dofile(nativeFixture); SWEP=nil
end
function P:Give(class)
    local w=setmetatable({owner=self,valid=true,class=class,clip=8,drawBullet=true,
        ishgweapon=class=='gun',Primary={Wait=0.1,Next=0,Ammo='mock'}},{__index=base})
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
-- v0.12.4 regression: actual state transition, native gun hooks and projectiles.
check(#W.events==35,'35 registered incidents')
local function reset()
    W.Reset(); now=now+100; p.BZWOUUsedLast=nil
    p.alive=true; q.alive=true; other.alive=true
    p.pos=Vector(400,0,0); q.pos=Vector(); other.pos=Vector(200,0,0)
    p.FakeRagdoll=nil; q.FakeRagdoll=nil; p.organism.otrub=nil; q.organism.otrub=nil
    q.look=Vector(1,0,0); q.vel=Vector(); q.keys={}; q.reserve=54
    gun=q:Give('gun'); trace=nil
    check(W.Give(p),'grant')
    return W.owners[p]
end
local function mark(s)
    trace=function() return {Hit=true,Entity=q,HitPos=q:WorldSpaceCenter()} end
    check(W.Activate(s.w,'fate'),'mark cast')
    trace=nil
    return s.pairs[q]
end
local function input(t,pressed,reload)
    t.keys[IN_ATTACK]=pressed; t.keys[IN_RELOAD]=reload
    local cmd={KeyDown=function(_,k) return t.keys[k] end,RemoveKey=function(_,k) t.keys[k]=false end}
    hook.Run('StartCommand',t,cmd)
    if t==other then hook.Run('Tick') end
end
local s=reset(); local a=mark(s)
check(a.score==0 and not a.active and not a.awakened and W.Marked(a,now),'silent mark')
for i=1,30 do W.StepIntent(a,{weapon=gun,distance=20,aim=true,visible=true,moving=true,closing=true},now+i,1) end
check(a.score==0 and not a.due,'aim and proximity stay dormant')
input(q,true); gun:PrimaryAttack()
check(gun.clip==0 and gun.click and a.score==60 and a.awakened,'marked first native shot blocked')
now=now+1; W.UpdateEffects(W.Victim(q),now); input(q,false); W.Aggression(a,false,'shot',now)
check(a.score==70 and a.peak==70,'repeat attack +10')
now=now+3; W.StepIntent(a,{retreat=true,distance=1900},now,3)
check(a.score==61 and not a.active and a.retired,'retreat decay')
W.StepIntent(a,{weapon=gun,retreat=true},now+15,15)
check(a.score==16,'gradual decay')
W.StepIntent(a,{weapon=gun,visible=true,moving=true,closing=true,focus=true},now+16,1)
check(eq(a.score,70*(1-18/60)+2) and a.active,'return restores only faded memory plus chase')
s=reset(); input(q,true); gun:PrimaryAttack()
a=s.pairs[q]; check(a and a.awakened and a.score==60 and gun.clip==7 and not gun.click,'unmarked first native shot goes through')
s=reset(); a=mark(s); W.Aggression(a,true,'shot',now); check(a.score==20 and not s.mark,'initiator'); W.Aggression(a,false,'shot',now)
check(a.awakened and a.score==60 and not a.firstMarked,'reply wakes without guarantee')
-- Admin tests do not require automatic activation; test actual input hooks.
debugOn=true
local function force(id,actor)
    local args={'1','2',id}; if actor then args[4]=tostring(actor) end
    cmds.bz_wou_force(nil,nil,args)
    local v=W.Victim(q); check(v.pending and v.pending.e.id==id,'armed '..id)
end
s=reset(); force('empty_hope'); input(q,true); gun:PrimaryAttack()
check(gun.clip==0 and q.reserve==0 and not gun.bullets and gun.Clip1_nw==0,'empty hope real clip, reserve and native NWInt')
s=reset(); force('weapon_jam'); input(q,true); gun:PrimaryAttack()
local v=W.Victim(q); check(v.jam and v.jam.manual and gun.clip==8,'manual jam')
input(q,false,true); check(v.jam.clearAt==now+1,'hold R'); now=now+0.7; input(q,false); check(not v.jam.clearAt,'release R'); input(q,false,true); now=now+1; input(q,false,true)
check(not v.jam,'jam clears')
-- Direct projectile reflection: no spawned intercept prop, same grenade and fuse.
local function projectile(class)
    local e={valid=true,owner=q,owner2=q,timer=now+4,pos=q:EyePos()+Vector(55,0,0),vel=Vector(650,0,0),
        GetClass=function() return class end,GetPhysicsObject=function(self) return self end,
        IsMotionEnabled=yes,WorldSpaceCenter=function(self) return self.pos end,
        GetVelocity=function(self) return self.vel end,SetVelocity=function(self,v) self.vel=v end,
        SetOwner=function(self,v) self.engineOwner=v; self.ownerCleared=true end,SetCollisionGroup=function(self,v) self.group=v end}
    return e
end
s=reset(); force('return_to_sender'); local grenade=projectile('ent_hg_grenade_m67'); local fuse=grenade.timer
W.ObserveThrow(grenade); W.StepThrowables(now); check(not W.redirects[grenade] and grenade.vel.x<0 and #W.flights==0,'instant grenade return, no prop')
now=now+.11; W.StepRedirects(now)
check(grenade.vel.x<0 and grenade.timer==fuse and grenade.owner==q,'same grenade reflected; fuse unchanged')
s=reset(); force('grenade_slip'); grenade=projectile('ent_hg_grenade_m67'); W.ObserveThrow(grenade); W.StepThrowables(now)
check(grenade.vel:Length()<20 and not W.redirects[grenade],'slip falls directly')
s=reset(); force('returning_weapon'); local axe=projectile('ent_throwable'); axe.wep='weapon_hg_axe'
W.ObserveThrow(axe); W.StepThrowables(now); now=now+.11; W.StepRedirects(now)
check(axe.vel.x<0 and axe.vel:Length()>=500 and axe.wep=='weapon_hg_axe' and axe.ownerCleared and axe.owner==q,'native throwable reflected with collision owner cleared, native attacker preserved')
for _,class in ipairs({'ent_hg_grenade_flashbang','ent_hg_grenade_pipebomb','ent_hg_smokenade'}) do
    s=reset(); force('return_to_sender'); grenade=projectile(class); W.ObserveThrow(grenade); W.StepThrowables(now); now=now+.11; W.StepRedirects(now)
    check(grenade.vel.x<0 and grenade.owner==q and grenade.ownerCleared,'reflected '..class)
end
-- Neutral third party can aim using already-held weapon. Native firing consumes ammo.
local function third(auto,clip)
    local g=other:Give('gun'); g.Primary.Automatic=auto; g.Primary.RealAutomatic=auto; g.clip=clip or 8
    other.look=Vector(-1,0,0); other.keys={}
    trace=function(x)
        if x.start:DistToSqr(x.endpos)<1 then return {Hit=false} end
        return {Hit=true,Entity=q,HitPos=q:WorldSpaceCenter()}
    end
    return g
end
s=reset(); local g=third(false); force('friendly_fire',3); input(other,false)
check(g.clip==7 and g.bullets==1 and not W.bursts[other],'one semi-auto shot')
s=reset(); g=third(true); force('friendly_fire',3); input(other,false)
check(g.clip==7 and W.bursts[other],'auto first shot and queue')
for i=1,4 do now=now+.15; W.StepBursts(now) end
check(g.clip==5 and g.bullets==3 and not W.bursts[other],'exactly three auto shots')
s=reset(); g=third(true,2); force('friendly_fire',3); input(other,false)
for i=1,4 do now=now+.15; W.StepBursts(now) end
check(g.clip==0 and g.bullets==2,'limited by actual ammo')
s=reset(); g=third(true); a=mark(s); trace=function(x) if x.start:DistToSqr(x.endpos)<1 then return {Hit=false} end return {Hit=true,Entity=q} end
input(other,false); check(g.clip==8,'dormant mark never causes friendly fire')
W.Aggression(a,false,'shot',now); W.Aggression(a,false,'shot',now+1); W.Aggression(a,false,'shot',now+1.1); now=now+2
local random=math.random; math.random=function(n) return n and 1 or 0.01 end
input(other,false); math.random=random
check(g.clip==7,'normal friendly fire without equip event')
-- Exercise the real Z-City grenade Throw and tomahawk CustomAttack2,
-- with engine entities/physics mocked. The actual native initialization order is preserved.
if BZNativeGrenadeThrow and BZNativeTomahawkThrow then
    local created
    local oldCreate=ents.Create
    ents.Create=function(class)
        local e=projectile(class); e.owner=nil; e.owner2=nil; e.timer=nil; e.vel=Vector(); e.MaxSpeed=1500
        e.Spawn=noop; e.EmitSound=noop; e.SetPos=function(self,pos) self.pos=pos end; e.SetAngles=noop; e.AddAngleVelocity=noop
        e.GetOwner=function(self) return self.engineOwner end; e.IsPlayer=no
        created=e; hook.Run('OnEntityCreated',e); return e
    end
    local oldStored=weapons.GetStored
    weapons.GetStored=function(class) if class=='weapon_hg_grenade_tpik' then return {Throw=BZNativeGrenadeThrow} end return oldStored(class) end
    COLLISION_GROUP_WEAPON=1; COLLISION_GROUP_INTERACTIVE=2
    q.Team=function() return 1 end; q.SteamID=function() return 'test' end; q.EmitSound=noop; q.AnimRestartGesture=noop
    q.SetVelocity=function(self,v) self.vel=v end; q.SelectWeapon=noop; q.EyeAngles=function() return Angle(0,0,0) end
    hg.eye=function(owner) return owner:EyePos() end
    s=reset(); force('return_to_sender')
    local gw=q:Give('weapon_hg_grenade_tpik'); gw.ENT='ent_hg_grenade_m67'; gw.lastOwner=q; gw.Throw=BZNativeGrenadeThrow
    gw.GetEyeTrace=function() return nil,nil,{GetTranslation=function() return q:EyePos() end} end
    gw.GetAngles=function() return Angle(0,0,0) end; gw.ThrowAdd=noop; W.GuardThrow(q,gw)
    local fuse=now-1
    gw:Throw(1200,fuse,nil,Vector(2,4,0),Angle(-40,0,0))
    check(created and created.vel.x<0 and not W.redirects[created] and created.timer==fuse and created.owner==q,'real native grenade Throw captured after initialization')
    now=now+.11; W.StepRedirects(now)
    check(created.vel.x<0 and created.timer==fuse and created.owner2==q,'real native grenade reversed, timer/attribution intact')
    gw:Throw(0,fuse)
    created.vel=Vector(120,0,0); W.StepThrowables(now)
    check(not W.redirects[created] and not created.BZWOUReflected,'holster release is never a throw')
    now=now+1; force('return_to_sender'); gw:Throw(600,fuse)
    now=now+.06; W.StepRedirects(now)
    check(created.vel.x<0 and created.timer==fuse,'native alternate throw returns after original impulse')
    s=reset(); force('returning_weapon')
    local tw=q:Give('weapon_tomahawk'); BZNativeTomahawkThrow(tw)
    check(created:GetClass()=='ent_throwable' and created.wep=='weapon_tomahawk' and not IsValid(tw),'real native tomahawk creates projectile and removes original SWEP')
    W.StepThrowables(now); created.pos=created.pos+created.vel*.11; now=now+.11; W.StepRedirects(now)
    check(created.vel.x<0 and created.vel:Length()>=500 and created.owner==q,'real native tomahawk return')
    weapons.GetStored=oldStored; ents.Create=oldCreate
end
-- Source-derived native ammo box. The real Use gives exactly AmmoCount.
local box
scripted_ents.GetStored=function(class) if class=='ent_ammo_test' then return {t={Base='ammo_base'}} end end
hg.ammotypeshuy.mock.name='test'
ents.Create=function(class)
    box={valid=true,AmmoType='mock',SetPos=noop,Spawn=noop,GetPhysicsObject=function() return nil end,
        EmitSound=noop,Remove=function(self) self.valid=false end,GetClass=function() return class end}
    if BZNativeAmmoUse then box.Use=BZNativeAmmoUse else box.Use=function(self,actor) actor:GiveAmmo(self.AmmoCount); self:Remove() end end
    return box
end
s=reset(); force('empty_hope'); input(q,true); gun:PrimaryAttack()
check(box and box.AmmoCount==62 and gun.clip==0 and q.reserve==0,'native ammo spill exact 8+54')
box:Use(q); check(q.reserve==62 and not IsValid(box),'native pickup restores exactly 62 rounds')
-- SCHULTZ's private reload cannot be exported through a forced unload.
s=reset(); box=nil; gun.BZVirtualReserve=true; gun.Drum={1,1,1,1,1,1}; gun.clip=6
a=mark(s); input(q,true)
check(not box and gun.clip==0 and gun.Drum[6]==0 and not q.keys[IN_ATTACK],'marked SCHULTZ disarmed without loot')
s=reset(); box=nil; gun.BZVirtualReserve=true
force('magazine_failure'); input(q,true)
check(not box and gun.clip==0 and q.reserve==54,'SCHULTZ magazine cannot be looted')
s=reset(); box=nil; gun.BZVirtualReserve=true
force('empty_hope'); input(q,true)
check(box and box.AmmoCount==54 and gun.clip==0 and q.reserve==0,'only real inventory ammo can drop')
-- Native melee Attack trace interception before caller applies damage.
s=reset(); a=mark(s)
local melee=q:Give('melee'); melee.ismelee2=true; melee.inattack=true
melee.GetLastAttack=function() return now end; melee.GetInAttack=function(self) return self.inattack end
melee.SetInAttack=function(self,b) self.inattack=b end
melee.Attack=function() return {Entity=p,Hit=true} end
local original=melee.Attack
local getStored=weapons.GetStored
weapons.GetStored=function(class) if class=='weapon_melee' then return {Attack=original} end return getStored(class) end
W.GuardMelee(q,melee)
check(melee:Attack(q,q,0,false,0)==nil and not melee.inattack and a.awakened,'marked native melee trace canceled before damage')
W.ClearMelee(q); check(melee.Attack==original,'melee wrapper restored')
weapons.GetStored=getStored
-- v0.12.6 regressions for live feedback.
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); a=s.pairs[q]
check(a.awakened and a.active and a.score==100 and a.attack>now,'admin score actually awakens pursuit')
local random=math.random; math.random=function(n) return n and 1 or 0.5 end
input(q,true); gun:PrimaryAttack(); math.random=random
check(gun.clip==8 and not gun.bullets and gun.click,'critical defense uses misfire before bullet, not ammo loss')
s=reset(); a=mark(s); q.look=Vector(1,0.16,0):GetNormalized()
input(q,true); gun:PrimaryAttack()
check(a.awakened and gun.clip==0 and not gun.bullets,'marked near miss intercepted before bullet')
s=reset(); q.look=Vector(1,0.16,0):GetNormalized(); input(q,true); gun:PrimaryAttack()
check(s.pairs[q].score==60 and gun.clip==7,'unmarked near miss allowed and tracked')
s=reset(); a=mark(s); hook.Run('PlayerPostThink',q); gun:PrimaryAttack()
check(a.awakened and gun.clip==0 and not gun.bullets,'primary attack guard available before next command')
do
    local previous=W.BeforeShot
    W.BeforeShot=no
    for _,six in ipairs({true,false}) do
        reset()
        gun.class='weapon_bz_schultz'
        gun.GetNWBool=function(_,key) return key=='BZ.S.Six' and six end
        local v=W.Victim(q)
        W.gates[q]=true
        gun.PrimaryAttack=function(self)
            self.clip=self.clip-(six and 6 or 1)
            v.physSetup=(v.physSetup or 0)+1
        end
        W.Guard(q)
        gun:PrimaryAttack()
        local msg=sent[#sent]
        check(msg.name=='bz_wou_weapon' and msg.to==q and msg[8]==not six,'only ordinary SCHULTZ shots need a gated presentation')
    end
    W.BeforeShot=previous
end
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); grenade=projectile('ent_hg_grenade_m67')
grenade.vel=Vector(650,50,0); local timerBefore=grenade.timer
math.random=function(n) return n and 1 or .99 end
W.ObserveThrow(grenade); W.StepThrowables(now)
check(grenade.vel.x<0 and not W.redirects[grenade],'automatic critical grenade return even with imperfect aim')
now=now+.11; W.StepRedirects(now)
math.random=random
check(grenade.vel.x<0 and grenade.timer==timerBefore,'automatic critical grenade reverses same entity')
s=reset(); g=third(false); g.UsePhysBullets=true; force('friendly_fire',3); input(other,false)
check(g.clip==7 and g.bullets==1,'friendly fire accepts PhysBullet-enabled gun')
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); local med=q:Give('medicine'); med.ScrappersSlot='Medicine'; med.deploy=true
-- No inheritance-specific Heal or inventory registration required for native medicine slot.
q.inventory.Weapons.medicine=nil; drop=nil
math.random=function(n) return n and 1 or 0.01 end; input(q,true); math.random=random
check(drop==med and W.Victim(q).cool.medicine_drop>now,'native medicine equip/use drops despite deploy and missing cache')
s=reset(); gun.UsePhysBullets=true; cmds.bz_wou_force(nil,nil,{'1','2','accidental_discharge'})
check(gun.clip==7 and not gun.bullets and q.lastDamage.DamagePosition.z==14,'artificial injury without projectile')
s=reset(); local loose=q:Give('gun'); loose.owner=nil; loose.WorldSpaceCenter=function() return q:GetPos()+Vector(80,0,15) end
loose.FireBullets=function(self,bullet) self.looseBullet=bullet end
loose.SetAngles=noop; local pair=W.Pair(s,q)
loose.GetPhysicsObject=function() return loose end; loose.Wake=noop; loose.IsMotionEnabled=yes; loose.SetVelocity=noop; loose.AddAngleVelocity=noop
check(W.LegShot(loose,q,pair,false) and loose.clip==7 and loose.Clip1_nw==7 and not loose.looseBullet and q.lastDamage.Inflictor==loose,'loose simulated shot costs one')
s=reset(); a=mark(s); gun.Shoot=false; gun.FireBullet=false
local customFired=false; gun.PrimaryAttack=function() customFired=true end
input(q,true); gun:PrimaryAttack()
check(a.awakened and not customFired and gun.clip==0 and gun.Clip1_nw==0,'unsupported HG attack disarmed before firing')
-- v0.12.8: regressions explicitly exercise input, not a manually invoked SWEP alone.
s=reset(); a=mark(s); input(q,true)
check(q.keys[IN_ATTACK]==false and a.inputBlocks==1 and gun.clip==0,'StartCommand physically strips first marked IN_ATTACK')
check(W.Victim(q).jam and W.Victim(q).jam.ends>now,'authoritative jam survives command')
s=reset(); input(q,true)
check(q.keys[IN_ATTACK]==true and s.pairs[q].score==60,'first unmarked command stays unblocked')
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); a=s.pairs[q]
local oldRandom=math.random; math.random=function(n) return n and 1 or 0.5 end
q.look=Vector(0,1,0); input(q,true)
math.random=oldRandom
check(q.keys[IN_ATTACK] and gun.clip==8 and a.shots==0,'off-axis shot not scored')
-- Native Fake and Fake Up must not erase the curse caused by that incident.
local oldAttack=a.attack; hg.Fake(q)
check(a.active and a.awakened and a.attack>=oldAttack,'own ragdoll preserves pursuit')
W.StepIntent(a,{blocked='control'},now+1,1)
check(a.active,'scan does not erase temporarily incapacitated target')
q.FakeRagdoll=nil; hook.Run('Fake Up',q)
check(a.active and a.due,'rising reschedules incidents')
now=now+20; W.StepIntent(a,{distance=300,weapon=gun},now,1)
check(a.active and a.score>=75,'brief stop near owner does not retire curse after attack timer')
W.StepIntent(a,{retreat=true,distance=850},now+1,1)
check(a.active and not a.retired,'short withdrawal inside the zone stays dangerous')
-- Forced ammo changes synchronize the actual revolver cylinder in addition to Clip1.
s=reset(); gun.Drum={1,1,1,1,0,-1}; gun.clip=4; gun.SendDrum=function(self) self.drumSent=true end
force('magazine_failure'); input(q,true)
check(not q.keys[IN_ATTACK] and gun.clip==0 and gun.Clip1_nw==0 and gun.Drum[1]==0 and gun.Drum[4]==0 and gun.drumSent,'revolver chambers empty on command, networked')
-- Actual critical return is independent of an unrelated armed event and recovery grace.
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); a=s.pairs[q]; force('misfire'); W.Victim(q).safe=now+10
for _,cls in ipairs({'ent_hg_grenade','ent_hg_grenade_rgd5','ent_hg_grenade_type59','ent_hg_grenade_hl2grenade','ent_hg_grenade_flashbang','ent_hg_grenade_impact','ent_hg_molotov','ent_hg_smokenade','ent_hg_grenade_pipebomb','ent_hg_grenade_m67','ent_hg_grenade_shg'}) do
    local proj=projectile(cls); proj.vel=Vector(650,50,0); local originalFuse=proj.timer
    W.ObserveThrow(proj); W.StepThrowables(now)
    check(proj.vel.x<0 and not W.redirects[proj],'critical grenade independent of pending misfire: '..cls)
    now=now+.11; W.StepRedirects(now)
    check(proj.vel.x<0 and proj.timer==originalFuse,'same grenade reflected: '..cls)
end
-- Friendly-fire fallback uses real command injection when native override refuses before consuming ammo.
s=reset(); g=third(false); force('friendly_fire',3)
local nativeShoot=g.Shoot; g.Shoot=function(self,override) if not self.owner.keys[IN_ATTACK] then return false end return nativeShoot(self,override) end
local function cmdFor(t)
    return {KeyDown=function(_,k) return t.keys[k] end,RemoveKey=function(_,k) t.keys[k]=false end,AddKey=function(_,k) t.keys[k]=true end}
end
hook.Run('StartCommand',other,cmdFor(other))
check(other.keys[IN_ATTACK] and W.friendInput[other] and g.clip==8,'EVADE-style fallback adds real attack input without early ammo deduction')
g:PrimaryAttack(); W.StepFriendlyInput(now+.02)
check(g.clip==7 and g.bullets==1 and not W.friendInput[other],'fallback verifies actual native shot and ends after one')

-- SetupMove independently covers an earlier hook consuming StartCommand.
s=reset(); a=mark(s); q.keys[IN_ATTACK]=true
hook.Run('SetupMove',q,{},cmdFor(q))
check(not q.keys[IN_ATTACK] and a.inputBlocks==1,'SetupMove fallback removes input before weapon processing')
-- Firearm defense and autonomous world scheduler are independent clocks.
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); a=s.pairs[q]; a.due=now
local oldAttempt=W.Attempt; local requested={}
W.Attempt=function(_,_,_,id) requested[#requested+1]=id or 'generic'; return id=='flying_disaster' end
local oldRand=math.random; math.random=function(n) return n and 1 or 0.5 end
input(q,true); check(a.due==now,'shot defense does not move autonomous deadline')
W.StepPair(a,now); check(#requested==0,'pause during recovery')
W.Attempt=oldAttempt; math.random=oldRand
-- v0.12.8 / server to HUD contract and retained targets.
s=reset(); check(W.Activate(s.w,'omen') and not s.focus and s.strength==0,'quiet OMEN')
a=W.Pair(s,q); W.Aggression(a,false,'shot',now)
local rival=W.Pair(s,other); W.Aggression(rival,false,'shot',now)
a.due=now+30; rival.due=now+30
q.pos=Vector(392,240,0); other.pos=Vector(390,-300,0)
tick()
local msg=sent[#sent]
check(s.focus==a and s.bearing==90 and msg.name=='bz_wou_state' and msg.to==p
    and #msg==8 and msg[8]==90 and msg[6]==s.strength and s.strength>0,'private, quantized OMEN direction')
other.pos=Vector(390,-232,0); tick()
check(s.focus==a,'similar threats do not flicker')
q.pos=Vector(140,5,0); tick()
check(s.bearing==180,'direction follows moving target')
q.alive=false; tick()
check(s.focus==rival and s.bearing==270,'switches immediately after death')
other.alive=false; tick(); check(not s.focus and s.strength==0,'no ghost threat')
-- Owner vulnerability, timing and input restoration.
s=reset(); a=mark(s); hook.Run('PlayerPostThink',q); input(q,true)
gun:Shoot(true); gun:PrimaryAttack()
check(not gun.bullets and gun.clip==0 and not W.guards[q],'override blocked during jam')
now=now+C.Jam; W.UpdateEffects(W.Victim(q),now)
check(rawget(gun,'Shoot')==nil and rawget(gun,'PrimaryAttack')==nil,'inherited methods restored without wrappers')
s=reset(); p.organism.blood=2300
input(q,true); gun:PrimaryAttack(); a=s.pairs[q]
check(gun.clip==7 and a.score==100,'LAST never vetoes first unmarked attack')
local deadline=now+12
check(s.lastEnd==deadline and a.due>=now+1.5 and a.due<=now+2.5,'exact last phase and cadence')
math.random=function(n) return n and 1 or .999 end
for _,offset in ipairs({11,6,0.01}) do
    now=deadline-offset; input(q,false); input(q,true); gun:PrimaryAttack()
    check(gun.clip==7 and s.lastEnd==deadline and W.DefenseChance(a,now)==1,'emergency blocks without extension')
end
now=deadline; input(q,false); input(q,true); gun:PrimaryAttack(); math.random=oldRand
check(gun.clip==6 and W.DefenseChance(a,now)==0.6 and a.score==100,'strict expiry under continued attack')




p.organism.blood=5000
s=reset(); a=mark(s)
q.look=Vector(1,.3,0):GetNormalized(); p.pos=Vector(1800,0,0)
input(q,true)
check(not a.awakened and q.keys[IN_ATTACK],'distant stray shot cannot wake hidden mark')
s=reset(); a=mark(s); trace=function(t) return {Hit=true,HitPos=t.start+Vector(20,0,0)} end
input(q,true); check(not a.awakened,'opaque obstacle truncates attack ray')
s=reset(); a=mark(s); forced=true; input(q,true); forced=false
check(not a.awakened,'puppet commands do not awaken')
s=reset(); a=mark(s); W.Aggression(a,true,'swing',now)
cmds.bz_wou_setscore(nil,nil,{'1','2','100'})
check(a.defense==0 and a.active and W.Allowed(a,W.Victim(q),now),'admin activation clears earlier exemption')
if os.getenv('BZ_FORM_I_ONLY')~='1' then
    BZ.Suppressed=function(p) return p==a.owner end
    check(not W.Allowed(a,W.Victim(q),now) and not W.Activate(s.w,'omen'),'FINAL REQUIEM blocks events and OMEN')
    BZ.Suppressed=nil
    check(W.Allowed(a,W.Victim(q),now),'normal access returns with the same grant')
end
-- Exercise the normal reactive pool, with deterministic weighted rolls.
for _,choice in ipairs({{0.805,'empty_hope',0,0},{0.84,'magazine_failure',0,54},{0.65,'weapon_jam',8,54}}) do
    s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); a=s.pairs[q]
    local roll=0; math.random=function(n) roll=roll+1; return roll==1 and 0.1 or choice[1] end
    input(q,true); math.random=oldRand
    check(a.chosen==choice[2] and not q.keys[IN_ATTACK] and gun.clip==choice[3] and q.reserve==choice[4],choice[2]..' through live input')
end
s=reset(); force('empty_hope'); q.SetAmmo=noop; input(q,true)
check(q.reserve==54 and box.AmmoCount==8,'failed reserve mutation cannot duplicate pickup')
q.SetAmmo=nil
s=reset(); force('weapon_jam'); input(q,true); local jamGun=gun
local alt=q:Give('gun'); q.look=Vector(-1,0,0); input(q,true); alt:PrimaryAttack()
check(alt.clip==7 and W.Victim(q).jam.weapon==jamGun,'jam limited to matching weapon')
q.active=jamGun; input(q,true); check(not q.keys[IN_ATTACK],'switch back still jammed')
local beforePost=W.LaunchCount(q)
hook.Run('PostEntityFireBullets',q,{Attacker=q})
check(W.Victim(q).enginePost==beforePost+1,'separate engine post counter')
-- Another active pursuer with an already held HG weapon can participate.
s=reset(); g=third(true); cmds.bz_wou_setscore(nil,nil,{'1','2','100'})
cmds.bz_wou_setscore(nil,nil,{'1','3','100'})
math.random=function(n) return n and 1 or 0.01 end
input(other,false); math.random=random; check(g.clip==7 and W.bursts[other],'two pursuers, automatic friendly fire')
trace=function(t) return {Hit=true,HitPos=t.start} end
now=now+.18; W.StepBursts(now)
check(g.clip==7 and not W.bursts[other],'cover interrupts remaining burst')
s=reset(); g=third(true); g.NumBullet=8; force('friendly_fire',3); input(other,false)
check(g.clip==7 and not W.bursts[other],'automatic pellet weapon uses one shell')
s=reset(); g=third(true); force('friendly_fire',3); input(other,false)
hook.Run('PlayerDisconnected',q); check(not W.bursts[other],'leaving target cancels queued burst synchronously')
s=reset(); g=third(false); force('friendly_fire',3); now=now+6; W.StepVictim(W.Victim(q),now)
check(not W.assists[other] and not W.Victim(q).pending and g.clip==8,'friendly expires without trigger')
-- Physical loose weapon, original instance through collision restoration.
s=reset(); a=W.Pair(s,q); W.Aggression(a,false,'shot',now)
local floorGun=q:Give('gun'); floorGun.owner=nil; q.active=gun
floorGun.WorldSpaceCenter=function() return Vector(90,0,15) end
floorGun.GetPhysicsObject=function(self) return self end
floorGun.GetParent=noop; floorGun.IsPlayerHolding=no; floorGun.IsMotionEnabled=yes
floorGun.FireBullets=function(self,b) self.fired=(self.fired or 0)+1 end
floorGun.GetCollisionGroup=function(self) return self.group end; floorGun.group=7
floorGun.SetCollisionGroup=function(self,id) self.group=id end
floorGun.SetVelocity=function(self,v) self.vel=v end
floorGun.Wake=noop; floorGun.AddAngleVelocity=noop
floorGun.AddCallback=function(self,_,fn) self.cb=fn;return 5 end
floorGun.RemoveCallback=function(self) self.cb=nil end
objects={floorGun}
check(W.Attempt(a,W.Victim(q),now,'loose_weapon',true),'select real loose weapon')
W.PhysicsTick(); now=now+.02; W.PhysicsTick(); now=now+.02; W.PhysicsTick()
check(not floorGun.fired and floorGun.clip==7 and floorGun.vel.x>0 and not floorGun.cb,'one simulated shot, recoil without flight')
floorGun.owner=other; W.PhysicsTick()
check(floorGun.valid and floorGun.group==7 and not floorGun.cb and floorGun.owner==other,'pickup releases flight, preserves owner')
objects={}
-- With two owners the global victim gap survives removal of the first.
s=reset(); a=W.Pair(s,q); W.Aggression(a,false,'shot',now)
check(W.Give(other),'second owner')
local second=W.Pair(W.owners[other],q); W.Aggression(second,false,'shot',now)
W.Victim(q).gap=now+1
check(not W.Allowed(second,W.Victim(q),now) and a~=second,'distinct scores and shared global gap')
hook.Run('PlayerDeath',p)
check(W.owners[other] and second.active and W.Victim(q).gap>now,'second owner survives first owner death')
-- Generated props, callbacks and real lifecycle through the scheduler.
s=reset(); a=W.Pair(s,q); W.Aggression(a,false,'shot',now)
local realCreate=ents.Create
local generated={}
ents.Create=function(class)
    assert(class=='prop_physics')
    local size=Vector(8,8,8)
    local e={valid=true,SetModel=noop,SetAngles=noop,Spawn=noop,Activate=noop,IsSolid=yes,Wake=noop,
        GetModelBounds=function() return -size,size end,SetPos=function(self,pos) self.pos=pos end,
        WorldSpaceAABB=function(self) return self.pos-size,self.pos+size end,
        GetPhysicsObjectCount=function() return 1 end,GetPhysicsObject=function(self) return self end,
        IsMotionEnabled=yes,IsGravityEnabled=yes,GetMass=function() return 30 end,
        SetVelocity=function(self,vel) self.vel=vel end,AddCallback=function(self,_,fn) self.observe=fn;return 1 end,
        RemoveCallback=function(self) self.observe=nil end,Remove=function(self) self.valid=false end}
    generated[#generated+1]=e
    return e
end
local victim=W.Victim(q)
check(not W.Finite(Vector(0/0,0,0),5000) and not W.Finite(Vector(0,math.huge,0),5000),'reject nonfinite velocities')
ents.GetEdictCount=function() return 8100 end
check(not W.FlightRoom({a=a},1),'edict headroom')
ents.GetEdictCount=nil
other.pos=Vector(2000,0,0)
local acted,why=W.Attempt(a,victim,now,'flying_disaster',true)
check(acted and W.CountFlights()==1 and generated[1].vel:Length()<=1150,'bounded empty-map flight '..tostring(why))
generated[1].observe(nil,{HitEntity=q,Speed=450})
check(not q.FakeRagdoll and a.contacts==1,'collision callback only records contact')
W.PhysicsTick(); check(q.FakeRagdoll,'physics processed outside callback')
q.FakeRagdoll=nil; hook.Run('Fake Up',q)
now=now+5; W.PhysicsTick()
check(not generated[1].valid and not generated[1].observe and W.CountFlights()==0,'expiry cleans observer and generated prop')
check(W.Attempt(a,victim,now,'heavy_object_fall',true),'heavy object above target')
local num=#generated
check(generated[num].pos.z>q:EyePos().z and (generated[num].pos-q.pos):Length2D()==0 and generated[num].vel:Length()==0,'vertical drop under gravity')
hook.Run('ZB_EndRound')
check(not generated[num].valid and #W.flights==0 and not timers['BZ.WOU'],'round cleanup stops scheduler and removes props')
-- Repeated creation / collision observer cleanup and empty-map simulation.
s=reset(); a=W.Pair(s,q); W.Aggression(a,false,'shot',now)
check(not W.Attempt(a,W.Victim(q),now,'blackout',true),'no blackout in healthy player')
q.organism.pain=70; q.organism.shock=39
check(W.Attempt(a,W.Victim(q),now,'blackout',true) and hg.organism.paincheck(q.organism),'critical native shock threshold')
q.organism.pain=0; q.organism.shock=0
debugOn=false
other.pos=Vector(1800,0,0)
for i=1,100 do
    if q.FakeRagdoll then q.FakeRagdoll=nil; hook.Run('Fake Up',q) end
    now=now+1.3
    W.Tick(); W.PhysicsTick(); W.StepChains(now)
    assert(#W.flights<=C.MaxFlights and W.CountFlights()<=C.TempOwner)
end
W.Reset()
for _,e in ipairs(generated) do assert(not e.observe and not e.valid) end
check(#generated>5 and not next(W.chains),'bounded 100-step simulation and teardown')
debugOn=true
do
    local function prepare()
        s=reset(); a=W.Pair(s,q); W.Aggression(a,false,'shot',now); a.score=100; a.peak=100
        other.pos=Vector(1800,0,0)
        return W.Victim(q)
    end
    local v=prepare()
    local factory=ents.Create
    local tries=0
    ents.Create=function(class)
        local e=factory(class); tries=tries+1
        e.SetModel=function(self,path) self.path=path end
        e.GetMass=function() return tries==1 and 900 or 30 end
        return e
    end
    check(W.Attempt(a,v,now,'heavy_object_fall',true) and tries==2,'unsafe mass retries another model')
    local first,second=generated[#generated-1],generated[#generated]
    check(not first.valid and second.valid and first.path~=second.path,'no refused model leak')
    v=prepare()
    local hull=util.TraceHull
    util.TraceHull=function(t)
        if t.endpos.z>t.start.z and t.maxs.z>24 then return {StartSolid=true} end
        return {Hit=false}
    end
    check(W.Attempt(a,v,now,'heavy_object_fall',true) and generated[#generated].path:find('crate'),'compact overhead fallback')
    v=prepare()
    util.TraceHull=function() return {StartSolid=true} end
    local old=#generated
    check(not W.Attempt(a,v,now,'heavy_object_fall',true) and old==#generated,'no unsafe spawn under blocked ceiling')
    util.TraceHull=hull
    ents.Create=function(class)
        local e=factory(class); e.GetMass=function() return 3 end
        return e
    end
    check(W.Attempt(a,v,now,'falling_object',true) and not q.FakeRagdoll,'fall alone is not a hit')
    generated[#generated].observe(nil,{HitEntity=q,Speed=130,HitPos=q:EyePos()})
    check(not q.FakeRagdoll,'defer head impact')
    W.PhysicsTick()
    check(q.FakeRagdoll,'actual falling head contact requests Fake')
    v=prepare()
    q.vel=Vector(190,0,0)
    trace=function(t) return {Hit=true,HitPos=Vector(t.start.x,t.start.y,0),HitNormal=Vector(0,0,1)} end
    check(W.Attempt(a,v,now,'tripping_object') and generated[#generated].pos.x>20 and not v.slow,'visible obstacle ahead, no automatic trip')
    generated[#generated].observe(nil,{HitEntity=q,Speed=180,HitPos=q.pos})
    W.PhysicsTick()
    check(v.slow and not q.FakeRagdoll,'contact causes actual stumble')
    v=prepare()
    local real=factory('prop_physics')
    real.pos=Vector(0,150,80); real.GetClass=function() return 'prop_physics' end
    real.GetModel=function() return 'models/props_c17/chair02a.mdl' end
    real.WorldSpaceCenter=function(self) return self.pos end
    real.GetName=function() return '' end; real.GetVelocity=function() return Vector() end
    real.GetKeyValues=function() return {} end; real.GetInternalVariable=noop
    real.BoundingRadius=function() return 16 end; real.IsPlayerHolding=no
    real.GetParent=noop; real.GetOwner=noop; real.GetPhysicsAttacker=noop; real.GetCreator=noop
    real.GetNoDraw=no; real.IsWeapon=no; real.CreatedByMap=yes
    objects={real}; old=#generated
    check(W.Attempt(a,v,now,'flying_disaster') and real.vel and old==#generated and a.source=='map','prefer original prop')
    objects={}
    v=prepare()
    check(real.valid and not real.observe,'map object retained')
    force('misfire')
    check(W.Attempt(a,v,now,'chain_reaction') and a.links==1 and v.pending,'armed shot allows physical lane')
    local chain=W.chains[q]
    generated[#generated].observe(nil,{HitEntity=real,Speed=90})
    check(chain.next<=now+.30,'contact accelerates next link')
    util.TraceHull=function() return {StartSolid=true} end
    now=now+.55; W.StepChains(now)
    check(a.links==1 and chain.tries==1,'failed route costs one try, not a link')
    util.TraceHull=hull
    hg.Fake(q,nil,true)
    for i=1,10 do now=now+.55; W.StepChains(now) end
    check(a.links==a.goal and a.links>=4 and a.links<=6 and not W.chains[q],'bounded successful sequence after fall')
    check((generated[#generated].pos-q.pos):Length2D()>120,'later objects miss downed target')
    v=prepare(); check(W.Attempt(a,v,now,'chain_reaction'),'start cancellable chain')
    hook.Run('DoPlayerDeath',p)
    old=#generated; now=now+1; W.StepChains(now)
    check(#generated==old and not next(W.chains) and not next(W.flights),'no new links on owner death')
    ents.Create=factory
    -- Physical selection must not pay for all possible trajectories.
    v=prepare()
    local before=W.paths
    local x={a=a,v=v,p=q,o=q.organism,w=gun,now=now,ground=true,speed=0,vel=q.vel,
        pos=q.pos,body=q,director=W.DirectorContext(a,now),onlyPhysics=true}
    check(W.Choose(x) and before==W.paths,'shortlist without tracing paths')
    local oldRandom=math.random
    math.random=function(n) return n and 1 or 0 end
    local ceiling=util.TraceHull
    util.TraceHull=function(t)
        if t.endpos.z-t.start.z>120 then return {StartSolid=true} end
        return {Hit=false}
    end
    -- Force random draw to the first tier. A blocked overhead route must
    -- give way to a different incident in the same decision.
    check(W.Attempt(a,v,now,nil,false,'physical'),'local geometry refusal fallback')
    local report=W.Totals(a)
    check(report.failed and report.fallbackSuccess==1 and report.launches==1,'one real fallback counted')
    math.random=oldRandom
    v=prepare()
    local count=0
    util.TraceHull=function() count=count+1; return {StartSolid=true} end
    a.physicalDue=now; a.physicalBand=5; a.due=now+9
    W.StepPair(a,now)
    check(a.physicalDue==now+C.Retry and count>0 and count<=C.MaxPaths*5 and not W.Totals(a).success,'bounded failed physical search')
    util.TraceHull=ceiling
    force('misfire')
    now=now+.41; W.StepPair(a,now)
    check(v.pending and W.Totals(a).launches==1 and a.physicalDue>now+1.4,'pending reaction independent of physical clock')
    W.CleanupFlights()
    v=prepare()
    cmds.bz_wou_setscore(nil,nil,{'1','2','100'})
    check(not s.lastEnd and not p.BZWOUUsedLast,'setscore cannot invoke LAST')
    cmds.bz_wou_force_last(q,nil,{'1','2'})
    check(not s.lastEnd,'admin required for LAST')
    debugOn=false
    cmds.bz_wou_force_last(nil,nil,{'1','2'})
    check(not s.lastEnd,'debug required for LAST')
    debugOn=true
    cmds.bz_wou_force_last(nil,nil,{'1','2'})
    local start=now
    check(s.lastEnd==start+12 and a.lastDue==now and W.DefenseChance(a,now)==1,'debug invokes actual LAST')
    v.hardUntil=now+8; v.critical=now+20; v.gap=now+8
    for _,e in ipairs(W.events) do v.cool[e.id]=start+15 end
    for i=0,59 do
        now=start+i*.2
        if i==4 then
            cmds.bz_wou_force_last(nil,nil,{'1','2'})
            check(s.lastEnd==start+12,'LAST cannot be extended')
            hg.Fake(q)
        end
        if i==30 then q.FakeRagdoll=nil; hook.Run('Fake Up',q) end
        W.PhysicsTick(); W.StepChains(now); W.Tick()
        if i==0 then check(#W.flights==1 and a.lastDue>now and a.lastDue<=now+1,'immediate emergency launch') end
        if i==25 then check((W.Totals(a).launches or 0)>3,'scenic flights continue while down') end
        check(W.InFlight(q)<=C.TargetFlights and #W.flights<=C.LastFlights,'emergency limits')
    end
    now=start+12; W.StepPair(a,now); W.StepChains(now)
    local endCount=W.Totals(a).launches
    check(endCount>=8 and not a.lastDue and not a.lastEnd and W.DefenseChance(a,now)==.6,'storm ends on time with normal defense')
    cmds.bz_wou_director_stats(nil,nil,{'1','2'})
    cmds.bz_wou_status(nil,nil,{'1','2'})
    now=now+61; check(not next(W.Totals(a)),'stats expire')
    s=reset(); p.organism.blood=2400
    input(q,true)
    a=s.pairs[q]; check(a and a.lastDue==now and a.score==100 and a.hits==0,'native intent before impact')
    W.StepPair(a,now)
    check((W.Totals(a).launches or 0)==1,'natural activation runs same scheduler')
    hook.Run('DoPlayerDeath',p)
    check(not next(W.flights) and not next(W.chains) and not timers['BZ.WOU'],'LAST owner death teardown')
    p.organism.blood=5000
end
ents.Create=realCreate
if BZNativeDrop then
    s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'})
    local native,delayed=hg.drop,{}
    local simple=timer.Simple
    timer.Simple=function(_,fn) delayed[#delayed+1]=fn end
    local hands=q:Give('weapon_hands_sh')
    local item=q:Give('medicine'); item.modeValues={3}; item.Heal=noop
    item.SetOwner=function(self,owner) self.owner=owner end
    hg.drop=BZNativeDrop; isentity=IsValid; ishgweapon=no
    q.LocalEyeAngles=function() return Angle(0,0,0) end
    q.DoAnimationEvent=noop; q.SelectWeapon=noop
    q.SetActiveWeapon=function(self,w) self.active=w end
    q.DropWeapon=function(self,w,_,velocity) drop=w; self.inventory.Weapons[w.class]=nil; w.speed=velocity end
    input(q,true)
    check(#delayed==1 and not q.keys[IN_ATTACK] and item.owner==q,'suppression before deferred native drop')
    table.remove(delayed,1)(); table.remove(delayed,1)()
    check(q.active==hands and drop==item and not item.owner and item.modeValues[1]==3
        and not q.inventory.Weapons.medicine and item.speed.x==85,'real hg.drop, same item and original state')
    hg.drop=native; timer.Simple=simple
    s=reset(); a=mark(s); gun.Shoot=BZNativeDrumShot; gun.ShiftDrum=BZNativeShift
    gun.Drum={1,1,0,0,0,0}; gun.clip=2
    gun.SetLastShootTime=noop; gun.SetNWString=noop; gun.GetNWInt=function() return 0 end
    math.Round=function(x) return math.floor(x+.5) end
    table.Copy=function(t) local c={}; for k,v in pairs(t) do c[k]=v end; return c end
    weapons.Get=weapons.GetStored
    input(q,true); gun:PrimaryAttack()
    check(gun.Drum[1]==0 and gun.Drum[2]==0 and gun.clip==0 and not gun.bullets and q.reserve==54,'marked revolver emptied without reserve loss')
    now=now+C.Jam; W.UpdateEffects(W.Victim(q),now)
    gun.Drum={1,1,0,0,0,0}; gun.clip=2; gun.drawBullet=true -- reload fixture
    q.look=Vector(-1,0,0); W.StopPursuit(a,'retreat'); gun:PrimaryAttack()
    check(gun.Drum[6]==-1 and gun.clip==1 and gun.bullets==1,'real Z-City Shoot and ShiftDrum resume after jam')
end
-- LAW OF PURSUIT / actual command, launch and damage hooks.
do
    local function cues(start,name)
        local n,by=0,{}
        for i=start+1,#sent do
            local msg=sent[i]
            if msg.name=='bz_wou_cue' and msg[1]==name then
                n=n+1; by[msg.to]=true
            end
        end
        return n,by
    end
    s=reset()
    local start=#sent
    a=mark(s)
    local count,by=cues(start,'mark')
    check(count==1 and by[p] and not by[q],'private mark cue')
    check(W.Activate(s.w,'omen') and cues(start,'sense')==0,'quiet omen does not send audio')
    input(q,true)
    count,by=cues(start,'awaken')
    check(count==2 and by[p] and by[q] and not by[other],'pair awakening')
    now=now+26; W.UpdateEffects(W.Victim(q),now)
    W.Aggression(a,false,'swing',now)
    check(cues(start,'awaken')==2 and W.Activate(s.w,'omen'),'no repeated awakening')
    count,by=cues(start,'sense')
    check(count==2 and by[p] and by[q] and s.focus==a,'private omen pair')
    hook.Run('DoPlayerDeath',q); hook.Run('PlayerDeath',q)
    count,by=cues(start,'death')
    check(count==1 and by[p] and not W.gates[q],'death once, ungated')
    s=reset(); start=#sent; a=mark(s); hook.Run('PlayerDeath',q)
    check(cues(start,'death')==0,'unawakened death silent')
    s=reset(); start=#sent; input(q,true); hook.Run('PlayerDisconnected',q)
    check(cues(start,'death')==0,'disconnect silent')

    local function launch()
        W.OnShot(q,{Attacker=q,Inflictor=gun,Src=q:GetShootPos(),Dir=q.look},false)
    end
    local function impact()
        local d=DamageInfo()
        d:SetAttacker(q)
        d:SetInflictor(gun); d:SetDamageType(DMG_BULLET); d:SetDamage(6)
        hook.Run('HomigradDamage',p,d,0,p)
    end
    s=reset()
    local injury=DamageInfo()
    injury:SetDamageType(DMG_BULLET); injury:SetAttacker(q); injury:SetInflictor(gun); injury:SetDamage(40)
    hook.Run('PreHomigradDamage',p,injury,0,p)
    p.organism.blood=2400
    hook.Run('HomigradDamage',p,injury,0,p)
    check(not s.lastEnd and s.pairs[q].score==85,'injury from current hit does not retroactively trigger emergency')
    p.organism.blood=5000
    s=reset(); input(q,true); launch(); launch(); impact(); impact()
    a=s.pairs[q]
    check(a.score==85 and a.shots==1 and a.hits==1,'first hit + pellets = 85')
    now=now+.1; input(q,true); launch(); impact()
    check(a.score==85 and a.hits==1 and a.shots==1,'automatic burst counted once')
    s=reset(); input(q,true); launch(); a=s.pairs[q]
    check(a.score==60,'first miss 60')
    local rng=math.random
    math.random=function(n) return n and 1 or .99 end
    now=now+.3; input(q,false); input(q,true); launch()
    check(a.score==70 and a.shots==2,'second miss +10')
    now=now+.3; input(q,false); input(q,true); launch(); impact(); impact()
    check(a.score==95 and a.shots==3 and a.hits==1,'repeat hit +25 even after misses')
    s=reset(); input(q,true); a=s.pairs[q]
    now=now+.3; input(q,false)
    math.random=function(n) return n and 1 or .01 end
    input(q,true)
    check(a.score==70 and not q.keys[IN_ATTACK] and W.Victim(q).jam,'misfire +10')
    now=now+.56; input(q,false)
    check(W.Window(a,now) and a.window==now+2,'window begins on recovery')
    now=now+1; input(q,true)
    check(q.keys[IN_ATTACK] and a.score==80,'guaranteed pass during window')
    now=now+1; check(not W.Window(a,now),'window expires on time')
    s=reset(); input(q,true); a=s.pairs[q]
    now=now+1; input(q,false)
    trace=function() return {Hit=true,Entity=other} end
    input(q,true); launch()
    check(a.score==60 and a.shots==1 and q.keys[IN_ATTACK],'shot at other player not counted')
    trace=nil
    s=reset(); hg.Fake(p); input(q,true)
    check(not p.BZWOUUsedLast and not s.lastEnd and s.pairs[q].score==60,'healthy ragdoll is not critical')
    p.organism.blood=2250
    now=now+.3; input(q,false); input(q,true)
    local ends=s.lastEnd
    check(ends==now+12 and not q.keys[IN_ATTACK] and s.pairs[q].score==100,'critical ragdoll + attempt')
    p.organism.blood=5000; now=now+4
    check(W.LastCalamity(s.pairs[q],now),'healing does not end phase')
    p.organism.blood=2200; now=ends+1; input(q,false); input(q,true)
    check(s.lastEnd==ends and not W.LastCalamity(s.pairs[q],now),'cannot refresh by injury')
    W.Reset(); p.FakeRagdoll=nil; check(W.Give(p),'same life regrant')
    s=W.owners[p]; input(q,false); input(q,true)
    check(not s.lastEnd and p.BZWOUUsedLast,'same life regrant cannot reset phase')
    hook.Run('PlayerSpawn',p); check(not p.BZWOUUsedLast,'new life resets phase')
    s=reset(); a=mark(s); input(q,true)
    check(a.score==100 and gun.clip==0 and W.LastCalamity(a,now),'critical marked first attack')
    hook.Run('DoPlayerDeath',p)
    check(not W.LastCalamity(a,now) and not W.owners[p] and not W.gates[q] and not next(W.victims),'owner death cancels')
    p.organism.blood=5000
    math.random=rng
    s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','45'}); a=s.pairs[q]; a.window=now+2
    local proj=projectile('ent_hg_grenade_m67')
    math.random=function(n) return n and 1 or 0.01 end
    W.ObserveThrow(proj); W.StepThrowables(now)
    math.random=rng
    check(not W.redirects[proj] and proj.vel.z<0,'natural slip and return mutually exclusive')
    check(proj.BZWOUReflected and a.score==55,'grenade +10, protected even in recovery')
    proj=projectile('ent_hg_grenade_m67'); proj.vel=Vector(-650,0,0)
    W.ObserveThrow(proj); W.StepThrowables(now)
    check(not proj.BZWOUReflected and a.score==55,'grenade going away untouched')
    s=reset(); a=mark(s)
    trace=function() return {Hit=true,HitWorld=true} end
    check(not W.LegShot(gun,q,a,true) and gun.clip==8,'wall prevents simulated discharge')
    trace=nil
    local signal=#sent
    check(W.LegShot(gun,q,a,true) and gun.clip==7 and not a.awakened,'synthetic injury does not awaken')
    local fx,personal=0,0
    for i=signal+1,#sent do
        local msg=sent[i]
        if msg.name=='bz_wou_discharge' then
            if msg.to==q and msg[4] then personal=personal+1
            elseif msg.to.excluded==q and not msg[4] then fx=fx+1 end
        end
    end
    check(fx==1 and personal==1,'disjoint personal and ambient discharge recipients')

    for _,level in ipairs({{0,0},{19,0},{20,.1},{44,.1},{45,.25},{74,.25},{75,.45},{94,.45},{95,.6},{100,.6}}) do
        a.score=level[1]
        check(W.DefenseChance(a,now)==level[2],'normal odds '..level[1])
    end
    s=reset(); a=mark(s); input(q,true); input(q,false)
    local replacement=q:Give('gun')
    check(W.Window(a,now) and a.window==now+2,'switch starts recovery window')
    q.active=gun; now=now+2
    check(not W.Window(a,now),'switching back cannot restart window')
    s=reset(); a=mark(s); input(q,true); q.active=nil
    now=now+C.ReadyTimeout; check(W.Window(a,now) and a.window==now+2,'recovery timeout for absent gun')
    now=now+3; q.active=gun; gun.clip=0
    check(not W.Window(a,now),'empty gun does not give infinite quiet time')
    now=now+2; gun.clip=5; gun.drawBullet=true
    check(W.Window(a,now) and a.window==now+2,'delayed ready weapon receives a full window')
    now=now+2; check(not W.Window(a,now),'delayed window expires normally')
    s=reset(); a=W.Pair(s,q); W.Aggression(a,false,'shot',now)
    W.StepIntent(a,{retreat=true,distance=2100},now+3,3)
    W.StepIntent(a,{retreat=true},now+182,1)
    check(a.score==0 and not a.awakened and not W.gates[q],'memory expiry clears eligibility')
    -- Door completion requires observed movement, never merely Fire(Close).
    s=reset(); input(q,true); a=s.pairs[q]
    local door={valid=true,n=0,GetNoDraw=no,IsSolid=yes,GetParent=no,GetOwner=no,GetCreator=no,
        CreatedByMap=yes,IsWeapon=no,GetClass=function() return 'prop_door_rotating' end,
        GetInternalVariable=function(self,k) if k=='m_eDoorState' then return self.n end end,
        WorldSpaceCenter=function() return Vector(50,0,40) end,Fire=function(e) e.requests=(e.requests or 0)+1 end}
    door.NearestPoint=door.WorldSpaceCenter
    objects={door}; q.SetVelocity=function(self,v) self.push=v end
    local pending={a=a,e=W.registry.bad_landing}
    W.Victim(q).pending=pending
    W.Used(q,door); W.CheckDoors(now)
    check(W.Victim(q).pending==pending,'door preserves another conditional incident')
    W.Victim(q).pending=nil
    check(W.doorJobs[door] and not door.requests,'door waits for actual opening')
    door.n=2; W.CheckDoors(now+.2)
    check(door.requests==1 and not q.push,'closing requested, not yet confirmed')
    door.n=3; W.StepDoors(now+.22)
    check(q.push.x<=-125 and not W.doorJobs[door],'push at start of actual closure')
    local secondDoor=setmetatable({n=2,requests=0},{__index=door})
    W.Used(q,secondDoor); W.CheckDoors(now+.4)
    check(secondDoor.requests==1,'independent cooldown for a different door')
    secondDoor.n=0; W.StepDoors(now+.45)
    local nailed=setmetatable({n=2,LockedDoorNail=true},{__index=door})
    W.Used(q,nailed); W.CheckDoors(now+.5)
    check(not W.doorJobs[nailed],'nailed door excluded')
    door.n=2; W.Used(q,door); W.CheckDoors(now+.6)
    check(not W.doorJobs[door],'door-specific cooldown')
    now=now+16; q.vel=Vector(80,0,0); W.CheckDoors(now)
    check(door.requests==2,'approach open door after cooldown')
    -- Test native body handoff as well as fallback on unsupported rigs.
    local previous=BZ.ZCity
    local pushes={}
    BZ.ZCity={Fake=function(player)
        hg.Fake(player)
        local body=player.FakeRagdoll
        body.GetPhysicsObjectCount=function() return 3 end
        body.GetPhysicsObjectNum=function() return {valid=true,AddVelocity=function(_,vec) pushes[#pushes+1]=vec end} end
        return body
    end}
    door.n=3; W.StepDoors(now+.2)
    check(q.FakeRagdoll and #pushes==3 and pushes[1].x<0 and pushes[1]:Length()<355,'door native bounded ragdoll')
    q.FakeRagdoll=nil; hook.Run('Fake Up',q)
    secondDoor.n=2
    W.Used(q,secondDoor); W.CheckDoors(now+.3)
    check(not W.doorJobs[secondDoor],'another door cannot chain fake after rising')
    BZ.ZCity=previous
    objects={}; q.SetVelocity=nil
end
do
    s=reset(); g=third(true)
    local start=#sent
    hg.ammotypeshuy.mock.BulletSettings.NumBullet=8
    force('friendly_fire',3); input(other,false)
    check(g.clip==7 and not W.bursts[other],'ammo-defined shotgun never bursts')
    local confirmations,omitted=0,0
    for i=start+1,#sent do
        local m=sent[i]
        if m.name=='bz_wou_weapon' and m.to==other and m[1]==g and m[5]==7 and m[8] then confirmations=confirmations+1 end
        if m.name=='hgwep shoot' and m.omit==other then omitted=omitted+1 end
    end
    check(confirmations==1 and omitted==1,'one confirmation for shooter, one replication excluding shooter')
    hg.ammotypeshuy.mock.BulletSettings.NumBullet=nil
    s=reset(); g=third(true); g.FireBullet=noop
    force('friendly_fire',3); input(other,false)
    check(g.clip==7 and not W.bursts[other] and not W.assists[other],'no retry after silent ammo consumption')
    s=reset(); p.organism.blood=2200; q.look=Vector(1,.16,0):GetNormalized(); input(q,true)
    check(s.lastEnd==now+12 and s.pairs[q].score==100 and q.keys[IN_ATTACK],'critical miss starts LAST, first neutral attack passes')
    p.organism.blood=5000
    s=reset(); gun.Primary.Automatic=true; input(q,true)
    p.organism.blood=2200; now=now+.2; input(q,true)
    check(s.lastEnd==now+12 and s.pairs[q].score==100 and not q.keys[IN_ATTACK]
        and s.pairs[q].shots==1,'next automatic round after critical injury blocked without scoring twice')
    p.organism.blood=5000
    s=reset(); p.pos=Vector(17,2,0); q.look=Vector(0,1,0); input(q,true)
    check(not s.pairs[q] or not s.pairs[q].awakened,'perpendicular close shot ignored')
    for _,melee in ipairs({false,true}) do
        s=reset(); a=W.Pair(s,q); W.Aggression(a,false,'shot',now)
        floorGun.owner=nil; floorGun.clip=0; floorGun.vel=nil
        floorGun.ismelee2=melee; floorGun.ishgweapon=not melee
        objects={floorGun}
        check(not W.Attempt(a,W.Victim(q),now,'loose_weapon',true),'reject empty or melee item')
        check(not floorGun.vel and not floorGun.cb and floorGun.group==7,'no physical weapon attack')
        objects={}
    end
    if nativeFixture then
        s=reset(); a=mark(s)
        local old={0.1,Vector(),Angle(),'original',now}
        q.organism.wounds={old}
        q.GetBonePosition=function(self) return self.pos+Vector(0,0,14),Angle() end
        q.TranslatePhysBoneToBone=function() return 0 end
        q.GetBoneName=function() return 'ValveBiped.Bip01_Pelvis' end
        q.EntIndex=q.UserID; gun.IsNPC=no
        WorldToLocal=function(pos,ang,origin) return pos-origin,ang end
        q.TakeDamageInfo=function(self,d)
            BZNativeAddWound(self,{HitNormal=Vector(0,0,1),Normal=Vector(1,0,0)},0,d,d:GetDamagePosition(),1,{}, {})
        end
        check(W.LegShot(gun,q,a,true) and gun.clip==7 and not gun.bullets,'native wound without projectile')
        local wounds=q.organism.wounds
        check(#wounds==2 and wounds[1][4]:find('_Calf$') and wounds[1][1]==1 and wounds[2]==old and old[4]=='original','native sort and calf binding')
        q.TakeDamageInfo=nil; q.organism.wounds=nil
        timers['WoundsSend'..q.id]=nil
    end
end
-- CRUEL FATE. Standard scheduler and input paths unless explicitly forced.
do
    local savedRandom=math.random
    local function pursuit(score)
        s=reset()
        cmds.bz_wou_setscore(nil,nil,{'1','2',tostring(score)})
        a=s.pairs[q]
        return W.Victim(q)
    end
    local v
    for _,row in ipairs({{20,10,15,0},{45,6,9,.15},{75,4,6,.40},{85,2.5,4,.60},{95,2,3,.75},{100,2,3,.75}}) do
        v=pursuit(row[1])
        local b=W.Band(row[1])
        check(a.due>=now+row[2] and a.due<=now+row[3] and b.friend==row[4],'band '..row[1])
        check(b.weights[1]+b.weights[2]+b.weights[3]+b.weights[4]==100,'severity total')
    end
    check(not W.Band(19) and W.registry.friendly_fire.min==45 and W.registry.chain_reaction.min==85,'director thresholds')
    local counts={}
    for _,e in ipairs(W.events) do counts[e.lane]=(counts[e.lane] or 0)+1 end
    check(counts.REACTIVE and counts.PHYSICAL and counts.PHYSIOLOGICAL,'all three lanes')
    v=pursuit(85); gun.zoom=true; p.pos=Vector(1000,0,0)
    for i=1,10 do now=now+.2; W.Scan(now,.2) end
    local d=W.DirectorContext(a,now)
    check(d.sustained and d.far and d.mult==1,'sustained ranged aim from real scanner')
    local tool=p:Give('medicine'); tool.Heal=noop; tool.modeValues={1}; tool.reload=now+4
    check(W.DirectorContext(a,now).mult==1.5,'reload modifier')
    p.keys[IN_ATTACK]=true
    d=W.DirectorContext(a,now)
    check(d.mult==2 and d.state=='healing','owner healing takes precedence')
    local x={director=d,a=a,v=v,speed=0,now=now}
    check(W.Priority(W.registry.flying_disaster,x)>2 and W.Priority(W.registry.hand_spasm,x)>4,'situational priorities')
    p.organism.blood=3100
    check(W.DirectorContext(a,now).mult==2.5,'owner injury takes precedence')
    a.lastEnd=now+12; s.lastEnd=a.lastEnd
    check(W.DirectorContext(a,now).mult==4,'LAST modifier never stacks')
    p.keys={}; p.organism.blood=5000
    s=reset(); a=mark(s); input(q,true); input(q,false)
    p.pos=Vector(2100,0,0); q.look=Vector(-1,0,0)
    for i=1,64 do now=now+1; W.Scan(now,1)
        if i==32 then check(eq(W.MemoryFloor(a),30),'half minute floor') end
    end
    check(a.retired and a.score==0 and a.awakened and W.MemoryFloor(a)==0 and a.spent,'separate memory and spent mark')
    W.Aggression(a,false,'shot',now)
    check(a.score==10 and a.active and not a.firstMarked,'no old peak or guaranteed mark on return')
    v=pursuit(85); now=now+40; W.StepIntent(a,{distance=300},now,1)
    check(a.active and a.score==85 and a.away==0,'waiting nearby is not retreat')
    v=pursuit(100)
    force('misfire')
    local pending=v.pending
    check(W.Attempt(a,v,now,'dizziness') and v.pending==pending and v.symptom,'armed shot allows physiology')
    local natural=q.organism.disorientation
    now=now+1; W.StepVictim(v,now)
    check(v.pending==pending and v.symptom and natural==q.organism.disorientation,'independent pending incident, native dizziness untouched')
    W.Recover(a,now)
    check(not v.symptom and W.Window(a,now),'counterplay cancels aim interference')
    check(W.Give(other),'grant second owner')
    local second=W.Pair(W.owners[other],q); W.Aggression(second,false,'shot',now)
    check(not W.Allowed(second,v,now),'shared window across owners')
    now=now+2; check(W.Allowed(second,v,now),'shared window expires')
    v=pursuit(85)
    W.Protect(q,now,false); now=now+3.99
    q.vel=Vector(200,0,0)
    check(not W.Attempt(a,v,now,'leg_failure') and not q.FakeRagdoll,'post-fake protection')
    now=now+.02
    check(W.Attempt(a,v,now,'leg_failure') and q.FakeRagdoll,'running leg failure uses Fake')
    v=pursuit(45)
    local events=hg.organism.module.random_events
    local original=events.TriggerRandomEvent
    local emitted=0
    events.TriggerRandomEvent=function(_,name) if name=='Cough' then emitted=emitted+1 end end
    check(W.Attempt(a,v,now,'cough'),'cough starts')
    for i=1,16 do now=now+.2; W.StepVictim(v,now) end
    check(emitted>=3 and emitted<=4 and not v.symptom,'cough count and duration')
    events.TriggerRandomEvent=original
    v=pursuit(85); g=third(false)
    local rolls=0
    math.random=function(n) if n then return 1 end rolls=rolls+1; return .8 end
    for i=1,12 do now=now+.25; input(other,false) end
    check(rolls==1 and g.clip==8,'one failed roll on sustained third-party aim')
    local sight=trace
    trace=function() return {Hit=true,HitPos=other:GetShootPos(),HitWorld=true} end
    for i=1,4 do now=now+.25; input(other,false) end
    trace=sight; math.random=function(n) if n then return 1 end rolls=rolls+1; return .5 end
    now=now+.25; input(other,false)
    check(rolls==2 and g.clip==7 and v.friendUntil==now+35 and W.Victim(other).friendUntil==now+45,'new opportunity and both cooldowns')
    math.random=savedRandom
    v=pursuit(100); g=third(false); s.lastEnd=now+12; a.lastEnd=s.lastEnd
    math.random=function(n) return n and 1 or .99 end
    input(other,false); math.random=savedRandom
    check(g.clip==7,'LAST guaranteed friendly opportunity')
    -- Detection uses the server Tick hook with no StartCommand or equipment event.
    v=pursuit(75); g=third(false)
    local priorTransform=LocalToWorld
    if BZNativeTrace then
        LocalToWorld=function(_,_,origin,angle) return origin,angle end
        g.GetTrace=BZNativeTrace
        g.GetWeaponEntity=function() return g end
        g.WorldModel_Transform=function() return other:GetShootPos(),{Forward=function() return other.look end} end
    end
    force('misfire')
    local reserved=v.pending
    local normal,physical=a.due,a.physicalDue
    v.hardUntil=now+3
    math.random=function(n) return n and 1 or .39 end
    g.reload=now+1; hook.Run('Tick')
    check(not W.Totals(a).rolls and g.clip==8,'not ready never consumes a roll')
    g.reload=nil
    local clearRay=trace
    trace=function(t) return {Hit=true,HitWorld=true,HitPos=t.start} end
    now=now+.16; hook.Run('Tick')
    check(not W.Totals(a).rolls,'obstacle does not count as a muzzle opportunity')
    trace=clearRay; now=now+.16; hook.Run('Tick')
    check(g.clip==7 and g.bullets==1 and W.Totals(a).rolls==1,'independent natural shot without commands')
    check(v.pending==reserved and a.due==normal and a.physicalDue==physical,'preserve pending slot and both timers')
    check(a.friendReason:find('40%%') and a.friendReason:find('muzzle confirmed'),'FF stage diagnostics')
    if BZNativeTrace then check(g.cache_trace and g.cache_trace[1].Entity==q,'HG refreshed actual trace') end
    LocalToWorld=priorTransform
    math.random=savedRandom
    for _,row in ipairs({{44,0},{45,.15},{74,.15},{75,.4},{84,.4},{85,.6},{94,.6},{95,.75},{100,.75}}) do
        v=pursuit(row[1]); g=third(false)
        math.random=function(n) return n and 1 or row[2]+.001 end
        for i=1,10 do now=now+.16; hook.Run('Tick') end
        check(g.clip==8 and (W.Totals(a).rolls or 0)==(row[1]<45 and 0 or 1),'single roll boundary '..row[1])
        math.random=savedRandom
    end
    v=pursuit(95); g=third(false); W.Conflict(q,other,now)
    hook.Run('Tick')
    check(g.clip==8 and not W.Totals(a).rolls,'exclude recent conflict')
    v=pursuit(95); g=third(false)
    local extra=make(42,250)
    check(W.Give(extra),'second owner for same opportunity')
    cmds.bz_wou_setscore(nil,nil,{'42','2','45'})
    local lower=W.owners[extra].pairs[q]
    math.random=function(n) return n and 1 or .6 end
    hook.Run('Tick')
    check(g.clip==7 and W.Totals(a).rolls==1 and not W.Totals(lower).rolls,'highest eligible owner, one shared sight episode')
    math.random=savedRandom
    hook.Run('PlayerDisconnected',extra)
    list[#list]=nil
    v=pursuit(100); g=third(false)
    local budget=C.FriendSightBudget
    C.FriendSightBudget=1
    local first=make(51,200)
    first:Give('gun')
    list[3],list[4]=list[4],list[3]
    local firstRay=trace
    trace=function(t)
        if t.filter[1]==first then return {Hit=false} end
        return firstRay(t)
    end
    math.random=function(n) return n and 1 or .4 end
    hook.Run('Tick')
    check(g.clip==8,'scanner respects strict one-actor budget')
    now=now+.16; hook.Run('Tick')
    check(g.clip==7,'rotation prevents later actor starvation')
    C.FriendSightBudget=budget; math.random=savedRandom
    list[3]=other; list[4]=nil
    v=pursuit(95); q.active=nil; q.look=Vector(-1,0,0)
    trace=function() return {Hit=true,HitWorld=true} end
    for i=1,60 do now=now+.2; W.Scan(now,.2) end
    check(a.zone=='inside' and a.active and a.score==95 and not a.intent,'idle hidden cursed player stays exposed')
    p.pos=Vector(1400,0,0); now=now+.2; W.Scan(now,.2)
    check(a.zone=='transition' and a.active,'transition holds existing conflict')
    p.pos=Vector(1870,0,0); now=now+.2; W.Scan(now,.2)
    p.pos=Vector(1780,0,0); now=now+.2; W.Scan(now,.2)
    check(a.zone=='outside' and a.active,'boundary hysteresis with confirmation')
    p.pos=Vector(2200,0,0)
    for i=1,16 do now=now+.2; W.Scan(now,.2) end
    check(a.retired and a.score<95,'real departure confirmed')
    p.pos=Vector(650,0,0); now=now+.2; W.Scan(now,.2)
    check(a.active and a.away==0,'short return interrupts fading')
    v=pursuit(100)
    q.vel=Vector(-240,0,0); p.vel=q.vel; q.look=Vector(-1,0,0)
    for i=1,33 do
        now=now+.2; q.pos=q.pos+q.vel*.2; p.pos=p.pos+p.vel*.2
        W.Scan(now,.2)
    end
    check(a.retired and a.escaped and a.score<100,'owner tailing a retreat cannot sustain curse')
    q.vel=Vector(); p.vel=Vector()
    now=now+.2; W.Scan(now,.2)
    check(a.retired,'owner approaching cannot reacquire escaped runner')
    s=reset(); hook.Run('PlayerSpawn',p)
    local start=#sent
    check(W.Give(p) and W.Give(p),'repeat grant')
    local owned=W.owners[p].w
    W.Equip(owned,p); W.Release(owned); W.Give(p)
    local received=0
    for i=start+1,#sent do
        local m=sent[i]
        if m.name=='bz_wou_cue' and m[1]=='grant' then
            check(m.to==p,'only owner hears first grant')
            received=received+1
        end
    end
    check(received==1,'first grant once despite re-equip and same-life regrant')
    check(not W.chains[q] and not next(W.bursts),'no stale chain or burst')
    v=pursuit(85)
    BZ.Mandom.IsProtected=function(e) return e==q end
    check(not W.Attempt(a,v,now,'cough'),'protected rewind')
    BZ.Mandom.IsProtected=no
    BZ.Erasure.IsAffected=function(e) return e==p end
    check(not W.Attempt(a,v,now,'dizziness'),'erased owner')
    BZ.Erasure.IsAffected=no
    BZ.Rage.ServerLevel=function() return 1 end
    q.organism.pain=70
    check(not W.Attempt(a,v,now,'blackout',true),'rage prevents blackout')
    q.organism.pain=0; BZ.Rage.ServerLevel=function() return 0 end
    local registered=hooks.StartCommand['BZ.WOU']
    check(W.Give(other) and hooks.StartCommand['BZ.WOU']==registered,'single binding for multiple owners')
    W.Reset()
    check(not hooks.StartCommand['BZ.WOU'] and not hooks.Tick['BZ.WOU'] and not timers['BZ.WOU'],'idle director unbound')

end
W.Reset(); check(not next(W.owners) and not next(W.bursts) and not next(W.redirects),'cleanup')
print('WOU v0.12.11 checks passed:',n,nativeFixture and '(Z-City source fixture: GetTrace, shooting, Throw, CustomAttack2, ammo Use, drop, revolver, AddWound)' or '(mock)')
