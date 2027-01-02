-- Real BZR state machines and damage routing, deterministic Source doubles.
SERVER=true
local function noop() end
local function yes() return true end
local function no() return false end
function isfunction(f) return type(f)=='function' end
function IsValid(e) return type(e)=='table' and not e.removed end
function include(name) return dofile('lua/'..name) end
function math.Clamp(x,a,b) return math.min(b,math.max(x,a)) end
function math.Round(x) return math.floor(x+.5) end
function math.Rand(x,y) return (x+y)/2 end
function math.AngleDifference(a,b) return (a-b+180)%360-180 end
function Lerp(n,a,b) return a+(b-a)*n end
local V={};V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function isvector(v) return getmetatable(v)==V end
function V:__add(b) return Vector(self.x+b.x,self.y+b.y,self.z+b.z) end
function V:__sub(b) return Vector(self.x-b.x,self.y-b.y,self.z-b.z) end
function V:__unm() return Vector(-self.x,-self.y,-self.z) end
function V:__mul(k) return Vector(self.x*k,self.y*k,self.z*k) end
function V:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function V:LengthSqr() return self:Dot(self) end
function V:Length2D() return math.sqrt(self.x^2+self.y^2) end
function V:GetNormalized() return self*(1/math.max(math.sqrt(self:LengthSqr()),1e-8)) end
function V:DistToSqr(b) return (self-b):LengthSqr() end
function V:Cross(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function Angle(_,y)
    local f=math.rad(y or 0)
    return {y=y or 0,Forward=function() return Vector(math.cos(f),math.sin(f),0) end,
        Right=function() return Vector(math.sin(f),-math.cos(f),0) end,Up=function() return Vector(0,0,1) end}
end
function V:Angle() return Angle(0,math.deg((math.atan2 or math.atan)(self.y,self.x))) end
local now=100
function CurTime() return now end
local hooks,cmds,timers,packet,rx,wire={},{},{},{},{},{}
local sent,traces,steps,scans,plays,visits=0,0,0,0,0,0
local humans,ents={},{}
local blocked=false
local function nativeDamage(e,d) e.taken=d:GetDamage() end
hooks.EntityTakeDamage={['homigrad-damage']=nativeDamage}
hook={Add=function(k,id,f) hooks[k]=hooks[k] or {};hooks[k][id]=f end,
    Remove=function(k,id) if hooks[k] then hooks[k][id]=nil end end,
    GetTable=function() return hooks end}
local function event(k,...)
    for _,f in pairs(hooks[k] or {}) do
        local res=f(...)
        if res~=nil then return res end
    end
end
local function send() sent=sent+1 end
local function write(v) packet[#packet+1]=v end
net={Start=function(name) packet={name} end,Receive=function(k,f) rx[k]=f end,WriteBool=write,WriteString=write,
    WriteUInt=write,WriteFloat=write,Send=send,Broadcast=send,ReadUInt=function() return table.remove(wire,1) end}
timer={Create=function(k,dt,n,fn) timers[k]=fn end,Exists=function(k) return timers[k]~=nil end,Remove=function(k) timers[k]=nil end}
concommand={Add=function(k,fn) cmds[k]=fn end}
resource={AddFile=noop}
weapons={GetStored=function(c) return {BZHitmanControl=c=='weapon_bz_hitman'} end}
player={GetHumans=function() scans=scans+1;return humans end}
function Entity(i) return ents[i] end
function Player(i) return ents[i] end
function EmitSound() steps=steps+1 end
local played={}
sound={Play=function(path,point,level,pitch,volume)
    plays=plays+1
    played[plays]={path,point,level,pitch,volume}
end}
ErrorNoHalt=error
MASK_VISIBLE,MASK_SHOT=10,20
MOVETYPE_WALK,OBS_MODE_NONE=2,0
IN_WALK,IN_SPEED,IN_DUCK,IN_FORWARD,IN_ATTACK,IN_ATTACK2,IN_RELOAD=1,2,4,8,16,32,64
DMG_CLUB,DMG_SLASH=128,256
util={AddNetworkString=noop,TraceLine=function(tr)
    traces=traces+1
    assert(tr.mask==MASK_VISIBLE)
    return {Hit=blocked==true or type(blocked)=='number' and tr.endpos.z<blocked}
end}
local function pulse(p,o) p.pulsePain,p.pulseShock=o.pain,o.shock end
local function stamina(p) p.cost=p.StaminaExhaustMul end
hg={armor={head={helmet={}}},DropArmorForce=function(p,key) assert(p.armors.head==key);p.armors.head=nil end,
    RagdollOwner=function(r) return r.owner end,organism={module={pulse={[2]=pulse},stamina={[2]=stamina}}},
    eye=function(p) visits=visits+1;return p:EyePos() end}
include('bizarre/sh_config.lua')
include('bizarre/sh_schultz.lua')
include('bizarre/inverse/sh_rules.lua')
include('bizarre/inverse/sv_classes.lua')
include('bizarre/sv_damage.lua')
BZ.Dimension={actors={}}
BZ.Erasure={IsActive=no}
BZ.Console=noop
function BZ.Suppressed(p) return p.muted end
function BZ.SetAnomalyActive(p,k,x) p.flag=x end
local S=BZ.Schultz
S.Free=yes
S.Held=function(p) return p.wep end
S.Muzzle=function(q) return q.aimed end
S.Eyes=function(q) return q:EyePos() end
local offsets={Head1=Vector(0,0,66),Spine2=Vector(0,0,48),Pelvis=Vector(0,0,32),
    L_UpperArm=Vector(0,8,50),R_UpperArm=Vector(0,-8,50),Neck1=Vector(0,0,56)}
S.BonePoint=function(b,k) return b.pos+offsets[k] end
include('bizarre/hitman/sh_hitman.lua')
include('bizarre/hitman/sv_hitman.lua')
local H=BZ.Hitman
local function loadWeapon()
    local base='lua/weapons/'..H.class..'/'
    local files={}
    local nativeInclude=include
    function AddCSLuaFile(file) files[file]=true end
    function include(file) return dofile(base..file) end
    SWEP={}
    dofile(base..'init.lua')
    assert(files['shared.lua'] and files['cl_init.lua'] and not SWEP.Spawnable and SWEP.NoDrop)
    include=nativeInclude
end
loadWeapon()
local obj={IsPlayer=yes,IsNPC=no,IsNextBot=no,IsWeapon=no,IsRagdoll=no,IsBot=no,IsAdmin=no,IsListenServerHost=no,InVehicle=no,
    GetNoDraw=no,GetMaterial=no,IsFrozen=no,OnGround=yes,GetMoveType=function() return 2 end,EmitSound=noop,ViewPunch=noop,HasGodMode=no}
obj.__index=obj
function obj:GetTable() return self end
function obj:Alive() return self.hp>0 end
function obj:Kill() self.hp=0;event('PlayerDeath',self) end
function obj:Health() return self.hp end
function obj:SetHealth(x) self.hp=x end
function obj:GetNWBool(k) return self[k] or false end
function obj:SetNWBool(k,v) self[k]=v end
function obj:GetNWEntity(k) return self[k] end
function obj:GetObserverMode() return self.obs or 0 end
function obj:GetAngles() return Angle(0,self.yaw) end
function obj:GetAimVector() return self:GetAngles():Forward() end
obj.EyeAngles=obj.GetAngles
obj.GetForward=obj.GetAimVector
function obj:GetFOV() return 90 end
function obj:EntIndex() return self.uid end
obj.UserID=obj.EntIndex
function obj:GetVelocity() return Vector(self.speed,0,0) end
function obj:GetSlowWalkSpeed() return 40 end
function obj:GetCrouchedWalkSpeed() return 60 end
function obj:GetRunSpeed() return 280 end
function obj:KeyDown(k) return self.keys[k] end
function obj:RemoveKey(k) self.keys[k]=nil end
function obj:IsWalking() return self:KeyDown(IN_WALK) end
function obj:Crouching() return self:KeyDown(IN_DUCK) end
function obj:EyePos() return self.pos+Vector(0,0,62) end
function obj:WorldSpaceCenter() return self.pos+Vector(0,0,40) end
function obj:SetNetVar(k,v) self.vars[k]=v end
function obj:GetNetVar(k,d) return self.vars[k] or d end
function obj:PlayCustomAnims(anim,_,_,_,_,cb)
    self.anim=anim
    self.CustomAnimCallbacks=cb
end
function obj:GetNWString(k,d) if k=='hg_CustomAnim' then return self.anim end;return d end
function obj:GetWeapon(c) return self.ws[c] end
function obj:GetActiveWeapon() return self.wep end
function obj:HasWeapon(c) return IsValid(self.ws[c]) end
function obj:GetWeapons()
    local l={};for _,w in pairs(self.ws) do l[#l+1]=w end
    return l
end
function obj:SelectWeapon(c) self.wep=self.ws[c] end
function obj:StripWeapon(c) self.ws[c]:Remove() end
function obj:DropWeapon(w)
    self.drops=self.drops+1; self.ws[w:GetClass()]=nil;w.owner=nil
    event('PlayerDroppedWeapon',self,w)
end
local function weapon(c)
    local w={BZHitmanControl=c==H.class,GetClass=function() return c end,IsPlayer=no,IsRagdoll=no,IsWeapon=yes,
        GetOwner=function(self) return self.owner end,GetTable=obj.GetTable,count=1}
    if c=='weapon_hg_f1_tpik' then w.Base='weapon_hg_grenade_tpik' end
    function w:Remove()
        if self.owner then self.owner.ws[c]=nil end
        self.removed=true
        if self.removal then self.removal(self) end
    end
    function w:CallOnRemove(_,fn) self.removal=fn end
    function w:RemoveCallOnRemove() self.removal=nil end
    return w
end
function obj:Give(c)
    assert(not self.ws[c],c)
    local w=weapon(c)
    event('WeaponEquip',w,self)
    if w.removed then return end
    self.ws[c]=w; w.owner=self;return w
end
local function person(uid,x,yaw)
    local q=setmetatable({uid=uid,hp=100,drops=0,vars={},keys={},ws={},pos=Vector(x,0,0),yaw=yaw},obj)
    q.organism={owner=q,alive=true,shock=4,pain=7}
    q.wep=q:Give('weapon_hands_sh')
    ents[uid]=q
    return q
end
local function quiet()
    assert(not next(H.owners) and not H.views and not H.sensors and not H.list and not H.join)
    assert(not next(timers))
    for k,set in pairs(hooks) do
        for key,f in pairs(set) do assert(k=='EntityTakeDamage' and f==nativeDamage,k..' '..key) end
    end
    assert(hg.organism.module.pulse[2]==pulse and hg.organism.module.stamina[2]==stamina)
end
local function advance(amount)
    for i=1,math.floor(amount*40+.5) do
        now=now+.025
        if timers[H.id] then timers[H.id]() end
    end
end
local function approx(a,b,d) assert(math.abs(a-b)<(d or .00001),a..' vs '..b) end
quiet()
advance(30)
assert(traces+visits+sent+scans==0)
local p,q=person(1,0,0),person(2,240,180)
humans={p,q}
local armor={HitBoxSet='vest',WearOwner=p,Unwear=function(e) e.WearOwner=nil end}
ents[88]=armor
p.vars.zc_equipment={88}
p.armors={head='helmet'}
cmds.bz_hitman_give(q,nil,{'1'})
quiet()
cmds.bz_hitman_give(nil,nil,{'1'})
local s=assert(H.owners[p])
assert(not hooks.SetupMove or not next(hooks.SetupMove))
event('PlayerInitialSpawn',q)
event('SetupMove',q,nil,{IsForced=yes});assert(H.join[q])
event('SetupMove',q,nil,{IsForced=no});assert(not next(H.join) and not next(hooks.SetupMove))
assert(s.stock==1 and p:HasWeapon(H.flash) and p:HasWeapon(H.class) and p.flag)
assert(not armor.WearOwner and not p.armors.head and event('CanEquipArmor',p)==false)
assert(not event('CanEquipArmor',q))
p.StaminaExhaustMul=1.6
hg.organism.module.stamina[2](p,p.organism,.1)
approx(p.cost,.4);approx(p.StaminaExhaustMul,1.6)
for _,c in ipairs({'weapon_pistol','weapon_ar2','weapon_hg_f1_tpik','weapon_hg_grenade_tpik','weapon_claymore','weapon_breachcharge','weapon_slam','weapon_traitor_ied'}) do
    assert(event('PlayerCanPickupWeapon',p,weapon(c))==false,c)
end
for _,c in ipairs({'weapon_hands_sh','weapon_hg_coolhands','weapon_bat','weapon_hg_flashbang_tpik','weapon_hg_flaszarya_tpik','weapon_bandage_sh','gmod_tool','weapon_physgun','weapon_walkie_talkie','weapon_needle','weapon_painkillers','weapon_handcuffs'}) do
    assert(not H.Forbidden(weapon(c)),c)
end
local gun=p:Give('weapon_pistol')
local knife=p:Give('weapon_knife')
knife.Base='weapon_melee'
knife.PlayAnim=function(_,_,d) return d end
local oldPlay=knife.PlayAnim
assert(event('PlayerSwitchWeapon',p,p.wep,gun))
event('PlayerSwitchWeapon',p,p.wep,knife);p.wep=knife
approx(knife:PlayAnim('deploy',1),.55);approx(knife:PlayAnim('attack',1),1)
advance(.2);assert(not gun.owner and s.x==0)
advance(.35);assert(s.x>0)
blocked=true
local before=s.x
advance(.45);approx(s.x,before)
advance(.5);approx(s.x,0)
assert(event('HG_PlayerFootstep',p,p.pos,1,'footsteps/test.wav',1)==true)
blocked=55
for i=1,2 do H.Scan(s,now,humans);now=now+.3 end
approx(H.Scan(s,now,humans),100/7*.34)
blocked=false
q.wep=weapon('weapon_ar2');q.wep.GetTrace=yes;q.wep.ishgweapon=true;q.aimed=p;now=now+.3
approx(H.Scan(s,now,humans),100/7*1.5)
q.wep=nil
local function scan()
    now=now+.3
    return H.Scan(s,now,humans)
end
local function targetCheck()
    scan()
    return scan()
end
q.yaw=0;approx(targetCheck(),0)
q.yaw=180;q.obs=1;approx(targetCheck(),0)
q.obs=0;q.organism.otrub=true;approx(targetCheck(),0)
q.organism.otrub=false;q.organism.blindness=0;approx(targetCheck(),0)
q.organism.blindness=nil;q.FakeRagdoll={owner=q,IsPlayer=no,IsRagdoll=yes}
approx(targetCheck(),100/7)
q.FakeRagdoll=nil;q.IsBot=yes;approx(targetCheck(),0);q.IsBot=no
q.hp=0;approx(targetCheck(),0);q.hp=100
wire={0,178};rx.bz_hitman_vision(0,q);approx(targetCheck(),0)
wire={16,178};rx.bz_hitman_vision(0,q);approx(targetCheck(),100/7*16/31)
now=now+2;q.yaw=130
assert(targetCheck()>0 and targetCheck()<9)
q.yaw=180;q.pos=Vector(3200,0,0)
assert(targetCheck()<5)
q.pos=Vector(240,0,0)
for i,n in ipairs({7,4.5,3,2.5,2.5}) do
    if i>1 then humans[#humans+1]=person(i+1,275,180) end
    local rate=targetCheck()
    approx(rate,100/n)
    s.x=0;s.last=now
    for j=1,n*10 do now=now+.1;H.Advance(s,now,rate) end
    approx(s.x,100)
end
humans={p,q}
local function mul()
    local v={1};event('HG_MovementCalc_2',v,p,p);return v[1]
end
s.x=0
approx(mul(),1.35);p.keys={[IN_SPEED]=true,[IN_FORWARD]=true};approx(mul(),1.65)
p.keys[IN_DUCK]=true;approx(mul()*60,1.65*280);s.x=40;approx(mul(),1)
s.x=60;approx(mul(),.6)
s.x=100
local o=p.organism
hg.organism.module.pulse[2](p,o,.1)
assert(o.needotrub and o.needfake and p.pulsePain>90 and p.pulseShock>30 and o.pain==7 and o.shock==4)
o.needotrub=nil;o.needfake=nil;s.x=0
q.yaw=0
local function hit(v,w)
    local d={GetAttacker=function() return p end,GetInflictor=function() return w end,value=10,
        IsDamageType=function(_,mask) return math.floor(mask/(w==p.ws.weapon_hands_sh and DMG_CLUB or DMG_SLASH))%2==1 end,
        GetDamage=function(d) return d.value end,ScaleDamage=function(d,n) d.value=d.value*n end}
    event('EntityTakeDamage',v,d)
    return v.taken
end
q.pos=Vector(48,0,0)
assert(hit(q,knife)==20)
s.x=.01;assert(hit(q,knife)==20)
s.x=10;assert(hit(q,knife)==20)
s.x=10.01;assert(hit(q,knife)==10);s.x=0
q.pos=Vector(-42,0,0);assert(hit(q,knife)==10)
q.pos=Vector(0,42,0);assert(hit(q,knife)==10)
q.pos=Vector(48,0,0)
local function start()
    s.ready=0;assert(H.Toggle(p))
    assert(p.vars.disappearance and s.vanish)
end
s.w.SetNextPrimaryFire=function(_,at) approx(at,now+.25) end
SWEP.PrimaryAttack(s.w)
assert(not s.vanish)
p.wep=s.w
SWEP.PrimaryAttack(s.w)
assert(p.vars.disappearance and s.vanish)
local finish=s.vanish
p.keys={[IN_ATTACK]=true}
for i=1,20 do
    event('StartCommand',p,p)
    SWEP.PrimaryAttack(s.w)
    assert(not H.Toggle(p,s.w) and s.vanish==finish and plays==1)
end
assert(played[1][1]==H.sounds.enter and played[1][3]==82 and played[1][5]==1)
local incoming={GetAttacker=function() return q end,GetDamage=function() return 23 end}
event('EntityTakeDamage',p,incoming)
assert(p.taken==23 and s.vanish)
assert(event('EntityEmitSound',{Entity=p,SoundName='zcitysnd/male/sneez_3.mp3'})==false)
assert(event('EntityEmitSound',{Entity=p,SoundName='physics/glass/glass_impact_bullet1.wav'})==nil)
p.wep=knife
p.keys={[IN_WALK]=true,[IN_SPEED]=true}
p.speed=170
event('StartCommand',p,p)
assert(not p.keys[IN_SPEED])
local mv={KeyDown=yes,GetMaxSpeed=function() return 410 end,GetMaxClientSpeed=function() return 410 end,
    SetMaxClientSpeed=function(_,n) assert(n==40) end,SetMaxSpeed=function(_,n) assert(n==40) end}
event('Move',p,mv)
event('HG_PlayerFootstep',p,p.pos,1,'footsteps/x',1);assert(steps==1)
p.speed=40;event('HG_PlayerFootstep',p,p.pos,1,'footsteps/x',1);assert(steps==1)
p.keys={[IN_DUCK]=true};event('HG_PlayerFootstep',p,p.pos,1,'footsteps/x',1);assert(steps==2)
assert(event('EntityEmitSound',{Entity=p,SoundName='snds_jack_hmcd_breathing/f3.wav'})==false)
assert(event('EntityEmitSound',{Entity=p,SoundName='doors/door2_open.wav'})==nil)
event('PlayerSwitchWeapon',p,knife,p.ws.weapon_hands_sh)
assert(s.vanish and knife.PlayAnim==oldPlay)
p.keys={};advance(14.9);assert(s.vanish)
advance(.2);assert(not s.vanish and not p.vars.disappearance)
approx(s.ready-now,34.9,.05)
assert(not H.Toggle(p))
advance(35);assert(H.Toggle(p))
assert(plays==3 and played[2][1]==H.sounds.leave and played[3][1]==H.sounds.enter)
assert(p.ws[H.flash].count==2 and not H.Refill(s,now,true))
event('PlayerSwitchFlashlight',p,true);assert(not s.vanish and plays==4 and played[4][1]==H.sounds.leave)
start()
p:SetNetVar('flashlight',true)
assert(not s.vanish and p.vars.flashlight and s.ready==now+35)
start()
p.wep=p.ws.weapon_hands_sh
p.keys={[IN_ATTACK2]=true};event('StartCommand',p,p);assert(s.vanish)
p.keys={[IN_ATTACK]=true};event('StartCommand',p,p)
assert(not s.vanish and p.keys[IN_ATTACK])
start()
local med=p:Give('weapon_bandage_sh');med.ScrappersSlot='Medicine';p.wep=med
p.keys={[IN_ATTACK2]=true};event('StartCommand',p,p);assert(s.vanish)
p.keys={[IN_ATTACK]=true};event('StartCommand',p,p);assert(not s.vanish and p.wep==med)
p.keys={}
local function prepare(contact)
    event('PlayerCanLegAttack',p)
    obj.PlayCustomAnims(p,'kick_pistol_base',true,1,true,1,{[.33]=contact})
    local name=s.kickBind
    if name then
        local fn=assert(timers[name])
        timers[name]=nil
        fn()
    end
    return p.CustomAnimCallbacks[.33]
end
local function kick(contact)
    local f=prepare(contact)
    now=now+.66
    f(p)
end
q.wep=q:Give('weapon_ar2')
start();kick(noop);assert(not s.vanish and q.drops==0)
kick(function() hit(q,p.ws.weapon_hands_sh) end);assert(q.drops==0)
local swing=0
p.EmitSound=function(_,snd) if snd=='player/shove_01.wav' then swing=swing+1 end end
local function strike()
    assert(event('EntityEmitSound',{Entity=p,SoundName='player/shove_01.wav'})==false)
    hit(q,p.ws.weapon_hands_sh)
end
q.pos=Vector(-40,0,0)
start();kick(strike);assert(q.drops==0 and swing==1)
q.pos=Vector(40,0,0)
local function leg() hit(q,p.ws.weapon_hands_sh) end
start()
local stopped=prepare(leg)
p:PlayCustomAnims('')
stopped(p)
assert(q.drops==0,'interrupted animation')
start()
stopped=prepare(leg)
event('Fake',p)
stopped(p)
assert(q.drops==0 and not s.kickToken,'ragdoll cleared delayed bonus')
start()
event('PlayerCanLegAttack',p)
local pending=s.kickBind
event('Fake',p)
assert(pending and not timers[pending])
local originalGun=q.wep
originalGun.bigNoDrop=true
originalGun.clip=22
originalGun.mag={rounds=22}
local mag=originalGun.mag
start();kick(function() strike();hit(q,p.ws.weapon_hands_sh) end)
assert(q.drops==1 and not originalGun.owner and not H.contact and swing==1 and not s.kickSounds)
assert(originalGun.IsSpawned and originalGun.clip==22 and originalGun.mag==mag and not originalGun.removed)
q.wep=q:Give('weapon_pistol')
local duplicate=prepare(leg)
duplicate(p)
assert(q.drops==1 and not s.kickToken)
start()
stopped=prepare(leg)
H.Remove(p)
stopped(p)
assert(q.drops==1 and not H.contact)
assert(H.Apply(p));s=H.owners[p]
-- Run the supplied HG attack (including its delayed .33 contact) when
-- available. Only the single hit player is in the native target list.
do
    local z=os.getenv('BZ_ZCITY_FULL_ROOT')
    if z then
        local f=assert(io.open(z..'/lua/homigrad/dynamic_anims_util/animations/legkick/sv_legkick.lua'))
        local src=assert(f:read('*a'):match('(function PLAYER:LegAttack%(%).-\nend)') or nil)
        f:close()
        local target=person(307,55,0)
        local gun=target:Give('weapon_adar215')
        target.wep,gun.bigNoDrop=gun,true
        local delivered,rays=0,0
        local function dmg()
            return {SetAttacker=function(d,a) d.a=a end,SetInflictor=function(d,w) d.w=w end,
                SetDamage=function(d,num) d.amount=num end,SetDamageType=function(d,k) d.k=k end,
                SetDamageForce=noop,SetDamagePosition=noop,GetAttacker=function(d) return d.a end,
                GetInflictor=function(d) return d.w end,GetDamage=function(d) return d.amount end,
                IsDamageType=function(d,k) return d.k==DMG_CLUB and (k==DMG_CLUB or k==DMG_CLUB+DMG_SLASH) end}
        end
        local env=setmetatable({PLAYER={},DamageInfo=dmg,hgIsDoor=no,hook={Run=event},
            table={HasValue=no},timer={Simple=noop},hg={GetCurrentCharacter=function(x) return x end,AddForceRag=noop},
            util={TraceHull=function() rays=rays+1;return {Hit=true,HitPos=target.pos,Entity=target} end}
        },{__index=_G})
        src=src:gsub('!', 'not '):gsub('then continue end','then return end')
        assert(load(src,'HG LegAttack','t',env))()
        target.GetPhysicsObjectNum,target.SetVelocity=noop,noop
        target.GetClass=function() return 'player' end
        target.TakeDamageInfo=function(self,d)
            delivered=delivered+1
            event('EntityTakeDamage',self,d)
        end
        p.GetNWFloat=function(_,k,d) return d end
        p.SetNWFloat,p.IsOnGround,p.IsSprinting,p.IsBerserk=noop,yes,no,no
        p.GetPos,p.OBBCenter,p.GetUp=function() return p.pos end,function() return Vector(0,0,36) end,function() return Vector(0,0,1) end
        p.EyeAngles=function() local a=Angle(0,0);a[1]=0;return a end
        p.organism.stamina={75,max=100,subadd=0}
        p.EmitSound=function(self,name) event('EntityEmitSound',{Entity=self,SoundName=name}) end
        start()
        env.PLAYER.LegAttack(p)
        assert(not s.vanish and s.kickBind and p.CustomAnimCallbacks[.33])
        local key=s.kickBind
        local install=assert(timers[key]);timers[key]=nil
        install()
        now=now+.62
        p.CustomAnimCallbacks[.33](p)
        assert(delivered==1 and rays==1 and target.drops==1 and not gun.owner and gun.IsSpawned)
        assert(not H.contact and not s.kickToken)
        p.EyeAngles,p.EmitSound,p.InLegKick=nil,nil,nil
        print('HITMAN Z-City LegAttack + delayed native contact OK')
    end
end
start()
p.muted=true;H.Suppress(p)
assert(not s.vanish and s.muted and not H.Active(p) and not event('CanEquipArmor',p))
p.muted=false;advance(.2);assert(H.Active(p))
OverrideSpawn=true;event('PlayerSpawn',p);OverrideSpawn=nil
assert(H.Active(p))
start()
local grenade=p.ws[H.flash]
p:DropWeapon(grenade)
H.Remove(p)
assert(not p.vars.disappearance and not p.flag and not grenade.removal and not p:HasWeapon(H.class))
quiet()
-- Changing loadouts or the order of native wrappers must not retain an owner.
for i=1,100 do
    local function via(f,...) return f(...) end
    local m=hg.organism.module.pulse
    local detach
    if i%2==1 then detach=BZ.Damage.Layer(m,via) end
    assert(H.Apply(p) and not p:HasWeapon(H.flash))
    if not detach then detach=BZ.Damage.Layer(m,via) end
    if i%3==0 then detach();detach=nil end
    if i%2==0 then event('PlayerDisconnected',p) else event('ZB_EndRound') end
    if detach then detach() end
    assert(not rawget(p,'SetNetVar') and not rawget(p,'PlayCustomAnims') and knife.PlayAnim==oldPlay)
    quiet()
end
-- Fresh owner granted in a conscious ragdoll. No SWEP in a detached
-- inventory, stock and VANISH appear after native get-up.
local f=person(90,64,90)
f.FakeRagdoll={pos=f.pos,owner=f,WorldSpaceCenter=obj.WorldSpaceCenter}
assert(H.Apply(f) and not f:HasWeapon(H.class) and not f:HasWeapon(H.flash))
f.FakeRagdoll=nil;event('Player Getup',f);advance(.35)
assert(f:HasWeapon(H.class) and f:HasWeapon(H.flash))
cmds.bz_hitman_debug(nil,nil,{'1'})
cmds.bz_hitman_exposure(nil,nil,{'90','42'})
approx(H.owners[f].x,42)
cmds.bz_hitman_debug(nil,nil,{'0'})
cmds.bz_hitman_flash(nil,nil,{'90'})
assert(f.ws[H.flash].count==2)
f.ws[H.flash].count=1
event('PlayerCanPickupWeapon',f,weapon(H.flash))
advance(.3);assert(H.owners[f].stock==1)
cmds.bz_hitman_vanish(nil,nil,{'90'})
assert(H.owners[f].vanish)
event('PlayerInitialSpawn',p)
cmds.bz_hitman_remove(nil,nil,{'90'})
assert(not f.vars.disappearance and not f:HasWeapon(H.class))
quiet()
-- A late disconnection callback can receive a handle already invalidated by Source.
local gone=person(91,280,0)
assert(H.Apply(gone) and H.Toggle(gone))
gone.removed=true
event('PlayerDisconnected',gone)
quiet()
-- Load is staggered, not per-tick. A recently cached trace must never
-- keep running when the final owner disconnects.
for _,n in ipairs({16,32}) do
    humans={}
    for i=1,n do humans[i]=person(i,i<=4 and 0 or 320,0) end
    for i=1,4 do humans[i].pos.y=(i-2.5)*56;assert(H.Apply(humans[i])) end
    traces,visits,scans=0,0,0;advance(2)
    assert(traces==0 and visits==0 and scans<15,traces..','..visits..','..scans)
    for i=5,n do humans[i].yaw=180 end
    advance(2)
    assert(traces>0 and traces<=4*(n-4)*5*21 and visits<traces/6)
    print('HITMAN synthetic crowd',n,'players, 4 owners, two seconds facing away = 0 rays, facing owners',traces,'LOS +',visits,'HG eye calls')
    for i=4,1,-1 do event('PlayerDisconnected',humans[i]) end
    quiet()
    local total=scans+sent+visits+traces
    advance(120);assert(total==scans+sent+visits+traces)
end
p=person(1,0,0);q=person(2,240,180)
humans={p,q}
assert(H.Apply(p));advance(8);s=H.owners[p];assert(s.x==100 and p.hp<100)
p.FakeRagdoll={pos=p.pos,owner=p,WorldSpaceCenter=obj.WorldSpaceCenter}
p.organism.otrub=true;advance(9)
assert(not p:Alive());quiet()
p,q=person(1,0,0),person(2,48,180)
humans={p,q}
blocked=false
dofile('tests/fixtures/hitman_disguise.lua')(p,q,person(3,240,0),weapon,event,hit,rx,advance,mul,quiet)
print('HITMAN: sight, physiology, gear, steps, melee, VANISH, disarm, blackout, suppression, lifecycle and 100 release cycles OK')
