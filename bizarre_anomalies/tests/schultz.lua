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
mt.DotProduct=mt.Dot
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
BZ.PlayerOfBody=function(e) if IsValid(e) and e:IsPlayer() then return e elseif IsValid(e) and e:IsRagdoll() then return e.organism.owner end end
BZ.WOU={Forced=no,FateLocked=no,Immobile=function(p) return p.organism.otrub end,victims={},owners={}}
BZ.SetAnomalyActive=noop
BZ.Erasure={IsActive=no}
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
base.CanUse=BZNativeCanUse or function(w) return not w.deploy and not w.reload end
base.ShiftDrum=BZNativeShift or function(self,val)
    for i=1,math.max(1,val%6) do table.insert(self.Drum,table.remove(self.Drum,1)) end
end
base.FireBullet=function(self) self.normal=(self.normal or 0)+1 end
timer={Simple=noop}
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
        SendDrum=noop,SetNWString=noop,SetNWInt=function(self,k,n) self.nw[k]=n end,GetNWInt=function(self,k) return self.nw[k] or 0 end,
        GetDeploy=function(self) return self.deadline or 0 end,SetDeploy=function(self,n) self.deadline=n end,
        SetHolster=noop,CooldownDeploy=class~=C.class and 1 or nil,Ergonomics=.9,IsSprinting=no,
        Deploy=BZNativeDeploy or function(self) self.deploy=now+self.CooldownDeploy/self.Ergonomics; self:SetDeploy(self.deploy) end,
        Deploy_End=BZNativeDeploy_End or function(self) self.deploy=nil; self:SetDeploy(0) end,
        Step_HolsterDeploy=BZNativeStep_HolsterDeploy or function(self,t) if self:GetDeploy()<t then self:Deploy_End() end end,
        SetNWBool=function(self,k,v) self.nw[k]=v end,GetNWBool=function(self,k) return self.nw[k] end,
        GetTrace=function() return {},p:EyePos(),Angle() end,
        Remove=function(self) self.valid=false end,EmitShoot=noop,PrimarySpread=noop,PrimaryShootPost=noop,
        GetPrimaryAmmoType=function() return 5 end,GetMaxClip1=function() return 6 end,LastShootTime=function() return 0 end,
        ReloadStart=noop,ReloadStartPost=noop,ReloadTime=3.5,ReloadCooldown=.1,Reload=BZNativeReload or noop,
        TakePrimaryAmmo=function(self,n) self.n=self.n-n end,Draw=noop,
    }
    if class==C.class then w.CanUse=nil; setmetatable(w,{__index=SWEP}) end
    return w
