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
CONTENTS_SLIME=16; CONTENTS_WATER=32
bit={band=function(a,b) return a&b end,bor=function(a,b) return a|b end,lshift=function(a,b) return a<<b end}
local function stubs(t) return setmetatable(t or {},{__index=function() return noop end}) end
local hooks,cmds,shots,players={},{},{},{}
hook={Add=function(k,_,fn) hooks[k]=fn end,Remove=function(k) hooks[k]=nil end}
concommand={Add=function(k,fn) cmds[k]=fn end,GetTable=function() return cmds end}
file={Exists=no}; net=stubs(); sound=stubs()
function EffectData() return stubs() end
player={GetAll=function() return players end}
engine={TickCount=function() return math.floor(now*100) end}
local target,blocked
util=stubs({IsInWorld=yes,PointContents=function() return 0 end,NetworkStringToID=function() return 0 end,
    TraceLine=function(tr) return {Hit=blocked or target~=nil,Entity=not blocked and target,HitPos=tr.endpos,Fraction=1} end,
    TraceHull=function(q)
        local floor=q.endpos.z<q.start.z-24
        return {Hit=blocked or floor,HitWorld=floor,HitPos=q.endpos,HitNormal=Vector(0,0,1)}
    end})
local base={Primary={Ammo='.38 Special',Sound={'shot.wav'},Damage=40,Force=30,Wait=.2,Next=0}}
weapons={GetStored=function() return base end,Get=function() return base end}
BZ.Body=function(p) return rawget(p,'FakeRagdoll') or p end
BZ.PlayerOfBody=function(e) if IsValid(e) and e:IsPlayer() then return e end end
BZ.WOU={Forced=no,FateLocked=no}
BZ.Puppet={IsBusy=no,IsControlling=no}
BZ.Evade={IsCaptured=no}
BZ.Damage={Acquire=yes,Release=noop}
BZ.SetAnomalyActive=noop
local function originalFake(p)
    p.FakeRagdoll={valid=true}
    hooks.Fake(p,p.FakeRagdoll)
