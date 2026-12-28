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
function math.ApproachAngle(a,b,d) return a+math.Clamp(b-a,-d,d) end
function mt:Forward() local a=math.rad(self.y); return Vector(math.cos(a),math.sin(a),0) end
function mt:Right() return Vector(0,1,0) end
function mt:Up() return Vector(0,0,1) end
function mt:WithinAABox(a,b) return self.x>=a.x and self.x<=b.x end
function game.GetMap() return 'mock' end
net.Start=noop; net.Send=noop; net.WriteUInt=noop; net.WriteInt=noop; net.WriteBool=noop
net.ReadBool=no
timer.Exists=no
local scurvy='models/skum/player/scurvy.mdl'
util.IsValidModel=function(path) return path==scurvy end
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
hg.OverrideSpawn=function() error("must not suppress client Player Spawn") end; hg.CreateInv=noop; net.Broadcast=noop
hg.organism={list={},Clear=function(o) o.alive=true; o.otrub=false; o.analgesia=0 end,
    Add=function(p) p.organism={owner=p,alive=true}; return p.organism end}
hg.Appearance={ForceApplyAppearance=function(p,app)
    p.CurAppearance=table.Copy(app)
    p:SetNWString('PlayerName',app.AName)
    p:SetModel(app.AModel)
    p:SetSubMaterial()
end}
local function actor(x)
    local p=t.person(x)
    p.EyeAngles=function() local v=Angle(); v.p=0; return v end
    p.HandsStun=0; p.InLegKick=0; p.organism.lightstun=0
    p.organism.alive=true; p.OnGround=yes; p.Crouching=no
    local look={name='prior',model='native',skin=3,tint=Vector(.22,.35,.8),slots={[0]='scar'},groups={[0]=2}}
    p.look=look
    function p:GetNWString(k) if k=='PlayerName' then return look.name end end
    function p:SetNWString(k,v) if k=='PlayerName' then look.name=v end end
    function p:GetSkin() return look.skin end
    function p:SetSkin(v) look.skin=v end
    function p:GetModel() return look.model end
    function p:SetModel(v) look.model=v; look.groups={} end
    function p:GetPlayerColor() return look.tint end
    function p:SetPlayerColor(v) look.tint=v end
    function p:GetBodyGroups() return {{id=0,name='head'}} end
    function p:GetBodygroup(i) return look.groups[i] end
    function p:SetBodygroup(i,v) look.groups[i]=v end
    function p:GetMaterials() return {'face'} end
    function p:GetSubMaterial(i) return look.slots[i] end
    function p:SetSubMaterial(i,v) if i then look.slots[i]=v else look.slots={} end end
    p.held=nil; p.CurAppearance={AModel='Male 03',AName='test'}
    function p:SetPos(v) self.pos=v end
    function p:SetLocalVelocity(v) self.vel=v end
    function p:Team() return 1 end
    function p:Spawn() spawns=spawns+1; self.live=true end
    function p:Kill(killer)
        self.live=false
        self.RagdollDeath={valid=true,WorldSpaceCenter=function() return self.pos+Vector(0,0,28) end,
            Remove=function(e) e.valid=false end,inventory={Weapons={[C.class]=true}},SetNetVar=noop}
        hook.Run('PlayerDeath',self,nil,killer)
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
    assert(b.LifeTime==10 and b.Penetration==0 and b.NoNetwork and type(b.TraceFilter)=='function')
    local owner=b.Attacker
    local prev=rawget(owner,'FakeRagdoll')
    owner.FakeRagdoll={valid=true}
    assert(not b.TraceFilter(owner) and not b.TraceFilter(owner.FakeRagdoll))
    owner.FakeRagdoll=prev
    b.Pos=Vector(); b.Vel=Vector(1000,0,0)
    b.SetVelocity=function(self,v) self.Vel=v end
    local _,_,speed=b:Hit({HitWorld=true,HitNormal=Vector(-1,0,0),HitPos=Vector(5),StartPos=Vector(),Fraction=.5},1000,1000)
    assert(speed==990 and b.Vel.x<0 and b.bzHits==1 and not b.PenetratingMaterial)
    reflections=reflections+1
    b.Die=function(self) self.Removed=true end
    b:Hit({HitSky=true},1000,1000)
    assert(b.Removed and b.bzReason=='surface' and b.bzHits==1)
    b:PostRemove()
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
    if q.mask==MASK_PLAYERSOLID then return {Hit=unsafe or (q.endpos.x==q.start.x and q.endpos.z<q.start.z-2),HitNormal=Vector(0,0,1)} end
    if not q.mask and kicking then return {Entity=p} end
    return {Hit=false,HitPos=q.endpos}
