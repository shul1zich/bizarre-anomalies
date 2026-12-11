-- Lifecycle and adapter tests using fake Source entities. No actual GMod physics or audio.
local now,scans,spawned,blasts,fx=0,0,0,0,0
local hooks,timers,doors,props,players={},{},{},{},{}
local function noop() end
local function count(t) local n=0; for _ in pairs(t) do n=n+1 end; return n end
function CurTime() return now end
function isfunction(x) return type(x)=='function' end
function isstring(x) return type(x)=='string' end
function IsValid(x) return type(x)=='table' and x.valid==true end
function math.Rand(a,b) return (a+b)/2 end
function math.Clamp(x,a,b) return math.max(a,math.min(b,x)) end
function math.NormalizeAngle(x) return (x+180)%360-180 end
function math.AngleDifference(a,b) return math.NormalizeAngle(a-b) end
unpack=table.unpack
local V={}; V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function isvector(x) return getmetatable(x)==V end
function Angle(p,y,r) return {p=p or 0,y=y or 0,r=r or 0,angle=true} end
function isangle(a) return type(a)=='table' and a.angle end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__mul(a,b) if type(a)=='number' then a,b=b,a end; return Vector(a.x*b,a.y*b,a.z*b) end
function V:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function V:LengthSqr() return self:Dot(self) end
function V:Length() return math.sqrt(self:LengthSqr()) end
function V:DistToSqr(b) return (self-b):LengthSqr() end
function V:Distance(b) return math.sqrt(self:DistToSqr(b)) end
function V:GetNormalized() local l=self:Length(); return self*(l>0 and 1/l or 0) end
function V:Normalize() local v=self:GetNormalized(); self.x,self.y,self.z=v.x,v.y,v.z end
function V:Rotate(a)
    local r,p,y=math.rad(a.r),math.rad(a.p),math.rad(a.y)
    local x,yy,z=self.x,self.y*math.cos(r)-self.z*math.sin(r),self.y*math.sin(r)+self.z*math.cos(r)
    x,z=x*math.cos(p)+z*math.sin(p),-x*math.sin(p)+z*math.cos(p)
    self.x=x*math.cos(y)-yy*math.sin(y); self.y=x*math.sin(y)+yy*math.cos(y); self.z=z
end
function V:Angle() return Angle(0,math.deg(math.atan(self.y,self.x)),0) end
vector_origin=Vector(); MASK_SHOT=4; MASK_SOLID=5; DMG_CLUB=128; SOLID_NONE=0; MOVETYPE_WALK=2; IN_USE=1; IN_RELOAD=2; IN_DUCK=4; IN_JUMP=8; MASK_PLAYERSOLID=1; MASK_SOLID_BRUSHONLY=2; COLLISION_GROUP_NONE=0; COLLISION_GROUP_WEAPON=1
hook={Add=function(ev,id,f) hooks[ev]=hooks[ev] or {}; hooks[ev][id]=f end,Remove=function(ev,id) if hooks[ev] then hooks[ev][id]=nil end end,GetTable=function() return hooks end}
local function runHook(ev,...) for _,f in pairs(hooks[ev] or {}) do local r=f(...); if r~=nil then return r end end end
local function activeHooks() local n=0; for _,t in pairs(hooks) do n=n+count(t) end; return n end
timer={Create=function(id,delay,reps,f) timers[id]={at=now+math.max(delay,0.001),delay=math.max(delay,0.001),reps=reps,f=f} end,Remove=function(id) timers[id]=nil end}
local function advance(t)
    while true do
        local id,first
        for k,r in pairs(timers) do if r.at<=t and (not first or r.at<first.at) then id,first=k,r end end
        if not first then break end
        now=first.at
        if first.reps==1 then timers[id]=nil else first.at=first.at+first.delay end
        first.f()
    end
    now=t
end
local index=0
local M={}; M.__index=M
local phys={}; phys.__index=phys
function phys:GetMass() return self.mass or 50 end
function phys:SetMass(x) self.mass=x end
function phys:EnableMotion() end
function phys:Wake() end
function phys:SetVelocity(v) self.vel=v end
function phys:AddVelocity(v) self.vel=(self.vel or vector_origin)+v end
function phys:AddAngleVelocity() end
local function ent(class,pos)
    index=index+1; return setmetatable({valid=true,id=index,class=class,pos=pos or Vector(),ang=Angle(),solid=6,flags=0,draw=true,opened=false,locked=false,model='models/door.mdl',sounds={},fires={},physics=setmetatable({valid=true},phys)},M)
