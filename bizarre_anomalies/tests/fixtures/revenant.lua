-- End-to-end server state transitions using the server harness in schultz.lua.
return function(t)
local n=0
local function check(x,name) assert(x,name); n=n+1 end
local function yes() return true end
local function no() return false end
local function noop() end
local S=BZ.Schultz
local events={}
hook.Add=function(key,id,f) events[key]=events[key] or {}; events[key][id]=f end
hook.Remove=function(key,id) if events[key] then events[key][id]=nil end end
function hook.Run(key,...)
    for _,f in pairs(events[key] or {}) do
        local v=f(...)
        if v~=nil then return v end
    end
end
local function step(dt) t.tick(dt); hook.Run('Tick') end
function math.Round(x) return math.floor(x+.5) end
vector_origin=Vector()
local mt=getmetatable(Vector())
function mt:Forward() local a=math.rad(self.y); return Vector(math.cos(a),math.sin(a),0) end
function mt:Right() return Vector(0,1,0) end
function mt:Up() return Vector(0,0,1) end
function mt:WithinAABox(a,b) return self.x>=a.x and self.x<=b.x end
function game.GetMap() return 'mock' end
net.Start=noop; net.Send=noop; net.WriteUInt=noop; net.WriteInt=noop; net.WriteBool=noop
net.ReadBool=no
timer.Exists=no
util.IsValidModel=no
local old=SWEP
SWEP={}
include('weapons/weapon_bz_schultz_ii/shared.lua')
local personal=SWEP
SWEP=old
include('bizarre/sh_revenant.lua')
include('bizarre/sv_revenant.lua')
local R=BZ.Revenant
local C=R.C
local base=t.base
local wfa=BZRequiem or {ShiftDrum=function(self,v)
    for i=1,math.max(1,v%5) do table.insert(self.Drum,table.remove(self.Drum,1)) end
end,SendDrum=noop,Shoot=function(self)
    self.Drum[1]=-1; self:ShiftDrum(1); self:PrimaryShoot()
end}
weapons.GetStored=function(k)
    if k==C.base then return wfa end
    if k==S.C.class then return old end
    return base