end
cmds.fake=function(p) hg.Fake(p) end
local nativeFake=originalFake
hg={Fake=nativeFake,OverrideSpawn=noop,RenewInv=noop,BreakNeck=function(p) p:Kill() end,
    ammotypeshuy={['.38 Special']={BulletSettings={Damage=40}}},
    PhysBullet={CreateBullet=function(b) shots[#shots+1]=b end},
    organism={module={pulse={[2]=noop}},list={},Clear=function(o) o.otrub=false; o.blood=5000; o.canmove=true end}}
local fixture=os.getenv('BZ_ZCITY_FIXTURE')
SWEP={}
if fixture then dofile(fixture) end
local native=SWEP
SWEP={}
include('weapons/weapon_bz_schultz/shared.lua')
include('bizarre/sh_schultz.lua')
include('bizarre/sv_schultz.lua')
local S=BZ.Schultz
local C=S.C
local function weapon(p,class)
    local w={valid=true,owner=p,Primary=table.Copy(base.Primary),nw={},shot2=0,ishgweapon=class~=C.hands,
        CanUse=yes,CanPrimaryAttack=yes,KeyDown=no,SetNextPrimaryFire=noop,SetLastShootTime=noop,GetOwner=function(self) return self.owner end,
        GetClass=function() return class end,SetClip1=function(self,n) self.n=n end,Clip1=function(self) return self.n end,
        SendDrum=noop,SetNWString=noop,SetNWInt=noop,GetNWInt=function() return 0 end,SetNWFloat=noop,
        SetNWBool=function(self,k,v) self.nw[k]=v end,GetNWBool=function(self,k) return self.nw[k] end,
        GetTrace=function() return {},p:EyePos(),Angle() end,
        Remove=function(self) self.valid=false end,EmitShoot=noop,PrimarySpread=noop,PrimaryShootPost=noop,
        TakePrimaryAmmo=function(self,n) self.n=self.n-n end,FireBullet=SWEP.FireBullet,
        ShiftDrum=BZNativeShift or function(self) table.insert(self.Drum,table.remove(self.Drum,1)) end}
    return w
end
local function person(x)
    local p=stubs({valid=true,live=true,hp=100,pos=Vector(x,0,0),inv={},IsBot=yes,IsPlayer=yes,InVehicle=no,
        OnGround=yes,GetModel=function() return 'model' end,Team=function() return 1 end,
        GetForward=function() return Vector(1,0,0) end,GetRight=function() return Vector(0,1,0) end,
        EyeAngles=function() return Angle() end,GetVelocity=function() return Vector() end,
        GetAimVector=function() return Vector(1,0,0) end,GetNWFloat=function() return 0 end,
        GetMaxHealth=function() return 100 end,GetEyeTrace=function() return {HitPos=Vector(1000,0,60)} end})
    p.organism={owner=p,alive=true,blood=5000}
    function p:Alive() return self.live end
    function p:GetPos() return self.pos end
    function p:SetPos(v) self.pos=v end
    function p:EyePos() return self.pos+Vector(0,0,60) end
    function p:WorldSpaceCenter() return self.pos+Vector(0,0,40) end
    function p:SetEyeAngles(v) self.view=v end
    function p:GetActiveWeapon() return self.held end
    function p:GetWeapon(k) return self.inv[k] end
    function p:HasWeapon(k) return IsValid(self.inv[k]) end
    function p:Give(k) self.inv[k]=weapon(self,k); hooks.WeaponEquip(self.inv[k],self); return self.inv[k] end
    function p:SelectWeapon(k) self.held=self.inv[k] end
    function p:Health() return self.hp end
    function p:SetHealth(n) self.hp=n end
    function p:Spawn() self.live=true; self.spawns=(tonumber(self.spawns) or 0)+1 end
    function p:Kill()
        self.live=false
        hooks.DoPlayerDeath(self,self)
        self.rag=stubs({valid=true,inventory={Weapons=self.inv},WorldSpaceCenter=function() return self.pos end})
        hooks.ItemsTransfered(self,self.rag); hooks.PostPostPlayerDeath(self,self.rag)
        self.inv={}; hooks.PlayerDeath(self,nil,self)
    end
    function p:UserID() return x end
    p.FakeRagdoll=false
    p.held=weapon(p,C.hands)
    players[#players+1]=p
    return p
end
local p,a,b=person(0),person(150),person(-200)
function b:GetAimVector() return Vector(-1,0,0) end
check(S.Apply(p) and S.Apply(b),'two independent owners')
local s=S.owners[p]
check(s.stage==1 and S.Rounds(s.gun)==6 and not S.Apply(p),'grant once')
local med=weapon(p,'medicine'); med.Heal=yes
local food=weapon(p,'food'); food.Food=true
check(not S.Combat(med) and not S.Combat(food) and not S.Combat(p.held),'utilities')
check(hooks.PlayerCanPickupWeapon(p,weapon(p,'gun'))==false and hooks.PlayerCanPickupWeapon(a,s.gun)==false,'loadout')
local gun=weapon(a,'gun')
a.held=gun; S.observed[a]=gun; S.Scan(now)
check(#shots==0,'already armed')
a.held=weapon(a,C.hands); S.Scan(now)
a.held=gun; S.Scan(now)
check(#shots==1 and S.Rounds(s.gun)==5 and s.cd.quick==130,'quick draw spends exactly one')
local old=s.gun
local quickCD=s.cd.quick
s.cd.quick=0; s.busy=nil; p:SelectWeapon(C.hands)
BZ.WOU.owners={[a]={}}
BZ.WOU.BeforeShot=function(q,w,t,armed,dir,confirmed) return q==p and w==old and confirmed==a end
check(S.React(s,'quick',a,now) and #shots==1 and S.Rounds(old)==5,'WOU refusal takes priority')
BZ.WOU.owners={}; s.cd.quick=quickCD
old.owner=nil; S.Inventory(s)
check(not IsValid(old) and S.Rounds(s.gun)==5,'no refill after forced drop')
cmds.fake(p)
check(not s.pending,'voluntary fake')
p.FakeRagdoll=false; hooks['Fake Up'](p)
hg.Fake(p)
hooks.HG_OnOtrub(p)
check(s.pending and not S.Loss(s,'duplicate'),'single pending transition')
local function rebirth(stage)
    S.LifeTick(s,now)
    check(not p:Alive() and s.dead,'corpse produced')
    now=now+.04; S.LifeTick(s,now)
    check(s.stage==stage and p:Alive() and p.organism.blood==5000 and not p.rag.inventory.Weapons[C.class],'stage '..stage)
end
rebirth(2)
check(s.cd.quick==130 and S.Rounds(s.gun)==5 and S.owners[b].stage==1,'cooldown and ammo persist')
p.pos=Vector(); a.pos=Vector(-500,0,0); target=p
blocked=true; S.Scan(now); check(not s.cd.swap,'wall')
blocked=false; S.Scan(now)
check(s.cd.swap==now+25 and a.pos.x==0 and p.pos.x==-500 and not s.cd.instinct,'rear swap')
target=nil
s.attacker=a; s.hitAt=now; p.organism.blood=100; p.organism.needotrub=true; p.organism.canmovehead=false
hooks.HG_OnOtrub(p); rebirth(3)
S.LifeTick(s,now)
check(not s.pending and not p.organism.needotrub and p.organism.canmovehead,'no stale loss on new body')
check(s.marks[a] and S.Rounds(s.gun)==4,'vendetta and death round')
now=now+.4; S.TriggerTick(now); S.TriggerTick(now)
check(#shots==2 and shots[2].Shooter==p.rag and shots[2].DieOnHit and s.triggers==1,'exactly one old body shot')
p.pos=Vector(); a.pos=Vector(9000,0,0); target=p
S.Scan(now)
check(s.cd.instinct==now+12 and #shots==2,'sniper turn')
local vel=S.Bounce(Vector(40,0,-200),Vector(0,0,1),Vector(0,200,0))
check(vel.z>0 and vel.y>0 and vel:Length()<204,'bounce bounded')
now=now+1; target=nil
local bomb,changes
ents={Create=function(class)
    assert(class=='ent_hg_grenade_pipebomb')
    changes=0
    local phys={valid=true,SetVelocity=function() changes=changes+1 end}
    bomb=stubs({Exploded=false,valid=true,GetPhysicsObject=function() return phys end,AddCallback=function(_,_,f) bomb.hit=f; return 1 end})
    return bomb
end}
check(S.Use(s,'pipe',now) and not S.Use(s,'pipe',now),'one pipe')
S.ActivesTick(s,now); check(changes==1,'no steering')
bomb.hit(bomb,{Speed=200,OurOldVelocity=Vector(0,0,-200),HitNormal=Vector(0,0,1),HitPos=Vector()})
S.ActivesTick(s,now); S.ActivesTick(s,now); check(changes==2,'one correction per collision')
bomb.valid=false
S.Loss(s,'test'); rebirth(4)
local drop
hg.drop=function(q,w) drop=w end
target=a
check(S.Use(s,'disarm',now),'arm disarm')
if fixture then
    s.gun.PrimaryShoot=native.PrimaryShoot
    BZNativeDrumShot(s.gun)
else
    assert(S.Spend(s.gun)); s.gun:FireBullet()
end
check(drop==gun and not s.disarm and S.Rounds(s.gun)==3 and #shots==2,'disarm without second hit')
target=nil; S.Loss(s,'test'); rebirth(5)
check(S.Use(s,'curtain',now),'curtain')
for i=1,3 do S.ActivesTick(s,now); now=now+.34 end
check(s.volley.ready and #s.volley.points==3 and S.Rounds(s.gun)==0,'three frozen rounds')
local fixed=s.volley.points[1]
p.pos=Vector(50,0,0)
local button=0
local cmd={KeyDown=function(_,key) return key==button end,RemoveKey=noop,GetViewAngles=function() return Angle() end}
S.Commands(s,cmd); button=IN_ATTACK; S.Commands(s,cmd); S.Commands(s,cmd)
check(#s.volley.goals==1,'edge only')
button=IN_ATTACK2; S.Commands(s,cmd); S.ActivesTick(s,now)
check(#shots==5 and shots[3].Src==fixed and not s.volley and not S.Use(s,'curtain',now),'early volley')
S.Loss(s,'test'); rebirth(6)
p.organism.blood=300
p.organism.needotrub=true
hg.organism.module.pulse[2](p,p.organism,.1)
local deadline=s.final
check(deadline==now+6 and p.organism.blood==300,'last stand without healing')
S.LifeTick(s,now); S.Spend(s.gun); hg.BreakNeck(p)
now=deadline-.01; S.LifeTick(s,now)
check(s.final==deadline and p:Alive() and S.Rounds(s.gun)==5,'deadline and once-only refill')
now=deadline; S.LifeTick(s,now); now=now+.03; S.LifeTick(s,now)
check(not p:Alive() and not S.owners[p] and p.spawns==5 and S.owners[b],'no seventh life')
local other=S.owners[b]; other.stage=5
check(S.Use(other,'curtain',now),'other volley')
S.ActivesTick(other,now); S.Loss(other,'cancel')
check(not other.volley and #shots==5,'death cancels pending volley')
hooks.ZB_EndRound()
check(not next(S.owners) and not next(S.corpses) and not hooks.Tick and hg.Fake==nativeFake,'cleanup')
-- Direct engine damage reaches the native hook first. Final stage then prevents
-- engine death, without erasing blood loss or granting another respawn.
b.live=true; b.FakeRagdoll=false
check(S.Apply(b),'grant after round')
local final=S.owners[b]
final.stage=6
local d={GetAttacker=function() return a end,GetDamage=function() return 500 end,
    IsDamageType=no,IsBulletDamage=yes,SetDamage=function(self,n) self.result=n end}
S.Damage(function(q) q.organism.blood=1600 end,b,d)
check(d.result==0 and final.final==now+6 and b.organism.blood==1600 and final.killer==a,'engine lethal')
S.LifeTick(final,now)
b.organism.blood=5000
now=now+6
S.LifeTick(final,now); now=now+.04; S.LifeTick(final,now)
check(not b.live and not S.owners[b],'treatment cannot cancel expiration')
now=now+1; S.TriggerTick(now)
check(#shots==6 and shots[6].Shooter==b.rag,'final trigger survives state removal')
hooks.ZB_EndRound()
check(not next(S.owners) and not next(S.corpses) and not hooks.Tick and hg.Fake==nativeFake,'cleanup')
print('SCHULTZ checks',count,fixture and '(native revolver source, mocked engine)' or '(mock)')