end
function M:EntIndex() return self.id end
function M:GetClass() return self.class end
function M:GetPos() return self.pos end
function M:SetPos(p) self.pos=p end
function M:GetAngles() return self.ang end
function M:IsAdmin() return true end
function M:SetAngles(a) self.ang=a end
function M:GetNoDraw() return not self.draw end
function M:SetNoDraw(x) self.draw=not x end
function M:GetSolid() return self.solid end
function M:SetSolid(x) self.solid=x end
function M:IsSolid() return not self.nonsolid and self.solid~=0 end
function M:SetNotSolid(x) self.nonsolid=x end
function M:GetSolidFlags() return self.flags end
function M:SetSolidFlags(x) self.flags=x end
function M:GetParent() return nil end
function M:OBBMins() return Vector(-2,-24,0) end
function M:OBBMaxs() return Vector(2,24,80) end
function M:GetInternalVariable(k) if k=='m_angRotationClosed' then return Angle() elseif k=='m_eDoorState' then return self.opened and 2 or 0 elseif k=='m_bLocked' then return self.locked elseif k=='m_flSpeed' then return 100 elseif k=='m_flWait' then return 4 elseif k=='m_angRotationOpenForward' then return Angle(0,90,0) end end
function M:GetModel() return self.model end
function M:SetModel(x) self.model=x end
function M:GetMaterial() return '' end
function M:SetMaterial() end
function M:GetSkin() return 0 end
function M:SetSkin() end
function M:GetColor() return {} end
function M:SetColor() end
function M:SetName(x) self.name=x end
function M:GetName() return self.name or '' end
function M:Spawn() end
function M:Activate() end
function M:GetPhysicsObject() return self.physics end
function M:GetPhysicsObjectCount() return 1 end
function M:GetPhysicsObjectNum() return self.physics end
function M:SetCollisionGroup(g) self.group=g end
function M:EmitSound(name,level,pitch,volume) self.sounds[#self.sounds+1]={name,level,pitch,volume} end
function M:AddCallback(n,f) self[n]=f end
function M:Remove() if not self.valid then return end; self.valid=false; runHook('EntityRemoved',self) end
function M:WorldSpaceCenter() return self.pos+Vector(0,0,40) end
function M:NearestPoint(p) return self:WorldSpaceCenter() end
function M:Fire(cmd,value,delay,activator,caller)
    if runHook('AcceptInput',self,cmd,activator,caller,value) then return end
    self.fires[#self.fires+1]=cmd
    cmd=cmd:lower(); if cmd=='open' or cmd=='openawayfrom' then self.opened=true elseif cmd=='close' then self.opened=false elseif cmd=='lock' then self.locked=true elseif cmd=='unlock' then self.locked=false end
end
function M:IsPlayer() return self.class=='player' end
function M:IsBot() return false end
function M:Alive() return not self.dead end
function M:InVehicle() return false end
function M:IsFrozen() return false end
function M:GetMoveType() return MOVETYPE_WALK end
function M:KeyDown(k) return k==IN_USE end
function M:EyePos() return self.pos+Vector(0,0,64) end
function M:EyeAngles() return self.ang end
function M:SetEyeAngles(a) self.ang=a end
function M:SetLocalVelocity(v) self.vel=v end
function M:SetVelocity(v) self.vel=v end
function M:Crouching() return self.duck or false end
function M:OnGround() return not self.airborne end
function M:SetSaveValue(k,v) self.save=self.save or {}; self.save[k]=v end
function M:GetHull() return Vector(-16,-16,0),Vector(16,16,72) end
function M:ChatPrint() end
function M:HasGodMode() return false end
function M:GetActiveWeapon() return self.active end
function M:HasWeapon(c) return IsValid(self.weps[c]) end
function M:Give(c) local w=ent(c); w.owner=self; self.weps[c]=w; return w end
function M:SelectWeapon(c) self.active=self.weps[c] end
function M:StripWeapon(c) self.weps[c]:Remove(); self.weps[c]=nil end
function M:GetOwner() return self.owner end
function M:Kill() self.dead=true; runHook('PlayerDeath',self) end
function DamageInfo()
    local d={}; for _,k in ipairs({'Attacker','Inflictor','Damage','DamageType','DamagePosition','DamageForce'}) do
        d['Set'..k]=function(self,v) self[k]=v end
    end; return d
end
function M:TakeDamageInfo(d) self.receivedDamage=self.receivedDamage or {}; self.receivedDamage[#self.receivedDamage+1]=d end
function M:LookupBone(name) if name=='ValveBiped.Bip01_Spine' then return 1 end end
function M:GetBonePosition(id) return self.pos+Vector(0,0,42) end
local function newPlayer(pos)
    local p=ent('player',pos); p.organism={larmamputated=false,rarmamputated=false,brain=0,disorientation=0}; p.weps={}; p:Give('weapon_hands_sh'); p:SelectWeapon('weapon_hands_sh'); players[#players+1]=p; return p
end
function DoorIsOpen2(e) return e.opened end
function SetGlobalBool() end; function SetGlobalString() end; function ErrorNoHalt(s) error(s) end
function FindMetaTable() return M end
local nativeBreak=0
function hgBlastThatDoor() nativeBreak=nativeBreak+1 end
local originalBreak=hgBlastThatDoor
function hgBlastDoors(blaster,pos) end
local nativeHands={AttackFront=noop}; local nativeRam={PrimaryAttackAdd=function(w,e) hgBlastThatDoor(e,Vector(1,0,0)); assert(IsValid(w),'weapon removed inside native attack') end}
weapons={GetStored=function(c) if c=='weapon_hands_sh' then return nativeHands elseif c=='weapon_ram' then return nativeRam end end}
scripted_ents={GetStored=function() return nil end}; concommand={Add=noop}
local oldDoorClose=function() return nil end; hook.Add('PlayerUse','DoorClose',oldDoorClose)
local oldInput=function() return nil end; hook.Add('AcceptInput','StealthOpenDoors',oldInput)
ents={FindByClass=function(c) scans=scans+1; local t={}; for _,e in ipairs(doors) do if e.class==c and IsValid(e) then t[#t+1]=e end end; return t end,Create=function(c) local e=ent(c); spawned=spawned+1; props[#props+1]=e; return e end}
player={GetAll=function() return players end}
net={Start=noop,Send=noop,WriteBool=noop,WriteUInt=noop,WriteVector=noop,WriteString=noop,WriteFloat=noop,WriteAngle=noop}; function CreateSound() return {SetSoundLevel=noop,PlayEx=noop,Stop=noop} end
util={AddNetworkString=noop,IsValidProp=function(m) return m~='*brush' end,TraceLine=function(t) return {Hit=true,HitPos=t.endpos,HitNormal=Vector(0,0,1),StartSolid=false,AllSolid=false} end,TraceHull=function() return {Hit=false,StartSolid=false,AllSolid=false} end,IsInWorld=function() return true end,BlastDamage=function(e,att,p,r,d) blasts=blasts+1; assert(r==145 and d==220) end}
sound={Play=noop}; function ParticleEffect() fx=fx+1 end
hg={ExplosionEffect=noop,eyeTrace=function(p) return {Entity=p.look} end}
local amputation=0; local stunCount=0; hg.ExplosionDisorientation=function(q,t,d) stunCount=stunCount+1; assert(t==0.75 and d==3) end
BZ={Body=function(p) return p.rag or p end,ZCity={Ready=function(p) return true end,Fake=function(p) if not p.rag then p.rag=ent('prop_ragdoll',p.pos) end; return p.rag end,Amputate=function(p,a) amputation=amputation+1; p.organism[a[1]..'amputated']=true; return 1 end}}
for i=1,120 do local e=ent('prop_door_rotating',Vector(i*1000,0,0)); e.locked=i%5==0; e.opened=i%7==0; doors[i]=e end
local originals={}; for _,e in ipairs(doors) do originals[e]={open=e.opened,locked=e.locked} end
local p=newPlayer(Vector(-10000,0,0)); local p2=newPlayer(Vector(-10000,0,0))
math.randomseed(583)
dofile('lua/bizarre/sv_doors.lua')
local D=BZ.Doors
assert(D.Settings.AmbushChance==0.10); D.Settings.AmbushChance=0
local function up(f,n) for i=1,100 do local k,v=debug.getupvalue(f,i); if not k then break end; if k==n then return v end end; error(n) end
local function state() return up(D.Start,'state') end
local weights=up(up(D.Start,'build'),'types'); local sum=0; local w={}
for _,v in ipairs(weights) do w[v[1]]=v[2]; sum=sum+v[2] end
assert(math.abs(sum-100)<1e-8 and w.falling_door==w.demon and w.demon==w.dont_look)
assert(math.abs(w.personal_space-16.35)<1e-8 and math.abs(w.rejection-7.55)<1e-8)
print('Updated weights total 100%, three equal rare types; default AMBUSH 10%: OK')
local function group(s) local t={}; for e,d in pairs(s.entries) do t[d.kind]=t[d.kind] or {}; table.insert(t[d.kind],e) end; return t end
local function use(p,e) p.rag=nil; p.pos=e.pos+Vector(25,0,0); runHook('KeyRelease',p,IN_USE); assert(runHook('PlayerUse',p,e)==false) end
local function brk(p,e) runHook('EntityTakeDamage',e,{GetAttacker=function() return p end}); hgBlastThatDoor(e,Vector(1,0,0)) end
local function clean()
    assert(D.Stop()); assert(count(timers)==0 and activeHooks()==2 and state()==nil and hgBlastThatDoor==originalBreak)
    assert(hooks.PlayerUse.DoorClose==oldDoorClose and hooks.AcceptInput.StealthOpenDoors==oldInput)
    for _,v in ipairs(props) do assert(not IsValid(v),'owned prop leaked') end
    for e,v in pairs(originals) do assert(e.draw and e:IsSolid() and e.opened==v.open and e.locked==v.locked,'door not restored') end
end
assert(scans==0 and count(timers)==0 and activeHooks()==2)
assert(D.Start('rare',false)); local s=state(); assert(s.count==24 and scans==4); clean()
assert(D.Start('all',false)); s=state(); local g=group(s); assert(count(g)==11 and s.count==120)
for e,l in pairs(s.links) do assert(e~=l.to.ent and s.entries[l.to.ent].kind=='paradox') end
local trap=g.booby_trap[1]; use(p,trap); local start=now; brk(p,trap); assert(s.entries[trap].fuse==start+1.6); advance(start+1.59); assert(blasts==0); clean(); advance(now+5); assert(blasts==0)
print('Inactive lifecycle, rare/all distribution, eleven types, paired exits, indestructible and canceled fuse: OK')
assert(D.Start('all',true)); s=state(); g=group(s); assert(count(g)==11)
local e=g.booby_trap[1]; use(p,e); start=now; advance(start+0.2); brk(p,e); local due=s.entries[e].fuse; assert(math.abs(due-(start+1.2))<1e-6); advance(due-0.01); assert(blasts==0); advance(due+0.01); assert(blasts==1 and fx==1 and s.entries[e].broken and e:GetNoDraw()); advance(due+4); assert(blasts==1)
local h=g.hysteria[1]; local far=g.hysteria[2]; local n1,n2=#h.fires,#far.fires; p.pos=h.pos+Vector(30,0,0); advance(now+0.4); assert(#h.fires>n1 and #far.fires==n2); p.pos=Vector(-5000,0,0); n1=#h.fires; advance(now+3); assert(#h.fires==n1); brk(p,h); assert(s.entries[h].broken and h:GetNoDraw())
local r=g.rejection[1]; brk(p,r); assert(s.entries[r].broken and not r.draw); local vortex=s.replicas[r]; advance(now+1.1); assert(vortex.flying); advance(now+5.1); assert(not vortex.flying)
-- Paradox: capture the weapon from the native ram callback and remove it only next tick.
local par=g.paradox[1]; local pair=s.links[par]; assert(pair); use(p,par); assert(p.pos:Distance(pair.to.center)<100)
p:Give('weapon_ram'); p:SelectWeapon('weapon_ram'); local w=p.active; nativeRam.PrimaryAttackAdd(w,par); assert(IsValid(w) and s.entries[par].broken); advance(now+0.002); assert(not IsValid(w) and p.active:GetClass()=='weapon_hands_sh')
local par2; for e2 in pairs(s.links) do if e2~=par then par2=e2; break end end; assert(par2); brk(p,par2); advance(now+0.002); assert(p.active:GetClass()=='weapon_hands_sh' and IsValid(p.active))
print('Trap acceleration, one explosion, local Hysteria activation, Rejection vortex, native-actor confiscation / fist exclusion: OK')
local demon=g.demon[1]; demon.opened=false; p.pos=demon.pos+Vector(25,0,0); p.look=demon; start=now; runHook('KeyPress',p,IN_RELOAD); assert(s.entries[demon].safeUntil==start+40 and demon.sounds[#demon.sounds][4]==0.25)
use(p,demon); assert(amputation==0 and p.organism.brain==0); use(p,demon); assert(not demon.opened)
local other=g.demon[2]; other.opened=false; use(p2,other); assert(amputation==1 and p2.organism.brain==0.1 and s.entries[other].safeUntil>now)
p2.pos=Vector(-5000,0,0); advance(start+40.01); use(p,demon); assert(amputation==2 and p.organism.brain==0.1)
local falling=g.falling_door[1]; use(p,falling); local rr=s.replicas[falling]; assert(rr and rr.prop and not rr.launched); start=now; advance(start+2.99); assert(not rr.launched); advance(start+3.01); assert(rr.flying); advance(start+3.4); assert(not p.dead and p.rag and p.rag.physics.vel:Length()>0); p.pos=Vector(-50000,0,0); p.rag=nil; advance(start+3.8); assert(not rr.flying and s.replicas[falling] and not falling.draw)
local mimic=g.hysteria_swing[1]; p.pos=mimic.pos+Vector(-30,0,0); p.rag=nil; advance(now+0.2); p.pos=mimic.pos+Vector(30,0,0); advance(now+0.2); assert(p.rag and s.entries[mimic].safeUntil>now); local safe=s.entries[mimic].safeUntil; advance(now+2); use(p,mimic); assert(s.entries[mimic].safeUntil==safe)
local mimic2=g.hysteria_falling[1]; use(p,mimic2); assert(s.replicas[mimic2]); advance(now+3.1); assert(s.replicas[mimic2].flying)
local demonBreak=g.demon[3] or g.demon[1]; p.organism.larmamputated=false; p.organism.rarmamputated=false; p.organism.brain=0; p.rag=nil; brk(p,demonBreak); assert(p.organism.brain==0.1 and s.entries[demonBreak].broken and stunCount==3)

local swing=g.personal_space[1]; swing.opened=false; use(p,swing); assert(s.markers[swing] and swing.opened); advance(now+0.19); assert(not s.markers[swing] and p.rag and not p.dead)
-- Distinguish E's mild swing from the old lethal break revenge.
p.rag=nil; brk(p,swing); rr=s.replicas[swing]; assert(rr and rr.permanent); advance(now+2.01); assert(rr.launched); rr.prop.PhysicsCollide(rr.prop,{OurOldVelocity=Vector(1500,0,0),HitEntity=p}); advance(now+0.002); assert(p.dead)
print('Independent demon, quiet exorcism + 40 s return, falling-door chase at 3 s nonlethal, mimic crossing/cooldown, demon break, swing marker cleanup, lethal break revenge: OK')
clean(); print('All timers, temporary props, hooks, wrappers and original open/lock states restored: OK')


-- v0.8.6: quotas on 63 doors, including the actual 20% selection, and tiny/large maps.
p.dead=false; p.rag=nil; p2.dead=false; p2.rag=nil; p.pos=Vector(-50000,0,0); p2.pos=p.pos
local allDoors=doors
for _,n in ipairs({2,3,9,10,12,20,63,120}) do
    doors={}; for i=1,n do doors[i]=allDoors[i] end
    for _,mode in ipairs({'all','rare'}) do
        for iteration=1,10 do
            assert(D.Start(mode,true)); s=state(); g=group(s)
            local expected=mode=='all' and n or math.min(n,math.max(n>=60 and 14 or 2,math.floor(n*.2+.5)))
            assert(s.count==expected and #(g.paradox or {})%2==0)
            for e,l in pairs(s.links) do assert(s.links[l.to.ent].to.ent==e) end
            if expected>=14 then assert(count(g)==11 and #g.paradox>=4 and #g.hysteria_swing>=1 and #g.hysteria_falling>=1) end
            clean()
        end
    end
end
doors=allDoors
print('160 assignments: 2–120 doors, both modes, even reciprocal pairs, all eleven types at 14+ compatible slots: OK')

-- Prove 1.6 s use, rearming, 40 s closing, both arms + native head, and cooldown-independent destruction.
assert(D.Start('all',true)); s=state(); g=group(s)
trap=g.booby_trap[1]; local td=s.entries[trap]; local baseline=blasts
use(p,trap); start=now; assert(math.abs(td.fuse-start-1.6)<1e-6)
advance(start+1.59); assert(blasts==baseline); advance(start+1.61); assert(blasts==baseline+1 and td.spent and trap.opened)
local untilTime=td.safeUntil; use(p,trap); assert(not td.fuse); p.pos=Vector(-50000,0,0); advance(untilTime+.01)
assert(not td.spent and not trap.opened); use(p,trap); advance(now+1.61); assert(blasts==baseline+2)
local d=g.demon[1]; local dd=s.entries[d]; p.organism.larmamputated=false; p.organism.rarmamputated=false; p.organism.brain=0
local headCount=0; hg.ExplodeHead=function(q) headCount=headCount+1; q:Kill() end
use(p,d); assert(p.organism.larmamputated~=p.organism.rarmamputated and dd.safeUntil>now)
advance(dd.safeUntil+.01); assert(not d.opened); use(p,d); assert(p.organism.larmamputated and p.organism.rarmamputated and p.organism.brain==.2)
advance(dd.safeUntil+.01); assert(not d.opened); use(p,d); assert(headCount==1 and p.dead)
p.dead=false; p.rag=nil; p.organism.larmamputated=false; p.organism.rarmamputated=false; p.organism.brain=0
print('Trap rearm + fuse 1.6, two native amputations, head on third use, automatic closure: OK')

-- Broken doors remain same type and preserve the original pair even during restoration.
local broken={}; for kind,doorsOfKind in pairs(g) do
    local e=doorsOfKind[#doorsOfKind]; local entry=s.entries[e]; local pair=s.links[e]; brk(p,e)
    if entry.fuse then advance(entry.fuse+.01) end
    assert(entry.broken,kind); broken[#broken+1]={e=e,d=entry,pair=pair}
end
p.pos=Vector(-50000,0,0); p.rag=nil; advance(now+41)
for _,v in ipairs(broken) do assert(not v.d.broken and v.e.draw and v.e:IsSolid() and s.entries[v.e]==v.d and s.links[v.e]==v.pair,v.d.kind) end
print('Restoration of all eleven types after 40 s; original reciprocal Paradox links: OK')

-- Forced ambush: fresh demon first, spent demons -> charged bomb, all spent -> normal pair.
D.Settings.AmbushChance=1
local source=g.paradox[1]; local normal=s.links[source].to.ent
local ready=g.demon[1]; local bomb=g.booby_trap[1]
for _,q in ipairs(g.demon) do local a=s.entries[q]; a.safeUntil=now+100; a.lastAttack=nil; a.lastAmbush=nil; q.opened=false end
for _,q in ipairs(g.booby_trap) do local a=s.entries[q]; a.safeUntil=now+100; a.spent=true; a.lastAmbush=nil; q.opened=false end
s.entries[ready].safeUntil=nil; s.entries[bomb].safeUntil=nil; s.entries[bomb].spent=nil
use(p,source); assert(p.pos:Distance(s.entries[ready].g.center)<100 and s.entries[ready].lastAmbush==now)
assert(not s.entries[ready].safeUntil and not p.rag) -- merely transported; no attack until E
use(p,source); assert(p.pos:Distance(s.entries[bomb].g.center)<100 and not s.entries[bomb].fuse)
use(p,source); assert(p.pos:Distance(s.entries[normal].g.center)<100)
D.Settings.AmbushChance=0
print('Ambush priority, no automatic damage, target reuse restriction, ordinary fallback: OK')

-- Regression: the former 84-unit hull never fits at launch. Flight must still move.
local f=g.falling_door[1]; local oldHull=util.TraceHull
util.TraceHull=function(t) return {Hit=true,StartSolid=true,AllSolid=true} end
use(p,f); local flight=s.replicas[f]; local oldPos=flight.prop:GetPos(); p.pos=p.pos+Vector(100,0,0); start=now
advance(start+3.3); assert(flight.flying and flight.prop:GetPos():Distance(oldPos)>1)
p.pos=Vector(-50000,0,0); p.rag=nil; advance(start+4); assert(not flight.flying and not flight.motion)
util.TraceHull=oldHull; advance(now+40); assert(f.draw and f:IsSolid() and not s.entries[f].broken)
print('Flight in blocked launch hull, actual displacement, escape, timer stop, restoration: OK')
clean()
-- Native grenade packet and owned fuse sound layers, tested without audio playback.
local packets,patches={},{}
local current
net.Start=function(id) current={id=id,fields={}} end
local function field(x) current.fields[#current.fields+1]=x end
net.WriteString=field; net.WriteVector=field; net.WriteEntity=field; net.WriteBool=field
net.Broadcast=function() packets[#packets+1]=current end
util.NetworkStringToID=function(id) return id=='projectileFarSound' and 42 or 0 end
function CreateSound(e,path)
    local a={path=path}; patches[#patches+1]=a
    function a:SetSoundLevel(level) self.level=level end
    function a:PlayEx(volume,pitch) self.played=volume end
    function a:Stop() self.stopped=true end
    return a
end
assert(D.Start('all',true)); s=state(); g=group(s); trap=g.booby_trap[1]
use(p,trap); assert(#patches==2 and patches[1].path=='snds_jack_gmod/flareburn.wav' and patches[1].level==110 and patches[2].level==100)
advance(now+1.61); assert(patches[1].stopped and patches[2].stopped)
assert(#packets==1 and packets[1].id=='projectileFarSound' and #packets[1].fields==6 and packets[1].fields[1]=='m67/m67_detonate_01.wav')
use(p,g.booby_trap[2]); clean(); assert(patches[3].stopped and patches[4].stopped)
print('Native six-field explosion packet, louder actual pipebomb loops and cleanup: OK (no real audio playback)')

-- v0.8.7: no ritual polling or recharge before E, and separate ownership.
p.dead=false; p.rag=nil; p2.dead=false; p2.rag=nil; p.pos=Vector(-50000,0,0); p2.pos=p.pos
assert(D.Start('all',true)); s=state(); g=group(s)
local rid='BZ.DoorParadox.ritual'; local tid=s.id..'.ritual'
assert(count(timers)==1 and timers[s.nearID] and not timers[tid] and not (hooks.Fake or {})[rid])
for _,entry in pairs(s.entries) do assert(not entry.safeUntil and not entry.ritual and not entry.broken) end
local respect=g.respect[1]; local look=g.dont_look[1]; local respectD=s.entries[respect]; local lookD=s.entries[look]
local function bow(w) runHook('KeyPress',w,IN_DUCK); runHook('KeyRelease',w,IN_DUCK) end
use(p,respect); assert(timers[tid] and hooks.KeyPress[rid] and not respect.opened)
bow(p); assert(respectD.ritual.bows==1); runHook('KeyPress',p,IN_JUMP); assert(respectD.ritual.bows==0)
bow(p); p.rag=ent('prop_ragdoll',p.pos); runHook('Fake',p,p.rag); assert(not respectD.ritual and not timers[tid] and not hooks.KeyPress[rid]); p.rag=nil
use(p,respect); bow(p); p.pos=p.pos+Vector(200,0,0); advance(now+.11); assert(not respectD.ritual and not timers[tid]); use(p,respect); bow(p); assert(not respect.opened and respectD.ritual.bows==1)
-- Another door can be used without affecting the first player.
use(p2,look); p2.ang=Angle(0,180,0); advance(now+.2); assert(not look.opened and s.ritualCount==2)
bow(p); assert(respect.opened and respectD.ritualOpen and s.ritualCount==1 and timers[tid])
local respectAt=now; p2.ang=Angle(0,0,0); advance(now+.11); assert(lookD.ritual.opening and look.save.Speed==9)
p2.ang=Angle(0,180,0); advance(now+.11); assert(not look.opened and not lookD.ritual and not timers[tid] and p2.vel:Length()>0 and look.save.Speed>=600)
advance(now+.61); assert(look.save.Speed==100 and not lookD.ritualClosing)
use(p2,look); p2.ang=Angle(0,0,0); advance(now+.11); local begin=lookD.ritual.opening; assert(begin)
advance(begin+9.9); assert(lookD.ritual and not lookD.ritualOpen)
advance(begin+10.2); assert(lookD.ritualOpen and not timers[tid] and look.opened and look.save.Speed==100)
advance(respectAt+40.2); assert(not respect.opened and not respectD.ritualOpen)
advance(begin+50.5); assert(not look.opened and not lookD.ritualOpen and count(timers)==1)
-- Breaking active rituals cancels their listeners and starts only the normal 40s restore.
use(p,respect); bow(p); brk(p,respect); assert(respectD.broken and not respectD.ritual and not timers[tid]); advance(now+40.1); assert(not respectD.broken and not respect.opened)
-- Closed Personal Space: use geometric plane and push once per entry. Stay near as a ragdoll without a second impulse.
local ps=g.personal_space[1]; ps.opened=false; p.rag=nil; p.pos=ps.pos+Vector(20,0,0); advance(now+.16)
assert(p.rag and p.rag.physics.vel:Length()>=405); local impulse=p.rag.physics.vel:Length(); advance(now+.5); assert(p.rag.physics.vel:Length()==impulse)
p.rag=nil; p.pos=Vector(-50000,0,0); p2.pos=p.pos; advance(now+.2)
print('v0.8.7: lazy ritual hooks, jump/Fake/range reset, independent rituals, 10 s opening, interruption/weak push, 40 s closure, break cleanup, closed Personal Space contact: OK')
clean()

-- v0.8.8: a real compatibility bottleneck: six valid physical leaves, only two rotating.
p.dead=false; p.rag=nil; p2.dead=false; p2.rag=nil; p.pos=Vector(-50000,0,0); p2.pos=p.pos
local mixed={}; local originalModels={}
for i=1,63 do
    local e=allDoors[i]; mixed[i]=e; originalModels[e]={e.class,e.model}
    if i>2 then e.class='func_door' end
    if i>6 then e.model='*brush' end
end
doors=mixed
for i=1,20 do
    assert(D.Start('rare',true)); s=state(); g=group(s)
    assert(s.count==14 and count(g)==11 and #g.paradox==4 and #g.rejection==1)
    assert(s.eligibility.rejection==63 and s.eligibility.hysteria_swing==63)
    clean()
end
for e,v in pairs(originalModels) do e.class=v[1]; e.model=v[2] end
doors=allDoors
print('20 mixed-model assignments: all eleven types, REJECTION, two Paradox pairs despite scarce compatible models: OK')

-- Inversion belongs to the opener; exorcised and attack modes differ. No server
-- command hook for human players; overlapping effects clear by owner, not globally.
local inversionPackets={}
net.Send=function(q) if current and current.id=='BZ.Door.Invert' then inversionPackets[#inversionPackets+1]={p=q,on=current.fields[1]} end end
assert(D.Start('all',true)); s=state(); g=group(s)
local d1,d2,d3=g.demon[1],g.demon[2],g.demon[3]
local function exorcise(q,e)
    q.rag=nil; q.pos=e.pos+Vector(25,0,0); q.look=e; runHook('KeyPress',q,IN_RELOAD)
    assert(s.entries[e].exorcised)
end
exorcise(p,d1); assert(not next(s.inversions) and #inversionPackets==0)
use(p,d1); assert(s.entries[d1].inverted==p and #inversionPackets==1 and inversionPackets[1].on==true)
assert(not (hooks.StartCommand or {})['BZ.DoorParadox.invert'])
exorcise(p,d2); use(p,d2); assert(count(s.inversions[p])==2 and #inversionPackets==1)
use(p2,d1); assert(not d1.opened and count(s.inversions[p])==1 and #inversionPackets==1)
advance(s.entries[d2].safeUntil+.01); assert(not d2.opened and not next(s.inversions) and inversionPackets[2].on==false)
p.organism.larmamputated=false; p.organism.rarmamputated=false
use(p,d3); local curse=s.entries[d3]; local expiry=curse.safeUntil
assert(not curse.exorcised and curse.invertAttack and curse.inverted==p and #inversionPackets==3)
use(p2,d3); assert(not d3.opened and curse.inverted==p and #inversionPackets==3)
use(p2,d3); assert(curse.inverted==p and not s.inversions[p2])
advance(expiry-.01); assert(curse.inverted==p)
advance(expiry+.01); assert(not next(s.inversions) and not d3.opened and inversionPackets[#inversionPackets].on==false)
-- A fresh attack overlapping an exorcised door survives its closure and a later break.
exorcise(p,d1); use(p,d1); p.organism.larmamputated=false; p.organism.rarmamputated=false
use(p,d3); expiry=curse.safeUntil; assert(count(s.inversions[p])==2)
use(p2,d1); assert(count(s.inversions[p])==1 and curse.invertAttack)
advance(now+5); p2.organism.larmamputated=false; p2.organism.rarmamputated=false; brk(p2,d3)
assert(curse.broken and curse.inverted==p and curse.safeUntil>expiry)
advance(expiry+.01); assert(curse.broken and not next(s.inversions))
advance(curse.safeUntil+.01); assert(not curse.broken)
exorcise(p,d1); use(p,d1); p:Kill(); assert(not next(s.inversions) and inversionPackets[#inversionPackets].on==false)
p.dead=false; p.rag=nil; use(p,d1); use(p,d1); assert(s.entries[d1].inverted==p)
clean(); assert(inversionPackets[#inversionPackets].on==false)
print('DEMON inversion: attack survives closing, 40s expiration, break overlap, exorcised mode, death and Stop: OK')

-- Four mandatory denials, then exactly 15% (boundary 15 succeeds, 16 fails).
assert(D.Start('all',true)); s=state(); g=group(s)
local re=g.rejection[1]; local rd=s.entries[re]; local random=math.random; local rolls=0; local roll=1
math.random=function(n,...) if n==100 and select('#',...)==0 then rolls=rolls+1; return roll end; if n==nil then return random() end; return random(n,...) end
for i=1,4 do use(p,re); advance(now+.21); assert(not re.opened and rd.rejectAttempts[p]==i and rolls==0) end
use(p2,re); advance(now+.21); assert(rd.rejectAttempts[p2]==1 and rolls==0)
roll=16; use(p,re); advance(now+.21); assert(not re.opened and rolls==1)
roll=15; use(p,re); advance(now+.21); assert(re.opened and rolls==2 and not rd.rejectAttempts[p]); use(p,re); assert(not re.opened)
use(p,re); advance(now+.21); assert(rd.rejectAttempts[p]==1 and rolls==2)
math.random=random; brk(p,re); local vr=s.replicas[re]; local at=now; assert(vr and not vr.flying)
advance(at+.99); assert(not vr.flying); advance(at+1.01); assert(vr.flying)
clean(); print('REJECTION: 4 mandatory denials, personal counters, 15% threshold, reset on success, 1s vortex: OK')

-- No detachable physics on any door: still allocate all types, do not allow external
-- destruction, and create a stock proxy only for self-activated FALLING.
local savedModels={}; doors=mixed
for _,e in ipairs(doors) do savedModels[e]=e.model; e.model='*brush' end
p.pos=Vector(-50000,0,0); p2.pos=p.pos
assert(D.Start('rare',true)); s=state(); g=group(s); assert(count(g)==11 and #g.paradox==4)
for e,d in pairs(s.entries) do assert(not d.g.breakable and runHook('hg_CanDestroyDoor',e)==false); brk(p,e); assert(not d.broken and not s.replicas[e] and not d.fuse) end
local brushReject=g.rejection[1]; use(p,brushReject); advance(now+.21); assert(s.entries[brushReject].rejectAttempts[p]==1)
local brushFalling=g.falling_door[1]; use(p,brushFalling); local proxy=s.replicas[brushFalling]; assert(proxy and proxy.prop.model=='models/props_c17/door01_left.mdl' and not brushFalling.draw)
advance(now+3.1); assert(proxy.flying); p.pos=Vector(-50000,0,0); advance(now+40); assert(brushFalling.draw and not s.replicas[brushFalling])
clean(); for e,m in pairs(savedModels) do e.model=m end; doors=allDoors
print('All-brush assignment: 11 types, break blocked, REJECTION works, FALLING proxy is lazy and restored: OK')

-- Doorway crossing without E triggers falling impostor, three seconds before launch.
p.pos=Vector(-50000,0,0); p2.pos=p.pos; p.rag=nil
assert(D.Start('all',true)); s=state(); g=group(s)
local f2=g.hysteria_falling[1]; p.pos=f2.pos+Vector(-30,0,0); advance(now+.16)
assert(not s.replicas[f2]); p.pos=f2.pos+Vector(30,0,0); advance(now+.16)
local f2r=s.replicas[f2]; assert(f2r and not f2r.launched); local due=s.entries[f2].safeUntil-40
advance(due+2.99); assert(not f2r.launched); advance(due+3.1); assert(f2r.flying)
p.pos=Vector(-50000,0,0); p.rag=nil; advance(now+.8)
local respect2=g.respect[1]; p.pos=respect2.pos+Vector(25,0,0); p.ang=Angle(0,0,0); brk(p,respect2)
local previousDamage=#(p.receivedDamage or {})
advance(now+.49); assert(not p.rag and #(p.receivedDamage or {})==previousDamage)
advance(now+.02); assert(p.rag and p.rag.physics.vel.x>=300 and not p.dead)
assert(#p.receivedDamage==previousDamage+1); local damage=p.receivedDamage[#p.receivedDamage]
assert(damage.Damage==7 and damage.DamageType==DMG_CLUB and damage.Attacker==respect2 and damage.Inflictor==respect2)
assert(damage.DamagePosition:DistToSqr(p.pos+Vector(-8,0,42))<0.01 and damage.DamageForce.x>0)
print('RESPECT native rear torso damage exactly once, delayed and non-script-lethal: OK')
p.rag=nil; p.pos=Vector(-50000,0,0)
print('Hysteria Falling crossing, 3-second delay, Respect delayed rear impulse: OK')

-- Gaze pursuit: only a corner ray is visible; occlusion permits through-wall pursuit.
local look2=g.dont_look[1]; local trace=util.TraceLine; MASK_VISIBLE=3
local blocked=false; local onlyCorner=true
util.TraceLine=function(t)
    if t.mask==MASK_VISIBLE then
        local visible=not blocked and (not onlyCorner or t.endpos.y>20)
        return {Hit=not visible,Fraction=visible and 1 or .1}
    end
    return trace(t)
end
p.pos=look2.pos+Vector(220,0,0); p.ang=Angle(0,180,0); brk(p,look2)
local lr=s.replicas[look2]; local t0=now; assert(lr and lr.motion and not lr.flying)
advance(t0+.11); assert(not lr.flying and lr.lastSeenPoint and lr.lastSeenPoint~=1)
p.ang=Angle(0,0,0); local from=lr.prop:GetPos(); advance(t0+.31)
assert(lr.flying and lr.prop:GetPos():Distance(from)>1)
p.ang=Angle(0,180,0); advance(t0+.41); assert(not lr.flying and lr.motion)
blocked=true; advance(t0+.51); assert(lr.flying)
-- Elevated pursuit uses the leaf's actual center, not the hinge/bottom.
p.pos=look2.pos+Vector(400,0,250); p.rag=nil
advance(t0+1.01); assert(lr.flying and lr.prop:GetPos().z>40)
local oldHull=util.TraceHull; local gazeStopTests=0; local stopZ
-- Force a ceiling intersection on the stop pose; accept the first lower clear pose.
local function centerOfLeaf()
    local offset=lr.gazeLocalCenter*1; offset:Rotate(lr.prop:GetAngles()); return lr.prop:GetPos()+offset
end
local elevated=centerOfLeaf(); stopZ=elevated.z
util.TraceHull=function(t)
    if t.filter==lr.prop then
        assert(t.maxs.z<10 and t.maxs.x>=40 and t.maxs.y>=24,'expected flat model-sized hull')
        if t.mask==MASK_SOLID then gazeStopTests=gazeStopTests+1; local hit=t.start.z>stopZ-15; return {Hit=hit,StartSolid=hit,AllSolid=hit} end
    end
    return oldHull(t)
end
blocked=false; onlyCorner=false; p.ang=Angle(0,180,0); advance(t0+1.11)
assert(not lr.flying and not lr.prop.nonsolid and gazeStopTests>=2 and centerOfLeaf().z<stopZ-15)
-- Fully blocked landing must never restore solid physics inside a brush.
p.pos=p.pos+Vector(300,0,0); p.rag=nil
blocked=true; advance(t0+1.21); assert(lr.flying)
util.TraceHull=function(t) if t.filter==lr.prop then return {Hit=true,StartSolid=true,AllSolid=true} end; return oldHull(t) end
blocked=false; advance(t0+1.31); assert(not lr.flying and lr.prop.nonsolid)
util.TraceHull=oldHull; blocked=true; advance(t0+1.41); assert(lr.flying)
print('DON’T LOOK elevated center, model-sized flat landing, ceiling fallback, blocked landing safe resume: OK')
p.pos=look2.pos+Vector(1800,0,0); advance(t0+12); assert(lr.motion and lr.flying) -- no ordinary 10-second limit or escape radius
p.pos=look2.pos+Vector(50000,0,0); advance(t0+39.9); assert(lr.motion and s.entries[look2].broken)
advance(t0+40.1); assert(not lr.motion or not timers[lr.motion]); assert(not s.replicas[look2] and look2.draw and not s.entries[look2].broken)
util.TraceLine=trace; clean()
print('DON’T LOOK corner visibility, looking/occluded/turning, persistent chase and restore cleanup: OK')

-- Actual client receivers: native Z-City mouse delta hook, directional command bits,
-- temporary disable for Puppet and vehicles, no hooks after packet false.
local receivers={}; local incoming
net.Receive=function(id,fn) receivers[id]=fn end; net.ReadBool=function() return incoming end
function Color(...) return {...} end
function LocalPlayer() return p end
function M:GetNWBool() return self.busy or false end
IN_FORWARD=16; IN_BACK=32; IN_MOVELEFT=64; IN_MOVERIGHT=128
local cmd={fm=100,sm=-20,keys={[IN_FORWARD]=true,[IN_MOVELEFT]=true}}
function cmd:GetForwardMove() return self.fm end; function cmd:GetSideMove() return self.sm end
function cmd:SetForwardMove(v) self.fm=v end; function cmd:SetSideMove(v) self.sm=v end
function cmd:KeyDown(k) return self.keys[k] end; function cmd:RemoveKey(k) self.keys[k]=nil end; function cmd:AddKey(k) self.keys[k]=true end
dofile('lua/bizarre/cl_doors.lua')
local iid='BZ.Door.Invert'; assert(not (hooks.CreateMove or {})[iid])
incoming=true; receivers[iid](); local mouse={x=12,y=-7}; runHook('HG.InputMouseApply',mouse); runHook('CreateMove',cmd)
assert(mouse.x==-12 and mouse.y==7 and cmd.fm==-100 and cmd.sm==20 and cmd.keys[IN_BACK] and cmd.keys[IN_MOVERIGHT] and not cmd.keys[IN_FORWARD] and not cmd.keys[IN_MOVELEFT])
p.busy=true; runHook('HG.InputMouseApply',mouse); runHook('CreateMove',cmd); assert(mouse.x==-12 and cmd.fm==-100); p.busy=false
incoming=false; receivers[iid](); assert(not hooks.CreateMove[iid] and not hooks['HG.InputMouseApply'][iid])
print('Client native mouse and movement inversion, Puppet priority, active-only hook cleanup: OK')
