-- Actual BZR router / state / server modules and SWEP. Source entities,
-- client calls, time, native damage and ragdoll creation are simulated.
SERVER=true; CLIENT=false; BZ={}
local time,checks=10,0
local function check(ok,why) checks=checks+1; assert(ok,why) end
local function equal(a,b) check(math.abs(a-b)<1e-6,tostring(a)..' vs '..tostring(b)) end
local function noop() end
local function no() return false end
function CurTime() return time end
function IsValid(e) return type(e)=='table' and e.valid==true end
function isfunction(f) return type(f)=='function' end
function isnumber(n) return type(n)=='number' end
function ErrorNoHalt(why) error(why) end
engine={TickCount=function() return math.floor(time*66) end}
bit={bor=function(...) local n=0; for _,v in ipairs({...}) do n=n|v end; return n end}
for i,k in ipairs({'FALL','CRUSH','DROWN','DROWNRECOVER','POISON','NERVEGAS','RADIATION','DISSOLVE','ACID','BLAST','BLAST_SURFACE','BULLET','BUCKSHOT','AIRBOAT','CLUB','SLASH','BURN','SHOCK','GENERIC'}) do _G['DMG_'..k]=1<<i end
IN_ATTACK=1; IN_ATTACK2=2
local V={}
V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V:LengthSqr() return self.x*self.x+self.y*self.y+self.z*self.z end
function V:DistToSqr(b) return (self-b):LengthSqr() end
function V:GetNormalized() return self*(1/math.max(.001,math.sqrt(self:LengthSqr()))) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__mul(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
vector_origin=Vector(); vector_up=Vector(0,0,1)
local hooks,timers,commands,messages={},{},{},{}
hook={Add=function(ev,k,fn) hooks[ev]=hooks[ev] or {}; hooks[ev][k]=fn end,
    Remove=function(ev,k) if hooks[ev] then hooks[ev][k]=nil end end,GetTable=function() return hooks end}
timer={Create=function(id,d,n,fn) timers[id]=fn end,Remove=function(id) timers[id]=nil end,Exists=function(id) return timers[id]~=nil end}
concommand={Add=function(n,f) commands[n]=f end}
util={AddNetworkString=noop}
local netid
local function finish() messages[netid]=(messages[netid] or 0)+1;netid=nil end
net={Start=function(k) assert(not netid);netid=k end,WriteUInt=noop,WriteFloat=noop,WriteInt=noop,WriteVector=noop,WriteBool=noop,Send=finish,SendPVS=finish}
local ammo={[1]='.357 Magnum',[2]='14.5x114mm B32',[3]='Metal Debris',[4]='12/70 Slug',[5]='9x19 mm Parabellum',[6]='12/70 beanbag'}
game={GetAmmoName=function(n) return ammo[n] end}
function include(n) return dofile('lua/'..n) end
AddCSLuaFile=noop
local function fire(ev,...)
    if hooks[ev] and hooks[ev]['BZ.Inverse'] then return hooks[ev]['BZ.Inverse'](...) end
end
local function weapon(c,load,p)
    return {valid=true,owner=p,Primary={Ammo=load},IsWeapon=function() return true end,IsPlayer=no,IsNPC=no,IsRagdoll=no,
        GetClass=function() return c end,GetOwner=function(w) return w.owner end, Remove=function(w) w.valid=false end}
end
local players={}
function Player(uid) return players[uid] end
local function player(uid)
    local p={valid=true,alive=true,UserID=function() return uid end,IsAdmin=function() return uid==1 end,
        IsPlayer=function() return true end,Alive=function(self) return self.alive end,IsRagdoll=no,IsNPC=no,IsWeapon=no,IsFrozen=no,GetMoveType=function() return 2 end,
        GetClass=function() return 'player' end,IsBot=no,HasGodMode=no,GetNetVar=no,GetOwner=no,
        GetWeapon=function(self) return self.gun end,HasWeapon=function(self) return IsValid(self.gun) end,
        StripWeapon=function(self) if IsValid(self.gun) then self.gun:Remove() end end,
        GetActiveWeapon=function(self) return self.held end,GetForward=function() return Vector(1) end,
        WorldSpaceCenter=function() return Vector(1,2,40) end,LookupBone=function() return 1 end,
        Give=function(self,c)
            local g=weapon(c,'none',self); assert(fire('PlayerCanPickupWeapon',self,g)~=false)
            self.gun=g; fire('WeaponEquip',g,self); return g
        end}
    p.organism={owner=p,alive=true,blood=5000,avgpain=0,painadd=0,larmamputated=false,rarmamputated=false,
        llegamputated=false,rlegamputated=false}
    players[uid]=p
    return p
end
local function rag(p)
    local phys={valid=true,IsMotionEnabled=function() return true end,AddVelocity=function(self,v) self.speed=v end}
    p.FakeRagdoll={valid=true,organism=p.organism,IsPlayer=no,IsRagdoll=function() return true end,LookupBone=p.LookupBone,
        WorldSpaceCenter=p.WorldSpaceCenter,GetPhysicsObjectCount=function() return 1 end,GetPhysicsObjectNum=function() return phys end,
        GetClass=function() return 'prop_ragdoll' end}
    return p.FakeRagdoll
end
local p,q,a=player(1),player(2),player(3)
local function nativeFake(v) v.falls=(v.falls or 0)+1; rag(v) end
hg={RenewInv=noop,GetCurrentCharacter=function(v) return v.FakeRagdoll or v end,Fake=nativeFake,LightStunPlayer=nativeFake,StunPlayer=nativeFake,
    organism={AmputateLimb=function(org,k) org[k..'amputated']=true end}}
function BZ.PlayerOfBody(e) return e.organism and e.organism.owner end
BZ.Body=hg.GetCurrentCharacter
BZ.Schultz={Live=function(v) return v:Alive() end,Free=function(v) return v:Alive() and not v.FakeRagdoll end,Held=p.GetActiveWeapon}
function BZ.SetAnomalyActive(v,k,on) v[k]=on end
function BZ.Suppressed(v) return v.silenced==true end
local tokens=0
function BZ.AudioCue(recipient,cue)
    assert(recipient==p and cue==0)
    tokens=tokens+1
end
local console={}
function BZ.Console(admin,k,...) console[#console+1]=k end
local function submit(e,d) return hooks.EntityTakeDamage['homigrad-damage'](e,d) end
local calls,last=0,0
local function native(e,d)
    if e.FakeRagdoll then return submit(e.FakeRagdoll,d) end
    calls=calls+1;last=d:GetDamage()
    e.organism.blood=e.organism.blood-last
    e.organism.wound=true
end
hook.Add('EntityTakeDamage','homigrad-damage',native)
include('bizarre/sv_damage.lua')
include('bizarre/sv_zcity.lua')
include('bizarre/inverse/sh_rules.lua')
include('bizarre/inverse/sv_inverse.lua')
SWEP={}
local oldInclude=include
function include(n) return oldInclude('weapons/weapon_bz_inverse/'..n) end
oldInclude('weapons/weapon_bz_inverse/init.lua')
include=oldInclude
local I,c=BZ.Inverse,BZ.Inverse.config
check(SWEP.NoDrop and SWEP.bigNoDrop and not SWEP:ShouldDropOnDie() and not SWEP.Spawnable)
local function hit(w,t,n,source)
    return {amount=n or 10,GetAmmoType=function(self) return self.ammo or -1 end,
        GetInflictor=function() return w end,GetAttacker=function() return source or a end,
        IsDamageType=function(_,mask) return (t&mask)~=0 end,GetDamage=function(d) return d.amount end,
        ScaleDamage=function(d,m) d.amount=d.amount*m;d.scales=(d.scales or 0)+1 end,
        SetDamage=function(d,new) d.amount=new end,SetDamageForce=function(d,v) d.force=v end,
        GetDamagePosition=p.WorldSpaceCenter,GetDamageForce=function() return Vector(20,0,0) end}
end
local weapons={
    weapon('weapon_hands_sh'),weapon('weapon_chair_leg'),weapon('weapon_hg_sledgehammer'),weapon('weapon_makarov','9x18 mm'),
    weapon('weapon_uzi','9x19 mm Parabellum'),weapon('weapon_dshk','12.7x108 mm'),weapon('weapon_aa12','12/70 gauge'),
    weapon('ent_hg_grenade_m67')}
local types={DMG_CLUB,DMG_CLUB,DMG_SLASH,DMG_BULLET,DMG_BULLET,DMG_BULLET,DMG_BUCKSHOT,DMG_BLAST}
local rates={[0]=0,1.25,1.6,2.1,2.8,4,6,10}
check(not timers['BZ.Inverse'])
check(I.Apply(p) and I.Apply(q) and p.inverse and p.gun~=q.gun)
local s=I.owners[p]
for selected=1,8 do
    for category=1,8 do
        time=time+.5; p.FakeRagdoll=nil
        I.Set(s,selected,time)
        local d=hit(weapons[category],types[category])
        local before,blood=calls,p.organism.blood
        p.organism.wound=false
        local blocked=submit(p,d)
        local gap=math.abs(selected-category)
        equal(d.amount,10*rates[gap])
        if selected==category then
            check(blocked and calls==before and not p.organism.wound and p.organism.blood==blood and d.force==vector_origin,'immune')
        else
            check(calls==before+1 and d.scales==1 and last==d.amount and p.organism.wound,'scaled once')
            if gap==7 then
                local body=p.FakeRagdoll
                check(body and body:GetPhysicsObjectNum(0).speed.x>600,'catastrophic launch')
                for _,k in ipairs(c.limbs) do check(p.organism[k..'amputated']);p.organism[k..'amputated']=false end
            end
        end
    end
end
p.FakeRagdoll=nil;p.organism.stun=nil
-- Player hit -> hidden body forwarding, and direct ragdoll damage.
I.Set(s,6,time)
local b=rag(p)
local d=hit(weapons[4],DMG_BULLET)
submit(p,d);equal(d.amount,16);check(d.scales==1)
local before=calls
for j=1,240 do submit(b,hit(weapons[6],DMG_BULLET)) end
check(calls==before and messages.bz_inverse_impact<70,'bounded impact effects')
p.FakeRagdoll=nil
local w=weapon('weapon_bz_schultz','.357 Magnum')
check(I.Weapon(w)==5 and I.Weapon(w,2)==6 and I.Weapon(w)==5)
check(I.Weapon(weapon('weapon_bz_schultz_ii','12.7x55 mm'))==6)
check(I.Weapon(weapon('weapon_deagle','.50 Action Express'))==5)
check(I.Weapon(weapon('weapon_hg_bottle'))==2)
local custom=weapon('weapon_test','9x19 mm Parabellum')
custom.Primary.Automatic=true;custom.Primary.Wait=.08
check(I.Weapon(custom)==5);custom.Primary.Ammo='12/70 gauge';check(I.Weapon(custom)==7)
custom.Primary.Ammo='7.62x51 mm';check(I.Weapon(custom)==6)
custom.Primary.Ammo='none';custom.ismelee2=true;custom.DamagePrimary=31;check(I.Weapon(custom)==3)
check(I.Weapon(weapons[4],1)==5 and I.Weapon(weapons[4])==4,'alternate magnum then native')
local pistol=weapon('weapon_custom','Pistol')
pistol.Primary.Damage=36; check(I.Weapon(pistol)==5)
check(I.Source(p,hit(weapon('arrow_projectile'),DMG_BULLET,50))==4)
check(I.Source(p,hit(weapon('crossbow_projectile'),DMG_BULLET,20))==5)
local prop=weapon('prop_physics');prop.IsWeapon=no
check(I.Source(p,hit(prop,DMG_SLASH))==nil)
local later
timer.Simple=function(_,callback) later=callback end
local thrown=weapon('ent_throwable')
thrown.wep='weapon_hatchet'; thrown.IsWeapon=no; a.held=weapons[1]
local cutting=hit(thrown,DMG_SLASH)
I.Set(s,3,time)
check(submit(p,cutting) and thrown.shouldntlodge,'block embedded hatchet'); later()
check(not thrown.shouldntlodge and cutting.amount==0)
thrown.wep='weapon_hg_bottle'
check(I.Source(p,hit(thrown,DMG_CLUB))==2,'thrown bottle')
I.Set(s,4,time)
p.EntIndex=p.UserID; p.StopSound=noop
local taser=hit(weapon('weapon_taser','Taser Cartridge'),DMG_SLASH)
check(submit(p,taser));timers.Tasering1=noop;p.organism.tasered=time+6;later()
check(not timers.Tasering1 and not p.organism.tasered)
local heat=assert(load('return function(p,d) local n=BZ.Inverse.Source(p,d); return n end',
    '@lua/entities/ent_hg_grenade_flashbang/init.lua'))()
check(heat(p,hit(a,DMG_BURN))==8 and not I.Source(p,hit(a,DMG_BURN)))
local chip=hit(weapons[4],DMG_AIRBOAT+DMG_BULLET)
chip.ammo=3; check(I.Source(p,chip)==8)
local bag=hit(weapons[7],DMG_CLUB);bag.ammo=6;check(I.Source(p,bag)==7)
local slug=hit(weapons[7],DMG_BULLET);slug.ammo=4;check(I.Source(p,slug)==7)
-- Optional contract test. Run the actual damage construction code from the
-- installed Z-City tree, without bundling it or requiring GMod for the suite.
local ref=os.getenv('BZ_ZCITY_FULL_ROOT')
if ref then
    local function read(name)
        local f=assert(io.open(ref..'/lua/homigrad/'..name..'.lua'))
        local raw=f:read('*a'):gsub('\r','')
        f:close()
        return raw
    end
    local function makeInfo()
        local info=hit(nil,0)
        for _,key in ipairs({'Inflictor','Attacker','DamageType','AmmoType'}) do
            info['Set'..key]=function(obj,value) obj[key]=value end
            info['Get'..key]=function(obj) return obj[key] end
        end
        info.IsDamageType=function(obj,bits) return (obj.DamageType&bits)~=0 end
        info.SetDamagePosition=noop;info.SetReportedPosition=noop
        return info
    end
    local init=read('sh_luabullets')
    local dispatch=assert(init:match('(local info = DamageInfo%(%)%s+info:SetAttacker.-pEntity:DispatchTraceAttack%(info, tr, vShotDir%))'))
    local env={pAttacker=a,pEntity=p,flAmmoForce=1,flForce=1,flPhysPush=1,vShotDir=Vector(1),
        iActualDamage=12,DamageInfo=makeInfo,IsValid=IsValid,iAmmoDamageType=DMG_BULLET}
    function p:DispatchTraceAttack(d) env.final=d;submit(self,d) end
    local shoot=assert(load(dispatch,'@lua/homigrad/sh_luabullets.lua','t',env))
    I.Set(s,6,time)
    env.pInflictor=w;env.iAmmoType=2
    shoot();equal(env.final.amount,0)
    env.iAmmoType=1;shoot();equal(env.final.amount,15)
    env.pInflictor=weapons[8];env.iAmmoType=3;shoot();equal(env.final.amount,19.2)
    env.pInflictor=weapons[7];env.iAmmoType=4
    for i=1,8 do shoot();equal(env.final.amount,15);check(env.final.scales==1) end
    local leg=read('dynamic_anims_util/animations/legkick/sv_legkick')
    local kick=assert(leg:match('(local dmginfo = DamageInfo%(%)%s+dmginfo:SetAttacker%(self%).-ent:TakeDamageInfo%(dmginfo%))'))
    env.handClass=assert(leg:match('local handClass = "(.-)"'))
    env.normal=Vector(1);env.DMG_CLUB=DMG_CLUB;env.DMG_SLASH=DMG_SLASH;env.tr={};env.dmg=15;env.self=a;env.ent=p;env.hg={AddForceRag=noop}
    a.gun=weapons[1]
    function p:TakeDamageInfo(d) env.final=d;submit(self,d) end
    local strike=assert(load(kick,'@lua/homigrad/dynamic_anims_util/animations/legkick/sv_legkick.lua','t',env))
    I.Set(s,1,time);strike();equal(env.final.amount,0)
    I.Set(s,2,time);strike();equal(env.final.amount,18.75)
    local native=read('organism/tier_1/sv_input')
    local start=assert(native:find('hook.Add("EntityTakeDamage", "homigrad-damage"',1,true))
    local forward=assert(native:find('ent.FakeRagdoll:TakeDamageInfo(dmgInfo)',start,true))
    check(forward<assert(native:find('local dmg = dmgInfo:GetDamage()',start,true)))
    local grenade=read('../entities/ent_hg_grenade/init')
    check(grenade:find('local ammo = "Metal Debris"',1,true) and grenade:find('bullet.AmmoType = ammo',1,true))
    print('Z-City source excerpts: native bullet and kick construction, forwarding and shrapnel contracts')
end
-- Native PhysBullet only sets Shooter. A gun change in flight must
-- not change the classification of the pellet that is already in transit.
local phys={}
hg.PhysBullet={Class_Bullet=phys}
function phys:Think(target)
    local category=I.Source(target,hit(self.Shooter,DMG_BULLET))
    return category
end
a.held=weapons[2]
check(phys.Think({HG_IsBullet=true,AmmoID=2,AttackedEnts={[p]=true},Inflictor=w,Shooter=a},p)==6,'PhysBullet context')
for _,v in ipairs({DMG_FALL,DMG_DROWN,DMG_CRUSH,DMG_POISON,DMG_NERVEGAS,DMG_DISSOLVE,DMG_BURN,DMG_GENERIC}) do
    local x=hit(weapons[6],v)
    submit(p,x);check(x.amount==10 and not x.scales,'unrelated damage')
end
local map=hit(weapon('trigger_hurt'),DMG_BLAST);submit(p,map);check(map.amount==10)
I.Set(s,8,time)
check(I.Apply(p) and s.segment==8 and I.owners[q].segment==1,'independent grants')
local function cmd(l,r)
    fire('StartCommand',p,{KeyDown=function(_,k) return k==IN_ATTACK and l or k==IN_ATTACK2 and r or false end})
end
local function advance(dt) time=time+dt; timers['BZ.Inverse']() end
local function force(n) commands.bz_inverse_set(p,nil,{'1',tostring(n)}) end
force(1);p.held=p.gun;cmd(true,false)
local initial=messages.bz_inverse_state
for j=1,100 do advance(.01);cmd(true,false) end
check(messages.bz_inverse_state==initial and s.segment==1,'no HUD stream')
time=math.floor(time+.5)
advance(1.99);check(s.segment==1 and tokens==0)
advance(.01);check(s.segment==2 and tokens==1)
cmd(true,false);advance(0);I.Apply(p);check(tokens==1,'no second cue on input, timer or resync')
for j=3,8 do advance(3);check(s.segment==j and tokens==j-1,'continuous charge') end
advance(8.99);check(s.segment==8);advance(.01);check(s.segment==7)
advance(54);check(s.segment==1,'holding at cap drains all the way')
cmd(false,false);force(8);cmd(false,true)
advance(1.49);check(s.segment==8);advance(.01);check(s.segment==7)
cmd(false,false);force(4)
for j=1,4 do cmd(true,false);advance(1.9);cmd(false,false);advance(.1) end
cmd(true,false);advance(1);check(s.segment==3,'no tap refresh')
check(tokens==7,'no cue on decay, decrease, admin command or partial steps')
force(1);cmd(true,false);advance(6.05);check(tokens==9 and s.segment==3,'two real completions in a late update')
force(5);cmd(true,false);advance(2);p.held=w;advance(1.5);check(s.segment==5 and s.dir==0 and tokens==9,'holster')
p.held=p.gun;cmd(true,false);advance(2);fire('Ragdoll_Create',p);rag(p);advance(3.5)
check(s.segment==4 and s.dir==0,'decay while fake')
p.organism.otrub=true;advance(9);check(s.segment==3);p.organism.otrub=false
p.gun:Remove();advance(.5);check(not IsValid(p.gun))
p.FakeRagdoll=nil;advance(.5);check(IsValid(p.gun) and s.segment==3,'recover gun')
check(fire('PlayerCanPickupWeapon',a,p.gun)==false,'transfer')
local stolen=weapon(c.class,nil,a);fire('WeaponEquip',stolen,a);check(not IsValid(stolen))
force(3);p.silenced=true;I.Suppress(p)
local bypass=hit(weapons[3],DMG_SLASH);submit(p,bypass);check(bypass.amount==10 and s.muted)
p.silenced=false;advance(.1);check(not s.muted)
-- Native kick and grenade schedule separate actions after the attack.
local delayed=assert(load('return function(p) hg.Fake(p) end','@lua/homigrad/dynamic_anims_util/animations/legkick/sv_legkick.lua'))()
local grenade=assert(load('return function(p) hg.LightStunPlayer(p) end','@lua/entities/ent_hg_grenade/init.lua'))()
force(1);delayed(p);check(not p.FakeRagdoll,'kick timer')
force(8);grenade(p);check(not p.FakeRagdoll,'grenade')
delayed(q);check(not q.FakeRagdoll)
hg.Fake(p);check(IsValid(p.FakeRagdoll),'ordinary fake unaffected')
p.FakeRagdoll=nil
force(4)
p.InVehicle=no;p.TakeDamageInfo=submit
local replay=hit(weapons[5],DMG_BULLET)
check(BZ.Damage.Replay(p,replay));equal(replay.amount,12.5);check(replay.scales==1)
local stored
BZ.Damage.Acquire('debt',function(_,e,x) stored=x;return true end)
submit(p,hit(weapons[6],DMG_BULLET));check(stored.amount==10)
BZ.Damage.Release('debt');check(BZ.Damage.Replay(p,stored));equal(stored.amount,16)
commands.bz_inverse_set(q,nil,{'1','8'});check(s.segment==4,'non-admin')
commands.bz_inverse_status(p,nil,{'1'});check(console[#console]=='inverse.status')
commands.bz_inverse_classify(p,nil,{});check(console[#console]=='inverse.class')
-- A direct lethal blow can transfer the organism to a death ragdoll
-- before the damage hook returns. Never write to the replacement body.
local severed=0
Gib_RemoveBone=function(body,b,phys,handled)
    assert(body==q.RagdollDeath and not handled)
    severed=severed+1
end
I.Set(I.owners[q],8,time)
local originalOrg=q.organism
I.Intercept(function()
    q.alive=false
    q.RagdollDeath=rag(q);q.FakeRagdoll=nil
    q.RagdollDeath.TranslateBoneToPhysBone=function() return 0 end
    q.organism={}
end,q,hit(weapons[1],DMG_CLUB))
check(severed==4 and not next(q.organism) and q.RagdollDeath:GetPhysicsObjectNum(0).speed)
q.alive=true;q.organism=originalOrg;Gib_RemoveBone=nil
OverrideSpawn=true;fire('PlayerSpawn',p);check(I.owners[p]==s)
OverrideSpawn=false;fire('PlayerDeath',p);check(not p.inverse and not IsValid(p.gun) and q.inverse)
fire('PlayerDisconnected',q)
check(not timers['BZ.Inverse'] and not timers['BZ.Damage.Router'] and hg.Fake==nativeFake and not hooks.StartCommand['BZ.Inverse'])
check(I.Apply(p)); hooks.ZB_EndRound['BZ.Inverse']()
check(not next(I.owners) and hooks.EntityTakeDamage['homigrad-damage']==native)
print('INVERSE server',checks,'checks, all 64 damage pairs and simulated lifecycle')
