-- Real TIME STOP lifecycle and optionally the extracted Class_Bullet:Think.
-- No Source map, physics engine, Steam networking or predictor in this runner.
if os.getenv('BZ_FORM_I_ONLY') then return end
SERVER=true; CLIENT=false
local now,checks=100,0
local function check(v,label) assert(v,label); checks=checks+1 end
local function near(a,b) return math.abs(a-b)<.00001 end
local function noop() end
local function yes() return true end
local function no() return false end
function CurTime() return now end
function IsValid(e) return type(e)=='table' and e.valid end
function isnumber(n) return type(n)=='number' end
function isfunction(n) return type(n)=='function' end
function isvector() return false end
function istable(n) return type(n)=='table' end
function math.Clamp(n,a,b) return math.min(b,math.max(a,n)) end
function ErrorNoHalt(msg) error(msg) end
Vector=noop; Angle=noop
function include(p) dofile('lua/'..p) end
bit={bor=function(x,...) if select('#',...)==0 then return x end; return x | bit.bor(...) end}
for i,k in ipairs({'BULLET','BUCKSHOT','SLASH','CLUB','BLAST','ENERGYBEAM','SNIPER','FALL','DROWN','POISON','SLOWBURN','DROWNRECOVER','CRUSH'}) do _G['DMG_'..k]=2^i end
MOVETYPE_VPHYSICS=6; MOVETYPE_NONE=0; MOVETYPE_PUSH=7; vector_origin=0; angle_zero=0
local hooks,cmd,timers,async={},{},{},{}
hook={Add=function(k,_,fn) hooks[k]=fn end,Remove=function(k) hooks[k]=nil end}
function hook.Run(k,...) if hooks[k] then return hooks[k](...) end end
timer={Simple=function(_,fn) async[#async+1]=fn end,Exists=function(k) return timers[k]~=nil end,
    TimeLeft=function(k) return timers[k] end,Pause=function(k) timers[k]=-timers[k] end,
    UnPause=function(k) timers[k]=-timers[k] end}
local function advance(dt)
    now=now+dt
    local callbacks=async; async={}
    for _,fn in ipairs(callbacks) do fn() end
    hook.Run('Tick')
end
net=setmetatable({},{__index=function() return noop end})
concommand={Add=function(k,f) cmd[k]=f end}
util={AddNetworkString=noop}
local list,entities={},{}
player={GetAll=function() return list end}
ents={GetAll=function() return entities end}
local proto={valid=true,IsPlayer=no,IsNPC=no,IsWorld=no,IsWeapon=no,IsRagdoll=no,IsNextBot=no,
    IsScripted=no,GetParent=noop,IsVehicle=no,GetVehicle=noop,IsBot=no,IsAdmin=no,EyeAngles=function() return 1 end,
    WorldSpaceCenter=function() return 10 end,GetTable=function(self) return self end,GetNWEntity=noop,
    GetVelocity=function(self) return self.v end,GetLocalAngularVelocity=function(self) return self.av end,
    SetLocalVelocity=function(self,v) self.v=v end,SetLocalAngularVelocity=function(self,a) self.av=a end,
    GetPhysicsObjectCount=function(self) return #self.parts end,GetPhysicsObjectNum=function(self,n) return self.parts[n+1] end,
    IsEFlagSet=function(self) return self.ef end,AddEFlags=function(self) self.ef=true end,RemoveEFlags=function(self) self.ef=false end,
    GetInternalVariable=noop,NextThink=noop,GetNextPrimaryFire=function() return 0 end,GetNextSecondaryFire=function() return 0 end,
    GetClass=function(self) return self.class end,GetMoveType=function(self) return self.mt end,SetMoveType=function(self,v) self.mt=v end,
    GetPlaybackRate=function(self) return self.rate end,SetPlaybackRate=function(self,r) self.rate=r end,
    GetOwner=function(self) return self.owner end,EntIndex=function(self) return self.id end,Alive=function(self) return self.alive end,
    GetActiveWeapon=function(self) return self.weapons[1] end,GetWeapons=function(self) return self.weapons end,TakeDamageInfo=function(self,d) self.damage=self.damage+d:GetDamage() end}
local function make(t) return setmetatable(t,{__index=proto}) end
local phys={valid=true,moving=true,v=5,a=7,GetVelocity=proto.GetVelocity,IsAsleep=no,Wake=noop,
    GetAngleVelocity=function(self) return self.a end,AddAngleVelocity=function(self,n) self.a=self.a+n end,
    SetVelocity=proto.SetLocalVelocity,EnableMotion=function(self,b) self.moving=b; if not b then self.a=0; self.v=0 end end,
    IsMotionEnabled=function(self) return self.moving end}
local static={valid=true,IsMotionEnabled=no}
local plugin={BulletsTable={},Class_Bullet={},RunHook=function(_,k,b) return hook.Run('HG.Plugin.List[PhysBullet].Hooks['..k..']',b) end}
hg={organism={list={}},PhysBullet=plugin,RagdollOwner=function(e) return e.ply end}
local native=os.getenv('BZ_ZCITY_FIXTURE')
if native then
    local file=assert(io.open(native)); local source=file:read('*a');file:close()
    local method=assert(source:match('function PLUGIN.Class_Bullet:Think%(%)%s*.-\n\tend\n'))
    assert(load('local PLUGIN=...\n'..method))(plugin)
end
local function ply(i)
    local p=make({id=i,alive=true,IsPlayer=yes,rate=1,weapons={},damage=0})
    p.organism={owner=p,alive=true}
    hg.organism.list[p]=p.organism;list[i]=p;return p
end
local a,b,c=ply(1),ply(2),ply(3)
local w=make({id=4,owner=c,IsWeapon=yes,Think=yes,Step=yes,Heal=yes,CallbackTime=102,callback=yes,reload=103})
c.weapons={w}; timers.AnimCallback4=1.5
local grenade=make({class='ent_hg_grenade_rgd5',mt=6,Think=yes,timer=99,parts={phys,static},CreateTime=98})
local boxPhys=setmetatable({v=5,a=7,moving=true},{__index=phys})
local box=make({class='prop_physics',mt=6,parts={boxPhys}})
local door=make({class='func_door',mt=7,rate=1,v=7,av=4})
local npc=make({class='npc_zombie',mt=1,IsNPC=yes,rate=.8,v=13,av=0})
local rag=make({class='prop_ragdoll',IsRagdoll=yes,ply=c,mt=6,parts={static}})
c.FakeRagdoll=rag
entities={grenade,door,npc,rag,box}
local route
local busy=false
BZ={Damage={IsReplaying=no,Acquire=function(_,fn) route=fn end,Release=function() route=nil end},
    SetAnomalyActive=function(p,_,value) p.active=value end,Suppressed=function(p) return p.suppressed end,
    Schultz={Live=function(p) return IsValid(p) and p.alive end,Control=function(p) return not p.organism.otrub and not p.forced end,owners={}},
    Revenant={owners={}}}
for _,name in ipairs({'Mandom','Debt','Erasure','Evade'}) do BZ[name]={TemporalBusy=function() return busy end} end
local function dmg(amount,attacker,kind)
    return {n=amount,GetDamage=function(self) return self.n end,SetDamage=function(self,n) self.n=n end,
        GetDamageType=function() return kind end,SetDamageType=noop,GetAttacker=function() return attacker end,GetInflictor=function() return attacker end,
        SetAttacker=noop,SetInflictor=noop,SetDamageForce=noop,IsDamageType=function(_,mask) return (kind & mask)~=0 end}
end
function DamageInfo() return dmg(0,c,DMG_BULLET) end
include('bizarre/sh_config.lua')
include('bizarre/sh_timestop.lua')
include('bizarre/sv_timestop.lua')
local T=BZ.TimeStop
BZ.Mandom.Has=function(p) return p==c end
check(not T.Apply(c) and not T.owners[c],'MANDOM blocks TIME STOP only for its owner')
check(T.Apply(a) and T.Apply(b) and not T.Apply(a),'grant once')
for i,v in ipairs(T.C.thresholds) do check(T.Level(v)==i and T.C.duration[i]==i+1 and T.C.cooldown[i]==40+i*5,'levels') end
local function hurt(p,from,n,kind) hook.Run('HomigradDamage',p,dmg(n,from,kind or DMG_BULLET),1,p,n/100) end
hurt(a,a,25); hurt(a,c,15,DMG_FALL); hurt(a,c,10,DMG_POISON); hurt(a,c,10,0); advance(.01)
check(T.owners[a].score==0,'self, DOT, fall')
hurt(a,c,30); hurt(a,c,20); advance(.01); check(T.owners[a].score==50,'settled progression')
busy=true; check(not T.Start(a),'time conflict'); busy=false
a.organism.otrub=true; check(not T.Start(a),'unconscious'); a.organism.otrub=false
a.forced=true; check(not T.Start(a),'no control'); a.forced=false
check(T.Start(a) and not T.Start(b),'single preparation')
hurt(a,c,9); check(T.prep~=nil,'light wound'); hurt(a,c,8)
check(not T.Busy() and near(T.owners[a].ready,now+10),'interrupted')
advance(9.99); check(not T.Start(a),'penalty')
advance(.02); T.Add(a,1000); check(T.Start(a),'start')
advance(.79); check(T.prep and not T.world,'no premature freeze')
local bullet={Shooter=a,CreationTime=now-.2,LastUpdateTime=now-.1,LifeTime=1,Distance=1,DistanceTraveled=1,Die=function(self) self.died=true end}
plugin.BulletsTable[1]=bullet
BZ.Schultz.owners[a]={bullets={[bullet]=now+2}}
local deadline=BZ.Schultz.owners[a].bullets[bullet]
advance(.01)
check(T.world and T.Frozen(c) and not T.Frozen(b) and not T.Frozen(a),'separate budgets')
check(grenade.Think~=yes,'grenade Think shadowed')
check(not phys.moving and door.mt==0 and npc.mt==0 and grenade.ef,'physics, mover, NPC, fuse')
check(hg.organism.list[c]==nil and hg.organism.list[a] and not w:Heal() and not w:Step(),'organism and gun paused')
check(w.CallbackTime==math.huge and timers.AnimCallback4<0,'both native callback paths')
check(hook.Run('Should Fake Up',c)==false and hook.Run('PlayerSwitchWeapon',c)==true,'no fake-up or switch')
a.weapons={make({CarryEnt=box})}
hook.Run('Tick'); check(boxPhys.moving,'native hand pickup')
a.weapons={}; hook.Run('Tick'); check(not boxPhys.moving,'drop pins again')
local hit=dmg(27,a,DMG_BULLET)
check(route(rag,hit) and hit.n==0 and not T.Damage(rag,hit),'damage queued once')
rag.damage=0
local num,nLua=0,0
function a:FireBullets(data) assert(data.DisableLagComp); num=num+data.Num end
function w:FireLuaBullets(data) assert(data.DisableLagComp); nLua=nLua+data.Num end
check(T.Fire(a,{Num=1})==false and T.Fire(w,{Num=1,MaxPenLen=100})==false,'shot paths')
hurt(b,c,40); advance(1.99); check(T.owners[b].score==0 and not T.Frozen(b),'no progress in stop')
if native then plugin.Class_Bullet.Think(bullet); check(not bullet.died,'native hold precedes life expiry') end
advance(.02)
check(T.Frozen(b) and not T.Start(b),'counter budget exhausted')
check(hook.Run('PlayerUse',a,door)==nil and door.mt==7 and door.v==7 and door.av==4,'owner can use door')
advance(T.world.ends-now)
check(not T.Busy() and not hooks.Tick and not route and not hooks.Move,'no hooks leaked')
check(near(T.owners[a].ready,now+65) and T.owners[b].ready==0,'cd starts at release')
check(phys.moving and phys.v==5 and phys.a==7 and npc.mt==1 and npc.rate==.8 and not grenade.ef,'motion restored')
check(grenade.Think==yes,'grenade method restored')
check(near(grenade.timer,105) and near(w.reload,109) and near(w.CallbackTime,108) and timers.AnimCallback4==1.5,'clocks resumed')
check(w:Heal() and w:Step() and hg.organism.list[c]==c.organism and c.rate==1,'native state restored')
check(near(BZ.Schultz.owners[a].bullets[bullet],deadline+6) and near(now-bullet.CreationTime,.21),'bullet lifetime and ricochet')
if native then advance(.01); plugin.Class_Bullet.Think(bullet); check(bullet.died,'native trace budget resumed') end
T.Finish(); check(rag.damage==27 and num==1 and nLua==1,'exactly once')
plugin.BulletsTable={}
local function start()
    check(T.Start(b),'reacquire')
    advance(.81)
    check(T.world~=nil,'held')
end
for _,event in ipairs({'PlayerDeath','PlayerSilentDeath','PlayerDisconnected','PlayerSpawn','PreCleanupMap','ZB_EndRound'}) do
    start()
    T.Damage(c,dmg(1,b,DMG_CLUB))
    hook.Run(event,b)
    check(not T.Busy() and not T.owners[b] and phys.moving and not hooks.Move,event)
    T.Apply(b)
end
check(c.damage==4,'round and cleanup discard queued events')
start()
OverrideSpawn=true; hook.Run('PlayerSpawn',b); OverrideSpawn=nil
check(T.Busy() and T.owners[b],'technical spawn')
T.Damage(c,dmg(5,a,DMG_BLAST)); hook.Run('PlayerDeath',c)
OverrideSpawn=true; hook.Run('PlayerSpawn',c); OverrideSpawn=nil
check(hook.Run('PlayerCanPickupWeapon',c,w)==nil and hook.Run('PlayerSwitchWeapon',c)==nil,'allow REINCARNATION loadout')
advance(.01)
check(hook.Run('PlayerCanPickupWeapon',c,w)==false and not w:Heal(),'lock new inventory after native Give')
check(T.Frozen(c),'new life frozen without stale damage')
local fresh=make({class='ent_hg_grenade_m67',mt=6,parts={},Think=yes,timer=now})
local born=now
hook.Run('OnEntityCreated',fresh); advance(.01)
check(fresh.ef and fresh.Think~=yes,'new projectile')
advance(.35)
T.Suppress(b); check(not T.Busy() and c.damage==4 and phys.moving,'FINAL REQUIEM')
check(near(fresh.timer,born+.35) and fresh.Think==yes,'time since new projectile')
T.Reset();check(not hooks.HomigradDamage and not hooks.Tick and not next(T.owners),'idle')
print('TIME STOP checks',checks,native and 'native Class_Bullet:Think + mocked world' or 'mocked world')
