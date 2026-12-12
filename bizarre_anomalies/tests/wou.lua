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
function mt.__mul(a,n) return Vector(a.x*n,a.y*n,a.z*n) end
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
function mt:Angle() return {y=math.deg(math.atan(self.y,self.x))} end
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
function base:SetClip1(n) self.clip=n end
function base:SetNWInt(k,n) self[k..'_nw']=n end
function base:TakePrimaryAmmo(n) self.clip=self.clip-n end
function base:KeyDown(k) return self.owner:KeyDown(k) end
base.PrimaryShootPre=noop; base.PrimaryShootPost=noop; base.EmitShoot=noop; base.PrimarySpread=noop
base.PlaySnd=noop; base.AutomaticDraw=true; base.ShootAnimMul=2; base.shot2=0; base.shot=0
base.Primary={Automatic=false}
function base:Remove() self.valid=false end
function base:GetTrace() return {},self.owner:GetShootPos(),{Forward=function() return self.owner.look end} end
function base:FireBullet() self.bullets=(self.bullets or 0)+1 end
function base:PrimaryShoot() self:FireBullet(); self.clip=self.clip-1 end
function base:Shoot() self:PrimaryShoot() end
function base:PrimaryAttack() return self:Shoot() end
weapons={GetStored=function() return base end}
weapons_Get=weapons.GetStored
net.Broadcast=noop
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
check(#W.events==39,'39 registered incidents')
local function reset()
    W.Reset(); now=now+100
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
end
local s=reset(); local a=mark(s)
check(a.score==0 and not a.active and not a.awakened and W.Marked(a,now),'silent mark')
for i=1,30 do W.StepIntent(a,{weapon=gun,distance=20,aim=true,visible=true,moving=true,closing=true},now+i,1) end
check(a.score==0 and not a.due,'aim and proximity stay dormant')
input(q,true); gun:PrimaryAttack()
check(gun.clip==8 and gun.click and a.score==60 and a.awakened,'marked first native shot blocked')
now=now+1; W.UpdateEffects(W.Victim(q),now); q.keys={}; W.Aggression(a,false,'shot',now)
check(a.score==100 and a.peak==100,'repeat attack critical')
now=now+1; W.StepIntent(a,{retreat=true},now,1)
check(a.score==98 and not a.active and a.retired,'retreat decay')
W.StepIntent(a,{weapon=gun,retreat=true},now+15,15)
check(a.score==68,'gradual decay')
W.StepIntent(a,{weapon=gun,visible=true,moving=true,closing=true,focus=true},now+16,1)
check(a.score>=75 and a.active,'return restores memory')
s=reset(); input(q,true); gun:PrimaryAttack()
a=s.pairs[q]; check(a and a.awakened and a.score==100 and gun.clip==7 and not gun.click,'unmarked first native shot goes through')
s=reset(); a=mark(s); W.Aggression(a,true,'shot',now); W.Aggression(a,false,'shot',now)
check(not a.awakened and not a.active and not s.mark,'owner started fight exemption')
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
input(q,false,true); check(v.jam.ends<=now+0.65,'R starts clearing'); now=now+0.7; W.UpdateEffects(v,now)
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
W.ObserveThrow(grenade); W.StepThrowables(now); check(W.redirects[grenade] and #W.flights==0,'native grenade scheduled, no prop')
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
W.Aggression(a,false,'shot',now); W.Aggression(a,false,'shot',now+1); now=now+2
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
    check(created and W.redirects[created] and created.timer==fuse and created.owner==q,'real native grenade Throw captured after initialization')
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
check(a.awakened and gun.clip==8 and not gun.bullets,'marked near miss intercepted before bullet')
s=reset(); q.look=Vector(1,0.16,0):GetNormalized(); input(q,true); gun:PrimaryAttack()
check(s.pairs[q].score==100 and gun.clip==7,'unmarked near miss allowed and tracked')
s=reset(); a=mark(s); hook.Run('PlayerPostThink',q); gun:PrimaryAttack()
check(a.awakened and gun.clip==8 and not gun.bullets,'primary attack guard available before next command')
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); grenade=projectile('ent_hg_grenade_m67')
grenade.vel=Vector(0,650,0); local timerBefore=grenade.timer
W.ObserveThrow(grenade); W.StepThrowables(now)
check(W.redirects[grenade]~=nil,'automatic critical grenade return even with imperfect aim')
now=now+.11; W.StepRedirects(now)
check(grenade.vel.x<0 and grenade.timer==timerBefore,'automatic critical grenade reverses same entity')
s=reset(); g=third(false); g.UsePhysBullets=true; force('friendly_fire',3); input(other,false)
check(g.clip==7 and g.bullets==1,'friendly fire accepts PhysBullet-enabled gun')
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); local med=q:Give('medicine'); med.ScrappersSlot='Medicine'; med.deploy=true
-- No inheritance-specific Heal or inventory registration required for native medicine slot.
q.inventory.Weapons.medicine=nil; drop=nil
math.random=function(n) return n and 1 or 0.01 end; input(q,true); math.random=random
check(drop==med and W.Victim(q).cool.medicine_drop>now,'native medicine equip/use drops despite deploy and missing cache')
s=reset(); gun.UsePhysBullets=true; cmds.bz_wou_force(nil,nil,{'1','2','accidental_discharge'})
check(gun.clip==7 and gun.bullets==1,'stationary PhysBullet weapon accidental discharge')
s=reset(); local loose=q:Give('gun'); loose.owner=nil; loose.WorldSpaceCenter=function() return q:GetPos()+Vector(80,0,15) end
loose.FireBullets=function(self,bullet) self.looseBullet=bullet end
loose.SetAngles=noop; local pair=W.Pair(s,q)
check(W.LooseShot(loose,q,pair) and loose.clip==7 and loose.Clip1_nw==7 and loose.looseBullet.Attacker==loose and not loose.owner,'loose weapon engine shot consumes one real round without fake owner')
s=reset(); a=mark(s); gun.Shoot=false; gun.FireBullet=false
local customFired=false; gun.PrimaryAttack=function() customFired=true end
input(q,true); gun:PrimaryAttack()
check(a.awakened and not customFired and gun.clip==0 and gun.Clip1_nw==0,'unsupported HG attack disarmed before firing')
-- v0.12.8: regressions explicitly exercise input, not a manually invoked SWEP alone.
s=reset(); a=mark(s); input(q,true)
check(q.keys[IN_ATTACK]==false and a.inputBlocks==1 and gun.clip==8,'StartCommand physically strips first marked IN_ATTACK')
check(W.Victim(q).jam and W.Victim(q).jam.ends>now,'authoritative jam survives command')
s=reset(); input(q,true)
check(q.keys[IN_ATTACK]==true and s.pairs[q].score==100,'first unmarked command stays unblocked')
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); a=s.pairs[q]
local oldRandom=math.random; math.random=function(n) return n and 1 or 0.5 end
q.look=Vector(0,1,0); input(q,true)
math.random=oldRandom
check(q.keys[IN_ATTACK]==false and gun.clip==8,'active nearby pursuer cannot bypass misfire by missing widely')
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
check(not a.active and a.retired,'genuine retreat still stops pursuit')
-- Forced ammo changes synchronize the actual revolver cylinder in addition to Clip1.
s=reset(); gun.Drum={1,1,1,1,0,-1}; gun.clip=4; gun.SendDrum=function(self) self.drumSent=true end
force('magazine_failure'); input(q,true)
check(not q.keys[IN_ATTACK] and gun.clip==0 and gun.Clip1_nw==0 and gun.Drum[1]==0 and gun.Drum[4]==0 and gun.drumSent,'revolver chambers empty on command, networked')
-- Actual critical return is independent of an unrelated armed event and recovery grace.
s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); a=s.pairs[q]; force('misfire'); W.Victim(q).safe=now+10
for _,cls in ipairs({'ent_hg_grenade','ent_hg_grenade_rgd5','ent_hg_grenade_type59','ent_hg_grenade_hl2grenade','ent_hg_grenade_flashbang','ent_hg_grenade_impact','ent_hg_molotov','ent_hg_smokenade','ent_hg_grenade_pipebomb','ent_hg_grenade_m67','ent_hg_grenade_shg'}) do
    local proj=projectile(cls); proj.vel=Vector(0,650,0); local originalFuse=proj.timer
    W.ObserveThrow(proj); W.StepThrowables(now)
    check(W.redirects[proj]~=nil,'critical grenade independent of pending misfire: '..cls)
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
W.StepPair(a,now); check(#requested>=1 and requested[#requested]=='flying_disaster','critical physical scheduler tries alternatives even after a misfire')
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
    and #msg==8 and msg[8]==90 and msg[6]==3,'private, quantized OMEN direction')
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
check(not gun.bullets and gun.clip==8 and not W.guards[q],'override blocked during jam')
now=now+1; W.UpdateEffects(W.Victim(q),now)
check(rawget(gun,'Shoot')==nil and rawget(gun,'PrimaryAttack')==nil,'inherited methods restored without wrappers')
s=reset(); p.organism.blood=2300
input(q,true); gun:PrimaryAttack(); a=s.pairs[q]
check(gun.clip==7 and a.score==100,'LAST never vetoes first unmarked attack')
now=now+1; math.random=function(n) return n and 1 or .999 end
input(q,true); gun:PrimaryAttack()
check(gun.clip==7 and s.lastReady>now and a.reaction:find('LAST'),'wounded owner one emergency response')
now=now+1; input(q,true); gun:PrimaryAttack(); math.random=oldRand
check(gun.clip==6,'emergency cooldown is not immunity')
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
-- Exercise the normal reactive pool, with deterministic weighted rolls.
for _,choice in ipairs({{0.005,'empty_hope',0,0},{0.04,'magazine_failure',0,54},{0.07,'weapon_failure',8,54},{0.14,'weapon_jam',8,54}}) do
    s=reset(); cmds.bz_wou_setscore(nil,nil,{'1','2','100'}); a=s.pairs[q]
    math.random=function(n) return n and 1 or choice[1] end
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
hook.Run('PostEntityFireBullets',q,{Attacker=q})
check(W.Victim(q).enginePost==1,'separate engine post counter')
-- Another active pursuer with an already held HG weapon can participate.
s=reset(); g=third(true); cmds.bz_wou_setscore(nil,nil,{'1','2','100'})
cmds.bz_wou_setscore(nil,nil,{'1','3','100'})
input(other,false); check(g.clip==7 and W.bursts[other],'two pursuers, automatic friendly fire')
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
W.PhysicsTick(); W.PhysicsTick(); W.PhysicsTick()
check(floorGun.fired==1 and floorGun.clip==7 and floorGun.vel.x<0 and floorGun.cb,'one engine shot and physical flight')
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
debugOn=true; ents.Create=realCreate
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
    check(gun.Drum[1]==1 and gun.clip==2 and not gun.bullets,'prevent native revolver before ShiftDrum')
    now=now+1; W.UpdateEffects(W.Victim(q),now)
    q.look=Vector(-1,0,0); W.StopPursuit(a,'retreat'); gun:PrimaryAttack()
    check(gun.Drum[6]==-1 and gun.clip==1 and gun.bullets==1,'real Z-City Shoot and ShiftDrum resume after jam')
end
W.Reset(); check(not next(W.owners) and not next(W.bursts) and not next(W.redirects),'cleanup')
print('WOU v0.12.8 checks passed:',n,nativeFixture and '(Z-City source fixture: shooting, Throw, CustomAttack2, ammo Use, drop, revolver)' or '(mock)')