end
local ammo=BZRequiemAmmo or {Damage=255,Force=40,Speed=295,Penetration=21.5,Diameter=12.7}
hg.ammotypeshuy[C.ammo]={BulletSettings=ammo}
local roster={}
player.GetAll=function() return roster end
local blasts,spawns,shots,normal,reflections=0,0,0,0,0
hg.OverrideSpawn=noop; hg.CreateInv=noop; net.Broadcast=noop
hg.organism={list={},Clear=function(o) o.alive=true; o.analgesia=0 end}
hg.Appearance={ForceApplyAppearance=function(p,app) p.CurAppearance=app end}
local function actor(x)
    local p=t.person(x)
    p.EyeAngles=function() local v=Angle(); v.p=0; return v end
    p.HandsStun=0; p.InLegKick=0; p.organism.lightstun=0
    p.organism.alive=true; p.OnGround=yes; p.Crouching=no
    p.held=nil; p.CurAppearance={AModel='Male 03',AName='test'}
    function p:SetPos(v) self.pos=v end
    function p:SetLocalVelocity(v) self.vel=v end
    function p:Team() return 1 end
    function p:Spawn() spawns=spawns+1; self.live=true end
    function p:Kill()
        self.live=false
        self.RagdollDeath={valid=true,WorldSpaceCenter=function() return self.pos+Vector(0,0,28) end,
            Remove=function(e) e.valid=false end,inventory={Weapons={[C.class]=true}},SetNetVar=noop}
        hook.Run('PlayerDeath',self)
        hook.Run('PostPostPlayerDeath',self,self.RagdollDeath)
    end
    function p:Give(k)
        local w=t.weapon(self,k,k==C.class and 'gun' or nil)
        if k==C.class then
            w.Primary={Next=0,Wait=.28,Ammo=C.ammo,Sound={'report.wav'},Force=70}
            w.GetMaxClip1=function() return 5 end
            w.CanUse=nil; w.CooldownDeploy=nil; w.GetNWInt=function(self,k) return self.nw[k] or 0 end
            w.EntIndex=function() return 444 end
            w.FireLuaBullets=function(_,b)
                assert(b.AmmoType==C.ammo and b.Inflictor==w and b.Penetration==ammo.Penetration*C.penetrationMultiplier)
                shots=shots+1
            end
            w.PrimaryShoot=function(self) self:FireBullet(); self:TakePrimaryAmmo(1) end
            setmetatable(w,{__index=function(_,key) return personal[key] or wfa[key] end})
            if w.InitializePost then w:InitializePost() end
        end
        self.inv[k]=w
        hook.Run('WeaponEquip',w,self)
        return w
    end
    function p:SelectWeapon(k)
        local w=self.inv[k]
        if hook.Run('PlayerSwitchWeapon',self,self.held,w) then return end
        self.held=w
    end
    p:Give(S.C.hands); p:SelectWeapon(S.C.hands)
    roster[#roster+1]=p
    return p
end
base.FireBullet=function(self)
    assert(self.PenetrationMultiplier==C.penetrationMultiplier)
    normal=normal+1
end
hg.PhysBullet.CreateBullet=function(b)
    assert(b.AmmoType==C.ammo and b.Hit and b.DieOnHit)
    reflections=reflections+1
    b.Removed=true; b:PostRemove()
end
local p,a,b,f=actor(0),actor(120),actor(350),actor(520)
local target,blocked,unsafe,kicking
util.IsInWorld=yes
util.TraceLine=function(q)
    if q.mask==MASK_PLAYERSOLID then return {Hit=true,HitPos=Vector(q.start.x,q.start.y,0),HitNormal=Vector(0,0,1)} end
    local e=target
    if q.filter[1]==a and a.held and a.held.aim then e=p end
    return {Hit=blocked or e~=nil,Entity=not blocked and e,HitPos=q.endpos,HitBox=1,HitGroup=1}
end
MASK_PLAYERSOLID=999; MASK_SOLID_BRUSHONLY=998
util.TraceHull=function(q)
    if q.mask==MASK_PLAYERSOLID then return {Hit=unsafe or q.endpos.z<q.start.z,HitNormal=Vector(0,0,1)} end
    if not q.mask and kicking then return {Entity=p} end
    return {Hit=false,HitPos=q.endpos}
end
local bombs={}
ents={FindByClass=function() return {} end}
local function sphere() return {p,a,b} end
ents.FindInSphere=sphere
ents.Create=function(class)
    assert(class=='ent_hg_grenade_pipebomb')
    local e={valid=true,SetAngles=noop,SetOwner=noop,Spawn=noop,Arm=noop,IsPlayerHolding=no,
        SetPos=function(self,pos) self.pos=pos end,GetPos=function(self) return self.pos end,
        OBBCenter=function() return vector_origin end,Remove=function(self) self.valid=false end,
        GetPhysicsObject=function(self) return self end,SetVelocity=function(self,v) self.velocity=v end,
        Explode=function(self) self.found=ents.FindInSphere(self.pos,6/.01905) end,
        FireLuaBullets=function(self,b) self.fragment=b end}
    bombs[#bombs+1]=e
    return e
end
util.BlastDamage=function(_,att,pos)
    blasts=blasts+1
    assert(not att:Alive())
end
check(S.Apply(f) and R.Apply(p) and R.Apply(b),'both forms and multiple owners')
local s=R.owners[p]
local w=s.gun
check(not S.Apply(p) and not R.Apply(f) and S.owners[f].gun~=w,'independent grants')
check(p.organism.analgesia==1 and p.CurAppearance.AModel=='Male 07','physiology and appearance')
check(#w.Drum==5 and w:Clip1()==5 and w.CooldownDeploy<.02 and w.PenetrationMultiplier==6 and not wfa.PenetrationMultiplier,'personal WFA')
check(hook.Run('PlayerCanPickupWeapon',a,w)==false,'nontransferable')
p:SelectWeapon(C.class)
t.commands.hg_insertbullet(p,'',{'1'})
check(w:Clip1()==5 and t.commands.hg_insertbullet~=t.original,'shared chamber guard')
check(S.Remove(f) and t.commands.hg_insertbullet~=t.original,'guard retained when I removed')
local function fire() t.tick(.5); w:Shoot() end
fire()
check(normal==1 and w:Clip1()==4 and w.Drum[5]==-1,'normal native REQUIEM')
w:InsertAmmo()
check(R.Use(s,'ricochet',CurTime()) and s.special==5 and s.mask==31,'five prepared')
for i=1,5 do
    fire()
    check(s.special==5-i and w:Clip1()==5-i and (i==5 or not s.cd.ricochet),'five rotations '..i)
end
check(s.cd.ricochet==CurTime()+10 and reflections==5,'last chamber starts cooldown')
step(11)
check(not R.Use(s,'ricochet',CurTime()),'empty refused')
w:InsertAmmo(); fire(); fire()
check(R.Use(s,'ricochet',CurTime()) and s.special==3,'three live')
w:ShiftDrum(2); w:InsertAmmo()
check(s.special==3 and w:Clip1()==5,'spin and top up cannot mint charges')
local function stance()
    t.tick(.8)
    check(R.Use(s,'quick',CurTime()) and s.quick,'stance')
end
local function equip(name,kind)
    local g=a:Give(name)
    g.ishgweapon=kind=='gun'; g.ismelee2=kind=='melee'
    a:SelectWeapon(name)
    return g
end
target=a
a.pos=Vector(-125,0,0)
stance()
equip('bandage_sh').Heal=yes
step(.08)
check(s.quick,'medical ignored')
equip('weapon_traitor_poison3')
step(.08)
check(not s.quick and shots==1 and w:Clip1()==4,'360 poison draw')
local gun=equip('pistol','gun')
stance()
blocked=true; equip('knife','melee'); step(.1)
check(s.quick and shots==1,'wall blocks')
blocked=nil; gun=equip('pistol2','gun'); step(.1)
check(not s.quick and shots==2,'gun equip')
a.pos=Vector(145,0,0)
stance()
gun.aim=true
step(.09)
check(s.reaction=='aim' and s.assist and a.pos.x==145 and shots==2,'front assisted only')
step(.61)
check(not s.assist,'assist ends')
a.pos=Vector(-140,0,0)
stance(); step(.09)
check(s.reaction=='swap' and p.pos.x==-140 and a.pos.x==0 and a.held==a.inv[S.C.hands] and gun.valid,'swap and retain item')
step(.65)
a.pos=Vector(-280,0,0); a.held=gun
unsafe=true
stance(); step(.1)
check(s.reaction=='aim' and a.pos.x==-280,'invalid destination fallback')
unsafe=nil; gun.aim=false; step(.7)
stance()
hook.Run('PlayerCanLegAttack',a); a.InLegKick=CurTime()+1; step(.02)
check(s.quick,'kick not directed')
kicking=true; hook.Run('PlayerCanLegAttack',a); a.InLegKick=CurTime()+2; step(.02)
check(not s.quick and shots==3,'directed H kick')
kicking=nil
w:InsertAmmo()
p.FakeRagdoll={valid=true,GetVelocity=p.GetVelocity,vel=Vector(),GetBoneMatrix=p.GetBoneMatrix,LookupBone=p.LookupBone,pos=p.pos}
s.choice=2
check(not R.Use(s,'quick',CurTime()),'no prone stance')
hook.Run('KeyPress',p,IN_USE)
check(#s.bombs==0,'one E ignored')
step(.14); hook.Run('KeyPress',p,IN_USE)
check(#s.bombs==3 and s.cd.pipe==CurTime()+40,'double E triple')
check(bombs[1].velocity.y==0 and bombs[2].velocity.y<0 and bombs[3].velocity.y>0,'fan')
local info={GetInflictor=function() return bombs[1] end,SetDamage=noop,SetDamageForce=noop}
check(R.OwnBlast(p,info) and R.OwnBlast(p.FakeRagdoll,info) and not R.OwnBlast(b,info),'only own blast')
bombs[1]:Explode()
check(#bombs[1].found==2 and bombs[1].found[1]==a and ents.FindInSphere==sphere,'scoped disorientation exclusion')
bombs[1]:FireLuaBullets({AmmoType='Metal Debris'})
check(#bombs[1].fragment.Filter==3 and bombs[1].fragment.Filter[2]==p,'deferred fragments')
local fragment={AmmoType='Metal Debris',Filter={bombs[1]}}
hook.Run('EntityFireBullets',bombs[1],fragment)
hook.Run('EntityFireBullets',bombs[1],fragment)
check(fragment.DontUsePhysBullets and #fragment.Filter==3 and fragment.Filter[3]==p.FakeRagdoll,'native dispatch filtered once')
local foreign={AmmoType='Metal Debris'}
hook.Run('EntityFireBullets',gun,foreign)
check(not foreign.Filter and not foreign.DontUsePhysBullets,'foreign fragments unchanged')
p.FakeRagdoll=nil
step(.5)
local pipe=s.cd.pipe
if s.special==0 then check(R.Use(s,'ricochet',CurTime()),'recharge before death') end
local at=CurTime()
t.packets.bz_rev_return(0,p)
local cycle=s.death
check(cycle and cycle.ends==at+3 and s.special==0 and s.cd.ricochet==at+10 and not w.valid,'Q death, unspent charges closed')
check(not p.RagdollDeath.inventory.Weapons[C.class] and hook.Run('PlayerDeathThink',p)==false,'corpse loot and spawn guard')
R.Died(p); t.packets.bz_rev_return(0,p); step(2.99)
check(s.death==cycle and blasts==0 and spawns==0 and not p:Alive(),'no duplicate or early revival')
step(.02)
check(p:Alive() and s.death==nil and spawns==1 and blasts==1 and s.gun~=w and s.gun:Clip1()==5,'single return')
check(p.pos:Distance(cycle.center)>C.radius and not cycle.body.valid and s.cd.pipe==pipe and s.cd.ricochet==at+10,'safe distance and cooldowns')
check(not R.Use(s,'pipe',CurTime()) and not R.Use(s,'ricochet',CurTime()),'no death shortcut')
p:Kill()
check(s.death.id~=cycle.id,'ordinary new death')
bombs[2].Exploded=true
R.Remove(p); step(4)
check(bombs[2].valid and not bombs[2].BZRevenantBlast and not bombs[2].FireLuaBullets,'native pending callback retains entity without custom fields')
check(blasts==1 and spawns==1 and not bombs[1].valid and not R.owners[p] and R.owners[b],'administrative cancellation')
b:Kill()
hook.Run('ZB_EndRound')
step(4)
check(blasts==1 and not next(R.owners) and t.commands.hg_insertbullet==t.original,'round cleanup')
-- A technical respawn must not bypass hull tests, repeat the blast or
-- survive a round/map reset. A separate owner's corpse remains independent.
local c,d=actor(910),actor(1400)
check(R.Apply(c) and R.Apply(d),'second session')
local cs,ds=R.owners[c],R.owners[d]
cs.choice=3
c.FakeRagdoll={valid=true}
hook.Run('KeyPress',c,IN_USE)
step(.31)
hook.Run('KeyPress',c,IN_USE)
check(cs.special==0,'tap expired')
step(.1); hook.Run('KeyPress',c,IN_USE)
check(cs.special==5 and not cs.tap,'prone ricochet prepared')
t.packets.bz_rev_cycle(1,c)
check(cs.choice==1 and cs.special==5,'prone ALT cycle keeps rounds')
c.FakeRagdoll=nil
step(.2)
c:Kill(); d:Kill()
hook.Run('PlayerDisconnected',d)
unsafe=true
step(3.1)
check(cs.death and not R.owners[d] and blasts==2 and spawns==1,'no spawn into obstruction or disconnected revival')
unsafe=false
step(.6)
check(spawns==2 and blasts==2 and c:Alive() and not cs.death,'one retry, no second blast')
local count=spawns
c:Kill()
hook.Run('PreCleanupMap')
step(5)
check(spawns==count and blasts==2 and not next(R.owners),'no cycle after cleanup')
local e=actor(1800)
check(R.Apply(e),'grant before external spawn')
e:Kill(); e.live=true
step(.2); step(4)
check(spawns==count and blasts==2 and R.owners[e].gun:Clip1()==5,'external return cancels explosion')
R.Reset()
for event,handlers in pairs(events) do if event~='InitPostEntity' then check(not next(handlers),'leaked '..event) end end
print('REVENANT checks',n,BZRequiem and '(native WFA drum and Shoot, mocked engine)' or '(mock)')
end
