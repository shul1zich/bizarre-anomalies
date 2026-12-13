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
local count=0
local function check(x,msg)
    assert(x,msg)
    count=count+1
end
math.Round=function(x) return math.floor(x+.5) end
function table.Copy(a) local b={} for k,v in pairs(a) do b[k]=v end return b end
function Color() return {} end
isangle=isvector
function mt:Distance(other) return (self-other):Length() end
function VectorRand() return Vector(0,.1,.1) end
HITGROUP_HEAD=1; HITGROUP_RIGHTARM=5; MAT_FLESH=3; MAT_SLOSH=4; MAT_SNOW=5
local function stubs(t) return setmetatable(t or {},{__index=function() return noop end}) end
local hooks,cmds,shots,players,packets={},{},{},{},{}
hook={Add=function(k,_,fn) hooks[k]=fn end,Remove=function(k) hooks[k]=nil end}
local removed=0
local function nativeInsert() removed=removed+1 end
cmds.hg_insertbullet=nativeInsert
concommand={Add=function(k,fn) cmds[k]=fn end,GetTable=function() return cmds end}
net=stubs({Receivers={},Receive=function(k,f) packets[k]=f end}); sound=stubs()
function EffectData() return stubs() end
function DamageInfo() return stubs({SetDamage=function(self,n) self.amount=n end}) end
player={GetAll=function() return players end}
engine={TickCount=function() return math.floor(now*100) end}
local target,blocked,anatomy,physical
local traces=0
util=stubs({TraceLine=function(tr)
    traces=traces+1
    if physical then return physical(tr) end
    local e=target
    if target==players[1] and tr.filter and tr.filter[1]==players[1] then e=players[2] end
    if tr.endpos:DistToSqr(tr.start)<1 then e=nil end
    return {StartPos=tr.start,Hit=blocked or e~=nil,Entity=not blocked and e,HitPos=tr.endpos,
        HitBox=anatomy or 1,HitGroup=anatomy or 1,Fraction=.7}
end,TraceHull=function(q) return {Hit=blocked,HitPos=q.endpos} end})
local base={Primary={Ammo='.357 Magnum',Sound={'shot.wav'},Damage=45,Force=30,Wait=.2,Next=0},CanUse=yes}
weapons={GetStored=function() return base end,Get=function() return base end}
BZ.Body=function(p) return rawget(p,'FakeRagdoll') or p end
BZ.PlayerOfBody=function(e) if IsValid(e) and e:IsPlayer() then return e end end
BZ.WOU={Forced=no,FateLocked=no,Immobile=function(p) return p.organism.otrub end,victims={},owners={}}
BZ.SetAnomalyActive=noop
local interact
hg={RenewInv=noop,eyeTrace=function() return {Entity=interact} end,GetCurrentCharacter=BZ.Body,IsChanged=yes,
    ammotypeshuy={['.357 Magnum']={BulletSettings={Damage=40,Force=40,Speed=440}}},
    PhysBullet={}}
function FrameTime() return .015 end
physenv={GetGravity=function() return Vector() end}
game={GetAmmoForce=function() return 130 end,GetAmmoID=function() return 5 end,GetAmmoName=function() return '.357 Magnum' end}
local fixture=os.getenv('BZ_ZCITY_FIXTURE')
SWEP={}
if fixture then dofile(fixture) end
local native=SWEP
SWEP={}
base.CanReload=BZNativeCanReload or no
local plugin={RunHook=noop,NetworkBulletUpdate=noop,NetworkBulletFull=noop,NetworkBulletRemove=noop,
    NetCDUpdateBullet=.05,BulletsTable={},Class_Bullet={}}
