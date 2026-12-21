-- Server mock: real router, authoritative timing, collision sweep and cleanup.
SERVER=true; CLIENT=false; BZ={}; local now=10; function CurTime() return now end
dofile('tests/fixtures/locale.lua')

local function noop() end
function IsValid(v) return type(v)=='table' and not v.invalid end
function isfunction(v) return type(v)=='function' end
function ErrorNoHalt(s) error(s) end
local V={}; V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__mul(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
function V:LengthSqr() return self.x^2+self.y^2+self.z^2 end
function V:DistToSqr(b) return (self-b):LengthSqr() end
function V:Angle() return {x=self.x,y=self.y,z=self.z} end
function V:Normalize() local n=math.sqrt(self:LengthSqr()); self.x,self.y,self.z=self.x/n,self.y/n,self.z/n end
vector_origin=Vector()
DMG_BULLET=1; DMG_BUCKSHOT=2; DMG_CLUB=4; DMG_SLASH=8; DMG_BLAST=16; DMG_ENERGYBEAM=32; DMG_SHOCK=64; DMG_FALL=128; MOVETYPE_WALK=2; MASK_PLAYERSOLID=1; CHAN_AUTO=0; IN_ATTACK=1; IN_ATTACK2=2
local h,t,r={},{},{}; local sent,fx,sounds,ready,nativeHits=0,0,0,0,0
hook={GetTable=function() return h end,Add=function(e,id,f) h[e]=h[e] or {}; h[e][id]=f end,Remove=function(e,id) if h[e] then h[e][id]=nil end end,Run=function(e,...) for _,f in pairs(h[e] or {}) do local a=f(...); if a~=nil then return a end end end}
timer={Create=function(id,delay,n,f) t[id]={at=now+delay,reps=n,delay=delay,fn=f} end,Exists=function(id) return t[id]~=nil end,Remove=function(id) t[id]=nil end}
local function advance(at)
    while true do
        local id,entry
        for k,v in pairs(t) do if v.at<=at+1e-8 and (not entry or v.at<entry.at) then id,entry=k,v end end
        if not entry then break end
        now=entry.at
        if entry.reps==1 then t[id]=nil else entry.at=now+entry.delay end
        entry.fn()
    end
    now=at
end
local wall,ledge,occupied=false,false,false; local traces=0
util={AddNetworkString=noop,IsInWorld=function() return true end,TraceHull=function(q)
    traces=traces+1
    if q.start:DistToSqr(q.endpos)<0.01 then return {Hit=occupied,StartSolid=occupied} end
    if q.start.z>q.endpos.z+10 then return {Hit=not ledge,HitNormal=Vector(0,0,1),HitPos=Vector(q.endpos.x,q.endpos.y,0)} end
    return {Hit=wall,StartSolid=false}
end}
local finals,ids=0,{}; local channel,poseIndex; net={Start=function(n) channel=n; poseIndex=nil end,WriteEntity=noop,WriteBool=noop,WriteUInt=function(i,bits) if channel=='bz_evade_sound' then assert(bits==8); sounds=sounds+i else assert(bits==5); poseIndex=i end end,WriteVector=noop,WriteFloat=noop,Send=function() sent=sent+1; if channel=='bz_evade_pose' and poseIndex~=0 then if poseIndex>=16 then finals=finals+1; assert(BZ.EvadePoses[poseIndex-16]) else fx=fx+1; ids[#ids+1]=poseIndex; assert(BZ.EvadePoses[poseIndex]) end end end,Receive=function(n,f) r[n]=f end}
local globalRecipients=0
function RecipientFilter() return {AddPVS=noop,AddPlayer=noop,AddAllPlayers=function() globalRecipients=globalRecipients+1 end} end
local downloads={}
resource={AddFile=function(path) downloads[path]=true end}; concommand={Add=noop}
local function player(x)
    local p={pos=Vector(x,0,0),alive=true,nw={},moves=0,ground=true}
    function p:IsPlayer() return true end; function p:Alive() return self.alive end; function p:IsBot() return true end
    function p:IsWorld() return false end; function p:InVehicle() return self.vehicle end; function p:GetMoveType() return MOVETYPE_WALK end
    function p:GetPos() return self.pos end; function p:SetPos(v) self.pos=v; self.moves=self.moves+1 end
    function p:EyePos() return self.pos+Vector(0,0,64) end; function p:SetEyeAngles(a) self.aim=a end; function p:GetActiveWeapon() return self.weapon end
    function p:WorldSpaceCenter() return self.pos+Vector(0,0,36) end; function p:GetForward() return Vector(1,0,0) end
    function p:IsOnGround() return self.ground end; function p:Crouching() return false end
    function p:GetHull() return Vector(-16,-16,0),Vector(16,16,72) end; p.GetHullDuck=p.GetHull
    function p:GetNetVar(_,d) return d end; function p:SetNWInt(k,v) self.nw[k]=v end; p.SetNWFloat=p.SetNWInt
    function p:EmitSound() sounds=sounds+1 end; p.ChatPrint=noop
    return p
end
BZ.Body=function(p) return p.rag or p end; BZ.PlayerOfBody=function(e) return IsValid(e) and e.IsPlayer and e:IsPlayer() and e or nil end
BZ.SetAnomalyActive=function(p,id,on) p.nw[id]=on end; BZ.AudioCue=function(p,id) assert(id==0); ready=ready+1 end
local native=function(p,d) nativeHits=nativeHits+1; return 'native' end
hook.Add('EntityTakeDamage','homigrad-damage',native)
dofile('lua/bizarre/sh_evade.lua'); dofile('lua/bizarre/sv_damage.lua'); dofile('lua/bizarre/sv_evade.lua')
local E,C,D=BZ.Evade,BZ.EvadeConfig,BZ.Damage; local ID='BZ.Evade'
for _,path in ipairs({C.SoundMaster,C.SoundMono}) do
    assert(downloads['sound/'..path])
    local f=assert(io.open('sound/'..path,'rb'))
    local bytes=f:read('*a'); f:close()
    if path==C.SoundMaster then assert(#bytes==14963)
    else assert(#bytes==22094 and bytes:sub(1,4)=='RIFF' and bytes:sub(9,12)=='WAVE') end
end
local function phase(p) return p.nw['BZ.Evade.Phase'] end
local function deadline(p) return p.nw['BZ.Evade.End'] end
local function hit(p,a,kind)
    local d={damage=25,kind=kind or DMG_BULLET,force=Vector(1,1,1)}
    function d:GetDamage() return self.damage end; function d:GetAttacker() return a end
    function d:IsDamageType(mask) return math.floor(mask/self.kind)%2==1 end
    function d:SetDamage(v) self.damage=v end; function d:SetDamageForce(v) self.force=v end
    local ret=h.EntityTakeDamage['homigrad-damage'](p,d); return d,ret
end
local p,q=player(0),player(-100)
local function gun(q,rounds,stuck,miss)
    local w={ishgweapon=true,Primary={Wait=.1},rounds=rounds,shots=0,NoDrop=false}
    function w:GetOwner() return q end; function w:Clip1() return self.rounds end
    function w:GetNextPrimaryFire() return self.next or 0 end
    function w:PrimaryAttack(broadcast)
        assert(broadcast and q.aim); if stuck then return end
        self.rounds=self.rounds-1; self.shots=self.shots+1; self.next=now+.1
        if not miss then assert(hit(p,q).damage==0) end
    end
    q.weapon=w; return w
end
assert(not next(t)); assert(not E.Activate(p)); assert(E.Apply(p)); assert(not next(t))
assert(hit(p,q).damage==25); assert(E.Activate(p)); assert(phase(p)==1 and deadline(p)==13); assert(not E.Activate(p))
local cmd={n=0,RemoveKey=function(self) self.n=self.n+1 end}; h.StartCommand[ID](p,cmd); assert(cmd.n==2 and h.PlayerCanLegAttack[ID](p)==false)
assert(hit(p,q,DMG_FALL).damage==25 and phase(p)==1); assert(hit(p,p).damage==25 and phase(p)==1)
advance(13); assert(phase(p)==3 and deadline(p)==23 and not h.StartCommand[ID]); assert(hit(p,q).damage==25)
advance(23); assert(phase(p)==0 and ready==1 and not next(t))
-- Melee is one dodge only, then cooldown immediately.
assert(E.Activate(p)); assert(hit(p,q,DMG_CLUB).damage==0 and phase(p)==3 and not E.IsCaptured(q)); assert(hit(p,q,DMG_CLUB).damage==25); advance(deadline(p))
-- Magazine depletion with actual native attack calls, third-party immunity and lock.
local w=gun(q,8); local beginFx=fx; local beginPos=p:GetPos(); assert(E.Activate(p)); advance(now+.1); PenetrationGlobal=9; MaxPenLenGlobal=12
assert(hit(p,q).damage==0 and p:GetPos():DistToSqr(beginPos)<18^2 and PenetrationGlobal==nil and MaxPenLenGlobal==nil and E.IsCaptured(q) and w.NoDrop and phase(p)==2)
local third=player(-200); assert(hit(p,third).damage==0 and not E.IsCaptured(third))
local c={ClearButtons=function(self) self.clear=true end,ClearMovement=function(self) self.move=true end,SetImpulse=function(self,v) self.impulse=v end,SetViewAngles=function(self,a) self.aim=a end,AddKey=function(self,k) self.key=k end}; h.StartCommand[ID](q,c); assert(c.clear and c.move and c.impulse==0 and c.aim and c.key==IN_ATTACK2)
assert(h.PlayerSwitchWeapon[ID](q)==true and h.PlayerDropWeapon[ID](q)==true and h.PlayerCanLegAttack[ID](q)==false)
advance(now+1.7); assert(w.rounds==0 and w.shots==8 and fx==beginFx+9 and not E.IsCaptured(q) and w.NoDrop==false and phase(p)==3); advance(deadline(p)); assert(phase(p)==0)
-- Real shots that miss still animate the chain.
w=gun(q,5,false,true); assert(E.Activate(p)); assert(hit(p,q).damage==0); local oldFx,oldFinals=fx,finals
advance(now+1.5); assert(finals==oldFinals+1); assert(w.rounds==0 and fx==oldFx+5 and phase(p)==3); advance(deadline(p))
-- Death/disconnect/invalid weapon and stalled native fire release without leakage.
for _,case in ipairs({'death','disconnect','weapon','stall','ownerDeath'}) do
    q.alive=true; w=gun(q,20,case=='stall'); assert(E.Activate(p)); assert(hit(p,q).damage==0 and E.IsCaptured(q))
    if case=='death' then q.alive=false; hook.Run('DoPlayerDeath',q)
    elseif case=='disconnect' then hook.Run('PlayerDisconnected',q)
    elseif case=='weapon' then w.invalid=true; advance(now+.05)
    elseif case=='stall' then advance(now+5.1)
    else hook.Run('PlayerDeath',p) end
    assert(not E.IsCaptured(q)); if not w.invalid then assert(w.NoDrop==false) end
    if case=='ownerDeath' then assert(not p.nw.evade); assert(E.Apply(p)) else advance(deadline(p)); if phase(p)==3 then advance(deadline(p)) end end
    assert(phase(p)==0)
end
q.alive=true; q.weapon=nil
-- Closed wall, cliff, occupied place: dodge on the spot.
for _,case in ipairs({'wall','ledge','occupied'}) do
    wall=case=='wall'; ledge=case=='ledge'; occupied=case=='occupied'; local moves=p.moves
    assert(E.Activate(p)); assert(hit(p,q).damage==0 and p.moves==moves); advance(deadline(p)); advance(deadline(p)); assert(phase(p)==0)
end
wall,ledge,occupied=false,false,false
local mirrors=0; assert(D.Acquire('mirror',function(nextDamage,e,d) mirrors=mirrors+1; return nextDamage(e,d) end))
assert(E.Apply(q)); assert(E.Activate(p)); assert(E.Activate(q)); local a=player(-200)
assert(hit(p,a).damage==0 and mirrors==0); assert(hit(q,a).damage==0 and mirrors==0)
assert(E.Remove(p)); assert(E.IsLocked(q)); assert(hit(p,a).damage==25 and mirrors==1)
assert(E.Remove(q)); D.Release('mirror'); assert(not next(t) and h.EntityTakeDamage['homigrad-damage']==native and not h.PlayerDeath[ID])
assert(E.Apply(p)); w=gun(q,10); assert(E.Activate(p)); assert(hit(p,q).damage==0 and E.IsCaptured(q)); E.Reset(); assert(not E.IsCaptured(q) and not next(t) and w.NoDrop==false and not p.nw.evade)
print('STYLISH EVADE: 3s, single melee, forced native magazine, third-party dodges, death/disconnect/stall/cleanup, collision and independent owners OK')
-- Removable QA command: no timers while armed, real native forced shots,
-- repeated capture, no physical motion per subsequent bullet, no cooldown.
local function noStyleTimers() for id in pairs(t) do if id~="BZ.Damage.Router" then return false end end; return true end
local commands={}; concommand.Add=function(n,f) commands[n]=f end
local admin=player(-400); local outsider=player(-500); local selected=p
function admin:IsAdmin() return true end; function outsider:IsAdmin() return false end
function admin:GetEyeTrace() return {Entity=selected} end
function outsider:GetEyeTrace() return {Entity=selected} end
for i,v in ipairs({p,q,admin,outsider}) do
    v.UserID=function() return i end; v.Nick=function() return 'tester'..i end
end
_G.player={GetAll=function() return {p,q,admin,outsider} end}
dofile('lua/autorun/server/bz_evade_test.lua')
local command=assert(commands.bz_evade_test)
command(outsider,nil,{}); assert(not E.IsTest(p))
command(admin,nil,{}); assert(E.IsTest(p) and phase(p)==1 and noStyleTimers() and p.nw.evade and not E.IsLocked(p))
advance(now+60); assert(phase(p)==1 and noStyleTimers())
for i=1,3 do
    w=gun(q,5,false,true); local moves=p.moves; local before=p:GetPos(); local oldFx=fx
    assert(hit(p,q).damage==0 and E.IsCaptured(q)); assert(p:GetPos():DistToSqr(before)<8^2)
    local after=p:GetPos(); local moved=p.moves
    advance(now+1.6); assert(w.rounds==0 and fx==oldFx+6 and phase(p)==1 and E.IsTest(p) and not E.IsCaptured(q))
    assert(p.moves==moved and p:GetPos():DistToSqr(after)==0 and moved<=moves+1 and noStyleTimers())
end
assert(hit(p,q,DMG_CLUB).damage==0 and phase(p)==1 and noStyleTimers())
w=gun(q,15); assert(hit(p,q).damage==0 and E.IsCaptured(q)); command(admin,nil,{'1','off'})
assert(not E.IsTest(p) and not p.nw.evade and not E.IsCaptured(q) and not next(t) and w.NoDrop==false)
-- A pre-existing normal grant remains when the temporary mode is disabled.
assert(E.Apply(p)); command(admin,nil,{'tester1','on'}); assert(E.IsTest(p)); command(admin,nil,{'off'})
assert(not E.IsTest(p) and p.nw.evade and phase(p)==0 and not next(t)); assert(E.Activate(p)); E.Reset()
-- Death/cleanup clears even an idle test owner.
command(admin,nil,{}); assert(E.IsTest(p)); hook.Run('PlayerDeath',p); assert(not E.IsTest(p) and not next(t) and not h.StartCommand[ID])
print('STYLE test command: admin-only, crosshair/userid/name, idle >60s, three repeated forced magazines, single melee, no chain teleport, disable during burst, original grant, death cleanup OK')

assert(#BZ.EvadePoses==12 and #BZ.EvadeStyles==4)
for i,g in ipairs(BZ.EvadeStyles) do
    for _,side in ipairs({-1,1}) do
        local first=BZ.EvadeChoosePose(i,nil,side,0); assert(BZ.EvadePoses[first].side==side)
        local second=BZ.EvadeChoosePose(i,first,0,0)
        local third=BZ.EvadeChoosePose(i,second,0,0,first)
        assert(first~=second and third~=first and third~=second)
        assert(BZ.EvadeChoosePose(i,third,0,0,second)==first)
    end
end
print('STYLE: 4 styles, 12 valid pose IDs, directional first choice, no two-pose loop, finale only on magazine depletion OK')

-- A transient failure on the first bullet must not prevent capture on the
-- next bullet. Re-grants and active native-hook replacement stay independent.
assert(E.Apply(p)); assert(E.Activate(p)); q.weapon=nil
assert(hit(p,q).damage==0 and not E.IsCaptured(q) and phase(p)==2)
w=gun(q,5); advance(now+.10)
assert(hit(p,q).damage==0 and E.IsCaptured(q))
advance(now+1.6); assert(w.rounds==0 and phase(p)==3)
assert(E.Remove(p)); assert(E.Apply(p)); assert(E.Activate(p))
w=gun(q,4); assert(hit(p,q).damage==0 and E.IsCaptured(q))
assert(E.Remove(p)); assert(not E.IsCaptured(q) and w.NoDrop==false)
assert(E.Apply(p)); assert(E.Activate(p)); w=gun(q,4)
-- Replacing the native hook in between grants/commands must rebind promptly.
local newer=function() nativeHits=nativeHits+1; return 'new native' end
hook.Add('EntityTakeDamage','homigrad-damage',newer)
h.StartCommand[ID](p,cmd)
assert(hit(p,q).damage==0 and E.IsCaptured(q))
advance(now+1.4); assert(w.rounds==0 and phase(p)==3); E.Reset()
assert(h.EntityTakeDamage['homigrad-damage']==newer)
hook.Add('EntityTakeDamage','homigrad-damage',native)
-- Both test-ready players may shoot; idle test status isn't a shooter lock.
assert(E.SetTest(p,true)); assert(E.SetTest(q,true)); w=gun(q,6)
assert(hit(p,q).damage==0 and E.IsCaptured(q))
-- A temporary change of owner body cannot cancel an already armed defense.
local rag=player(0); p.rag=rag; rag.owner=p
local originalResolver=BZ.PlayerOfBody
BZ.PlayerOfBody=function(e) return IsValid(e) and e.owner or originalResolver(e) end
assert(hit(rag,q).damage==0)
advance(now+1.7)
assert(w.rounds==0 and E.IsTest(p) and phase(p)==1 and not E.IsCaptured(q))
p.rag=nil; BZ.PlayerOfBody=originalResolver; E.Reset()
-- Explicit repeated ON and a test burst whose expiry is reached before the
-- timer callback must both remain armed.
assert(E.SetTest(p,true)); assert(E.SetTest(p,true))
w=gun(q,5); assert(hit(p,q).damage==0 and E.IsCaptured(q))
local late=deadline(p); now=late+.001
w=gun(q,3); assert(hit(p,q).damage==0 and E.IsCaptured(q))
advance(now+1.1); assert(w.rounds==0 and phase(p)==1)
E.Reset(); assert(not next(t))
print('STYLE regression: retry after failed capture, re-grant, native-hook replacement, dual idle test, temporary ragdoll, late expiry and repeated ON OK')

-- Source-shaped Z-City integration: PrimaryAttack(true) merely broadcasts,
-- whereas Shoot(true) overrides drawBullet/CanUse. A weapon whose ordinary
-- attack refuses to fire must nevertheless spend rounds through native Shoot.
local fakeCalls,ragBroadcasts=0,0
local oldFake=function(who) fakeCalls=fakeCalls+1; return 'native fake' end
hg={Fake=oldFake}
net.Broadcast=function() assert(channel=='hgwep shoot'); ragBroadcasts=ragBroadcasts+1 end
local function hgGun(who,rounds,target)
    local w=gun(who,rounds)
    w.Primary.Next=0; w.Primary.NextFire=0
    function w:PrimaryAttack(broadcast)
        assert(broadcast); self.normal=(self.normal or 0)+1
        return self:Shoot() -- actual Z-City PrimaryAttack does not pass override
    end
    function w:Shoot(override)
        if not override then return false end
        assert(who.aim and self:Clip1()>0)
        self.shots=self.shots+1
        self.Primary.Next=now+self.Primary.Wait*1.1
        -- Z-City dispatches the damage synchronously BEFORE taking ammo.
        assert(hit(target,who).damage==0)
        self.rounds=self.rounds-1
    end
    return w
end
q.alive=true; q.invalid=nil; p.rag=nil; q.rag=nil
assert(E.SetTest(p,true))
w=hgGun(q,6,p)
assert(hit(p,q).damage==0 and E.IsCaptured(q))
assert(hg.Fake~=oldFake and hg.Fake(q)==false and fakeCalls==0)
assert(q.fakecd>now)
assert(hg.Fake(third)=='native fake' and fakeCalls==1)
local initialBroadcasts=ragBroadcasts
advance(now+2)
assert(w.rounds==0 and w.shots==6 and not w.normal and ragBroadcasts==initialBroadcasts+6)
assert(hg.Fake==oldFake and not E.IsCaptured(q) and phase(p)==1)
-- A live ragdoll can be the shooter, including attribution via rag.ply
-- and a fake weapon entity pointing back to its actual SWEP.
local shooterRag={ply=q}
function shooterRag:WorldSpaceCenter() return q:WorldSpaceCenter() end
q.rag=shooterRag
local move=q.GetMoveType; q.GetMoveType=function() return 0 end
w=hgGun(q,4,p)
q.ActiveWeapon=w; q.weapon=nil -- Z-City retains ActiveWeapon when fake
local d={damage=30,kind=DMG_BULLET,force=Vector(1,1,1)}
function d:GetDamage() return self.damage end
function d:GetAttacker() return shooterRag end
function d:GetInflictor() return {weapon=w} end
function d:IsDamageType(mask) return math.floor(mask/self.kind)%2==1 end
function d:SetDamage(v) self.damage=v end
function d:SetDamageForce(v) self.force=v end
-- Run the separate pre-native hook: even if another addon replaces the
-- named organism callback, cancellation and capture do not depend on it.
assert(h.EntityTakeDamage[ID](p,d)==true and d.damage==0 and E.IsCaptured(q))
assert(not h.CanControlFake or not h.CanControlFake[ID])
assert(h['Should Fake Up'][ID](q)==false and hg.Fake(q)==false)
advance(now+1.6)
assert(w.rounds==0 and w.shots==4 and not E.IsCaptured(q) and hg.Fake==oldFake)
q.rag=nil; q.GetMoveType=move; q.ActiveWeapon=nil; q.weapon=nil
-- Independent high-priority protection must not run for damage replay.
local originalReplay=D.IsReplaying; D.IsReplaying=function() return true end
d.damage=30
assert(h.EntityTakeDamage[ID](p,d)==nil and d.damage==30)
D.IsReplaying=originalReplay
-- Releasing the last owner must remove both the guard and router.
E.Reset(); assert(not next(t) and hg.Fake==oldFake and not h.EntityTakeDamage[ID])
print('Z-City adapter regression: native Shoot(true), broadcast, fake guard/restoration, ragdoll shooter + fake weapon resolution, early damage guard, replay exclusion and cleanup OK')

assert(E.SetTest(p,true)); w=hgGun(q,8,p)
assert(hit(p,q).damage==0 and E.IsCaptured(q))
q.organism={otrub=true}
assert(hg.Fake(q,nil,true)=='native fake' and not E.IsCaptured(q) and hg.Fake==oldFake)
q.organism=nil
advance(now+C.Gap+.01)
w=hgGun(q,8,p); assert(hit(p,q).damage==0 and E.IsCaptured(q))
q.alive=false; hook.Run('DoPlayerDeath',q)
assert(not E.IsCaptured(q) and hg.Fake==oldFake and w.NoDrop==false)
q.alive=true; E.Reset(); assert(not next(t))
print('Z-City forced physiological ragdoll transition and death release OK')

-- Cross-client delivery and server-side sandbox/collateral guards.
assert(E.SetTest(p,true)); w=hgGun(q,8,p)
local beforeRecipients=globalRecipients
assert(hit(p,q).damage==0 and E.IsCaptured(q) and globalRecipients>beforeRecipients)
assert(q.aim==nil or type(q.aim)=='table')
local upper=BZ.EvadeAimPoint(p); assert(upper.z>p:WorldSpaceCenter().z and upper.z<p:EyePos().z)
for _,name in ipairs({'PlayerSpawnProp','PlayerGiveSWEP','PlayerSpawnSWEP','CanTool','CanProperty','PhysgunPickup','PlayerSpawnSENT'}) do
    assert(h[name][ID](q)==false and h[name][ID](third)==nil)
end
assert(hit(third,q).damage==0 and hit(third,p).damage==25)
assert(hit(p,third).damage==0) -- independent attacks still dodge
advance(now+2); assert(not E.IsCaptured(q))
assert(hit(third,q).damage==25 and h.PlayerSpawnProp[ID](q)==nil)
E.Reset(); assert(not h.PlayerSpawnProp[ID] and not h.CanTool[ID])
-- Rollback affects choreography only, and the new selection spans families.
local legacy=false
GetConVar=function(n) if n=='bz_evade_legacy_poses' then return {GetBool=function() return legacy end} end end
local seen={}
for roll=0,120 do seen[BZ.EvadeBurstPose(1,1,0,roll,2)]=true end
assert(seen[12] and seen[7] and seen[5] and not seen[1] and not seen[2])
legacy=true
for roll=0,120 do assert(BZ.EvadeBurstPose(1,1,0,roll,2)==BZ.EvadeChoosePose(1,1,0,roll,2)) end
print('STYLE: reliable all-client poses, upper-chest aim, sandbox locks, no collateral during capture, release and rollback OK')

-- Source-shaped Z-City kick callback: side effects happen after trace, not
-- only through DamageInfo. A dodged kick must never reach these statements.
NULL={invalid=true}
function DamageInfo()
    local d={damage=0}
    function d:GetDamage() return self.damage end; function d:SetDamage(v) self.damage=v end
    function d:SetAttacker(v) self.attacker=v end; function d:GetAttacker() return self.attacker end
    function d:SetInflictor(v) self.inf=v end; function d:GetInflictor() return self.inf end
    function d:SetDamageType(v) self.kind=v end
    function d:IsDamageType(mask) return math.floor(mask/self.kind)%2==1 end
    function d:SetDamageForce(v) self.force=v end; function d:SetDamagePosition(v) self.position=v end
    return d
end
local hitsKick,forces,fakes=0,0,0
local function kickCallback(attacker)
    local tr=util.TraceHull({start=Vector(),endpos=Vector(0,0,72)})
    if tr.Hit and IsValid(tr.Entity) then
        hitsKick=hitsKick+1; forces=forces+1; fakes=fakes+1
        hit(tr.Entity,attacker,DMG_CLUB)
    end
end
local realTrace=util.TraceHull
local kickTrace=function(data)
    if not data.mins then return {Hit=true,Entity=p,HitPos=p:GetPos(),Fraction=.5} end
    return realTrace(data)
end
util.TraceHull=kickTrace
local meta={}
function FindMetaTable(name) if name=='Player' then return meta end end
function meta:LegAttack() self.CustomAnimCallbacks={[.33]=kickCallback} end
local nativeLeg=meta.LegAttack
function q:GetNWString(k) return 'kick_pistol_base' end
-- Existing windup before activation.
meta.LegAttack(q)
assert(E.Apply(p)); assert(E.Activate(p)); local prevSounds=sounds; local prevReady=ready
h.CalcMainActivity[ID..'.Kick'](q)
q.CustomAnimCallbacks[.33](q)
assert(phase(p)==3 and hitsKick==0 and forces==0 and fakes==0 and sounds==prevSounds+1)
assert(util.TraceHull==kickTrace and meta.LegAttack==nativeLeg and not h.CalcMainActivity[ID..'.Kick'])
advance(deadline(p)); assert(ready==prevReady+1 and phase(p)==0)
-- New kick after activation uses the method wrapper. Unarmed kick remains native.
assert(E.SetTest(p,true)); assert(meta.LegAttack~=nativeLeg)
meta.LegAttack(q); q.CustomAnimCallbacks[.33](q)
assert(phase(p)==1 and hitsKick==0 and sounds==prevSounds+2)
E.Reset(); meta.LegAttack(q); q.CustomAnimCallbacks[.33](q)
assert(hitsKick==1 and forces==1 and fakes==1 and util.TraceHull==kickTrace)
util.TraceHull=realTrace
print('STYLE: native kick trace cancellation before force/ragdoll, one dodge sound, cooldown Token, late windup and wrapper cleanup OK')

-- Aim offset remains close to torso and is interpolated, not a cursor snap.
local track={}
local initial=BZ.EvadeAimPoint(p)
BZ.EvadeAimStep(track,p,2,now)
assert(BZ.EvadeTrackedPoint(track,p,now):DistToSqr(initial)<1e-8)
local mid=BZ.EvadeTrackedPoint(track,p,now+.05)
local endAt=BZ.EvadeTrackedPoint(track,p,now+.10)
assert(mid:DistToSqr(initial)>0 and mid:DistToSqr(initial)<endAt:DistToSqr(initial))
for id=1,12 do
    BZ.EvadeAimStep(track,p,id,now+id*.2)
    assert(BZ.EvadeTrackedPoint(track,p,now+id*.2+.11):DistToSqr(initial)<=9^2+7^2+.01)
end
print('STYLE: bounded silhouette aim with smooth interpolation OK')
-- Rapid external attacks during captured burst are all audible, even if
-- pose throttle combines their visual motion.
assert(E.SetTest(p,true)); w=hgGun(q,8,p)
assert(hit(p,q).damage==0 and E.IsCaptured(q))
local beforeSounds=sounds; local beforeFx=fx
for i=1,4 do assert(hit(p,third).damage==0) end
assert(sounds==beforeSounds+4 and fx<=beforeFx+1)
E.Reset()
print('STYLE: sound on every external dodge independently of pose throttle OK')

-- Real shot audio remains one event per round, including multi-round native
-- decrements and normal cooldown. Native engine mixing is not mocked.
assert(E.SetTest(p,true)); w=hgGun(q,8,p)
local beforeSound=sounds
assert(hit(p,q).damage==0)
function w:Shoot(force)
    assert(force); self.rounds=self.rounds-2; self.shots=self.shots+2
    self.Primary.Next=now+self.Primary.Wait
end
advance(now+2)
assert(w.rounds==0 and sounds==beforeSound+9)
E.Reset()
print('STYLE: multi-round native decrements preserve one audio event per round OK')

-- Native disarm/knockback, delayed until after the attack stack, correct weapon
-- even when another weapon was selected; no unrelated drop for kicks.
local simpleSerial=0
timer.Simple=function(delay,fn)
    simpleSerial=simpleSerial+1; timer.Create('test.simple.'..simpleSerial,delay,1,fn)
end
local disarmed,knocked={},{}
hg.drop=function(who,weapon)
    timer.Simple(0,function()
        assert(who==q and weapon:GetOwner()==who)
        disarmed[#disarmed+1]=weapon; weapon.owner=nil
    end)
end
hg.Fake=function(who,rag,nofree,force)
    assert(force); knocked[#knocked+1]=who
end
local function meleeWeapon(class)
    local w={owner=q}
    function w:GetClass() return class end
    function w:IsWeapon() return true end
    function w:GetOwner() return self.owner end
    return w
end
local knife=meleeWeapon('weapon_melee'); local hands=meleeWeapon('weapon_hands_sh')
local unrelated=meleeWeapon('weapon_rifle'); q.weapon=unrelated
local function melee(inf)
    local d=DamageInfo(); d:SetAttacker(q); d:SetInflictor(inf); d:SetDamage(20); d:SetDamageType(DMG_CLUB)
    assert(h.EntityTakeDamage[ID](p,d)==true and d.damage==0)
end
assert(E.SetTest(p,true))
melee(knife); assert(#disarmed==0 and #knocked==0); advance(now+.1)
assert(#disarmed==1 and disarmed[1]==knife and #knocked==1 and unrelated.owner==q)
melee(hands); advance(now+.1); assert(#disarmed==1 and #knocked==2)
melee(q); advance(now+.1); assert(#disarmed==1 and #knocked==3)
melee(meleeWeapon('weapon_melee')); E.Reset(); advance(now+.1)
assert(#disarmed==1 and #knocked==3 and not next(t))
print('STYLE: melee disarm actual weapon, delayed native ragdoll, fists/kick no unrelated drop, pending reset OK')
