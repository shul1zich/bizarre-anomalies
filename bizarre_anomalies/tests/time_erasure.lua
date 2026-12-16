SERVER=true; CLIENT=false; BZ={}
local now=10
function CurTime() return now end
local function noop() end
function IsValid(v) return type(v)=='table' and v.valid~=false end
function isfunction(v) return type(v)=='function' end
function istable(v) return type(v)=='table' end
function ErrorNoHalt(s) error(s) end
function math.Clamp(x,a,b) return math.max(a,math.min(b,x)) end
local V={}; V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__mul(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
function V.__unm(a) return Vector(-a.x,-a.y,-a.z) end
function V:DistToSqr(b) return (self.x-b.x)^2+(self.y-b.y)^2+(self.z-b.z)^2 end
vector_origin=Vector()
NULL={valid=false}
MOVETYPE_WALK=2; MASK_PLAYERSOLID=1
DMG_GENERIC=0; DMG_BULLET=1; DMG_BUCKSHOT=2; DMG_BLAST=4; DMG_CLUB=8; DMG_SLASH=16; DMG_CRUSH=32; DMG_FALL=64
DMG_DROWN=128; DMG_POISON=256; DMG_NERVEGAS=512; DMG_RADIATION=1024
IN_ATTACK=1; IN_ATTACK2=2; IN_FORWARD=4; IN_BACK=8; IN_MOVELEFT=16; IN_MOVERIGHT=32; IN_JUMP=64; IN_DUCK=128; IN_SPEED=256; IN_WALK=512; IN_USE=1024
bit=bit32 or {band=function(a,b) local v,place=0,1; while a>0 and b>0 do if a%2==1 and b%2==1 then v=v+place end; a=math.floor(a/2); b=math.floor(b/2); place=place*2 end; return v end,bor=function(...) local v=0; for _,x in ipairs({...}) do v=v+x end; return v end}
local h,t={},{}
hook={GetTable=function() return h end,Add=function(e,id,f) h[e]=h[e] or {}; h[e][id]=f end,
    Remove=function(e,id) if h[e] then h[e][id]=nil end end}
timer={Create=function(id,delay,n,f) t[id]={at=now+delay,reps=n,delay=delay,fn=f} end,Exists=function(id) return t[id]~=nil end,Remove=function(id) t[id]=nil end}
function timer.Simple(delay,f) timer.Create('simple'..tostring(f),delay,1,f) end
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
local occupied,blockAll=false,false
util={AddNetworkString=noop,PrecacheSound=noop,IsInWorld=function() return true end,
    TraceHull=function(q)
        local bad=blockAll or (occupied and q.start:DistToSqr(occupied)<100)
        return {Hit=bad,StartSolid=bad,AllSolid=bad}
    end}
resource={AddFile=noop}; concommand={Add=noop}
local packets,packet={},nil
net={Receivers={},Receive=function(n,f) net.Receivers[n]=f end,Start=function(n) packet={name=n,data={}} end}
for _,k in ipairs({'UInt','Float','Entity','Vector','Angle','String','Bool'}) do net['Write'..k]=function(v,b) packet.data[#packet.data+1]={v,b,k} end end
net.Send=function(q) packet.to=q; packets[#packets+1]=packet end
net.Broadcast=function() packet.broadcast=true; packets[#packets+1]=packet end
local loot=0; local nativeLoot=function() loot=loot+1 end; net.Receive('ply_take_item',nativeLoot)
local all={}; player={GetAll=function() return all end}
local function actor(x,bot)
    local p={pos=Vector(x,0,0),alive=true,nw={},inventory={},hp=100,blood=4000,ammo=30,eye={y=0},custom=false,material='original',idx=#all+1}
    all[#all+1]=p
    function p:IsPlayer() return true end; function p:IsBot() return bot==true end
    function p:IsWorld() return false end; function p:Alive() return self.alive end
    function p:InVehicle() return self.vehicle==true end; function p:ExitVehicle() self.vehicle=false end
    function p:GetMoveType() return MOVETYPE_WALK end; function p:EntIndex() return self.idx end
    function p:GetNWBool(k,d) if self.nw[k]~=nil then return self.nw[k] end; return d end
    function p:SetNWBool(k,v) self.nw[k]=v end; p.SetNWFloat=p.SetNWBool
    function p:GetNetVar(k,d) if self.nw[k]~=nil then return self.nw[k] end; return d end; function p:SetNetVar(k,v) self.nw[k]=v end; function p:GetMaterial() return self.material end
    function p:SetMaterial(s) self.material=s end; function p:GetCustomCollisionCheck() return self.custom end
    function p:SetCustomCollisionCheck(v) self.custom=v end; p.CollisionRulesChanged=noop
    function p:GetPos() return self.pos end; function p:SetPos(v) self.pos=v end
    function p:WorldSpaceCenter() return self.pos+Vector(0,0,36) end
    function p:GetAngles() return {y=0} end; function p:GetModel() return 'models/player/kleiner.mdl' end
    function p:GetSkin() return 0 end; function p:GetNumBodyGroups() return 1 end
    function p:GetBodygroup() return 0 end; function p:GetSequence() return 5 end; function p:GetCycle() return 0.4 end
    function p:GetHull() return Vector(-16,-16,0),Vector(16,16,72) end; p.GetHullDuck=p.GetHull
    function p:Crouching() return false end; function p:DrawShadow(v) self.shadow=v end
    function p:GetChildren() return {} end; function p:FlashlightIsOn() return self.flash==true end
    function p:Flashlight(v) self.flash=v end; function p:GetWeapons() return self.inventory end
    function p:GetActiveWeapon() return self.weapon end; function p:GetWeapon() return self.weapon end
    function p:Give(class)
        local w={owner=self,class=class,NoDrop=true}
        function w:GetClass() return self.class end; function w:GetOwner() return self.owner end
        function w:IsWeapon() return true end; function w:GetChildren() return {} end
        function w:Remove() BZ.Erasure.Release(self); self.valid=false end
        self.inventory={w}; self.weapon=w; BZ.Erasure.Equip(w,self); return w
    end
    return p
end
BZ.Body=function(p) return p.rag or p end
BZ.PlayerOfBody=function(e) if not IsValid(e) then return end; if e.IsPlayer and e:IsPlayer() then return e end; if IsValid(e.ply) then return e.ply end end
local cues=0; BZ.AudioCue=function(p,id) assert(id==0); cues=cues+1 end
local nativeHits=0
local native=function(b,d) nativeHits=nativeHits+1; return 'native' end
hook.Add('EntityTakeDamage','homigrad-damage',native)
dofile('lua/bizarre/sh_erasure.lua'); dofile('lua/bizarre/sv_damage.lua'); dofile('lua/bizarre/sv_erasure.lua')
local E,C,D=BZ.Erasure,BZ.ErasureConfig,BZ.Damage
local ID='BZ.Erasure'
local function damage(p,a,typ,inf)
    local d={amount=20,typ=typ,attacker=a,inf=inf or a}
    function d:GetAttacker() return self.attacker end; function d:GetInflictor() return self.inf end
    function d:GetDamageType() return self.typ end; function d:IsDamageType(m) return bit.band(m,self.typ)~=0 end
    function d:SetDamage(v) self.amount=v end; function d:SetDamageForce(v) self.force=v end
    return d,h.EntityTakeDamage['homigrad-damage'](p,d)
end
local p,q,out=actor(0),actor(100),actor(800)
local originalEye=q.eye
assert(not next(t)); assert(E.Give(p)); local w=p.weapon
p.flash=true; p.fakecd=3
if os.getenv('BZ_FORM_I_ONLY')~='1' then
    BZ.Suppressed=function(a) return a==p end
    assert(not E.Toggle(w) and not E.IsActive(p))
    BZ.Suppressed=nil
end
assert(E.Toggle(w) and E.IsActive(p) and E.IsAffected(q) and not E.IsAffected(out))
assert(p.material=='NULL' and p.custom and not p.flash and p.fakecd>now)
local targetPackets,ownerPackets=0,0
for _,v in ipairs(packets) do
    if v.name=='bz_erasure_fx' and v.to==q then assert(#v.data==2 and v.data[2][1]==2); targetPackets=targetPackets+1 end
    if v.name=='bz_erasure_fx' and v.to==p then assert(v.data[2][1]==1 and v.data[3][1]==16 and v.data[4][1]==1); ownerPackets=ownerPackets+1 end
end
assert(targetPackets==0 and ownerPackets==1 and p.shadow==false and p:GetNetVar('disappearance')==true)
assert(h.PlayerUse[ID](p)==false and h.PlayerCanPickupItem[ID](p)==false and h.PlayerSwitchWeapon[ID](p,w,{})==true)
assert(h.PlayerUse[ID](q)==nil and h.ShouldCollide[ID](p,q)==false)
net.Receivers.ply_take_item(0,p); net.Receivers.ply_take_item(0,q); assert(loot==1)
local d,ret=damage(p,q,DMG_BULLET); assert(d.amount==0 and ret==true)
assert(damage(p,p,DMG_GENERIC).amount==20 and damage(p,p,DMG_POISON).amount==20)
assert(damage(q,out,DMG_BULLET).amount==20)
assert(damage(q,p,DMG_CLUB,w).amount==0)
local oldFilter={q}; local bullet={Attacker=q,Filter=oldFilter}
h.EntityFireBullets[ID](q,bullet); assert(bullet.Filter(p)==false and bullet.Filter(q)==false and bullet.Filter(out)==true)
assert(h.EntityFireBullets[ID](p,{Attacker=p})==false)
local cmd={buttons=IN_ATTACK+IN_USE+IN_FORWARD+IN_JUMP}
function cmd:KeyDown(k) return bit.band(self.buttons,k)~=0 end
function cmd:GetButtons() return self.buttons end; function cmd:SetButtons(b) self.buttons=b end
function cmd:SetImpulse(i) self.impulse=i end; function cmd:SelectWeapon(x) self.selected=x end
h.StartCommand[ID](p,cmd); assert(cmd.buttons==IN_FORWARD+IN_JUMP and cmd.selected==w and cmd.impulse==0)
assert(not E.Toggle(w)) -- early before 1 s
p:SetPos(Vector(40,0,0)); q:SetPos(Vector(1000,0,0)); q.hp=60; q.blood=2100; q.ammo=1; q.eye.y=125
out:SetPos(Vector(20,0,0)) -- entered after activation
advance(16.01)
assert(not E.IsActive(p) and not E.IsAffected(q) and p.material=='original' and not p.custom and p.fakecd==3)
assert(p.pos.x==40 and q.pos.x==100 and out.pos.x==20 and q.hp==60 and q.blood==2100 and q.ammo==1 and q.eye==originalEye and q.eye.y==125)
assert(p.weapon==w and not h.StartCommand[ID] and net.Receivers.ply_take_item==nativeLoot)
assert(p.shadow==true and p:GetNetVar('disappearance')==nil)
for _,v in ipairs(packets) do assert(not (v.name=='bz_erasure_fx' and v.to==q)) end
assert(not E.Toggle(w)); advance(46.1); assert(cues==1 and not next(t))
-- manual end after release + second press; owner occupying original anchor
out:SetPos(Vector(800,0,0)); q:SetPos(Vector(100,0,0)); p:SetPos(Vector(0,0,0))
assert(E.Toggle(w)); q:SetPos(Vector(300,0,0)); advance(now+1.1)
cmd.buttons=0; h.StartCommand[ID](p,cmd); cmd.buttons=IN_ATTACK; occupied=Vector(100,0,0)
h.StartCommand[ID](p,cmd); occupied=false
assert(not E.IsActive(p) and q.pos:DistToSqr(Vector(100,0,0))>0 and q.pos:DistToSqr(Vector(100,0,0))<=C.MaxReturnOffset^2)
advance(now+30.1)
-- Completely blocked returns keep current safe location, no forced teleport
assert(E.Toggle(w)); q:SetPos(Vector(350,0,0)); blockAll=true; advance(now+6.1); blockAll=false
assert(q.pos.x==350 and not E.IsActive(p))
advance(now+30.1)
-- Ragdoll translation preserves physics pose, rather than recreating body.
q:SetPos(Vector(100,0,0)); assert(E.Toggle(w))
local rag={ply=q,pos=Vector(200,0,0),parts={}}
function rag:GetPos() return self.pos end; function rag:WorldSpaceCenter() return self.pos+Vector(0,0,12) end
function rag:GetPhysicsObjectCount() return #self.parts end; function rag:GetPhysicsObjectNum(i) return self.parts[i+1] end
for i=1,2 do
    local ph={pos=rag.pos+Vector(i*5,0,20)}
    function ph:GetPos() return self.pos end; function ph:SetPos(v) self.pos=v end
    function ph:GetAABB() return Vector(-3,-3,-3),Vector(3,3,3) end
    function ph:IsMotionEnabled() return true end; ph.Wake=noop
    rag.parts[i]=ph
end
q.rag=rag; local dist=rag.parts[1].pos:DistToSqr(rag.parts[2].pos)
advance(now+6.1)
assert(rag.parts[1].pos.x==105 and rag.parts[2].pos.x==110 and rag.parts[1].pos:DistToSqr(rag.parts[2].pos)==dist)
q.rag=nil; advance(now+30.1)
-- Death / respawn target never rewound. Owner death restores visibility, returns surviving targets.
q:SetPos(Vector(100,0,0)); out:SetPos(Vector(150,0,0)); assert(E.Toggle(w)); q:SetPos(Vector(350,0,0)); out:SetPos(Vector(450,0,0))
q.alive=false; h.PlayerDeath[ID..'.Life'](q); q.alive=true; h.PlayerSpawn[ID..'.Life'](q)
p.alive=false; h.DoPlayerDeath[ID..'.Life'](p)
assert(not E.IsActive(p) and not E.IsAffected(out) and out.pos.x==150 and q.pos.x==350 and p.material=='original')
assert(not next(t))
p.alive=true
-- Independent sessions when radius sets overlap: a target belongs to first session,
-- owner cannot initiate while affected by someone else.
q:SetPos(Vector(550,0,0)); out:SetPos(Vector(1000,0,0)); p:SetPos(Vector(0,0,0)); assert(E.Give(q)); assert(E.Give(out))
assert(E.Toggle(w)); assert(not E.Toggle(q.weapon)); assert(E.Toggle(out.weapon))
assert(E.IsActive(p) and E.IsActive(out) and E.IsAffected(q))
advance(now+1.1); assert(E.Toggle(w)); assert(E.IsActive(out) and not E.IsActive(p)); assert(h.StartCommand[ID])
advance(now+5); assert(not E.IsActive(out) and not h.StartCommand[ID])
E.Reset(); assert(not next(t) and not IsValid(w) and net.Receivers.ply_take_item==nativeLoot)
print('TIME ERASURE: duration, private packets, native damage and loot gates, position-only rewind, cooldown, early release, blocked positions, rag physics, death, reset and concurrent sessions OK')

-- New on-demand instant mode. Flat ground, a wall and a stair/drop adapter.
for _,a in ipairs(all) do a.alive=false end
local x,y=actor(0),actor(100)
assert(E.Give(x)); local wx=x.weapon
for _,a in ipairs({x,y}) do
    function a:IsOnGround() return true end
    function a:GetVelocity() return self.vel or Vector(0,0,0) end
    function a:GetWalkSpeed() return 85 end
    function a:KeyDown(k) return self.held==true and k==IN_ATTACK2 end
    function a:EyePos() return self.pos+Vector(0,0,64) end
    function a:EyeAngles() return {Forward=function() return Vector(1,0,0) end} end
end
local world={IsWorld=function() return true end}
local wall,cliff,stair
util.TraceHull=function(d)
    if d.endpos.z<d.start.z then
        local floor=stair and d.start.x>=stair and 12 or 0
        if cliff and d.start.x>=cliff then floor=-100 end
        if d.endpos.z<=floor and d.start.z>=floor then return {Hit=true,HitPos=Vector(d.start.x,d.start.y,floor),HitNormal=Vector(0,0,1),Entity=world} end
        return {Hit=false}
    end
    if (wall and d.endpos.x>=wall and d.endpos.x>d.start.x)
        or (stair and d.endpos.x>=stair and d.endpos.z<12 and d.endpos.x>d.start.x) then return {Hit=true} end
    return {Hit=false}
end
util.TraceLine=function(d) return {HitPos=d.endpos} end
assert(BZ.ErasureConfig.SkipSeconds==3 and BZ.ErasureConfig.SkipCooldown==25)
assert(BZ.ErasureConfig.Duration==6 and BZ.ErasureConfig.Cooldown==30)
x.vel=Vector(520,0,0)
assert(E.SkipBudget(x,true)==1200 and E.SkipBudget(x,false)==1200)
assert(E.SkipRoute(x,x.vel,2000).x==1200)
x.vel=Vector(85,0,0)
assert(E.SkipBudget(x,false)==255)
assert(E.SkipRoute(x,x.vel,255).x==255)
wall=101; assert(E.SkipRoute(x,x.vel,255).x==96); wall=nil
cliff=101; assert(E.SkipRoute(x,x.vel,255).x==96); cliff=nil
stair=101; assert(E.SkipRoute(x,x.vel,255).z==12); stair=nil
x.vel=Vector(0,0,0); assert(E.SkipBudget(x,false)==0)
local gun={Primary={Wait=.1,Next=now+.11},clip=30,Shoot=noop,FireBullet=noop}
function gun:Clip1() return self.clip end
function gun:SetClip1(n) self.clip=n end
function gun:SetNWInt(k,n) self.nwclip=n end
y.weapon=gun; y.vel=Vector(40,0,0); y.pos=Vector(100,0,0)
assert(E.SkipShotCount(gun,now)==27)
assert(E.BeginSkip(wx)); assert(not E.Toggle(wx))
E.SkipThink(wx)
assert(x.pos.x==0 and y.pos.x==220 and gun.clip==3 and gun.nwclip==3)
assert(not E.BeginSkip(wx) and not h.StartCommand[ID])
local last=packets[#packets]; assert(last.to==x and last.data[2][1]==3)
local startCD=now
advance(startCD+24.99); assert(not E.BeginSkip(wx))
advance(startCD+25); assert(not next(t))
x.held=true; assert(E.BeginSkip(wx)); local packetCount=#packets; advance(now+.3); E.SkipThink(wx); assert(#packets==packetCount,'server sent a preview packet')
x.held=false; h.KeyRelease[ID..'.SkipRelease'](x,IN_ATTACK2); assert(x.pos.x==255 and not h.KeyRelease[ID..'.SkipRelease'])
E.Release(wx); assert(not next(t))
print('INSTANT ERASURE: speed budget, wall, cliff, stairs, ammunition, private cut, independent cooldown, hold/release preview and removal OK')

-- The last sub-step must not tunnel through a wall or over a ledge.
x.pos=Vector(0,0,0)
wall=101
local dest=E.AimedRoute(x)
assert(dest.x>=100.25 and dest.x<101)
wall=nil; cliff=101
dest=E.AimedRoute(x)
assert(dest.x>=100.25 and dest.x<101)
cliff=nil
print('Aimed endpoint: refined within 0.75 units before wall and ledge OK')

-- Non-floor hits and upward pitch use the entire horizontal budget.
local aim=Vector(.6,0,.8)
function x:EyeAngles() return {y=0,Forward=function() return aim end} end
assert(E.AimedRoute(x).x==255)
aim=Vector(.8,0,-.6)
local hit={Hit=true,HitPos=Vector(85,0,0),HitNormal=Vector(0,0,1),Entity=world}
util.TraceLine=function() return hit end
assert(E.AimedRoute(x).x==85)
hit.HitNormal=Vector(-1,0,0)
assert(E.AimedRoute(x).x==255)
wall=101; assert(E.AimedRoute(x).x>=100.25 and E.AimedRoute(x).x<101); wall=nil
hit.HitNormal=Vector(0,0,1)
hit.Entity={IsWorld=function() return false end,GetClass=function() return 'prop_physics' end}
assert(E.AimedRoute(x).x==255)
hit.Entity=world; hit.HitPos=Vector(85,0,-120); assert(E.AimedRoute(x).x==255)
hit.HitPos=Vector(210,0,0); cliff=101; assert(E.AimedRoute(x).x<101); cliff=nil
hit.Hit=false; assert(E.AimedRoute(x).x==255)
aim=Vector(0,0,1); assert(E.AimedRoute(x).x==255)
print('Held skip: horizontal budget, intentional floor, unsupported prop, other storey, wall, ledge and vertical view OK')