plugin.Class_Bullet.__index=plugin.Class_Bullet
if fixture then BZNativePhysics(plugin) end
hg.PhysBullet.CreateBullet=function(b)
    shots[#shots+1]=b
    if fixture then return plugin.CreateBullet(b) end
    b.Vel=b.Dir*b.Speed
    b.SetVelocity=function(self,v) self.Vel=v end
    b.Die=function(self) self.Removed=true; self:PostRemove() end
end
include('weapons/weapon_bz_schultz/shared.lua')
include('bizarre/sh_schultz.lua')
include('bizarre/sv_schultz.lua')
local S=BZ.Schultz
local C=S.C
local function weapon(p,class,kind)
    local w={valid=true,owner=p,Primary=table.Copy(base.Primary),nw={},shot2=0,ishgweapon=kind=='gun' or class==C.class,
        ismelee2=kind=='melee',GetHoldType=function() return kind end,
        CanUse=yes,CanPrimaryAttack=yes,KeyDown=no,SetNextPrimaryFire=noop,SetLastShootTime=noop,GetOwner=function(self) return self.owner end,
        GetClass=function() return class end,SetClip1=function(self,n) self.n=n end,Clip1=function(self) return self.n end,
        SendDrum=noop,SetNWString=noop,SetNWInt=noop,GetNWInt=function() return 0 end,
        SetNWBool=function(self,k,v) self.nw[k]=v end,GetNWBool=function(self,k) return self.nw[k] end,
        GetTrace=function() return {},p:EyePos(),Angle() end,
        Remove=function(self) self.valid=false end,EmitShoot=noop,PrimarySpread=noop,PrimaryShootPost=noop,
        GetPrimaryAmmoType=function() return 5 end,GetMaxClip1=function() return 6 end,LastShootTime=function() return 0 end,
        ReloadStart=noop,ReloadStartPost=noop,ReloadTime=3.5,ReloadCooldown=.1,Reload=BZNativeReload or noop,
        TakePrimaryAmmo=function(self,n) self.n=self.n-n end,Draw=noop,
        ShiftDrum=BZNativeShift or function(self) table.insert(self.Drum,table.remove(self.Drum,1)) end}
    if class==C.class then w.CanUse=nil; setmetatable(w,{__index=SWEP}) end
    return w
end
local function person(x)
    local p=stubs({valid=true,live=true,pos=Vector(x,0,0),inv={},inventory={Weapons={}},IsBot=yes,IsPlayer=yes,IsRagdoll=no,
        InVehicle=no,GetForward=function() return Vector(1,0,0) end,GetRight=function() return Vector(0,1,0) end,
        GetVelocity=function(self) return self.vel end,vel=Vector(),GetAimVector=function() return Vector(1,0,0) end,
        GetEyeTrace=function() return {Entity=target} end,KeyDown=no,GetAmmoCount=function() return 0 end,
        GetUseEntity=function() return interact end,GetNetVar=no,ammo=0,turns=0,hits=0})
    p.organism={owner=p,alive=true,blood=5000,stamina={180},pain=0,larm=0,rarm=0}
    function p:Alive() return self.live end
    function p:GetPos() return self.pos end
    function p:EyePos() return self.pos+Vector(0,0,60) end
    function p:WorldSpaceCenter() return self.pos+Vector(0,0,40) end
    function p:SetEyeAngles(v) self.turns=self.turns+1; self.view=v end
    function p:GetActiveWeapon() return self.held end
    function p:GetWeapons() return self.inv end
    function p:GetWeapon(k) return self.inv[k] end
    function p:HasWeapon(k) return IsValid(self.inv[k]) end
    function p:Give(k) self.inv[k]=weapon(self,k); hooks.WeaponEquip(self.inv[k],self); return self.inv[k] end
    function p:SelectWeapon(k) self.held=self.inv[k] end
    function p:DropWeapon(w) w.owner=nil end
    function p:UserID() return x end
    function p:LookupBone(n) return n:find('Head1') and 1 or 5 end
    function p:GetBoneMatrix(i) return {GetTranslation=function() return self.pos+Vector(0,0,i==1 and 66 or 39) end} end
    function p:GetHitBoxBone(i) return i end
    function p:DispatchTraceAttack(d,tr) self.hits=self.hits+1; self.region=tr.HitGroup; assert(d.amount>0) end
    function p:SetAmmo() error('virtual reserve leaked to inventory') end
    function p:GiveAmmo() error('virtual reserve leaked to inventory') end
    p.held=weapon(p,C.hands)
    players[#players+1]=p
    return p
end
local p,a,b=person(0),person(150),person(-200)
local extra=weapon(p,'bat','melee'); p.inv[1]=extra
function b:GetAimVector() return Vector(-1,0,0) end
local gun=weapon(a,'gun','gun')
a.held=gun
target=a
check(S.Apply(p) and S.Apply(b),'two owners')
local s=S.owners[p]
check(extra.owner==nil and extra.valid,'preexisting melee dropped, not destroyed')
local w=s.gun
check(s.form==1 and S.Rounds(w)==6 and w.Base=='weapon_revolver357' and w.BZVirtualReserve,'native base, virtual reserve')
check(hooks.PlayerSwitchWeapon(p,p.held,w)==true,'no manual draw')
check(hooks.PlayerCanPickupWeapon(p,gun)==false and hooks.PlayerCanPickupWeapon(a,w)==false,'loadout')
local radio=weapon(p,'weapon_walkie_talkie','slam')
local mine=weapon(p,'weapon_claymore','slam'); mine.Category='Weapons - Explosive'
check(not S.Kind(radio) and S.Kind(mine)=='explosive','shared slam stance')
local med=weapon(p,'medicine'); med.Heal=yes
local food=weapon(p,'food'); food.Food=true
check(not S.Kind(med) and not S.Kind(food) and not S.Kind(p.held),'utilities')
S.Draws(now); check(a.hits==0,'already armed')
local function switch(held)
    a.held=held; now=now+.02; S.Draws(now); S.Draws(now)
end
switch(med); switch(food)
check(a.hits==0,'utility draw')
switch(gun); check(a.hits==1 and a.region==1,'one draw, one head hit')
switch(weapon(a,'knife','melee')); switch(weapon(a,'axe','melee')); switch(weapon(a,'frag','grenade'))
check(a.hits==4 and w:Clip1()==2 and not s.cd.quick,'consecutive draws without cooldown')
blocked=true; switch(gun); blocked=false
check(a.hits==4,'wall')
BZ.WOU.owners[a]={}; BZ.WOU.BeforeShot=yes
switch(weapon(a,'blocked','gun'))
check(a.hits==4 and w:Clip1()==2,'WOU refusal')
BZ.WOU.owners={}
switch(gun); switch(weapon(a,'last','gun')); switch(gun)
check(a.hits==6 and S.Rounds(w)==0 and p.held==w,'empty')
check(S.Use(s,'ricochet',now) and s.waiting and not S.Use(s,'ricochet',now),'arm once')
check(w:Clip1()==0 and w:CanReload(),'no instant refill')
local function reload()
    if fixture then
        local n=S.Rounds(w)
        w:Reload()
        check(w.reload and w.reload>now and S.Rounds(w)==n,'native reload delay')
        now=w.reload; w.reload=nil; BZNativeReloadEnd(w); w.ReloadNext=nil
    else w:InsertAmmo() end
end
reload()
check(S.Rounds(w)==6 and w:Clip1()==6 and s.special==6 and not s.waiting,'reload')
cmds.hg_insertbullet(p); cmds.hg_insertbullet(a)
check(removed==1,'no single chamber exchange for owner')
net.Receivers.unload_ammo=function() local ok=w:CanUse(); return ok end
check(w:CanUse() and not net.Receivers.unload_ammo(),'no unload export')
target=nil
local function fire()
    now=now+.25
    if fixture then w.PrimaryShoot=native.PrimaryShoot; BZNativeDrumShot(w)
    else assert(S.Spend(w)); w:FireBullet() end
end
for i=1,6 do fire() end
check(#shots==6 and s.special==0 and S.Rounds(w)==0,'exactly six physical shots')
local function face(v,delta)
    return {Hit=true,HitWorld=true,HitNormal=-v,Normal=v,HitPos=Vector(20,0,0),StartPos=Vector(),Fraction=delta or .5,MatType=1}
end
local bullet=shots[1]
local normal,len,speed=bullet:Hit(face(Vector(1,0,0)),1000,1000)
check(normal.x<-.9 and speed>900 and speed<1000 and len<speed,'reflection')
check(bullet.TraceFilter[1]~=p and s.ricochets==1,'self hit enabled')
if fixture then
    local passes=0
    physical=function(q)
        passes=passes+1
        if passes==1 then return face(Vector(-1,0,0)) end
        return {Hit=true,Entity=p,HitPos=p.pos,HitGroup=5}
    end
    now=now+.025
    bullet:Think()
    physical=nil
    check(p.hits==1 and bullet.Removed and s.reasons.organism==1,'native Think self-hit and removal')
end
local capped=shots[2]
for i=1,C.perTick+1 do capped:Hit(face(Vector(1,0,0)),1000,1000) end
check(capped.Removed and s.reasons.limit==1,'per-tick limit')
now=now+5
if fixture then shots[3]:Think(); check(shots[3].Removed,'native expiry') end
S.BulletTick(s,now)
check(not next(s.bullets) and s.reasons.time>=4,'five second deadline')
reload()
now=now+41
check(S.Use(s,'ricochet',now) and s.special==6,'full drum')
fire(); now=now+.2; reload()
check(s.special==0 and S.Rounds(w)==6,'partial reload never extends')
a.held=gun; a.pos=Vector(-11500,0,0); target=p
blocked=true; S.Scan(now); check(p.turns==0,'rear wall')
blocked=false; S.Scan(now); S.Scan(now)
check(p.turns==1 and S.Rounds(w)==6,'sniper one turn no shot')
target=nil; S.Scan(now); target=p; S.Scan(now)
check(p.turns==2,'new aim episode')
a.held=weapon(a,'axe','melee'); a.pos=Vector(92,0,0); target=a
S.Scan(now); check(p.turns==2,'stationary melee')
a.vel=Vector(-90,0,0); S.Scan(now); S.Scan(now)
check(p.turns==3 and w:Clip1()==6,'closing melee once')
a.vel=Vector(); S.Scan(now)
now=now+C.idle+1; S.Inventory(s,now)
check(p.held~=w,'idle holster')
local dropped
hg.drop=function(q,item) dropped=item; item.owner=nil end
a.held=gun; anatomy=2
check(not S.Use(s,'disarm',now) and not dropped and S.Rounds(w)==6,'covered hand, torso rejected')
anatomy=5
check(S.Use(s,'disarm',now) and dropped==gun and a.region==5 and S.Rounds(w)==5,'immediate disarm')
now=now+21; a.pos=Vector(22000,0,0)
local frag=weapon(a,'grenade','grenade'); a.held=frag
frag.ENT='grenade'; frag.ReadyToThrow=true; frag.SpoonTime=now-2
local thrown=0
function frag:Throw(speed,fuse) assert(speed==0 and fuse==self.SpoonTime and not self.ReadyToThrow); thrown=thrown+1 end
check(S.Use(s,'disarm',now) and thrown==1 and not frag.valid and S.Rounds(w)==4,'long-range live grenade')
local bomb,changes
ents={Create=function(class)
    assert(class=='ent_hg_grenade_pipebomb')
    changes=0
    local phys={valid=true,SetVelocity=function(_,v) changes=changes+1; bomb.v=v end}
    bomb=stubs({Exploded=false,valid=true,GetPhysicsObject=function() return phys end,GetPos=function() return Vector() end,
        Arm=BZNativeArm or function(self,t) self.timer=t end,NotSpoon=true,lpos=false,IsPlayerHolding=no,
        Remove=function(self) self.valid=false end})
    return bomb
end}
target=nil; a.pos=Vector(0,125,0); b.pos=Vector(-1500,0,0)
interact={valid=true}
hooks.KeyPress(p,IN_USE); now=now+.03; S.InputTick(s,now)
check(not s.bomb,'native door priority')
interact=nil
hooks.KeyPress(p,IN_USE); hooks.PlayerUse(p,{}); now=now+.03; S.InputTick(s,now)
check(not s.bomb,'native PlayerUse priority')
hooks.KeyPress(p,IN_USE); now=now+.03; S.InputTick(s,now)
check(IsValid(s.bomb) and bomb.timer==now and not S.Use(s,'pipe',now),'native bomb and cooldown')
S.BombTick(s,now); check(changes==1,'no steering')
local function contact()
    now=now+.12
    bomb:PhysicsCollide({Speed=450,OurOldVelocity=Vector(200,0,-410),HitNormal=Vector(0,0,-1)})
    S.BombTick(s,now)
end
blocked=true; contact()
check(not s.bombTarget and s.blind==1 and bomb.v.z>0 and bomb.v.y==0,'occluded')
blocked=false; contact()
check(s.bombTarget==a and bomb.v.y>0 and changes==3,'around corner')
a.pos=Vector(2000,0,0); contact()
check(not s.bombTarget and bomb.v:Length()<460,'no target')
bomb.Exploded=true; S.BombTick(s,now)
check(not s.bomb and not S.Use(s,'pipe',now),'native dud clears charge but keeps cooldown')
now=now+41
check(S.Use(s,'pipe',now),'single charge recovers')
packets.bz_schultz_cycle(0,p); check(s.choice==2,'cycle')
p.organism.otrub=true
S.Inventory(s,now)
check(S.owners[p] and not S.Free(p,now) and p.live,'no forced death')
p.organism.otrub=false; p.FakeRagdoll={valid=true}
check(not S.Free(p,now) and S.owners[p],'ragdoll')
p.FakeRagdoll=nil
check(not hooks.Fake and not hooks.HG_OnOtrub and not hooks.DoPlayerDeath and not cmds.bz_schultz_setstage,'no lifecycle interception')
local old=S.owners[b]
check(S.Rounds(old.gun)==6 and old.choice==1 and not next(old.cd),'owner isolation')
target=nil; now=now+41
check(S.Use(s,'ricochet',now) and s.waiting,'new pending activation')
reload(); fire()
local live=shots[#shots]
p.live=false; hooks.PlayerDeath(p)
check(live.Removed and not next(s.bullets),'in-flight cleanup')
check(not S.owners[p] and S.owners[b] and not w.valid and not bomb.valid,'ordinary death, separate owner')
hooks.PlayerDisconnected(b)
check(not next(S.owners) and S.Apply(a),'disconnect and fresh grant')
hooks.ZB_EndRound()
check(not next(S.owners) and not hooks.Tick and cmds.hg_insertbullet==nativeInsert,'cleanup')
print('SCHULTZ FORM I checks',count,fixture and '(Z-City revolver, reload, Arm and PhysBullet source / mocked engine)' or '(mock)')