end
local bombs={}
local lastBlast
ents={FindByClass=function() return {} end}
local function sphere() return {p,a,b} end
ents.FindInSphere=sphere
ents.Create=function(class)
    assert(class=='ent_hg_grenade_pipebomb' or class==C.blastClass)
    local e={valid=true,SetAngles=noop,SetOwner=noop,Spawn=noop,Arm=noop,IsPlayerHolding=no,
        SetPos=function(self,pos) self.pos=pos end,GetPos=function(self) return self.pos end,
        OBBCenter=function() return vector_origin end,Remove=function(self) self.valid=false end,
        GetPhysicsObject=function(self) return self end,SetVelocity=function(self,v) self.velocity=v end,
        Explode=function(self) self.found=ents.FindInSphere(self.pos,6/.01905) end,
        FireLuaBullets=function(self,b) self.fragment=b end}
    if class==C.blastClass then
        lastBlast=e
        e.SetNoDraw=noop; e.SetSolid=noop; e.SetMoveType=noop
        e.Explode=function(self)
            assert(self.shouldBoom and not self:PoopBomb())
            self.Exploded=true; blasts=blasts+1
        end
        return e
    end
    bombs[#bombs+1]=e
    return e
end
util.BlastDamage=function() error('must go through native grenade') end
ents.FindByClass=function() error('no standard spawn fallback') end
BZ.Paradox={owners={[p]=true}}
check(not S.Apply(p) and not R.Apply(p),'PARALLEL PARADOX excludes both Schultz forms')
BZ.Paradox=nil
check(S.Apply(f) and R.Apply(p) and R.Apply(b),'both forms and multiple owners')
local s=R.owners[p]
do
    local h=R.owners[b]
    local g=h.gun
    g.Drum={1,0,-1,1,-1}
    S.AuditDrum(h)
    check(h.drum=='1,0,-1,1,-1' and g:Clip1()==2,'owner II private drum')
    for i=1,40 do
        b.FakeRagdoll=setmetatable({valid=true,IsRagdoll=yes,IsPlayer=no},{__index=b})
        g.reload=CurTime()+1; g:SetClip1(0); g:SetNWInt('Clip1',5)
        step(.02)
        b.FakeRagdoll=nil; g.reload=nil
        g.drawBullet=false;g:SetClip1(5)
        step(.02)
        check(g:Clip1()==2 and g:GetNWInt('Clip1')==2 and g.drawBullet and h.drum=='1,0,-1,1,-1','fake/getup II '..i)
    end
    h.mask=9; h.special=2
    g:Remove()
    R.Sync(h)
    step(.02)
    check(h.gun~=g and h.gun:Clip1()==2 and h.drum=='1,0,-1,1,-1' and h.mask==9,'rebind II preserves paid rounds')
    g=h.gun
    g.Drum={0,0,0,0,0}
    step(.02)
    check(g:Clip1()==0 and h.mask==0 and not g.drawBullet,'external unload II')
    g:InsertAmmo()
    check(g:Clip1()==5 and s.gun:Clip1()==5,'independent II reload')
end
local w=s.gun
if t.nativeCreate then
    -- Exercise the extracted Z-City CreateBullet + Think loop. Only the map
    -- contacts are scripted. The second segment must stay on the entry side.
    local previous,original,name=hg.PhysBullet.CreateBullet,util.TraceLine,game.GetAmmoName
    game.GetAmmoName=function() return C.ammo end
    hg.PhysBullet.CreateBullet=t.nativeCreate
    for _,kind in ipairs({'thin','ceiling','door','prop','corner'}) do
        t.tick(.05)
        local passes=0
        local first=kind=='ceiling' and Vector(0,0,-1) or Vector(-1,0,0)
        local dir=(Vector(1,1,1)):GetNormalized()
        local surface={valid=true,IsPlayer=no,IsNPC=no,IsRagdoll=no,DispatchTraceAttack=noop}
        util.TraceLine=function(q)
            passes=passes+1
            local v=(q.endpos-q.start):GetNormalized()
            if passes==1 or kind=='corner' and passes==2 then
                local normal=passes==1 and first or Vector(0,-1,0)
                local obj=(kind=='door' or kind=='prop') and surface or nil
                return {Hit=true,HitWorld=not obj,Entity=obj,Normal=v,HitNormal=normal,StartPos=q.start,
                    HitPos=q.start+v*5,Fraction=.1,MatType=1}
            end
            return {Hit=false,HitPos=q.endpos,StartPos=q.start,Fraction=1}
        end
        check(S.FireSpecial(s,{src=p:EyePos(),dir=dir},C.ammo),'launch '..kind)
        local bullet=next(s.bullets)
        check(bullet and bullet.bzHits==(kind=='corner' and 2 or 1) and not bullet.PenetratingMaterial
            and bullet.Vel:Dot(first)>0 and (kind~='corner' or bullet.Vel.y<0),'native reflection '..kind)
        bullet:Die()
        check(not next(s.bullets),'cleanup '..kind)
    end
    hg.PhysBullet.CreateBullet,util.TraceLine,game.GetAmmoName=previous,original,name
end
check(not S.Apply(p) and not R.Apply(f) and S.owners[f].gun~=w,'independent grants')
check(p.organism.analgesia==1 and p.CurAppearance.AModel==scurvy,'physiology and appearance')
check(#w.Drum==5 and w:Clip1()==5 and w.CooldownDeploy<.02 and w.PenetrationMultiplier==6 and not wfa.PenetrationMultiplier,'personal WFA')
check(hook.Run('PlayerCanPickupWeapon',a,w)==false,'nontransferable')
p:SelectWeapon(C.class)
t.commands.hg_insertbullet(p,'',{'1'})
check(w:Clip1()==5 and t.commands.hg_insertbullet~=t.original,'shared chamber guard')
check(S.Remove(f) and t.commands.hg_insertbullet~=t.original,'guard retained when I removed')
do
    local oldDoor=hgIsDoor
    local door={valid=true}
    hgIsDoor=function(e) return e==door end
    p.organism.stamina={12,max=154}
    local m={.8}
    p.GetMoveType=function() return MOVETYPE_WALK end
    hook.Run('HG_MovementCalc_2',m,p)
    check(math.abs(m[1]-1.2)<.0001,'ground multiplier composes')
    p.OnGround=no; hook.Run('HG_MovementCalc_2',m,p)
    check(math.abs(m[1]-1.2)<.0001,'no air multiplier')
    p.OnGround=yes
    s.choice=3
    hook.Run('KeyPress',p,IN_USE); hook.Run('PlayerUse',p,door); step(.02)
    check(s.special==0 and not s.cd.ricochet,'actual door prevents use')
    check(p.organism.stamina[1]==154,'native stamina maximum')
    hook.Run('PlayerUse',p,door); hook.Run('KeyPress',p,IN_USE); step(.02)
    check(s.special==0,'door before press')
    s.choice=1; hgIsDoor=oldDoor
end
local function fire() t.tick(.5); w:Shoot() end
do
    -- Record actual server packets, including packet order for ShiftDrum
    -- and authoritative insert. Keep native WFA SendDrum traffic separate.
    local saved,packet,packets={},{},{}
    for _,k in ipairs({'Start','Send','WriteBool','WriteUInt','WriteInt','WriteFloat'}) do saved[k]=net[k] end
    net.Start=function(name) packet=name=='bz_rev_state' and {} or nil end
    local function record(v,bits)
        if packet then packet[#packet+1]={v,bits} end
    end
    net.WriteUInt=record; net.WriteInt=record; net.WriteFloat=record; net.WriteBool=record
    net.Send=function(recipient)
        if packet then
            assert(recipient==p and #packet==30)
            packets[#packets+1]=packet
        end
        packet=nil
    end
    fire()
    check(normal==1 and w:Clip1()==4 and w.Drum[5]==-1,'normal native REQUIEM')
    local rotation=packets[#packets]
    check(rotation[21][1]==-1 and rotation[23][1]==1 and rotation[23][2]==3,'real spent chamber and rotation')
    w:InsertAmmo()
    local reload=packets[#packets]
    check(reload[22][1]==R.cue.seated and reload[22][2]==3 and reload[23][1]==0,'server insertion cue')
    for i=17,21 do assert(reload[i][1]==1 and reload[i][2]==3) end
    local actor={entity={valid=true,Health=function() return 67 end},ends=CurTime()+6,aim=2}
    local target=CurTime()+22
    local eyes={ends=CurTime()+3,phase=2,{state=2},{state=4}}
    local probe={p=p,choice=7,quick=false,mask=0,cd={},gun=w,clone=actor,eyes=eyes,finalEnd=target}
    R.Sync(probe)
    local details=packets[#packets]
    check(details[24][1]==eyes.ends and details[25][1]==2 and details[26][1]==2 and details[27][1]==4 and details[28][1]==target and details[29][1]==2 and details[30][1]==67,'active timers and copy')
    actor.dead=true;probe.eyes=nil
    R.Sync(probe,R.cue.shatter)
    local ended=packets[#packets]
    check(ended[13][1]==0 and ended[24][1]==0 and ended[30][1]==0 and ended[22][1]==R.cue.shatter,'closed timers')
    for k,f in pairs(saved) do net[k]=f end
end
s.choice=3
hook.Run('KeyPress',p,IN_USE); step(.02)
check(s.special==5 and s.mask==31,'no door interaction allows five prepared')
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
check(not s.quick and shots+reflections-5==1 and w:Clip1()==4,'360 poison draw')
local gun=equip('pistol','gun')
stance()
blocked=true; equip('knife','melee'); step(.1)
check(s.quick and shots+reflections-5==1,'wall blocks')
blocked=nil; gun=equip('pistol2','gun'); step(.1)
check(not s.quick and shots+reflections-5==2,'gun equip')
a.pos=Vector(145,0,0)
stance()
gun.aim=true
step(.09)
check(s.reaction=='aim' and s.assist and a.pos.x==145 and shots+reflections-5==2,'front assisted only')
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
check(not s.quick and shots+reflections-5==3,'directed H kick')
kicking=nil
w:InsertAmmo()
p.FakeRagdoll={valid=true,GetVelocity=p.GetVelocity,vel=Vector(),GetBoneMatrix=p.GetBoneMatrix,LookupBone=p.LookupBone,pos=p.pos}
s.choice=2
check(not R.Use(s,'quick',CurTime()),'no prone stance')
hook.Run('KeyPress',p,IN_USE)
check(#s.bombs==0,'one E ignored')
step(.14); hook.Run('KeyPress',p,IN_USE); step(.015)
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
check(cycle and cycle.ends==at+2 and s.special==0 and s.cd.ricochet==at+10 and not w.valid,'Q death, unspent charges closed')
check(not p.RagdollDeath.inventory.Weapons[C.class] and hook.Run('PlayerDeathThink',p)==false,'corpse loot and spawn guard')
R.Died(p); t.packets.bz_rev_return(0,p); step(1.99)
check(s.death==cycle and blasts==0 and spawns==0 and not p:Alive(),'no duplicate or early revival')
step(.02)
check(p:Alive() and s.death==nil and spawns==1 and blasts==1 and s.gun~=w and s.gun:Clip1()==5,'single return')
check(p.pos:Distance(cycle.center)<460 and not cycle.body.valid and s.cd.pipe==pipe and s.cd.ricochet==at+10,'safe distance and cooldowns')
local correct=p:GetPos()
p:SetPos(Vector(9999,9999,9999))
step(.1)
check(p:GetPos()==correct,'late native position overwrite repaired')
local debris={AmmoType='Metal Debris'}
hook.Run('EntityFireBullets',lastBlast,debris)
check(debris.Filter[2]==p and not debris.Filter[3],'delayed fragments ignore only their returning owner')
step(.35)
check(not s.verify,'position guard expires')
check(not R.Use(s,'pipe',CurTime()) and not R.Use(s,'ricochet',CurTime()),'no death shortcut')
p:Kill()
check(s.death.id~=cycle.id,'ordinary new death')

R.Remove(p); step(4)
check(not bombs[2].valid and not bombs[3].valid,'unexploded props cleaned on death')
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
c.FakeRagdoll={valid=true,LookupBone=no,WorldSpaceCenter=function() return c:WorldSpaceCenter() end}
hook.Run('KeyPress',c,IN_USE)
step(.31)
hook.Run('KeyPress',c,IN_USE)
check(cs.special==0,'tap expired')
step(.1); hook.Run('KeyPress',c,IN_USE); step(.015)
check(cs.special==5 and not cs.tap,'prone ricochet prepared')
c.organism.canmove=false; c.HandsStun=CurTime()+5
c.organism.otrub=true
t.packets.bz_rev_cycle(1,c)
check(cs.choice==3 and not R.Return(cs),'unconscious ragdoll cannot cycle or return')
c.organism.otrub=false
t.packets.bz_rev_cycle(1,c)
check(cs.choice==4 and cs.special==5,'prone ALT cycle keeps rounds')
check(R.Return(cs),'manual ragdoll return despite immobile hands')
c.FakeRagdoll=nil
d:Kill()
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
do
    local hero=actor(320)
    local prior=hook.GetTable
    local resets=0
    local replay,slots,originalOrg
    if BZLifeFixture then
        local native
        replay,slots,native=BZLifeFixture(hero)
        originalOrg=hg.organism
        hg.organism=native
        hero.EntIndex=function() return 320 end
        hero.GetNWEntity=function() return nil end
        hero.SetNWVarProxy=noop
        hero.weaponInv={[9]='obsolete'}
        local calls,delay,follow=replay(true)
        check(calls=='Player Getup' and not delay and follow,'FakeUp clears timer but skips spectator cleanup')
    end
    hook.GetTable=function() return {['Player Spawn']={['homigrad-weapons-inv2']=function(q)
        assert(q==hero and q:Alive() and not OverrideSpawn)
        if slots then
            slots(q)
            check(not q.weaponInv[9] and q.weaponInv[2].limit==2,'native weapon slot reset')
        end
        resets=resets+1
    end}} end
    check(R.Apply(hero) and hero.CurAppearance.AName=='ШУЛЬЦ','temporary identity')
    local look=hero.look
    check(look.name=='ШУЛЬЦ' and look.model==scurvy and look.skin==15 and not next(look.slots) and
        not next(hero.CurAppearance.AAttachments),'scurvy, skin, zero submaterials and no duplicate hat')
    for i,n in ipairs({1,4,18,15,0,0,0,0,0,2}) do check(look.groups[i-1]==n,'form2 group '..i) end
    check(math.abs(look.tint.z-8/255)<1e-6 and math.abs(look.tint.x-7/255)<1e-6,'form2 tint')
    local state=R.owners[hero]
    local revives=spawns
    function hero:Spawn()
        assert(OverrideSpawn and not self:Alive())
        spawns=spawns+1; self.live=true
        self.inv={}; self.held=nil
    end
    hero.FakeRagdoll={valid=true,LookupBone=no,WorldSpaceCenter=function() return hero:WorldSpaceCenter() end}
    hero.organism.needotrub=true
    step(.12)
    check(hero:Alive() and not state.death,'conscious rag and tentative needotrub')
    hero.organism.otrub=true
    step(.02)
    local first=state.death
    check(first and not hero:Alive() and not R.Return(state),'committed blackout single death')
    step(.5);check(state.death==first,'duplicate prevention')
    hero.organism.owner=nil
    step(1.51)
    check(hero:Alive() and hero.organism.owner==hero and not hero.organism.otrub and not state.death,'ragdoll organism recovery')
    if replay then
        local calls,delay,follow=replay(false)
        check(calls=='Player Getup/Player Spawn' and not delay and not follow,'native client return clears follow and timer')
        check(hero.organism.consciousness==1 and hero.fullsend,'native clear requests full snapshot')
    end
    check(hero.held==hero.inv[S.C.hands] and hero:HasWeapon(C.class) and resets==1,'slots, hands and gun after return')
    step(.12)
    check(not state.death and hero.CurAppearance.AName=='ШУЛЬЦ','no return loop')
    hero:Kill();step(2.1)
    check(hero:Alive() and spawns==revives+2 and resets==2 and hero.held==hero.inv[S.C.hands],'immediate second life')
    hero.FakeRagdoll={valid=true,LookupBone=no,WorldSpaceCenter=function() return hero:WorldSpaceCenter() end}
    hero.ActiveWeapon=hero.held
    hero:Kill(); step(2.1)
    check(resets==3 and hero:Alive() and rawget(hero,'FakeRagdoll')==nil and rawget(hero,'ActiveWeapon')==nil and
        hero:GetActiveWeapon()==hero.inv[S.C.hands] and state.gun==hero.inv[C.class],'ordinary death while prone')
    check(R.Return(state) and not R.Return(state),'single manual death while upright')
    step(2.1)
    check(spawns==revives+4 and resets==4 and not state.death and state.gun:Clip1()==5,'manual return after consecutive deaths')
    R.Remove(hero)
    check(hero.CurAppearance.AName=='test' and look.name=='prior','restore runtime identity')
    check(look.model=='native' and look.groups[0]==2 and look.slots[0]=='scar' and look.skin==3 and look.tint.x==.22,'restore pre-form slots and tint')
    if originalOrg then hg.organism=originalOrg end
    hook.GetTable=prior
end
-- New abilities use real server entry points. Actors, geometry and native
-- damage delivery are test doubles. These checks do not certify a live map.
do
local vecAngle=mt.Angle
function mt:Angle() local a=vecAngle(self); a.p=a.x; return a end
local owner,victim,other=actor(410),actor(790),actor(990)
check(R.Apply(owner) and R.Apply(other),'independent casters')
local one,two=R.owners[owner],R.owners[other]
local gun=one.gun
gun.CanUse=yes; gun.IsWeapon=yes
owner:SelectWeapon(C.class)
local oldCreate=ents.Create
local oldTrace=util.TraceLine
local oldDamage=DamageInfo
local function actorEntity()
    local e={valid=true,GetBodyGroups=function() return {} end,GetMaterials=function() return {} end,
        GetModel=function() return 'dummy' end,GetPos=function(self) return self.pos end,
        SetPos=function(self,v) self.pos=v end,WorldSpaceCenter=function(self) return self.pos+Vector(0,0,45) end,
        GetPhysicsObject=function(self) return self end,GetPhysicsObjectCount=function() return 0 end,
        LookupBone=no,hp=100,SetHealth=function(self,n) self.hp=n end,Health=function(self) return self.hp end,
        GetSequence=function() return 1 end,LookupSequence=function() return 1 end,IsPlayer=no,
        Remove=function(self) self.valid=false end}
    return setmetatable(e,{__index=function() return noop end})
end
ents.Create=function(name)
    if name==C.blastClass then return oldCreate(name) end
    return actorEntity()
end
function owner:GetBodyGroups() return {} end
function owner:GetMaterials() return {} end
function owner:GetEyeTrace() return {HitPos=victim:WorldSpaceCenter()} end
function gun:GetTrace() return owner:EyePos(),Angle() end
local echo={}
gun.FireLuaBullets=function(self,b)
    echo[#echo+1]=b
    R.Contact(self,{Trace={Entity=victim,HitPos=victim:WorldSpaceCenter()},Attacker=owner})
end
local seen=true
util.TraceLine=function(q)
    if q.mask==MASK_PLAYERSOLID then return oldTrace(q) end
    return {Hit=true,HitPos=q.endpos,Entity=seen and victim}
end
function game.GetAmmoName() return C.ammo end
function owner:KeyDown(k) return k==IN_USE and self.pressing end
function owner:IsWeapon() return false end
function victim:IsWeapon() return false end
function victim:GetNoDraw() return false end
function victim:GetNetVar() return false end
victim.pos=Vector(790,0,0)
target=victim
-- Personal seals, occlusion, changed body and interruption.
local order={}
local nativeDamage=DamageInfo
DamageInfo=function()
    local d=nativeDamage()
    function d:SetAttacker(v) self.att=v end
    function d:GetAttacker() return self.att end
    function d:SetInflictor(v) self.inf=v end
    function d:GetInflictor() return self.inf end
    function d:GetDamage() return self.amount end
    return d
end
hg.organism.AmputateLimb=function(org,limb)
    assert(org==victim.organism)
    order[#order+1]=limb
    org[limb..'amputated']=true
end
function victim:DispatchTraceAttack(d,tr)
    hook.Run('HomigradDamage',victim,d,1,self,1)
    hook.Run('PostEntityTakeDamage',self,d,true)
    self.hits=self.hits+1
end
owner.pressing=true
dofile('tests/fixtures/seals.lua')(R,one,victim,step,check)
check(R.Use(one,'souls',CurTime()) and one.marks[victim].n==1,'manual mark')
check(not R.Use(one,'souls',CurTime()) and one.manual==CurTime()+20,'independent manual cooldown')
OverrideSpawn=true; hook.Run('PlayerSpawn',victim); OverrideSpawn=nil
check(one.marks[victim],'technical spawn keeps marks')
hook.Run('PlayerDeath',victim)
check(not one.marks[victim] and gun:Clip1()==5 and not one.cd.souls,'death clears seals')
R.Mark(one,victim)
hook.Run('PlayerSpawn',victim)
check(not one.marks[victim],'real spawn clears seals')
step(20.1)
for i=1,4 do R.Mark(one,victim) end
check(R.Use(one,'souls',CurTime()) and one.marks[victim].n==5 and not one.souls and gun:Clip1()==5,'fifth manual seal does not fire')
R.Mark(two,victim); R.Mark(one,victim)
check(two.marks[victim].n==1 and one.marks[victim].n==5,'pair isolation and cap')
seen=false
check(not R.Use(one,'souls',CurTime()) and one.marks[victim].n==5,'no consumption on occlusion')
seen=true
check(R.Use(one,'souls',CurTime()) and not one.marks[victim] and two.marks[victim],'judgement instant despite manual cooldown')
R.Unmark(two,victim)
check(gun:Clip1()==4 and one.cd.souls==CurTime()+45 and #order==1,'one shot, one native limb callback')
local rag=actorEntity()
rag.pos=Vector(775,0,0); rag.LookupBone=victim.LookupBone; rag.GetBoneMatrix=victim.GetBoneMatrix
rag.hits=0; rag.DispatchTraceAttack=victim.DispatchTraceAttack
victim.FakeRagdoll=rag
util.TraceLine=function(q) return {Hit=true,HitPos=q.endpos,Entity=rag} end
for i=1,4 do step(.26) end
check(table.concat(order,',')=='rarm,larm,rleg,lleg' and rag.hits==4 and not one.souls and gun:Clip1()==0,'live bone changes and five rounds')
victim.FakeRagdoll=nil
util.TraceLine=oldTrace
target=victim; step(46); gun:InsertAmmo()
for i=1,5 do R.Mark(one,victim) end
check(R.Use(one,'souls',CurTime()),'repeat after cooldown')
victim.live=false; step(.26)
check(gun:Clip1()==4 and not one.souls,'no wasted rounds on dead target')
victim.live=true; gun:InsertAmmo()
check(R.Use(one,'scapegoat',CurTime()) and not R.Use(one,'scapegoat',CurTime()),'single double')
local x=one.clone
check(x.entity:GetPos()~=owner:GetPos(),'safe displacement')
local point=Vector(2000,22,55)
local before=#echo
one.firing=true
R.Contact(gun,{Attacker=owner,Trace={HitPos=point}})
one.firing=nil
R.Confirmed(one,one.confirmed); one.confirmed=nil
check(#echo==before+1 and echo[#echo].Src.x==x.entity:GetPos().x and echo[#echo].Dir:Dot((point-echo[#echo].Src):GetNormalized())>.999,'one converging shot from clone')
local reflectedBefore=reflections
R.Confirmed(one,point,true)
check(#echo==before+1 and reflections==reflectedBefore+1,'charged echo never uses ordinary x6 callback')
R.HurtClone(x.entity,{GetAttacker=function() return victim end,GetDamage=function() return 200 end})
local prior=blasts
step(.99); check(x.dead and x.rag.valid and blasts==prior,'ragdoll waits')
step(.02); check(not one.clone and not x.rag.valid and blasts==prior+1,'single double blast')
step(26); check(R.Use(one,'scapegoat',CurTime()),'second clone')
step(10.01); check(not one.clone and blasts==prior+1,'expiry does not explode')
step(16)
check(R.Use(one,'scapegoat',CurTime()),'command clone')
local clone=one.clone.entity
local ray=S.HawkRay
S.HawkRay=function() return owner:EyePos(),{Entity=clone,HitPos=clone:WorldSpaceCenter()} end
step(.08)
check(one.clone.target and one.clone.target~=owner and not one.clone.command,'aim alone tracks without firing')
S.HawkRay=ray
local n=#echo
one.firing=true
R.Contact(gun,{Trace={Entity=clone,HitPos=clone:WorldSpaceCenter()},Attacker=owner})
one.firing=nil
R.Confirmed(one,one.confirmed); one.confirmed=nil
check(one.clone.command and one.clone.target~=owner and not R.CommandClone(one,clone) and #echo==n,'one command and no mirror')
step(.34)
check(not one.clone and #echo==n+1 and blasts==prior+2,'one reply and immediate blast')
step(.1)
check(#echo==n+1 and blasts==prior+2,'no duplicate reply')
function hg.Fake(q)
    local b=actorEntity()
    b.pos=q.pos; b.LookupBone=q.LookupBone; b.GetBoneMatrix=q.GetBoneMatrix
    b.IsRagdoll=yes
    b.owner=q; q.FakeRagdoll=b
end
function hg.FakeUp(q,force)
    assert(not force)
    q.FakeRagdoll=nil
end
target=victim
do
    local oldDrop=hg.drop
    local count=0
    hg.drop=function(q,item)
        count=count+1; q:DropWeapon(item); hook.Run('PlayerDroppedWeapon',q,item)
    end
    victim.FakeRagdoll=nil
    victim.pos=owner.pos+Vector(180,0,0)
    victim.organism.rarmamputated=false; victim.organism.larmamputated=false
    for _,limb in ipairs({'rarm','larm'}) do
        local item=victim:Give('test_'..limb)
        item.GetParent=no; item.GetPhysicsObject=no
        item.ismelee2=true
        victim:SelectWeapon(item:GetClass())
        local rounds=gun:Clip1()
        check(R.Use(one,'disarm',CurTime()) and victim.organism[limb..'amputated'],'disarm '..limb)
        check(gun:Clip1()==rounds-1 and not item:GetOwner() and not R.Use(one,'disarm',CurTime()),'single cost and cooldown')
        step(21)
    end
    check(count==2,'single native drop per hand')
    hg.drop=oldDrop
end
dofile('tests/fixtures/abyss.lua')(R,one,victim,step,check)
do
    R.Mark(one,victim)
    owner:Kill(other)
    check(one.marks[other].n==1 and one.marks[victim].n==1,'actual killer distinct from old victim')
    step(2.15)
    check(one.marks[other].n==1 and one.marks[victim].n==1,'marks survive return')
    check(R.Return(one),'manual test death')
    step(2.1)
    owner:Kill(owner); step(2.1)
    owner:Kill(); step(2.1)
    check(one.marks[other].n==1 and one.marks[victim].n==1,'manual, self and unknown deaths award no mark')
    R.Unmark(one,other); R.Unmark(one,victim)
    hg.Fake(victim)
    local prior=victim.FakeRagdoll
    check(R.Final(one,CurTime()),'existing body at hit')
    step(6.51)
    check(victim.FakeRagdoll==prior and not R.FilmLocked(victim),'never lift existing body')
    R.DropTarget(victim); victim.FakeRagdoll=nil
    check(R.Final(one,CurTime()),'injury during film')
    victim.organism.otrub=true
    step(6.51)
    check(IsValid(victim.FakeRagdoll) and not R.FilmLocked(victim),'injured body remains on ground')
    R.DropTarget(victim); victim.FakeRagdoll=nil; victim.organism.otrub=false
end
local began,ended=0,0
R.RegisterSuppression('test',function()
    began=began+1; return {}
end,function() ended=ended+1 end)
check(R.Use(one,'final',CurTime()) and BZ.Suppressed(victim) and not BZ.Suppressed(owner),'target only')
check(one.cd.final==CurTime()+90,'90s deadline')
check(R.FilmLocked(victim) and hook.Run('Should Fake Up',victim)==false,'real body stand gate')
owner:Kill(); step(2.2)
check(BZ.Suppressed(victim) and owner:Alive(),'ordinary source death keeps final')
check(R.Use(two,'final',CurTime()) and began==1,'second source shares one suspension')
R.Remove(owner)
check(BZ.Suppressed(victim) and ended==0,'other source remains')
step(4.29); check(R.FilmLocked(victim),'still on ground before 6.5')
step(.02); check(not R.FilmLocked(victim) and not IsValid(victim.FakeRagdoll) and BZ.Suppressed(victim),'one nonforced getup, second caster does not prolong film')
step(25.68); check(BZ.Suppressed(victim),'still suppressed before 30s')
step(.02); check(not BZ.Suppressed(victim) and ended==1,'single release at expiry')
step(61)
check(R.Apply(victim) and R.Use(two,'final',CurTime()),'suppress second form')
local life=R.owners[victim]
victim.organism.stamina={21,max=180}
local m={1}
hook.Run('HG_MovementCalc_2',m,victim); step(.02)
check(m[1]==1 and victim.organism.stamina[1]==21,'no suppressed movement bonuses')
check(not R.Use(life,'ricochet',CurTime()) and not R.Return(life),'no activation while suppressed')
local spawnCount=spawns
victim.organism.otrub=true; step(.11)
check(victim:Alive() and not life.death,'suppression denies automatic return')
victim.organism.otrub=false
victim:Kill(); step(31)
check(not victim:Alive() and spawns==spawnCount and not BZ.Suppressed(victim) and hook.Run('PlayerDeathThink',victim)==nil,'suppressed death never auto-revives or blocks native respawn')
victim.live=true; step(.1)
check(not life.death and life.gun.valid,'native next life')
local originalFocus=R.Focus
R.Focus=function() return victim end
check(R.Final(two,CurTime()),'active before technical spawn')
OverrideSpawn=true; hook.Run('PlayerSpawn',victim); OverrideSpawn=nil
check(BZ.Suppressed(victim),'technical spawn keeps suppression')
hook.Run('PlayerSpawn',victim)
check(not BZ.Suppressed(victim) and not BZ.SuppressionActive,'regular spawn clears stale suppression')
R.Focus=originalFocus
if BZPlayerMeta then dofile('tests/fixtures/oosd.lua')(R,actor,one,two,check,step) end
dofile('tests/fixtures/compound.lua')(R,victim,two,check,events)
DamageInfo=oldDamage; ents.Create=oldCreate; util.TraceLine=oldTrace
R.Reset()
end
for event,handlers in pairs(events) do if event~='InitPostEntity' then check(not next(handlers),'leaked '..event) end end
print('REVENANT checks',n,BZRequiem and '(native WFA drum and Shoot, mocked engine)' or '(mock)')
end