end
local function person(x)
    local p=stubs({valid=true,live=true,pos=Vector(x,0,0),inv={},inventory={Weapons={}},IsBot=yes,IsPlayer=yes,IsRagdoll=no,
        InVehicle=no,GetNoDraw=no,GetForward=function() return Vector(1,0,0) end,GetRight=function() return Vector(0,1,0) end,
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
    function p:SelectWeapon(k)
        local new=self.inv[k]
        if self.held==new or hooks.PlayerSwitchWeapon(self,self.held,new) then return end
        self.held=new
        if new and new.Deploy then new:Deploy() end
    end
    function p:GetFOV() return 90 end
    function p:EyeAngles() return Angle() end
    function p:IsNPC() return false end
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
do
    local h=S.owners[b]
    local g=h.gun
    g.Drum={1,-1,1,0,1,-1}
    S.Inventory(h,now)
    check(h.drum=='1,-1,1,0,1,-1' and S.Rounds(g)==3,'owner I private drum')
    function g:GetNWString(k) return self.nw[k] end
    function g:SendDrum() self.nw.drum=table.concat(self.Drum,' ')..' ' end
    g.nw.drum='1 1 1 0 -1 -1 '
    S.Inventory(h,now)
    check(g.nw.drum=='1 -1 1 0 1 -1 ','same total, stale network chamber order')
    dofile('lua/bizarre/sv_mandom_state.lua')
    g.Clip2=no; g.GetNextPrimaryFire=CurTime; g.GetNextSecondaryFire=CurTime
    g.SetClip2=noop; g.SetNextSecondaryFire=noop
    local old=BZ.MandomState.Weapon(g,now)
    g.Drum[1]=-1
    S.Inventory(h,now)
    BZ.MandomState.RestoreWeapon(g,old)
    check(g:Clip1()==3 and g.Drum[1]==1 and g.Drum~=old.drum and h.drum=='1,-1,1,0,1,-1','MANDOM restores individual chambers')
    for i=1,40 do
        b.FakeRagdoll={valid=true}
        g:SetClip1(i%2==0 and 0 or 6)
        g:SetNWInt('Clip1',6)
        g.drawBullet=nil
        g.reload=now+2
        S.Inventory(h,now)
        g.reload=nil
        b.FakeRagdoll=nil
        S.Inventory(h,now)
        check(g:Clip1()==3 and g:GetNWInt('Clip1')==3 and g.drawBullet and h.drum=='1,-1,1,0,1,-1','fake/getup I '..i)
    end
    b.FakeRagdoll={valid=true}
    g:Remove()
    S.Sync(h)
    check(h.drum=='1,-1,1,0,1,-1','state packet while detached')
    b.FakeRagdoll=nil
    S.Inventory(h,now)
    check(h.gun~=g and h.gun:Clip1()==3 and table.concat(h.gun.Drum,',')==h.drum,'rebind I')
    g=h.gun
    g.Drum={0,0,0,0,0,0}
    S.Inventory(h,now)
    check(g:Clip1()==0 and not g.drawBullet and h.savedDrum[1]==0,'explicit empty cannot be refilled by stale clip')
    g:InsertAmmo()
    check(g:Clip1()==6 and s.gun:Clip1()==6,'independent I reload')
end
b.organism.analgesia=.8
p.BZPocketLink=true
p.organism.analgesia=.06
hooks.Tick()
check(p.organism.analgesia==.06 and S.owners[p]==s,'no pain floor or lost grant during a pocket duel')
p.BZPocketLink=nil
hooks.Tick()
check(p.organism.analgesia==.3 and b.organism.analgesia==.8 and not a.organism.analgesia,'owner-only floor preserves medication')
p.organism.analgesia=.1
b.organism.alive=false; b.organism.analgesia=.05
hooks.Tick()
check(p.organism.analgesia==.3 and b.organism.analgesia==.05,'floor maintained only on living organisms')
b.organism.alive=true
if fixture then
    local org={adrenaline=0,shock=60,shock_turn=10,analgesia=0}
    check(BZNativePainCheck(org),'native shock without analgesia')
    org.analgesia=p.organism.analgesia
    check(not BZNativePainCheck(org),'native analgesia raises threshold')
    org.shock=100
    check(BZNativePainCheck(org),'no shock immunity')
end
check(extra.owner==nil and extra.valid,'preexisting melee dropped, not destroyed')
local w=s.gun
check(w.CooldownDeploy==.27 and w.RecoilMul==.4 and w.addSprayMul==.5 and gun.CooldownDeploy==1,'personal multipliers only')
check(s.form==1 and S.Rounds(w)==6 and w.Base=='weapon_revolver357' and w.BZVirtualReserve,'native base, virtual reserve')
check(not s.quick and not hooks.PlayerSwitchWeapon(p,p.held,w) and w.DontEquipInstantly,'inactive by default, no late auto-switch')
p:SelectWeapon(C.class)
check(p.held==w and w:GetDeploy()>now and not w:CanUse(),'manual draw retains native delay')
check(math.abs((w:GetDeploy()-now)-.30)<1e-6,'server draw duration')
now=now+2; w:Step_HolsterDeploy(now)
check(w:CanUse(),'manual draw ready at deadline')
hooks.KeyPress(p,IN_USE); now=now+.03; S.InputTick(s,now)
check(s.quick and p.held~=w and hooks.PlayerSwitchWeapon(p,p.held,w),'E stance blocks manual draw')
now=now+.2; hooks.KeyPress(p,IN_USE); now=now+.03; S.InputTick(s,now)
check(not s.quick and not hooks.PlayerSwitchWeapon(p,p.held,w),'E exits')
local function stance()
    check(not s.quick and S.Use(s,'quick',now) and s.quick and p.held:GetClass()==C.hands,'manual re-arm')
end
stance()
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
a.pos=Vector(-150,0,0)
switch(gun); S.Scan(now)
check(s.quick and p.held~=w and a.hits==0 and not s.assist,'unseen unpointed rear draw does nothing')
a.pos=Vector(150,185,0)
S.Draws(now); check(s.quick and a.hits==0,'already drawn weapon entering screen is not a draw')
switch(food); switch(gun); S.Scan(now)
check(a.hits==1 and a.region==1 and S.Rounds(w)==5,'visible firearm draw at screen edge: one head hit')
a.pos=Vector(150,0,0)
check(not s.quick and p.held:GetClass()==C.hands and not s.assist,'automatic shot without deploying revolver')
switch(weapon(a,'ignored','melee'))
check(a.hits==1,'one reaction only')
for _,kind in ipairs({'knife','axe','grenade'}) do
    stance()
    switch(weapon(a,kind,kind=='grenade' and 'grenade' or 'melee'))
    check(not s.quick and p.held:GetClass()==C.hands,'auto off, holstered '..kind)
end
check(a.hits==4 and w:Clip1()==2 and not s.cd.quick,'consecutive activations without cooldown')
stance()
blocked=true; switch(weapon(a,'blocked_knife','melee')); blocked=false
check(a.hits==4 and s.quick,'wall keeps stance')
BZ.WOU.owners[a]={}; BZ.WOU.BeforeShot=yes
switch(weapon(a,'blocked','melee'))
check(a.hits==4 and w:Clip1()==2 and not s.quick,'WOU refusal after draw')
BZ.WOU.owners={}
stance(); switch(weapon(a,'knife','melee')); stance(); switch(weapon(a,'last','melee')); switch(gun)
check(a.hits==6 and S.Rounds(w)==0 and p.held:GetClass()==C.hands,'empty and holstered')
p:SelectWeapon(C.class); now=now+2; w:Step_HolsterDeploy(now)
check(not S.Use(s,'ricochet',now) and not s.cd.ricochet and s.refusal=='empty drum','reject empty no cooldown')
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
check(S.Rounds(w)==6 and w:Clip1()==6 and s.special==0,'reload without carryover')
check(S.Use(s,'ricochet',now) and s.special==6 and not s.cd.ricochet,'six active no cooldown')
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
for i=1,6 do
    fire()
    check(s.special==6-i and (i==6 and s.cd.ricochet==now+40 or i<6 and not s.cd.ricochet),'last charge cooldown '..i)
end
check(not S.Use(s,'ricochet',now),'no restacking in cooldown')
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
-- A partially used cylinder is refilled in place, including the case
-- where the first chamber is now ordinary and a later chamber is special.
for n=1,6 do
    now=now+41
    for i=1,6-n do fire() end
    check(S.Rounds(w)==n and S.Use(s,'ricochet',now) and s.special==n,'charge '..n)
    local chargedAt=now
    now=now+180
    check(not S.Use(s,'ricochet',now) and s.special==n and (s.cd.ricochet or 0)<chargedAt,'no timeout or stacking')
    if n<6 then
        reload()
        check(S.Rounds(w)==6 and s.special==n,'new rounds plain')
        w:ShiftDrum(n)
        local ordinary=w.normal or 0
        for i=1,6-n do fire() end
        check(w.normal==ordinary+6-n and s.special==n,'spin and fire unmarked first')
    end
    local prev=#shots
    for i=1,n do
        fire()
        check(#shots==prev+i and s.special==n-i,'exact charge order')
    end
    check(s.cd.ricochet==now+40,'last special spent')
    now=now+.2; reload()
    check(s.special==0 and not S.Use(s,'ricochet',now),'refill no charges')
    S.ClearBullets(s)
end
now=now+41
check(S.Use(s,'ricochet',now) and s.special==6,'full drum')
fire(); now=now+.2; reload()
check(s.special==5 and S.Rounds(w)==6 and s.mask==31,'partial reload preserves old only')
stance()
a.held=gun; a.pos=Vector(-11500,0,0); target=p
local savedTrace=gun.GetTrace
local cache={}
gun.cache_trace=cache
gun.GetTrace=function(self,refresh,_,_,skip)
    assert(refresh and skip)
    self.cache_trace={}
    return a:EyePos(),Angle()
end
blocked=true; S.Scan(now); check(p.turns==0 and s.quick,'rear wall')
do
local sent,starts,cancels,which=nil,0,0
local oldStart,oldBool,oldSend,oldEntity=net.Start,net.WriteBool,net.Send,net.WriteEntity
net.Start=function(id) sent=id end
net.WriteBool=function(v)
    if sent=='bz_schultz_assist' then
        if v then starts=starts+1 else cancels=cancels+1 end
    end
end
net.WriteEntity=function(q) if sent=='bz_schultz_assist' then which=q end end
net.Send=function(q) if sent=='bz_schultz_assist' then assert(q==p) end end
local savedDrum,savedMask,savedSpecial,savedCD=table.Copy(w.Drum),s.mask,s.special,s.cd.ricochet
local priorHits=a.hits
blocked=false; S.Scan(now); S.Scan(now)
check(gun.cache_trace==cache,'preserve native shot cache')
gun.GetTrace=savedTrace
check(starts==1 and which==a and S.Rounds(w)==6 and a.hits==priorHits and not s.quick and w:CanUse() and p.held==w and p.turns==1,'sniper instant draw and turn, no automatic shot')
local deadline=s.assist.ends
target=nil; S.Scan(now); target=p; S.Scan(now)
check(starts==1 and s.assist.ends==deadline and not S.Use(s,'quick',now),'no auto re-arm, no extension')
now=now+.649; S.Track(s,now)
check(s.assist.target==a and p.turns==1,'same target until expiry, no extra snap')
now=now+.0011; S.Track(s,now)
check(not s.assist,'assist ends after 0.65')
for i,pos in ipairs({Vector(120,0,0),Vector(0,200,0),Vector(0,-200,0)}) do
    a.pos=pos
    stance(); S.Scan(now)
    check(starts==1+i and not s.quick and s.assist and S.Rounds(w)==6 and a.hits==priorHits and p.turns==1+i,'automatic aim without shot from all angles '..i)
    blocked=i==1; p.organism.otrub=i==2; a.live=i~=3
    S.Track(s,now)
    check(not s.assist and cancels==i,'cancel on occlusion, unconsciousness, death '..i)
    blocked=false; p.organism.otrub=false; a.live=true; now=now+.2
end
net.Start,net.WriteBool,net.Send,net.WriteEntity=oldStart,oldBool,oldSend,oldEntity
-- Restore the pre-test cylinder for unrelated RICOCHET/disarm regressions.
w.Drum=savedDrum; w:SetClip1(S.Count(savedDrum)); s.mask=savedMask; s.special=savedSpecial; s.cd.ricochet=savedCD
S.Sync(s); p.turns=0
end
a.held=weapon(a,'axe','melee'); a.pos=Vector(92,0,0); target=a
stance(); S.Scan(now); check(p.turns==0 and s.quick,'stationary melee')
a.vel=Vector(-90,0,0); S.Scan(now); S.Scan(now)
check(p.turns==1 and w:Clip1()==6 and not s.quick,'closing melee once')
a.vel=Vector(); S.Scan(now)
now=now+120; S.Inventory(s,now)
check(p.held==w and s.special==5,'no idle holster')
local dropped
local pending={}
hg.drop=function(q,item,_,velocity)
    dropped=item
    if not fixture then item.owner=nil; return end
    isentity=IsValid; ishgweapon=yes
    q.GetNWFloat=function() return 0 end; q.LocalEyeAngles=q.EyeAngles
    item.SetOwner=function(self,owner) self.owner=owner end
    local old=timer.Simple
    timer.Simple=function(delay,cb) assert(delay==0); pending[#pending+1]=cb end
    BZNativeDrop(q,item,nil,velocity)
    timer.Simple=old
end
local function release()
    if not fixture then return end
    check(#pending==1,'one hg.drop queued')
    table.remove(pending,1)()
    check(dropped.init and dropped.IsSpawned and not dropped.owner,'native original released')
end
a.held=gun; anatomy=2
blocked=true
check(not S.Use(s,'disarm',now) and not dropped and S.Rounds(w)==6 and not s.cd.disarm,'wall/no cost')
blocked=false
local hits=a.hits
gun.deploy=now+1
check(S.Use(s,'disarm',now) and dropped==gun and S.Rounds(w)==5 and a.hits==hits and s.special==4,'covered hand, visible draw, no torso damage')
release()
now=now+21; anatomy=5
a.held=weapon(a,'knife','melee')
stance()
check(S.Use(s,'disarm',now) and dropped==a.held and a.hits==hits+1 and a.region==5 and S.Rounds(w)==4
    and s.special==3 and not s.quick and p.held==w,'melee disarm from empty hands ends stance')
release()
now=now+21; a.pos=Vector(22000,0,0)
local frag=weapon(a,'grenade','grenade'); a.held=frag
frag.ENT='grenade'; frag.ReadyToThrow=true; frag.SpoonTime=now-2
local thrown=0
local projectile
function frag:Throw(speed,fuse) assert(speed==0 and fuse==self.SpoonTime and not self.ReadyToThrow); thrown=thrown+1 end
if fixture then
    ents={Create=function(cls)
        assert(cls==frag.ENT)
        thrown=thrown+1
        projectile=stubs({valid=true,GetPhysicsObject=function(self) return self end,
            SetVelocity=function(self,v) self.velocity=v end})
        return projectile
    end}
    frag.lastOwner=a; frag.Throw=BZNativeGrenadeThrow; frag.ThrowAdd=noop
    frag.GetEyeTrace=function() return nil,nil,a:GetBoneMatrix(1) end
    frag.GetAngles=Angle; a.IsOnGround=no
end
check(S.Use(s,'disarm',now) and thrown==1 and not frag.valid and S.Rounds(w)==3,'long-range live grenade')
if fixture then
    check(projectile.timer==frag.SpoonTime and projectile.owner==a and projectile.velocity:Length()==0,'native original fuse and attribution')
end
now=now+21; target=nil
local side=person(200); side.pos=Vector(200,145,0); side.held=weapon(side,'axe','melee')
a.pos=Vector(1200,180,0); a.held=weapon(a,'pistol','gun')
local hideCenter=false
physical=function(tr)
    local e=tr.endpos.x>900 and a or side
    return {Entity=not (hideCenter and e==a) and e,HitPos=tr.endpos,HitGroup=5,HitBox=5}
end
check(S.Use(s,'disarm',now) and dropped==a.held,'center outranks distance')
release()
now=now+21; hideCenter=true; a.held=weapon(a,'another','gun')
local lookup=side.LookupBone; side.LookupBone=function() return nil end
check(S.Use(s,'disarm',now) and dropped==side.held,'hidden center skipped, peripheral missing wrist')
release()
side.LookupBone=lookup; physical=nil; side.live=false
check(s.cd.ricochet==now+40 and s.special==0 and S.Rounds(w)==1,'last scripted charge starts cooldown')
now=now+42; reload()
for i=1,3 do fire() end
stance(); check(S.Use(s,'ricochet',now) and s.quick and s.special==3,'charge while in stance')
packets.bz_schultz_cycle(0,p); check(s.choice==2 and s.quick and s.special==3,'cycle keeps effects')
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
interact={valid=true,IsPlayer=no}
hooks.KeyPress(p,IN_USE); now=now+.03; S.InputTick(s,now)
check(not s.bomb,'native door priority')
interact=nil
hooks.KeyPress(p,IN_USE); hooks.PlayerUse(p,{}); now=now+.03; S.InputTick(s,now)
check(not s.bomb,'native PlayerUse priority')
hooks.KeyPress(p,IN_USE); now=now+.03; S.InputTick(s,now)
check(s.quick and s.special==3 and IsValid(s.bomb) and bomb.timer==now and not S.Use(s,'pipe',now),'native bomb and cooldown')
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
packets.bz_schultz_cycle(0,p); check(s.choice==3 and s.quick and s.special==3,'cycle')
p.organism.otrub=true
S.Inventory(s,now)
check(S.owners[p] and not S.Free(p,now) and p.live,'no forced death')
p.organism.otrub=false; p.FakeRagdoll={valid=true}
check(not S.Free(p,now) and S.owners[p],'ragdoll')
do
    local savedMask=s.mask
    local calls=0
    function p:Spawn()
        calls=calls+1
        check(OverrideSpawn and hooks.PlayerSpawn(self)==nil,'allow native FakeUp and remaining handlers')
    end
    p.Health,p.Armor=function() return 100 end,function() return 0 end
    if fixture then BZNativeFakeSpawn(p)
    else OverrideSpawn=true; p:Spawn(); OverrideSpawn=nil end
    p.Spawn,p.Health,p.Armor=nil,nil,nil
    check(calls==1 and not OverrideSpawn and S.owners[p]==s and s.gun==w and w.valid and s.mask==savedMask,
        'hg.FakeUp technical Spawn must not remove FORM I or consume its drum')
end
p.FakeRagdoll=nil
check(not hooks.Fake and not hooks.HG_OnOtrub and not hooks.DoPlayerDeath and not cmds.bz_schultz_setstage,'no lifecycle interception')
local old=S.owners[b]
check(S.Rounds(old.gun)==6 and old.choice==1 and not next(old.cd),'owner isolation')
target=nil; now=now+41
check(S.Use(s,'quick',now) and not s.quick,'exit for manual shot')
p:SelectWeapon(C.class); now=now+2; w:Step_HolsterDeploy(now)
reload(); fire()
local live=shots[#shots]
-- Multiple owners sharing the same potential attacker must not multiply
-- the number of muzzle rays. Simulate a crowded scene, then tear it down.
local group={}
for i=1,6 do
    local actor=person(i*300)
    check(S.Apply(actor) and S.Use(S.owners[actor],'quick',now),'concurrent stance')
    group[#group+1]=actor
end
for i=1,48 do
    local actor=person(-i*100)
    actor.held=weapon(actor,'test','gun')
    group[#group+1]=actor
end
traces=0; S.Scan(now)
check(traces==C.budget,'single scan budget across six active stances')
for _,actor in ipairs(group) do hooks.PlayerDisconnected(actor) end
check(S.owners[p]==s and S.owners[b]==old and not next(s.observed or {}),'no cross-owner reset')
p.live=false
local originalClearBlood=S.ClearBlood
S.ClearBlood=function() error('injected cleanup failure') end
local okDeath,deathErr=pcall(hooks.PlayerDeath,p)
S.ClearBlood=originalClearBlood
check(okDeath,'death cleanup must not interrupt native hook chain: '..tostring(deathErr))
check(live.Removed and not next(s.bullets),'in-flight cleanup')
check(not S.owners[p] and S.owners[b] and not w.valid and not bomb.valid,'ordinary death, separate owner')
p.organism.analgesia=.13; hooks.Tick()
check(p.organism.analgesia==.13,'dead owner no longer maintained')
hooks.PlayerDisconnected(b)
check(not next(S.owners) and S.Apply(a),'disconnect and fresh grant')
do
    local charge={valid=true,Exploded=true,PhysicsCollide=yes,Remove=function() error('fragment task still pending') end}
    S.owners[a].bomb=charge; S.owners[a].metal=no
    check(hooks.PlayerSpawn(a)==nil and not S.owners[a] and not hooks.Tick,'normal spawn cleans interrupted death')
    check(charge.valid and charge.PhysicsCollide==no,'release collision listener without deleting the pending native fragment source')
end
check(S.Apply(a),'grant after regular spawn')
a.organism.analgesia=.7
hooks.ZB_EndRound()
check(a.organism.analgesia==.7,'removal preserves existing medication')
check(not next(S.owners) and not hooks.Tick and cmds.hg_insertbullet==nativeInsert,'cleanup')
-- FINAL FORM I. Test against the same addon instance after round cleanup.
do
local user,enemy=person(0),person(120)
local function fake(actor,x)
    local rag=stubs({valid=true,pos=Vector(x,0,0),IsRagdoll=yes,IsPlayer=no,GetVelocity=actor.GetVelocity,
        vel=Vector(),GetPos=actor.GetPos,GetBoneMatrix=actor.GetBoneMatrix,LookupBone=actor.LookupBone,
        WorldSpaceCenter=actor.WorldSpaceCenter,TranslatePhysBoneToBone=function(_,i) return i end,
        organism=actor.organism,hits=0,DispatchTraceAttack=actor.DispatchTraceAttack})
    actor.FakeRagdoll=rag
    return rag
end
local body=fake(enemy,-120)
enemy.pos=Vector(-5000,0,0)
user.HandsStun=0; enemy.HandsStun=0
check(S.Apply(user),'new round owner')
local u=S.owners[user]
local rev=u.gun
target=nil
physical=function(tr)
    local i=tr.endpos.z>59 and 1 or 5
    return {Entity=body,PhysicsBone=i,Hit=true,HitPos=tr.endpos,HitGroup=0}
end
local headTrace=physical
check(S.Use(u,'quick',now),'arm for prone firearm')
enemy.held=weapon(enemy,'weapon_pistol','gun')
enemy.held.GetTrace=function() return {},body:GetBoneMatrix(1):GetTranslation(),Angle() end
S.Draws(now)
check(u.quick and S.Rounds(rev)==6,'unseen rag firearm draw alone')
body.pos=Vector(120,0,0)
physical=function(tr)
    if tr.start.x==120 then return {Hit=true,HitPos=tr.endpos,Entity=user} end
    return headTrace(tr)
end
check(S.React(u,'instinct',enemy,now) and u.assist.target==enemy and not u.quick and S.Rounds(rev)==6 and body.hits==0,'actual rag muzzle, auto aim without shot')
now=now+.66; S.Track(u,now)
rev:InsertAmmo(); body.hits=0
physical=headTrace
for _,kind in ipairs({'knife','melee','grenade','bomb'}) do
    enemy.held=weapon(enemy,C.hands)
    check(S.Use(u,'quick',now),'arm for rag '..kind)
    local prior=S.Rounds(rev)
    local item=weapon(enemy,'weapon_'..kind,kind)
    if kind=='bomb' then enemy.held=nil; enemy.ActiveWeapon=item else enemy.held=item end
    now=now+.2
    S.Draws(now); S.Draws(now)
    check(not u.quick and S.Rounds(rev)==prior-1 and body.hits==7-prior and user.held:GetClass()==C.hands,'rag head and cost, holstered '..kind)
end
check(S.Use(u,'quick',now),'arm before fall')
local prone=fake(user,260)
S.InputTick(u,now)
check(not u.quick and not u.observed and not S.Use(u,'quick',now),'instant stance cancellation and lock')
user.FakeRagdoll=nil; S.InputTick(u,now)
check(not u.quick,'standing does not rearm')
user.FakeRagdoll=prone
physical=nil
local function press(dt)
    now=now+dt; S.InputTick(u,now); hooks.KeyPress(user,IN_USE)
end
local function cycle()
    now=now+.15; packets.bz_schultz_cycle(0,user)
end
net.ReadBool=yes
packets.bz_schultz_cycle(1,user); check(u.choice==5,'rag wheel up wrap')
net.ReadBool=no
now=now+.2; packets.bz_schultz_cycle(1,user); check(u.choice==1,'rag wheel down wrap')
cycle(); check(u.choice==2,'rag cycle')
press(.2); now=now+.1; S.InputTick(u,now)
check(not u.bomb,'one E or held E')
press(.31); check(not u.bomb,'late E starts a new pair')
cycle(); press(.05); check(u.choice==3 and u.special==0,'choice cancels pending double tap')
user.organism.otrub=true; S.InputTick(u,now)
check(not S.Use(u,'ricochet',now),'unconscious')
user.organism.otrub=false; press(.05)
check(u.special==0,'loss of consciousness clears input')
user.FakeRagdoll=nil; S.InputTick(u,now); user.FakeRagdoll=prone
press(.05); check(u.special==0,'body transition clears input')
press(.16); check(u.special==2 and not u.tap,'two E activate once')
check(not S.Use(u,'six',now) and u.refusal=='conflict' and u.special==2,'six blocks with ricochet')
user.FakeRagdoll=nil; S.InputTick(u,now); user.FakeRagdoll=prone; S.InputTick(u,now)
check(u.special==2,'charges survive fall')
local hand=prone:GetBoneMatrix(5):GetTranslation()
rev.GetTrace=function(_,_,_,_,skip)
    if skip then return hand,Angle() end
    return {},hand,Angle()
end
local start
local hull=util.TraceHull
util.TraceHull=function(q) start=q.start; return hull(q) end
u.choice=2; press(.3); press(.15)
check(u.bomb and u.cd.pipe==now+40 and start:DistToSqr(hand)==0,'pipe from hand with unchanged cooldown')
util.TraceHull=hull
local item=weapon(enemy,'gun','gun')
item.n=4; item.fakeGun={valid=true,Remove=function(self) self.valid=false end}
item.SetFakeGun=function(self,ent) self.fakeGun=ent end
item.RemoveFake=BZNativeRemoveFake or function(self) self.fakeGun=nil end
body.fakeGun=item.fakeGun
body.weldHuy={valid=true,Remove=function(self) self.valid=false end}
enemy.held=item; enemy.ActiveWeapon=item
physical=function(tr)
    if tr.endpos:DistToSqr(tr.start)<1 then return {Hit=false} end
    assert(tr.start.x==260,'no shot from standing body')
    return {Entity=body,PhysicsBone=5,Hit=true,HitPos=tr.endpos,HitGroup=0}
end
check(S.Use(u,'disarm',now,enemy) and dropped==item and not item.fakeGun and not IsValid(body.weldHuy) and not IsValid(body.fakeGun)
    and enemy.ActiveWeapon~=item and body.hits==5 and u.special==1,'one disarm from rag into rag')
release()
check(item.valid and item.n==4 and not item.owner,'item state and identity retained')
hooks.PlayerDroppedWeapon(enemy,item)
item.owner=enemy
S.ShotTick(u,now+.11)
check(item.owner==enemy and not u.kick,'repickup is not dropped again')
item.owner=nil
local armedGrenade=weapon(enemy,'weapon_grenade','grenade')
armedGrenade.ENT='grenade'; armedGrenade.ReadyToThrow=true; armedGrenade.SpoonTime=now+18
enemy.held=armedGrenade
local thrownOnce=0
function armedGrenade:Throw(v,t)
    assert(v==0 and t==self.SpoonTime and not self.ReadyToThrow)
    thrownOnce=thrownOnce+1
end
local observer=person(0)
check(S.Apply(observer),'extra standing owner for grenade test')
local watcher=S.owners[observer]
physical=function(tr) return {Hit=true,HitPos=tr.endpos,Entity=body,PhysicsBone=5,HitGroup=0} end
check(S.Use(watcher,'disarm',now,enemy) and thrownOnce==1 and not armedGrenade.valid,'one live grenade and original fuse from rag')
S.Remove(observer)
physical=nil; target=nil
user:SelectWeapon(C.class); now=now+2; rev:Step_HolsterDeploy(now)
local emitted=0
rev.EmitShoot=function() emitted=emitted+1 end
base.Shoot=BZNativeDrumShot or function(self)
    if self.Drum[1]~=1 then return false end
    self.Drum[1]=-1; self:ShiftDrum(1); self:PrimaryShoot(); self:PrimaryShootPost()
end
base.PrimaryShoot=native.PrimaryShoot or function(self)
    self:EmitShoot(); self:FireBullet(); self:TakePrimaryAmmo(1)
end
user.KeyDown=function(_,key) return key==IN_ATTACK end
rev:Shoot()
check(u.special==0 and rev:Clip1()==0 and shots[#shots].Src.x==260,'ordinary rag ricochet')
now=now+41
for n=0,5 do
    for i=1,6 do rev.Drum[i]=i<=n and 1 or 0 end
    rev:SetClip1(n)
    check(not S.Use(u,'six',now) and u.refusal=='full drum' and not u.cd.six and rev:Clip1()==n,'short drum '..n)
end
rev:InsertAmmo()
user.organism.rarmamputated=true
check(not S.Use(u,'six',now) and not S.Use(u,'ricochet',now),'missing limb')
user.organism.rarmamputated=nil
check(not S.Use(u,'six',now) and not u.six and not u.cd.six,'missing B32 fails closed')
local ptrd=BZPtrd or {Primary={Ammo=C.sixAmmo,Spread=0,Damage=320,Force=320},NumBullet=1}
local registered=BZPtrs
weapons.GetStored=function(id)
    if id=='weapon_ptrs' then return registered end
    if id=='weapon_ptrd' then return ptrd end
    return base
end
rev.GetTable=function(self) return self end
rev.GetWeaponEntity=rev.GetTable
rev.GetMuzzleAtt=yes
rev.PostFireBullet=function() error('revolver SlipWeapon in B32') end
rev.ShockMultiplier=3
local watch={}
timer.Create=function(id,_,_,fn) if id=='BZ.Schultz.Six' then watch[id]=fn end end
timer.Remove=function(id) watch[id]=nil end
local ammo=BZNativeB32 or {Damage=550,Force=100,Speed=1000,Penetration=270.2,Mass=64,Diameter=14.5}
hg.ammotypeshuy[C.sixAmmo]={BulletSettings=ammo}
game.GetAmmoID=function(name) return name==C.sixAmmo and 6 or 5 end
game.GetAmmoName=function(id) return id==6 and C.sixAmmo or C.ammo end
-- This branch tests dispatch accounting, not penetration. The separate
-- geometry replay below runs the extracted Z-City functions end to end.
local dispatched={}
local testSpread=.0125
local function dispatch(self,b)
    -- Same access order as an external listener indexing spread before
    -- native FireLuaBullets has normalized the scalar.
    local spread=b.Spread
    if type(testSpread)=='number' then
        check(spread.x==testSpread and spread[2]==testSpread and spread.z==0,'scalar spread before external listener')
    else check(spread==testSpread and spread.y==.025,'preserve asymmetric cone') end
    hooks.EntityFireBullets(self,b)
    self.bullet=b
    dispatched[#dispatched+1]=b
    hooks.PostEntityFireBullets(self,{Trace={Entity={},Hit=false},AmmoType=b.AmmoType,Attacker=user})
end
rev.FireLuaBullets=dispatch
base.PostFireBullet=noop
base.FireBullet=function(self)
    assert(self.Primary.Ammo==C.sixAmmo and not self.UsePhysBullets and self.NumBullet==1)
    self:FireLuaBullets({Attacker=user,Inflictor=self,AmmoType=self.Primary.Ammo,Spread=testSpread,penetrated=0})
    self:PostFireBullet()
end
u.choice=5; press(.1); press(.2)
check(u.six and not u.cd.six and rev:GetNWBool('BZ.S.Six'),'charged without cooldown')
cycle(); check(u.choice==1 and u.six and not u.tap,'wrap five slots')
check(not S.Use(u,'ricochet',now) and u.refusal=='conflict' and u.six and u.special==0,'exclusive ammo')
user.FakeRagdoll=nil; S.InputTick(u,now)
check(not S.Use(u,'disarm',now) and not S.Use(u,'quick',now) and not S.Use(u,'six',now),'precise shots blocked')
rev:ShiftDrum(3)
user:SelectWeapon(C.hands); user.FakeRagdoll=prone; S.InputTick(u,now)
check(u.six and rev:Clip1()==6,'survives holster, spin, fall')
user:SelectWeapon(C.class); now=now+3; rev:Step_HolsterDeploy(now)
blocked=true; rev:Shoot(); blocked=false
check(u.six and not u.cd.six and rev:Clip1()==6,'obstructed before commitment')
local previous,oldSounds=#shots,emitted
local impulse,stun,velocity,reports,spread=0,0,0,0,0
local root={valid=true,SetVelocity=function(_,v) assert(v.x==-2000); velocity=velocity+1 end}
prone.GetPhysicsObjectNum=function(_,bone) assert(bone==0); return root end
hg.AddForceRag=function(q,b,v,t) assert(q==user and (b==0 or b==2) and v.x==-10000 and t==.5); impulse=impulse+1 end
hg.LightStunPlayer=function(q,t) assert(q==user and t==1); q.FakeRagdoll=prone; stun=stun+1 end
local msg
net.Start=function(id) msg=id end
net.Broadcast=function() assert(msg=='bz_schultz_six'); reports=reports+1 end

local ordinary=rev.Primary
base.PrimarySpread=function(g)
    assert(g.Primary.Ammo==C.sixAmmo and g.Primary.Force==320 and g.RecoilMul==.8 and g.addSprayMul==1)
    g.Primary.Force2=100; spread=spread+1
end
rev.FireLuaBullets=noop
rev:Shoot()
check(S.Rounds(rev)==6 and u.six and not u.cd.six and reports==0 and not next(watch),'abort before dispatch restores native rotation')
do
    local oldError,called,post=ErrorNoHalt,false,rev.PostFireBullet
    ErrorNoHalt=function(msg) called=msg:find('simulated pre-dispatch failure',1,true)~=nil end
    rev.FireLuaBullets=function() error('simulated pre-dispatch failure') end
    now=now+1
    rev:Shoot()
    ErrorNoHalt=oldError
    check(called and rev.Primary==ordinary and rev.PostFireBullet==post and not rev.NumBullet and not rev.bullet,
        'error path restores the ordinary SWEP')
    check(u.six and rev:Clip1()==6 and S.Rounds(rev)==6 and not u.cd.six and reports==0 and not next(watch),
        'no cost, effect, retry or observer left by failed dispatch')
end
rev.FireLuaBullets=dispatch
now=now+1
check(rev:Shoot()==false and #dispatched==0 and reports==0,'no retry while held after exception')
hooks.StartCommand(user,{KeyDown=no,RemoveKey=noop})
check(rev:Shoot()==false,'bypass native .357 replication')
check(#shots==previous and #dispatched==1 and emitted==oldSounds and reports==1 and not rev.normal,'one native dispatch and one report')
check(dispatched[1].ShockMultiplier==1 and rev.ShockMultiplier==3,'no inherited revolver shock on B32')
check(S.Rounds(rev)==0 and rev:Clip1()==0 and u.cd.six==now+30 and not u.six and not rev:GetNWBool('BZ.S.Six'),'exact cost and cooldown')
for _,v in ipairs(rev.Drum) do check(v==-1,'all six chambers spent') end
check(u.drum=='-1,-1,-1,-1,-1,-1','HUD spent')
check(velocity==1 and stun==0 and impulse==0 and spread==1,'prone backlash once, no extra stun')
check(rev.Primary==ordinary and not ordinary.Force2 and ordinary.Ammo==C.ammo and rev.RecoilMul==.4 and rev.addSprayMul==.5,'no profile leak')
check(not rev.bullet and not rev.NumBullet and not rev.UsePhysBullets,'no temporary bullet or flags')
local blasts,protected,managed=0,false,false
local door={valid=true,GetClass=function() return 'prop_door_rotating' end,GetName=function() return '' end,
    IsSolid=yes,GetNoDraw=no,GetInternalVariable=no,GetModel=function() return 'door.mdl' end,GetParent=no,GetOwner=no}
function hgIsDoor(q) return q==door end
function hgBlastThatDoor(q,v) assert(q==door and v.x>0); blasts=blasts+1 end
BZ.Doors={Manages=function() return managed end}
BZ.Mandom={IsProtected=no}
hook.Run=function(id,q) assert(id=='hg_CanDestroyDoor' and q==door); return not protected end
util.IsValidProp=yes
plugin.SurfaceHardness={}; plugin.DefaultSurfaceHardness=.5; plugin.FirstPenetrationMul=.006
util.SharedRandom=function() return 0 end
local function contact()
    local tr={Entity=door,Fraction=.1,MatType=1,HitPos=Vector(15),HitNormal=Vector(-1),Normal=Vector(1)}
    S.SixDoor(user,tr,tr.Normal)
end
protected=true; contact()
protected=false; managed=true; contact()
managed=false
check(blasts==0,'native door veto and managed doors excluded')
door.GetInternalVariable=yes; contact()
door.GetInternalVariable=function(_,name) if name=='m_takedamage' then return 0 end end; contact()
door.GetInternalVariable=no; door.GetName=function() return 'scripted' end; contact()
check(blasts==3,'accept Z-City approved named, locked and zero-takedamage doors')
door.GetName=function() return '' end; contact()
check(blasts==4,'one allowed door')
now=now+1; watch['BZ.Schultz.Six']()
check(not next(watch) and not hooks.PostEntityFireBullets,'observer expires')
rev:InsertAmmo()
check(not S.Use(u,'six',now) and S.Rounds(rev)==6,'reload cannot reset cooldown')
now=now+31
user.FakeRagdoll=nil; S.InputTick(u,now)
check(S.Use(u,'six',now),'standing charge after cooldown')
testSpread=Vector(.0125,.025,.002)
rev:Shoot()
check(velocity==2 and stun==1 and impulse==2 and reports==2 and spread==2 and user.FakeRagdoll==prone,'standing backlash resolves new rag once')
check(#shots==previous and #dispatched==2 and emitted==oldSounds and S.Rounds(rev)==0,'no duplicate or ordinary round')
if fixture then
    dofile('tests/fixtures/schultz_b32.lua')({
        rev=rev,p=user,s=u,base=base,plugin=plugin,check=check,door=door,hooks=hooks,watch=watch,
        ordinary=ordinary,blastCount=function() return blasts end,
        tick=function(dt) now=now+dt end,setTrace=function(fn) physical=fn end,
        mount=function(ref) registered=ref end
    })
    physical=nil
end
net.Start=noop; net.Broadcast=noop
S.Remove(user)
check(not next(watch) and not hooks.PostEntityFireBullets and not next(u.bullets),'in-flight six cleanup')
end
do
local hunter,second,q=person(3001),person(3002),person(3003)
check(S.Apply(hunter) and S.Apply(second),'blood owners')
local one,two=S.owners[hunter],S.owners[second]
local previousStart,previousSend=net.Start,net.Send
local recipient,channel={},nil
net.Start=function(id) channel=id end
net.Send=function(who)
    if channel=='bz_schultz_blood' then recipient[who]=(recipient[who] or 0)+1 end
end
BZ.Damage={IsReplaying=no}
BZ.Mirror={IsRedirecting=no}
local function wound(p,amount)
    local d={GetAttacker=function() return p end,GetDamage=function() return amount end}
    hooks.HomigradDamage(q,d,5,q,amount/100)
end
q.EntIndex=function() return 7 end
q.organism.analgesiaAdd=0; q.organism.skull=0; q.organism.wounds={}
q.injectedinto={}; q.bandaged_limbs={}
timer.Create=noop
local function medicine(class,method)
    local med=weapon(q,class)
    med.GetTable=function(self) return self end
    med.Category='ZCity Medicine'
    med.modeValues={1,1,1,1,1}
    med.Heal=method or function(self,patient)
        if patient.organism.treat then self.modeValues[1]=self.modeValues[1]-.1; return true end
    end
    med.SpawnGarbage=noop
    hooks.PlayerSwitchWeapon(q,q.held,med)
    q.held=med
    return med
end
local bandage=medicine('weapon_bandage_sh',BZNativeWrap)
bandage.Bandage=BZNativeBandage
local original=bandage.Heal
wound(hunter,0); wound(q,40)
check(S.BloodCount(one)==0 and bandage.Heal==original,'zero/self damage ignored')
wound(hunter,30); wound(hunter,14)
check(S.BloodCount(one)==1 and S.BloodCount(two)==0,'individual nonstacking mark')
bandage:Heal(q)
check(S.BloodCount(one)==1 and not next(recipient),'no effect keeps mark')
q.organism.wounds={{1,0,0,'Head'}}; q.organism.bleed=1; q.organism.treat=true
bandage:Heal(q)
check(recipient[hunter]==1 and not recipient[second] and not recipient[q] and bandage.Heal==original,'first real treatment only, wrapper restored')
local pvs=0
hunter.TestPVS=no; AddOriginToPVS=function() pvs=pvs+1 end
hooks.SetupPlayerVisibility(second); hooks.SetupPlayerVisibility(hunter)
check(pvs==1,'temporary PVS restricted to owner')
now=now+.5; hooks.SetupPlayerVisibility(hunter)
check(not hooks.SetupPlayerVisibility and pvs==1,'PVS cleanup at 0.5s')
q.organism.wounds={{1,0,0,'Arm'}}; bandage.modeValues[1]=1; bandage:Heal(q)
check(recipient[hunter]==1 and not next(q.organism.wounds) or recipient[hunter]==1 and not fixture,'no reveal without new wound')
wound(hunter,10); wound(second,20)
local medkit=medicine('weapon_medkit_sh',BZNativeMedkit)
medkit.mode=2
medkit:Heal(q)
check(recipient[hunter]==2 and recipient[second]==1 and S.BloodCount(two)==0,'two independent recipients')
wound(hunter,10)
local pills=medicine('weapon_painkillers',BZNativePills)
pills:Heal(q)
check(recipient[hunter]==3 and recipient[second]==1,'new wound no cooldown')
local inj=medicine('weapon_morphine',BZNativeInjection)
wound(hunter,10); inj:Heal(q)
check(recipient[hunter]==4,'partial dose')
local turn=medicine('weapon_tourniquet',BZNativeTourniquet)
wound(hunter,10); turn.Tourniquet=no; q.organism.treat=false
turn:Heal(q); check(S.BloodCount(one)==1,'unsuccessful tourniquet')
turn.Tourniquet=yes; q.organism.treat=true
turn:Heal(q); check(recipient[hunter]==5,'successful tourniquet')
q.KeyDown=function(_,key) return key==IN_ATTACK end
hg.organism={bloodtypes={['o-']={['o-']=true}}}
q.organism.pulse=70
local bag=medicine('weapon_bloodbag')
bag.GetNetVar=function() return 1 end
bag.Think=BZNativeTransfusion or function(self)
    if q.organism.blood<5200 then
        q.organism.blood=q.organism.blood+1
        self.modeValues[1]=self.modeValues[1]-.01
    end
end
bag.SetHold=noop; bag.SetHasBlood=noop; bag.SetBodygroup=noop; bag.sndcd=0
wound(hunter,12); q.organism.blood=5200; bag:Think()
check(recipient[hunter]==5 and S.BloodCount(one)==1,'no transfer, no reveal')
q.organism.blood=4000; bag:Think(); bag:Think()
check(recipient[hunter]==6 and S.BloodCount(one)==0 and q.organism.blood>4000,'first successful transfusion tick only')
wound(hunter,7); wound(second,9)
hooks.PlayerDeath(hunter)
check(S.BloodCount(one)==0 and S.BloodCount(two)==1,'death clears only own marks')
hooks.PlayerDisconnected(q)
check(S.BloodCount(two)==0 and not hooks.SetupPlayerVisibility,'disconnect clears target')
wound(second,11); check(S.BloodCount(two)==1,'mark before round cleanup')
hooks.ZB_EndRound()
check(S.BloodCount(two)==0 and not next(S.owners) and not hooks.Tick,'round cleanup')
net.Start,net.Send=previousStart,previousSend
end
print('SCHULTZ FORM I checks',count,fixture and '(Z-City Deploy, revolver, reload, drop, Throw, Arm, PhysBullet and medical methods / mocked engine)' or '(mock)')
if os.getenv('BZ_FORM_I_ONLY')=='1' then return end
dofile('tests/fixtures/revenant.lua')({
    nativeCreate=fixture and plugin.CreateBullet,
    person=person,weapon=weapon,base=base,packets=packets,commands=cmds,original=nativeInsert,
    tick=function(dt) now=now+dt end
})
