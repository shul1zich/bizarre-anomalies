-- Run from the addon directory with texlua. No Source physics or network.
-- Optionally run Z-City's actual Org Think driver and knockout decisions
-- against the same controlled events (BZ_ZCITY_FULL_ROOT).
SERVER=true; CLIENT=false; BZ={}
function BZ.SetAnomalyActive(p,id,on) p:SetNWBool('BZ.Anomaly.'..id,on) end
local checks,now,serial,capacity=0,10,0,32
local function check(x,msg) checks=checks+1;assert(x,(msg or "check").." @ "..debug.traceback()) end
local function noop() end
local function no() return false end
function CurTime() return now end
function isfunction(f) return type(f)=='function' end
function IsValid(e) return type(e)=='table' and e.valid==true end
function ErrorNoHalt(e) error(e) end
function include(name) return dofile('lua/'..name) end
math.Rand=function(a,b) return (a+b)/2 end
math.Round=function(x) return math.floor(x+.5) end
math.Clamp=function(x,l,h) return math.min(h,math.max(l,x)) end
math.NormalizeAngle=function(a) return (a+180)%360-180 end
math.Approach=function(x,t,d) return x+math.Clamp(t-x,-d,d) end
bit={bxor=function(a,b) return a~b end,bor=function(...) local n=0;for _,k in ipairs({...}) do n=n|k end; return n end,band=function(a,b) return a&b end}
for i,k in ipairs({'IN_ATTACK','IN_ATTACK2','IN_RELOAD','IN_USE','IN_DUCK','IN_JUMP','IN_FORWARD','IN_BACK','IN_MOVELEFT',
    'IN_MOVERIGHT','IN_SPEED','IN_WALK','MASK_PLAYERSOLID','MASK_SOLID','MASK_WATER','CONTENTS_LADDER','MASK_SHOT','DMG_FALL','DMG_CRUSH',
    'MASK_SOLID_BRUSHONLY','MOVETYPE_WALK','COLLISION_GROUP_PLAYER','TEAM_SPECTATOR','DMG_CLUB','MOVETYPE_NOCLIP'}) do _G[k]=1<<i end
local V={};V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__mul(a,n) return Vector(a.x*n,a.y*n,a.z*n) end
function V.__unm(a) return a*(-1) end
function V:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function V:LengthSqr() return self:Dot(self) end
function V:DistToSqr(b) return (self-b):LengthSqr() end
function V:GetNormalized() return self*(1/math.max(.001,math.sqrt(self:LengthSqr()))) end
local function forward(a)
    local p,y=math.rad(a.p),math.rad(a.y)
    return Vector(math.cos(y)*math.cos(p),math.sin(y)*math.cos(p),-math.sin(p))
end
function Angle(p,y,r) return {p=p,y=y,r=r,p,y,r,Forward=forward} end
vector_origin=Vector();vector_up=Vector(0,0,1)
local hooks,timers,commands,readers,inbox,packets={},{},{},{},{},{}
hook={GetTable=function() return hooks end,Add=function(k,n,f) hooks[k]=hooks[k] or {}; hooks[k][n]=f end,
    Remove=function(k,n) if hooks[k] then hooks[k][n]=nil end end}
function hook.Run(k,...)
    for _,f in pairs(hooks[k] or {}) do
        local a,b,c=f(...)
        if a~=nil then return a,b,c end
    end
end
timer={Create=function(k,_,_,f) timers[k]=f end,Exists=function(k) return timers[k]~=nil end,Remove=function(k) timers[k]=nil end}
engine={TickInterval=function() return 1/66 end,TickCount=function() return 5 end}
game={MaxPlayers=function() return capacity end,SinglePlayer=no}
weapons={GetStored=function() return {} end}
concommand={Add=function(k,f) commands[k]=f end}
local function read() return table.remove(inbox,1) end
local packet
local function write(v) packet[#packet+1]=v end
net={Receive=function(k,f) readers[k]=f end,Start=function(k) packet={k} end,Send=function(p) packet.to=p;packets[#packets+1]=packet end,
    WriteEntity=write,WriteAngle=write,WriteTable=write,SendPVS=noop,Broadcast=noop,WriteUInt=write,WriteBool=write,WriteVector=write,WriteString=write,ReadUInt=read,ReadInt=read,ReadBool=read,ReadVector=read,ReadString=read}
local function recv(k,p,...) inbox={...};readers['bz_pd_'..k](0,p) end
local function voice() return false,true end
hook.Add('PlayerCanHearPlayersVoice','RealisticVoice',voice)
local E={};E.__index=E
E.DrawWorldModel=noop
local objects,humans={},{}
local function checkAlive()
    local t={}
    for _,e in ipairs(objects) do
        if e.valid and e.class=='player' and e.alive then t[#t+1]=e end
    end
    return t
end
zb={CheckAlive=checkAlive}
local function ent(class,at)
    serial=serial+1
    local e=setmetatable({valid=true,id=serial,class=class,pos=at or Vector(),hidden={},items={},armor=0},E)
    objects[#objects+1]=e
    return e
end
function E:GetPos() return self.pos end
function E:OnGround() return self.grounded end
function E:GetHull() return Vector(-16,-16,0),Vector(16,16,72) end
function E:IsListenServerHost() return self.host end
function E:SetPos(v) self.pos=v end
function E:WorldSpaceCenter() return self.pos+vector_up*36 end
function E:EyePos() return self.pos+vector_up*64 end
function E:GetAimVector() return Vector(1,0,0) end
function E:IsPlayer() return self.class=='player' end
function E:GetSolid() return self.solid end
function E:IsWorld() return self.class=='world' end
function E:IsBot() return self.bot end
function E:IsRagdoll() return self.class=='prop_ragdoll' end
function E:GetClass() return self.class end
function E:Alive() return self.alive end
function E:GetPhysicsObject() if self.broken then return nil end; return self end
function E:EntIndex() return self.id end
function E:UserID() return self.id+100 end
function E:Nick() return self.name end
function E:GetOwner() return self.owner end
function E:GetViewEntity() return self end
function E:EyeAngles() return self.aim or Angle(0,0,0) end
function E:SetEyeAngles(v) self.aim=v end
function E:GetMoveType() return self.move or MOVETYPE_WALK end
function E:SetMoveType(k) self.move=k end
function E:GetChildren() return self.kids or {} end
function E:GetCustomCollisionCheck() return self.custom or false end
function E:SetCustomCollisionCheck(v) self.custom=v end
function E:CollisionRulesChanged() self.invalidated=true end
function E:GetPreventTransmit(p) return self.hidden[p] end
function E:SetPreventTransmit(p,on) self.hidden[p]=on end
function E:SetArmor(v) self.armor=v end
function E:Armor() return self.armor end
function E:GetWeapons() return {unpack(self.items)} end
function E:GetActiveWeapon() return self.weapon end
function E:GetWeapon(k) for _,v in ipairs(self.items) do if v.class==k then return v end end end
function E:HasWeapon(k) return self:GetWeapon(k)~=nil end
E.IsWalking=no;E.Crouching=no
function SoundDuration(k) return 1 end
function E:Give(k)
    local w=ent(k,self.pos)
    if k=='weapon_bat' then
        assert(hook.Run('PlayerCanPickupWeapon',self,w)~=false)
        w.Attack=function(_,target) return {Hit=true,Entity=target} end
        w.SetFakeGun=function(self,e) self.fakeGun=e end
        w.PlayEffects=function(self) self.traces=(self.traces or 0)+1 end
    end
    w.owner=self;self.items[#self.items+1]=w;hook.Run('WeaponEquip',w,self)
    return w
end
function E:Kill(quiet)
    self.deaths=(self.deaths or 0)+1
    self.alive=false
    local r=self.FakeRagdoll or ent('prop_ragdoll',self.pos)
    self.RagdollDeath=r
    hook.Run('Ragdoll_Create',self,r)
    hook.Run(quiet and 'PlayerSilentDeath' or 'PlayerDeath',self)
    self.FakeRagdoll=nil
    hook.Run('RagdollDeath',self,r)
end
function E:KillSilent() self:Kill(true) end
function E:GetVelocity() return vector_origin end
function E:Health() return self.hp or 100 end
function E:SetHealth(v) self.hp=v end
function E:GetMaxHealth() return self.maxhp or 100 end
function E:SetMaxHealth(v) self.maxhp=v end
function E:GetNWBool(k,def) if self[k]==nil then return def end;return self[k] end
function E:SetNWBool(k,v) self[k]=v end
function E:Team() return self.team end
function E:SetTeam(v) self.team=v end
function E:HasGodMode() return self.god or false end
function E:GodDisable() self.god=false end
function E:IsAdmin() return self.admin or false end
for _,k in ipairs({'PrintMessage','Activate','SetLocalVelocity','UnSpectate','SetNetVar',
    'Freeze','RemoveAllAmmo','SyncArmor','SetCollisionGroup'}) do E[k]=noop end
for _,k in ipairs({'IsMotionEnabled','IsNPC','IsNextBot','InVehicle','IsFrozen'}) do E[k]=no end
local nativeSteps=0
local function metabolism() nativeSteps=nativeSteps+1 end
hg={organism={list={},module={metabolism={noop,metabolism}},fake_spine1=.5,fake_spine2=.5,fake_spine3=.5},
    likely_to_phrase=function() return 0 end}
function hg.organism.Clear(o)
    o.entindex=o.owner:EntIndex();o.wounds={};o.arterialwounds={}
    o.rarm=0;o.alive=true;o.blood=5000;o.stamina={180,max=180,subadd=0};o.otrub=false;o.canmove=true
    o.pulse=70;o.brain=0;o.stun=0;o.lightstun=0;o.bleed=0;o.spine1=0;o.spine2=0;o.spine3=0
    o.heart=0;o.berserk=0;o.noradrenaline=0;o.assimilated=0;o.thiamine=0;o.liver=0
    o.lungsL={0};o.lungsR={0};o.stomach=0;o.intestines=0;o.healthRegen=math.huge
end
unpack=unpack or table.unpack
local expectedError
function ErrorNoHalt(e)
    if expectedError and tostring(e):find(expectedError,1,true) then expectedError=nil;return end
    error(e)
end
function GetConVar() end
function FindMetaTable(k) assert(k=='Player');return E end
function Entity(i) return objects[i] end
local function detach(p,w)
    for i,item in ipairs(p.items) do if item==w then table.remove(p.items,i);break end end
    if p.weapon==w then p.weapon=nil end
    w.owner=nil
end
function E:DropWeapon(w)
    detach(self,w)
    if self.inventory.Weapons then self.inventory.Weapons[w.class]=nil end
    hook.Run('PlayerDroppedWeapon',self,w)
end
function E:PickupWeapon(w)
    assert(hook.Run('PlayerCanPickupWeapon',self,w)~=false)
    self.items[#self.items+1]=w;w.owner=self;hook.Run('WeaponEquip',w,self)
end
function E:SelectWeapon(k)
    local w=self:GetWeapon(k)
    if hook.Run('PlayerSwitchWeapon',self,self.weapon,w)~=true then self.weapon=w end
end
function E:CallOnRemove(id,fn,...)
    local args={...}
    self.callbacks=self.callbacks or {}
    self.callbacks[id]=function(r) fn(r,unpack(args)) end
end
function E:RemoveCallOnRemove(id) if self.callbacks then self.callbacks[id]=nil end end
function E:Remove()
    for _,fn in pairs(self.callbacks or {}) do fn(self) end
    if IsValid(self.owner) then detach(self.owner,self) end
    self.valid=false;hook.Run('EntityRemoved',self)
end
function E:GetNetVar(k,def) return self.net and self.net[k] or def end
function E:SetNetVar(k,v) self.net=self.net or {};self.net[k]=v end
function E:GetNWEntity(k) return self['nw'..k] end
function E:SetNWEntity(k,v) self['nw'..k]=v end
function E:GetNWInt(k,d) return self['nw'..k] or d or 0 end
E.SetNWInt=E.SetNWEntity;E.SetNWString=E.SetNWEntity;E.SetNWFloat=E.SetNWEntity
function E:GetNWString(k,d) return self['nw'..k] or d or '' end
function E:GetParent() return self.parent end
function E:SetParent(v) self.parent=v end
function E:GetAmmo() local a={};for k,n in pairs(self.ammo or {}) do a[k]=n end;return a end
function E:SetAmmo(n,k) self.ammo=self.ammo or {};self.ammo[k]=n end
function E:RemoveAllAmmo() self.ammo={} end
function E:GodEnable() self.god=true end
function E:SetPlayerClass(v) self.PlayerClassName=v or 'none' end
E.GetHullDuck=E.GetHull
function E:SyncArmor() self:SetNetVar('Armor',self.armors) end
function E:GetNoDraw() return self.nodraw or false end
function E:SetNoDraw(b) self.nodraw=b end
for _,k in ipairs({'SetHull','SetHullDuck','RemoveSolidFlags','AddSolidFlags','SetRenderMode'}) do E[k]=noop end
for _,k in ipairs({'RunSpeed','WalkSpeed','SlowWalkSpeed','CrouchedWalkSpeed','ViewOffset','ViewOffsetDucked','LaggedMovementValue','Gravity','JumpPower','ModelScale'}) do
    local key=k
    E['Set'..key]=function(p,x) p[key]=x end
    E['Get'..key]=function(p) return p[key] or 1 end
end
local originalKill=E.Kill
local nativePulse=noop
hg.ragdollFake={}
hg.organism.module.pulse={noop,nativePulse}
function hg.organism.Add(p)
    p.organism={owner=p}
    hg.organism.list[p]=p.organism
    return p.organism
end
function hg.organism.Remove(p)
    if hg.organism.list[p] then hg.organism.list[p].owner=nil end
    hg.organism.list[p]=nil
end
function hg.RenewInv(p)
    for _,w in ipairs(p.items) do p.inventory.Weapons[w.class]=w end
    p.inventory.Ammo=p:GetAmmo();p:SetNetVar('Inventory',p.inventory)
end
function hg.Fake(p,r)
    assert(p:IsPlayer(),'Fake called on a detached rag')
    if p.FakeRagdoll then return end
    r=r or ent('prop_ragdoll',p.pos)
    r.ply=p;p.FakeRagdoll=r;hg.ragdollFake[p]=r;r.organism=p.organism
    p:SetNWEntity('FakeRagdoll',r)
    r:CallOnRemove('Fake',function()
        if not r.override and p.FakeRagdoll==r then p.FakeRagdoll=nil;p:Kill() end
    end)
    hook.Run('Ragdoll_Create',p,r)
    hook.Run('Fake',p,r)
end
function hg.RagdollOwner(r) if r.ply and r.ply.FakeRagdoll==r then return r.ply end end
function hg.GetUpPos(_,pos) return pos end
function hg.FakeUp(p,forced)
    if not forced and (p.organism.otrub or p.organism.fake or hook.Run('Should Fake Up',p)~=nil) then return false end
    local r=p.FakeRagdoll;p.pos=r.pos;p.FakeRagdoll=nil;hg.ragdollFake[p]=nil;p:SetNWEntity('FakeRagdoll',nil)
    OverrideSpawn=true;hook.Run('PlayerSpawn',p);OverrideSpawn=nil
    r:Remove();return true
end

function BZ.Body(p) if IsValid(p) then return p.FakeRagdoll or p end end
function BZ.PlayerOfBody(e) return e and (e:IsPlayer() and e or e.organism and e.organism.owner) end
BZ.Notify=noop;BZ.Console=noop;BZ.Axis={Active=no};BZ.Diver={active={}};BZ.Suppressed=no
BZ.Paradox={Protected=no};BZ.TimeStop={Frozen=no}
local function patient(bot,name,pos)
    local p=ent('player',pos);p.name=name;p.bot=bot;p.alive=true;p.inventory={Weapons={},Ammo={},Attachments={}};p.armors={};p.team=2
    local o={owner=p};p.organism=o;hg.organism.list[p]=o;hg.organism.Clear(o)
    if not bot then humans[#humans+1]=p end
    return p
end
local created=0
player={GetHumans=function() return humans end,GetCount=function() return #humans end,
    CreateNextBot=function() created=created+1;error('unexpected server slot') end}
local full,ceiling,blocked,traceTarget,los,badPanel=false,9000
local volume,skyTest,brush,occupants,returnFloor,returnBlocked
ents={FindByClass=function(k) if k=='sky_camera' and skyTest then return {skyTest} end;return {} end,
    FindInBox=function() return occupants or {} end}
-- Execute the actual SENT setup and initialization. Only the engine's
-- spatial partition, physics object and generated accessors are stand-ins.
ENT={}
AddCSLuaFile=noop
local oldInclude=include
include=function(path) return oldInclude('entities/bz_dimension_panel/'..path) end
include('init.lua')
include=oldInclude
SOLID_BBOX,MOVETYPE_NONE,COLLISION_GROUP_NONE=2,0,0
scripted_ents={GetStored=function(k) if k=='bz_dimension_panel' then return ENT end end}
local broken,failSpawn,missing
function E:NetworkVar(kind,index,name)
    assert(kind=='Vector' and index==0 and name=='PanelHalf')
    self.SetPanelHalf=function(s,h) s.netHalf=h end
end
function E:PhysicsInitBox(lo,hi)
    if failSpawn then error('injected PhysicsInitBox error') end
    self.extent=hi;self.broken=broken
end
function E:SetCollisionBounds(lo,hi)
    assert(self.extent==hi and lo.x==-hi.x and lo.z==-hi.z)
    self.bound=hi
end
function E:SetSolid(k) self.solid=k end
function E:EnableMotion(on) self.frozen=not on end
function E:EnableCollisions(on) self.collides=on end
E.DrawShadow=noop;E.Sleep=noop
function E:SetModel(s) self.model=s end
function E:GetModel() return self.model or 'base' end
function E:GetNumBodyGroups() return 1 end
function E:GetMaterials() return {'cloth'} end
for _,k in ipairs({'Skin','PlayerColor','Color','Material','SubMaterial','Bodygroup'}) do
    E['Get'..k]=function(self) return self[k] or '' end
    E['Set'..k]=function(self,a,b) self[k]=b or a end
end
function table.Copy(t)
    local r={}
    for k,v in pairs(t) do r[k]=type(v)=='table' and table.Copy(v) or v end
    return r
end
function E:SendNetVar(key) self.sentVar=key end
function ents.Create(k)
    assert(k=='bz_dimension_panel')
    local e=ent(k)
    e.Spawn=function(self)
        self.BuildPanel=ENT.BuildPanel
        ENT.SetupDataTables(self);ENT.Initialize(self)
        if missing then badPanel=self end
    end
    return e
end
util={AddNetworkString=noop,IsInWorld=function(p) return p.z>=0 and p.z<=ceiling end}
function util.TraceLine(q)
    if q.mask==MASK_SOLID_BRUSHONLY then return brush and brush(q) or {Hit=false} end
    if los then return {Hit=true,Entity=los} end
    return {Hit=traceTarget~=nil,Entity=traceTarget}
end
-- Analytical box/segment intersection with actual six requested boxes.
function util.TraceHull(q)
    if q.maxs.x>180 and volume and not volume(q.start,q.maxs) then return {StartSolid=true} end
    if q.maxs.x>180 and (full or blocked and q.maxs.x>500) then return {StartSolid=true} end
    if returnFloor and q.maxs.x==16 then
        if returnBlocked then return {StartSolid=true} end
        if q.endpos.z<=0 and q.start.z>0 then
            return {Hit=true,HitPos=Vector(q.start.x,q.start.y,0),HitNormal=vector_up}
        end
    end
    local nearest,hit=2
    for _,e in ipairs(objects) do
        if e.valid and e.bound and e.collides and e.frozen and e.solid==SOLID_BBOX and not (badPanel and e==badPanel) then
            local low,high=0,1
            for _,axis in ipairs({'x','y','z'}) do
                local start=q.start[axis]-e.pos[axis]
                local d=q.endpos[axis]-q.start[axis]
                local l,h=-e.bound[axis]-q.maxs[axis]-start,e.bound[axis]-q.mins[axis]-start
                if d==0 then
                    if l>0 or h<0 then low=2 end
                else
                    local a,b=l/d,h/d
                    low=math.max(low,math.min(a,b));high=math.min(high,math.max(a,b))
                end
            end
            if high>=low and low<nearest then nearest=low;hit=e end
        end
    end
    return {Hit=hit~=nil,Entity=hit,HitNormal=vector_up,StartSolid=nearest==0}
end
local function nativeDamage(e,d)
    local o=e.organism
    o.blood=o.blood-d.n
    if d.n>=5000 then
        if o.owner:IsPlayer() then o.owner:Kill() else o.alive=false end
    end
end
hook.Add('EntityTakeDamage','homigrad-damage',nativeDamage)
include('bizarre/sv_damage.lua')
include('bizarre/dimension/sh_config.lua')
local D=BZ.Dimension
-- Test the physical module before loading a single session function.
local hgBackup,bots,damage=hg,player.CreateNextBot,BZ.Damage
hg=nil;player.CreateNextBot=nil;BZ.Damage=nil
include('bizarre/dimension/sv_room.lua')
do
    local host=ent('player',Vector());host.alive=true
    humans[1]=host
    local function run(k,...)
        local name='bz_dimension_'..k
        assert(commands[name],name)(host,name,{...})
    end
    local function advanceRoom()
        for i=1,600 do
            if not D.testRoom or D.testRoom.phase=='ready' then return end
            now=now+.02;hook.Run('Tick')
        end
        error('room failed to terminate')
    end
    local function gone()
        check(not D.testRoom and not next(hooks.Tick or {}))
        for _,e in ipairs(objects) do assert(not e.valid or e.class~=D.panel,'partial room leaked') end
    end
    run('room_test');check(not D.testRoom,'non-admin')
    host.host=true
    local getStored=scripted_ents.GetStored
    scripted_ents.GetStored=no
    run('room_test');check(not D.testRoom,'missing SENT rejected before search')
    scripted_ents.GetStored=getStored
    local begin=D.BeginSearch
    D.BeginSearch=function(s) s.stage='search';error('map setup failed') end
    run('room_here');gone()
    D.BeginSearch=begin
    run('room_test');advanceRoom()
    local pass=ent('player')
    hook.Run('PlayerInitialSpawn',pass)
    check(D.testRoom.panels[1].hidden[pass] and hook.Run('ShouldCollide',pass,D.testRoom.panels[1])==false)
    pass:Remove()
    check(D.testRoom and D.testRoom.phase=='ready' and #D.testRoom.panels==6)
    run('room_remove');gone()
    host.host=false;game.SinglePlayer=function() return true end
    run('room_status');run('debug','1');run('room_here')
    check(D.testRoom.stage=='search' and not D.Start)
    hook.Run('Tick');check(D.testRoom.stage=='verify' and #D.testRoom.panels==6)
    hook.Run('Tick');check(D.testRoom.phase=='ready')
    local r=D.testRoom
    check(r.center.x==288 and r.center.z==24 and r.size==384)
    check(packet[1]=='bz_pd_room' and packet[2] and packet[4]==384 and packet[5])
    for _,panel in ipairs(r.panels) do
        check(panel.netHalf==panel.bound and panel.frozen and panel.collides)
    end
    run('room_status');run('room_test');check(D.testRoom==r)
    run('room_tp');check(not r.visitors[host],'unsafe origin')
    returnFloor=true
    r.panels[5].solid=0
    run('room_tp');check(not r.visitors[host],'do not enter damaged room')
    r.panels[5].solid=SOLID_BBOX
    run('room_tp');check(host.pos==r.pair[1].spawn and r.visitors[host])
    check(not r.panels[1].hidden[host] and hook.Run('ShouldCollide',host,r.panels[1])==nil)
    run('room_tp');check(r.visitors[host].pos.z==0,'original return preserved')
    returnBlocked=true
    run('room_remove');check(r.visitors[host] and r.phase=='ready')
    returnBlocked=false
    run('room_remove');gone();check(host.pos.z==1 and host.pos.x==0 and not packet[2])
    returnFloor=nil;host.pos=Vector()
    run('debug','0')
    full=true;run('room_here');advanceRoom();gone()
    check(D.lastRoom:find('startsolid=true',1,true))
    full=false
    broken=true;run('room_here');advanceRoom();gone();check(D.lastRoom:find('PhysicsInitBox failed',1,true))
    broken=nil;failSpawn=true;run('room_here');advanceRoom();gone();check(D.lastRoom:find('injected PhysicsInitBox error',1,true))
    failSpawn=nil;missing=true;run('room_here');advanceRoom();gone();check(D.lastRoom:find('expected=',1,true))
    missing=nil;badPanel=nil
    run('room_test');advanceRoom();D.testRoom.panels[2]:Remove();hook.Run('Tick');gone()
    run('room_here');hook.Run('PreCleanupMap');gone()
    run('room_here');advanceRoom();hook.Run('PlayerDisconnected',host);gone()
    host:Remove();humans[1]=nil
    game.SinglePlayer=no
end
hg,player.CreateNextBot,BZ.Damage=hgBackup,bots,damage
D.ResetCache()
include('bizarre/dimension/sh_gamble.lua')
include('bizarre/dimension/sv_session.lua')
local roulette=D.Trial
include('bizarre/dimension/sv_bat.lua')
local function hit(e,attacker,n)
    local dmg={n=n,GetAttacker=function() return attacker end,GetInflictor=function() return attacker end,
        SetDamageForce=noop,SetDamage=function(d,num) d.n=num end,IsDamageType=no}
    return hooks.EntityTakeDamage['homigrad-damage'](e,dmg)
end
local function nativeTick(p,o)
    o.needotrub=o.blood<2200 or o.brain>=.3
    if p:IsPlayer() then hg.organism.module.metabolism[2](p,o,.1) end
    if o.brain>=.7 then o.alive=false end
    hg.organism.module.pulse[2](p,o,.1)
    o.otrub=o.needotrub
    o.canmove=not o.otrub
    if p:IsPlayer() and o.otrub then hg.Fake(p) end
    if p:IsPlayer() and not o.alive then p:Kill() end
end
-- Isolate blood loss and terminal hypoxia from the engine's wound/blood
-- particle system. Oxygen depletion itself is an injected test condition.
local function bleed(o,wound,dt)
    o.blood=math.max(o.blood-wound[1]*dt*4.5*math.max(o.pulse,20)/80,1)
end
local function hypoxia(o,dt)
    o.brain=math.min(o.brain+dt/(o.brain<.3 and 300 or 120),1)
end
local nativeBat,loot,transfuse
local deferred={}
function timer.Simple(t,fn) assert(t==0);deferred[#deferred+1]=fn end
E.EmitSound=noop
function E:FlashlightIsOn() return false end
function E:CanUseFlashlight() return self.useLight~=false end
function E:AllowFlashlight(v) self.useLight=v end
E.GetAngles=E.EyeAngles;E.SetAngles=E.SetEyeAngles;E.DropObject=noop;E.IsOnFire=no
function E:IsWeapon() return self.class:find('^weapon_')~=nil end
function hg.BreakNeck(e)
    local p=hg.RagdollOwner(e) or e
    if p:Alive() then p:Kill() end
    e.organism.spine3=1
end
local z=os.getenv('BZ_ZCITY_FULL_ROOT')
if z then
    local function file(name)
        local f=assert(io.open(z..'/lua/homigrad/'..name..'.lua'))
        local text=f:read('*a');f:close();return text
    end
    local function slice(text,a,b)
        local i=assert(text:find(a,1,true),a)
        return text:sub(i,assert(text:find(b,i,true),b)-1)
    end
    local function glua(script,env)
        local lua=script:gsub('//','--'):gsub('!=','~='):gsub('!','not '):gsub('&&',' and '):gsub('||',' or ')
        return assert(load(lua,'Z-City','t',setmetatable(env or {},{__index=_G})))()
    end
    local m=hg.organism.module
    for _,k in ipairs({'stamina','lungs','liver','blood','pain','random_events','pulse'}) do m[k]={noop,noop} end
    local root='organism/tier_1/'
    local driver=slice(file(root..'sv_organism'),'hook.Add("Org Think", "Main"','hook.Add("Org Think", "regenerationberserk"')
    local blood=slice(file(root..'modules/sv_blood'),'if org.blood < (2400','\n')
    m.blood[2]=glua('return function(owner,org) local adrenaline=0; '..blood..' end')
    local lungs=slice(file(root..'modules/sv_lungs'),'if org.brain >= 0.3 then\n\t\tif org.brain >= 0.5 then','if org.skull == 1 then')
    m.lungs[2]=glua('return function(owner,org) '..lungs..' end')
    local loss=slice(file(root..'modules/sv_blood'),'org.blood = max(org.blood - wound[1]','\n')
    bleed=glua('return function(org,wound,mulTime) local max=math.max; '..loss..' end')
    local damage=slice(file(root..'modules/sv_lungs'),'org.brain = min(org.brain + timeValue / (org.brain <','\n')
    hypoxia=glua('return function(org,timeValue) local min=math.min; '..damage..' end')
    glua(slice(file('organism/tier_0/sv_tier_0'),'function hg.organism.Add','function hg.organism.Clear'))
    glua(slice(file('organism/tier_0/sv_tier_0'),'function hg.organism.Remove','hook.Add("PlayerInitialSpawn"'))
    glua(slice(file('fake/sv_tier_0'),'function hg.RagdollOwner','hook.Add("PlayerDisconnected", "hg-killniers"'))
    glua(driver,{module=m,send_organism=noop,send_bareinfo=noop})
    -- Exercise the actual unlink / reattach contract. The engine model
    -- constructor and the get-up Spawn are still simulated.
    local src=file('fake/sv_tier_0')
    local function makeRag(p)
        local r=ent('prop_ragdoll',p.pos)
        r.ply=p
        r:SetNWEntity('ply',p)
        hook.Run('Ragdoll_Create',p,r)
        return r
    end
    hook.Add('Fake','organism',function(p,r) r.organism=p.organism end)
    glua(slice(src,'local function NET_Fake(self','local function NET_Up(')..
        slice(src,'local function RemoveRag(self','hg.queue_ragdolls =')..
        slice(src,'function hg.Fake(ply','local hg_ragdollcombat ='),
        {Ragdoll_Create=makeRag,hook_Run=hook.Run})
    glua(slice(file(root..'sv_input'),'function hg.BreakNeck(ent)','timer.Simple(0.1, function()')..'end')
    glua(slice(src,'function hg.GetCurrentCharacter(ply)','hook.Add("PlayerDisconnected", "Fake"'))
    local bag=file('../weapons/weapon_bloodbag')
    local infusion=slice(bag,'local old = -(-ent.organism.blood)','self.modeValues[1] = math.max')
    hg.organism.bloodtypes={['o-']={['o-']=true}}
    transfuse=glua('return function(self,ent) local ent=hg.GetCurrentCharacter(ent) '..infusion..' end',
        {FrameTime=function() return .1 end})
    local inv=file('sv_inventory')
    hg.eyeTrace=function(p) return {HitPos=p:GetPos()} end
    loot=glua('local TakeItem={} '..slice(inv,'TakeItem["Weapons"] = function','TakeItem["Ammo"] = function')..
        'return TakeItem.Weapons',{isentity=IsValid,hook={Run=function(...)
            local result=hook.Run(...)
            return result~=false
        end}})

    -- Execute the actual bat configuration, swing, first stamina charge
    -- and block decision. Physics traces and animation playback require GMod.
    nativeBat={}
    local env={SWEP=nativeBat,AddCSLuaFile=noop,IsFirstTimePredicted=function() return true end}
    glua(file('../weapons/weapon_bat'):gsub('^\239\187\191',''),env)
    check(D.bat=='weapon_bat' and nativeBat.Base=='weapon_melee' and nativeBat.TwoHanded)
    check(nativeBat.DamageType==DMG_CLUB and nativeBat.DamagePrimary==25)
    local melee=file('../weapons/weapon_melee')
    for _,k in ipairs({'CanPrimaryAttack','CanBlock','KeyDown','InUse','PrimaryAttack'}) do
        glua(assert(melee:match('function SWEP:'..k..'%([^\n]*.-\nend')),env)
    end
    glua(slice(melee,'function SWEP:Attack(owner','    self.HitEnts = self.HitEnts or {owner, ent}')..'end',env)
    glua('function SWEP:CheckBlock(owner)\n'..slice(melee,'local oldblocking = self:GetBlocking()',
        'if self:GetBlocking() then\n')..'end',env)
    for _,k in ipairs({'LastBlocked','StartedBlocking','InAttack','AttackTime','Blocking','AttackType',
        'LastAttack','AttackWait','AttackLength'}) do
        local key='net'..k
        nativeBat['Get'..k]=function(w)
            if w[key]~=nil then return w[key] end
            if key=='netBlocking' or key=='netInAttack' then return false end
            return 0
        end
        nativeBat['Set'..k]=function(w,v) w[key]=v end
    end
    nativeBat.PlayAnim=function(w,anim) w.animation=anim;w.plays=(w.plays or 0)+1 end
    E.EmitSound=noop
    E.GetNWFloat=function(_,_,def) return def or 0 end
    hg.GetCurrentCharacter=BZ.Body
    hg.KeyDown=function(p,k) return bit.band(p.keys or 0,k)~=0 end
    hg.RagdollCombatInUse=no
    nativeTick=hooks['Org Think'].Main
    check(file('organism/tier_0/sv_tier_0'):find('ragdoll.organism = ply.organism',1,true))
    check(file('fake/sv_tier_0'):find('hg.OverrideSpawn(ply)',1,true))
    check(file('dynamic_anims_util/animations/legkick/sv_legkick'):find('weapon_hands_sh',1,true))
    check(file('../weapons/homigrad_base/sv_drop'):find('or wep.NoDrop then return',1,true))
    check(file('cl_camera'):find('hook.Add("RenderScene", "jopa"',1,true))
    print('Z-City Org Think, Fake, RemoveRag, weapon loot and injury branches loaded (partial engine simulation)')
end
local function advance(n)
    for i=1,n do
        now=now+.11
        local callbacks=deferred;deferred={}
        for _,fn in ipairs(callbacks) do fn() end
        for p,o in pairs(hg.organism.list) do
            if p.valid and (p.alive or o.fakePlayer) then nativeTick(p,o,.11) end
        end
        hook.Run('Tick')
    end
end
local a=patient(false,'a',Vector())
local b=patient(false,'b',Vector(160,0,0))
local c=patient(false,'c',Vector(170,9,0))
local d=patient(false,'d',Vector(1200,0,0))
local function scan(p)
    local ticks=0
    while D.members[p] and D.members[p].session.phase=='search' do
        local job=D.members[p].session.search
        local n=job.total
        advance(1)
        assert(job.total-n<=24 and ticks<600,'search budget')
        ticks=ticks+1
    end
    advance(2)
    return ticks
end
local beforePulse,beforeNeck,beforeSilent=hg.organism.module.pulse[2],hg.BreakNeck,E.KillSilent
local originalStart=net.Start
local function timeWarp(data) if data.warp then return true end end
hook.Add('EntityEmitSound','TimeWarpSounds',timeWarp)
local function clear()
    advance(48)
    check(net.Start==originalStart and net.SendPVS==noop and net.Broadcast==noop and net.WriteEntity==write)
    check(hooks.EntityEmitSound.TimeWarpSounds==timeWarp and not next(hooks.HG_PlayerFootstep))
    check(not next(hooks.OnEntityCreated) and not next(hooks.ShouldCollide),'boundary detached')
    check(not next(D.sessions) and not next(D.members) and not next(D.actors) and not next(D.waking),'registries')
    check(not next(D.originals) and E.Kill==originalKill and E.KillSilent==beforeSilent and hg.BreakNeck==beforeNeck and hg.organism.module.pulse[2]==beforePulse,'restored guards')
    check(created==0 and player.GetCount()==math.min(4,capacity),'connection count')
    for p,org in pairs(hg.organism.list) do assert(p:IsPlayer() and org==p.organism and org.owner==p) end
    check(not next(hooks.Tick) and not next(hooks.StartCommand) and not next(timers),'scoped hooks')
    check(hooks.PlayerCanHearPlayersVoice.RealisticVoice==voice and hg.organism.module.metabolism[2]==metabolism)
    check(hooks.EntityTakeDamage['homigrad-damage']==nativeDamage and zb.CheckAlive==checkAlive)
    for _,e in ipairs(objects) do assert(not e.valid or not e.BZPocket,'leaked '..e.class) end
end
local function enter(p,q,bids,wordwar)
    local ok,reason=D.Start(p,q,true,nil,wordwar)
    check(ok,reason)
    local x,y=D.members[p],D.members[q];local s=x.session
    scan(p)
    check(s.phase=='waiting' and not x.link and not y.link,'room preflight')
    recv('ack',p,s.id,0);advance(1);check(not x.link,'one client is not enough')
    recv('ack',q,s.id,0);advance(1)
    check(s.phase=='closing' and not x.link,'pre-fall')
    advance(8)
    check(s.phase=='parking' and x.rag and not x.detached,'wait for rendered darkness')
    recv('ack',p,s.id,4);advance(1);check(not x.detached,'missing other blackout')
    recv('ack',q,s.id,4);advance(1)
    check(s.phase=='entering' and x.link,'exchange after both blackouts')
    if D.Trial==roulette then
        advance(18)
        check(s.stakes and s.stakes.untilTime==now+10 and (wordwar and not s.game or s.game.state==D.RR.table))
        if bids then bids(s,'opening') end
        advance(15)
    end
    recv('ack',p,s.id,1);advance(9);check(s.phase=='entering','both must see room')
    recv('ack',q,s.id,1);advance(1)
    if D.Trial==roulette then
        check(s.phase=='betting' and (wordwar or not s.game.due) and x.link and y.link)
        if bids then bids(s,'betting') end
        if s.phase~='betting' then return x,y,s end
        advance(math.ceil((s.stakes.untilTime-now)/.11))
        check(s.phase=='reveal' and (wordwar or s.game.state==D.RR.table),'no early turn')
        advance(24)
        check(s.phase=='fight' and not s.stakes.untilTime)
        return x,y,s
    end
    check(s.phase=='fight' and x.link and y.link,s.phase..' '..tostring(s.reason))
    check(p:GetPos():DistToSqr(q:GetPos())==math.min(500,s.size-128)^2)
    check(x.bat~=y.bat and player.GetCount()==s.before and s.before==s.during and created==0)
    for _,m in ipairs(s.pair) do
        local human,rag=m.p,m.rag
        check(m.bat:GetClass()=='weapon_bat' and m.bat:GetOwner()==human and m.bat==human:GetActiveWeapon())
        check(m.bat.NoDrop and m.bat.BZPocket==s.id and human:HasWeapon(D.hands))
        check(m.temporary==human.organism and m.real==rag.organism and m.real~=m.temporary)
        check(hg.organism.list[rag]==m.real and hg.organism.list[human]==m.temporary)
        check(m.real.owner==rag and m.temporary.owner==human and m.real.fakePlayer and not hg.RagdollOwner(rag))
        check(m.real.otrub and not human.organism.otrub and human.organism.blood==5000 and not human.FakeRagdoll)
        check(m.real.wounds~=m.temporary.wounds and m.real.stamina~=m.temporary.stamina)
    end
    return x,y,s
end
-- Exercise the shipped mode before the legacy bat regression fixture.
do
    local R=D.RR
    local bat=D.Trial
    D.Trial=roulette
    local create=ents.Create
    local instances,damage=0,0
    E.SetNWVector=E.SetNWEntity
    E.DrawShadow=noop
    function E:SetClip1(n) self.clip=n end
    function E:Clip1() return self.clip end
    function E:AddSolidFlags() self.locked=true end
    function E:RemoveSolidFlags() self.locked=false end
    FSOLID_NOT_SOLID,DMG_BULLET=4,2
    net.WriteFloat=write
    SWEP={Primary={}}
    dofile('lua/weapons/weapon_bz_gamble/shared.lua')
    local model=SWEP
    -- Native HG Camera + CoreStep multiply idle displacement by inverse mass.
    local inertia=(1/model.weight)*(model.NumBullet or 3)/3
    check(inertia>0 and math.sin(0)*inertia==0 and 0*inertia==0,'non-finite MR-96 pose')
    function ents.Create(k)
        if k~=R.weapon then return create(k) end
        instances=instances+1
        local w=ent(k)
        for f,v in pairs(model) do w[f]=v end
        w.Spawn,w.Activate=w.InitializePost,noop
        return w
    end
    local stored=weapons.GetStored
    local native={}
    local unload
    if z then
        local f=assert(io.open(z..'/lua/weapons/weapon_revolver2.lua'))
        local mr=f:read('*a')
        check(tonumber(mr:match('SWEP%.weight%s*=%s*([%d%.]+)'))==model.weight,'use native MR-96 inertia')
        local body=assert(mr:match('(function SWEP:ShiftDrum.-)\nfunction SWEP:Step'))
        f:close()
        assert(load(body,'MR96','t',setmetatable({SWEP=native},{__index=_G})))()
        f=assert(io.open(z..'/lua/weapons/homigrad_base/sh_options.lua'))
        local src=assert(f:read('*a'):match('(net%.Receive%("unload_ammo", function%(len, ply%).-\n\tend%))'))
        f:close()
        local receiver={Receive=function(_,fn) unload=fn end,ReadEntity=function() return a.weapon end}
        E.GetNWFloat=function(_,k,def) return def end
        assert(load(src,'HG unload','t',setmetatable({net=receiver,ishgweapon=function() return true end},{__index=_G})))()
    else
        function native:ShiftDrum(n)
            local d=table.Copy(self.Drum)
            for i=1,6 do self.Drum[i]=d[(i+n-1)%6+1] end
            self:SetNWInt('drumroll',self:GetNWInt('drumroll')+n)
        end
    end
    function weapons.GetStored(k) if k==R.base then return native end;return stored(k) end
    function DamageInfo()
        return {SetDamageType=noop,SetDamageForce=noop,SetDamagePosition=noop,
            SetDamage=function(t,v) t.damage=v end,
            SetAttacker=function(t,v) t.attacker=v end,GetAttacker=function(t) return t.attacker end,
            SetInflictor=function(t,v) t.inflictor=v end,GetInflictor=function(t) return t.inflictor end}
    end
    local victim
    function E:TakeDamageInfo(dmg)
        local block,allowed=D.Barrier(self,dmg)
        check(not block and allowed and dmg.damage==120 and self==victim)
        damage=damage+1
        self:Kill()
    end
    local rng=math.random
    for i=1,6 do
        math.random=function(n) assert(n==6);return i end
        local drum=roulette.Cylinder()
        for j=1,i do check(drum:Pull()==(i==j)) end
        check(not pcall(drum.Pull,drum))
        for j=1,6 do
            local d=roulette.Cylinder()
            math.random=function() return j end
            d:Spin()
            check(d.index==j-1 and d:Pull()==(i==j))
            math.random=function() return i end
        end
    end
    math.random=rng
    BZ.Schultz={owners={},Kind=function(w) if w.class=='weapon_revolver2' then return 'gun' end end}
    local old=a:Give('weapon_revolver2')
    old:SetClip1(3);a:SelectWeapon(old.class)
    local function confirm(s,n)
        recv('ack',a,s.id,1)
        recv('ack',b,s.id,1)
        advance(n)
    end
    local function ready()
        local count=instances
        local first,second,room=enter(a,b)
        local game=room.game
        check(game.state==R.table and game.owner==1 and not game.holder)
        check(game.gun.locked and game.gun.hidden[c] and not game.gun.hidden[a])
        check(room.size==384 and math.abs((a.pos-b.pos).x)==110 and instances==count+1)
        check(a:GetMoveType()==MOVETYPE_NONE and b:GetMoveType()==MOVETYPE_NONE)
        check(a.fakecd==math.huge and hook.Run('PlayerCanPickupWeapon',c,game.gun)==false)
        check(hook.Run('PlayerCanHearPlayersVoice',a,b)==true and hook.Run('PlayerCanHearPlayersVoice',a,c)==false)
        local cmd={ClearMovement=noop,SetImpulse=noop,ClearButtons=function(self) self.cleared=true end,
            GetViewAngles=function() return Angle(78,170,41) end,SetViewAngles=function(self,v) self.view=v end}
        hook.Run('StartCommand',a,cmd)
        check(cmd.cleared and cmd.view.p==45 and cmd.view.y==69 and cmd.view.r==0)
        confirm(room,15)
        local gun=game.gun
        check(game.state==R.ready and game.holder==first and a.weapon==gun and b.weapon==second.hands)
        if unload then unload(0,a) end
        check(not gun:CanUse() and not gun:InsertAmmo(6) and not gun:ShiftDrum(1))
        check(not gun.Drum and not gun.nwdrum and not gun:Unload() and not gun:Reload() and not gun:Shoot() and gun:Clip1()==1)
        check(hook.Run('PlayerSwitchWeapon',a,gun,first.hands)==true)
        check(hit(b,a,999)==true and hit(b,c,999)==true and b.organism.blood==5000)
        check(player.GetCount()==room.before and room.before==room.during and created==0)
        a:SetEyeAngles(Angle(0,0,0));b:SetEyeAngles(Angle(0,180,0))
        return room,game,gun
    end
    -- Both participants may own a grant. Removing the target's separate
    -- grant must neither end the match nor invalidate its one shared gun.
    do
        local flag='BZ.Anomaly.deadly_gamble'
        b.bot=true;check(not D.Apply(b));b.bot=false
        check(not hooks.PlayerDeath['BZ.DeadlyGamble'])
        check(D.Apply(a) and D.Apply(b) and a:GetNWBool(flag))
        check(hooks.PlayerDeath['BZ.DeadlyGamble'])
        local grant=a:GetWeapon(D.class)
        check(D.Apply(a) and D.Owns(a,grant) and a:GetWeapon(D.class)==grant)
        OverrideSpawn=true;hook.Run('PlayerSpawn',a);OverrideSpawn=nil
        check(D.Owns(a,grant))
        local log,history=D.Log,{}
        D.debug=true
        D.Log=function(session,line) history[#history+1]=session.id..' '..line end
        a:SetEyeAngles(Angle(-21,121,147))
        local room,game,gun=ready()
        check(not D.Apply(a) and not D.Apply(b))
        check(D.Remove(b) and not b:GetNWBool(flag) and room.phase=='fight')
        check(not D.Remove(b) and IsValid(gun) and game.gun==gun)
        check(D.Remove(a) and not IsValid(grant) and not a:GetNWBool(flag))
        check(room.phase=='returning' and room.reason=='admin')
        clear()
        D.Log=log;D.debug=false
        local report=table.concat(history,'\n')
        for _,marker in ipairs({'initiator uid=','target uid=','real[','temp[','temp eyes uid=',
            'camera ACK','both awake','roulette=take','end reason=admin','release to HG'}) do
            check(report:find(marker,1,true),'missing diagnostic '..marker)
        end
        check(a.aim.r==0 and a.aim.y==121 and a.aim.p==-21,'saved view restored without rag roll')
        check(not IsValid(gun) and a.weapon==old and old:Clip1()==3 and not a:HasWeapon(D.class))
        check(D.Apply(a))
        a:GetWeapon(D.class):Remove()
        check(not a:GetNWBool(flag) and not D.Remove(a))
        for _,event in ipairs({'PlayerDeath','PlayerSilentDeath','PlayerSpawn','PlayerDisconnected'}) do
            check(D.Apply(a))
            hook.Run(event,a)
            check(not a:GetNWBool(flag) and not a:HasWeapon(D.class),event)
        end
        check(D.Apply(a) and D.Apply(b))
        D.Cleanup('round')
        check(not a:GetNWBool(flag) and not b:GetNWBool(flag) and not hooks.PlayerDeath['BZ.DeadlyGamble'])
    end
    local function disarmed(p)
        advance(17)
        local k='BZ.Pocket.Penalty.'..p:UserID()..'.1'
        check(timers[k] and hook.Run('PlayerCanPickupWeapon',p,old)==false,'loser cannot pick up guns')
        local meds=ent('weapon_bandage_sh')
        check(not hook.Run('PlayerCanPickupWeapon',p,meds) and not hook.Run('PlayerSwitchWeapon',p,old,meds))
        check(hook.Run('PlayerSwitchWeapon',p,meds,old)==true and old:Clip1()==3)
        meds:Remove()
        check(not hook.Run('PlayerCanPickupWeapon',p==a and b or a,old),'no penalty on winner')
        local f=timers[k];timers[k]=nil;f()
        check(not hook.Run('PlayerCanPickupWeapon',p,old))
        if p==a then a:SelectWeapon(old.class) end
    end
    local function live(target,action)
        local s,g,w=ready()
        local before=damage
        victim=target
        g.cylinder.Drum={1,0,0,0,0,0}
        recv('play',a,s.id,g.seq,action)
        confirm(s,9)
        check(s.phase=='returning' and damage==before+1 and w:Clip1()==0 and g.cylinder.spent)
        check(s.reason=='temporary_death' and a:Alive() and b:Alive())
        disarmed(target)
        clear()
        check(not IsValid(w) and a.weapon==old and old:Clip1()==3 and (a.fakecd or 0)<CurTime() and a:GetMoveType()==MOVETYPE_WALK)
        check(a.organism==s.pair[1].real and b.organism==s.pair[2].real and not a.deaths and not b.deaths)
    end
    local s,g,w=ready()
    local seq=g.seq
    recv('play',b,s.id,seq,R.inward)
    recv('play',c,s.id,seq,R.shot)
    recv('play',a,s.id-1,seq,R.shot)
    check(g.seq==seq)
    recv('play',a,s.id,seq,R.turn)
    recv('play',a,s.id,seq,R.inward)
    recv('play',a,s.id,g.seq,R.shot)
    check(g.state==R.spin and g.used)
    confirm(s,11)
    check(g.state==R.ready and g.holder.p==a)
    recv('play',a,s.id,g.seq,R.turn)
    recv('play',a,s.id,seq,R.shot)
    check(g.state==R.ready and g.used)
    g.cylinder.Drum={0,0,1,0,0,0}
    recv('play',a,s.id,g.seq,R.inward)
    confirm(s,14)
    check(g.state==R.ready and g.owner==1 and g.cylinder.Drum[2]==1 and g.used)
    a:SetEyeAngles(Angle(0,66,0))
    recv('play',a,s.id,g.seq,R.shot)
    check(g.state==R.ready and g.cylinder.Drum[2]==1)
    a:SetEyeAngles(Angle(0,0,0))
    los=c
    recv('play',a,s.id,g.seq,R.shot)
    los=nil
    check(g.state==R.ready and g.cylinder.Drum[2]==1)
    seq=g.seq
    recv('play',a,s.id,seq,R.shot)
    confirm(s,13)
    check(g.state==R.pass and not g.holder and not IsValid(w.owner) and w.locked)
    recv('play',b,s.id,g.seq,R.shot)
    check(g.state==R.pass and w:Clip1()==1)
    confirm(s,17)
    check(g.state==R.ready and g.owner==2 and not g.used and g.holder.p==b and b.weapon==w)
    advance(80)
    check(s.phase=='fight' and g.state==R.ready and w.nwpdSide==1,'receiver pose, no camera lease')
    check(w.owner==b and not a:HasWeapon(R.weapon) and g.cylinder.Drum[1]==1 and not w.nwdrum)
    recv('play',a,s.id,seq,R.shot)
    victim=a
    recv('play',b,s.id,g.seq,R.shot)
    confirm(s,4)
    check(s.reason=='temporary_death' and damage==1 and g.cylinder.spent)
    disarmed(a)
    clear()
    check(not IsValid(w) and old:Clip1()==3 and a.weapon==old and not b:HasWeapon(R.weapon))
    live(a,R.inward)
    live(b,R.shot)
    s,g,w=ready()
    g.cylinder.Drum={0,1,0,0,0,0}
    recv('play',a,s.id,g.seq,R.shot)
    confirm(s,13)
    check(not w.owner)
    hook.Run('PlayerDisconnected',b)
    clear()
    check(not w.valid and damage==3 and old:Clip1()==3)
    s,g,w=ready()
    recv('play',a,s.id,g.seq,R.inward)
    w:Remove()
    clear()
    check(damage==3 and a.weapon==old and not a.BZPocketLink)
    s,g,w=ready()
    recv('play',a,s.id,g.seq,R.turn)
    hook.Run('ZB_EndRound')
    clear()
    check(not w.valid and old:Clip1()==3)
    -- Round resets leave the original ragdolls to the gamemode. Simulate the following native getup.
    for _,p in ipairs({a,b}) do if IsValid(p.FakeRagdoll) then hg.FakeUp(p) end end
    local power={ability='homelander'}
    b.TB=power;b.organism.superfighter=true;b.PlayerClassName='vihorkov'
    s,g,w=ready()
    check(not b.TB and not b.organism.superfighter and b.PlayerClassName=='none' and b.BZPocketLink)
    D.End(s,'admin');clear()
    check(b.TB==power and b.organism.superfighter and b.PlayerClassName=='vihorkov')
    b.TB=nil;b.organism.superfighter=nil;b.PlayerClassName=nil

    -- Two rooms must never share a gun, accept a foreign turn or
    -- tear each other down. Keep both camera heartbeats current.
    s,g,w=ready()
    confirm(s,1)
    check(D.Start(c,d,true))
    scan(c)
    local second=D.members[c].session
    recv('ack',c,second.id,0);recv('ack',d,second.id,0)
    confirm(s,10)
    recv('ack',c,second.id,4);recv('ack',d,second.id,4)
    confirm(s,35)
    recv('ack',c,second.id,1);recv('ack',d,second.id,1)
    confirm(s,127)
    check(s.phase=='fight' and second.phase=='fight' and second.game.state==R.ready)
    check(second.game.gun~=w and second.game.cylinder~=g.cylinder and second.game.gun.hidden[a])
    recv('play',c,s.id,g.seq,R.inward)
    check(second.game.state==R.ready and g.state==R.ready)
    D.End(second,'admin');confirm(s,15)
    check(s.phase=='fight' and w.valid and not D.members[c] and not D.members[d])
    D.End(s,'admin');clear()

    -- A real death while the trigger is being pulled wins over that action.
    local outer=patient(false,'outside',Vector(415,0,0))
    local first,other,match=enter(a,outer)
    recv('ack',a,match.id,1);advance(15)
    local weapon=match.game.gun
    match.game.cylinder.Drum={1,0,0,0,0,0}
    recv('play',a,match.id,match.game.seq,R.inward)
    check(match.game.state==R.self)
    other.real.alive=false
    advance(18)
    check(outer.deaths==1 and not outer.alive and a.alive and not a.deaths and damage==3)
    check(match.reason=='real_death' and not weapon.valid and not D.members[a])
    hg.organism.list[outer]=nil;outer:Remove();table.remove(humans)
    clear()
    -- Timed outcomes are per player, and end on their own schedules.
    do
        local nativeTimer=timer.Create
        local history={}
        function timer.Create(key,delay,reps,fn)
            history[key]=delay
            check(reps==1)
            nativeTimer(key,delay,reps,fn)
        end
        local function key(p,k) return 'BZ.Pocket.Penalty.'..p:UserID()..'.'..k end
        local function expire(p,k)
            local name=key(p,k)
            local f=timers[name]
            timers[name]=nil;f()
        end
        D.Penalties.Apply(a,1)
        D.Penalties.Apply(a,2)
        D.Penalties.Apply(c,1)
        check(history[key(a,1)]==30 and history[key(a,2)]==60)
        check(hook.Run('PlayerCanPickupWeapon',c,old)==false)
        expire(a,1)
        check(not hook.Run('PlayerCanPickupWeapon',a,old) and hook.Run('PlayerCanPickupWeapon',c,old)==false)
        expire(c,1)
        check(not next(hooks.EntityFireBullets) and not next(hooks.PlayerCanPickupWeapon) and next(hooks.StartCommand))
        expire(a,2)
        check(not next(hooks.StartCommand) and not next(timers))
        timer.Create=nativeTimer
        a:SelectWeapon(old.class)
    end
    -- A bid never leaves the server until the deadline. The server sees
    -- the last admissible choice, even if a later command arrives in flight.
    do
        local first=#packets+1
        local _,_,match=enter(a,b,function(room,stage)
            local w=room.stakes
            if stage=='opening' then
                recv('bid',a,room.id,3)
                recv('bid',a,room.id,7)
                recv('bid',b,room.id,0)
                recv('bid',c,room.id,5)
                recv('bid',b,room.id+1,4)
                check(w[1]==3 and w[2]==1)
                return
            end
            advance(math.floor((w.untilTime-now)/.11))
            check(w.untilTime>now and w.untilTime-now<=.11)
            recv('bid',b,room.id,3)
            check(w[1]==3 and w[2]==3)
            for i=first,#packets do
                local pkt=packets[i]
                if pkt[1]=='bz_pd_bid' then check(#pkt==4 and not pkt[3] and #pkt.to==2,'private bets') end
            end
        end)
        recv('bid',a,match.id,5)
        check(match.stakes[1]==3 and not match.game.card and match.game.owner==1)
        advance(15)
        local g=match.game
        recv('play',a,match.id,g.seq,R.double)
        check(g.state==R.ready and g.cylinder.index==0)
        D.End(match,'admin');clear()
        check(a.organism.blood==5000 and b.organism.blood==5000 and not match.stakes)
    end
    -- Start either side. Both pulls share one cylinder, use different
    -- revisions and cannot be interrupted by other actions. The card
    -- follows its owner if they wait until a later turn to use it.
    do
        local function burst(n,reverse)
            local first,other=reverse and b or a,reverse and a or b
            local _,_,room=enter(a,b,function(s,stage)
                if stage=='opening' then
                    recv('bid',first,s.id,4)
                    recv('bid',other,s.id,3)
                end
            end)
            local g=room.game
            local side=reverse and 2 or 1
            check(g.owner==side and g.card==side)
            advance(15)
            local cyl=g.cylinder
            cyl.Drum={0,0,0,0,0,0};cyl.Drum[n]=1
            local rev=g.seq
            local d0=damage
            local start=#packets+1
            victim=other
            recv('play',other,room.id,rev,R.double)
            check(g.seq==rev and g.card==side)
            recv('play',first,room.id,rev,R.double)
            check(not g.card and g.again and g.state==R.aim)
            recv('play',first,room.id,rev,R.double)
            recv('play',first,room.id,g.seq,R.turn)
            advance(3)
            check(cyl.index==1 and not g.used)
            recv('play',first,room.id,g.seq,R.inward)
            recv('play',first,room.id,g.seq,R.double)
            advance(9)
            local dry,live=0,0
            for i=start,#packets do
                local p=packets[i]
                if p[1]=='bz_pd_turn' then
                    if p[4]==R.dry then dry=dry+1 end
                    if p[4]==R.live then live=live+1 end
                    check(p[9]==false and p.to[1]==a and p.to[2]==b)
                end
            end
            check(dry==math.min(n-1,2) and live==(n>2 and 0 or 1))
            if n<=2 then
                check(cyl.spent and cyl.index==n and damage==d0+1)
                clear()
                check(other.organism.blood==3500 and first.organism.blood==5000 and not room.stakes)
                D.Stakes.Settle(room)
                check(other.organism.blood==3500,'verdict applied twice')
                other.organism.blood=5000
            else
                check(not cyl.spent and cyl.index==2 and damage==d0)
                advance(25)
                check(g.owner~=side and g.holder.p==other and g.state==R.ready and not g.card)
                recv('play',other,room.id,g.seq,R.double)
                check(g.state==R.ready)
                D.End(room,'admin');clear()
            end
            check(old.valid and old:Clip1()==3)
        end
        burst(1,false)
        burst(2,true)
        burst(3,true)
    end
    -- Cancellation during the private window does not produce a loser.
    do
        local _,_,room=enter(a,b,function(s,stage)
            if stage=='betting' then
                recv('bid',b,s.id,5)
                D.End(s,'admin')
            end
        end)
        clear()
        check(a.alive and b.alive and not room.stakes)
        enter(a,b,function(s,stage)
            if stage=='betting' then
                recv('bid',a,s.id,5)
                hook.Run('PlayerDisconnected',b)
            end
        end)
        clear()
        check(a.alive and b.alive)
    end
    do
        local q=patient(false,'outside during bids',Vector(410,0,0))
        local _,_,match=enter(a,q,function(s,stage)
            if stage=='betting' then
                recv('bid',a,s.id,5)
                s.pair[2].real.alive=false
                advance(1)
            end
        end)
        advance(15)
        check(match.reason=='real_death' and not match.stakes and q.deaths==1 and not a.deaths)
        hg.organism.list[q]=nil;q:Remove();table.remove(humans)
        clear()
    end
    -- The temporary victim can be the high bidder too. Bankruptcy uses
    -- the live bag on return. A stolen item still belongs to the looter.
    do
        local fists=b:Give(D.hands)
        local med=b:Give('weapon_bandage_sh')
        local item=b:Give('weapon_ordinary')
        local special=b:Give('weapon_bz_inverse')
        b:SetAmmo(37,8)
        b.inventory.Attachments.sight=true
        local x,y,room=enter(a,b,function(s,stage)
            if stage=='betting' then
                recv('bid',b,s.id,4)
                local bag=s.pair[2].rag.inventory
                bag.Weapons[item.class]=nil
                item:SetParent(nil);c:PickupWeapon(item)
            end
        end)
        advance(15)
        victim=b
        room.game.cylinder.Drum={1,0,0,0,0,0}
        recv('play',b,room.id,room.game.seq,R.inward)
        advance(10)
        clear()
        check(not IsValid(med) and special:GetOwner()==b and IsValid(special))
        check(not next(b.inventory.Attachments) and not next(b:GetAmmo()) and b:HasWeapon(D.hands))
        check(item:GetOwner()==c and a.weapon==old)
        special:Remove();item:Remove();fists:Remove()
    end
    do
        local x,y,room=enter(a,b,function(s,stage)
            if stage=='betting' then recv('bid',b,s.id,2) end
        end)
        advance(15)
        victim=b
        room.game.cylinder.Drum={1,0,0,0,0,0}
        recv('play',b,room.id,room.game.seq,R.inward)
        advance(25)
        local timerName='BZ.Pocket.Penalty.'..b:UserID()..'.2'
        check(timers[timerName])
        local cmd={buttons=IN_MOVELEFT+IN_FORWARD+IN_ATTACK+IN_USE,f=210,s=-74}
        function cmd:GetButtons() return self.buttons end
        function cmd:SetButtons(k) self.buttons=k end
        function cmd:KeyDown(k) return bit.band(self.buttons,k)~=0 end
        function cmd:SetForwardMove(n) self.f=n end
        function cmd:GetForwardMove() return self.f end
        function cmd:SetSideMove(n) self.s=n end
        function cmd:GetSideMove() return self.s end
        hg.Fake(b)
        hook.Run('StartCommand',b,cmd)
        check(cmd.buttons==IN_MOVERIGHT+IN_BACK+IN_ATTACK+IN_USE and cmd.f==-210 and cmd.s==74)
        hg.FakeUp(b,true)
        hook.Run('PlayerDisconnected',b)
        check(not timers[timerName])
        clear()
    end
    -- The maximum stake removes revivals on the actual owner before Kill.
    do
        local q=patient(false,'maximum',Vector(410,0,0))
        local o=q.organism
        local before=0
        BZ.RemovePlayerAnomalies=function(p)
            check(p==q and p:Alive() and p.organism==o and not D.members[p] and not p.BZPocketLink)
            before=before+1
        end
        hook.Add('PlayerDeath','maximum',function(p) if p==q then check(before==1) end end)
        local x,y,room=enter(a,q,function(s,stage) if stage=='betting' then recv('bid',q,s.id,5) end end)
        advance(15)
        victim=q
        room.game.cylinder.Drum={1,0,0,0,0,0}
        recv('play',q,room.id,room.game.seq,R.inward)
        advance(25)
        check(before==1 and q.deaths==1 and not q.alive and a.alive and not D.waking[q])
        hook.Remove('PlayerDeath','maximum')
        hg.organism.list[q]=nil;q:Remove();table.remove(humans)
        clear()
    end
    for _,packet in ipairs(packets) do
        if packet[1]=='bz_pd_turn' then
            check(#packet==9 and type(packet[9])=='boolean' and #packet.to==2 and type(packet[6])=='boolean' and type(packet[7])=='boolean')
        end
    end
    dofile('tests/fixtures/wordwar_session.lua')(D,a,b,c,d,enter,recv,advance,clear,check,packets,patient,humans,timers)
    old:Remove()
    D.Trial=bat;ents.Create=create;weapons.GetStored=stored
    D.ResetCache()
end
local v=ent('world')
local function admin(k,p,...)
    local name='bz_dimension_'..k
    commands[name](p,name,{...})
end
admin('give',c,a:UserID());check(not a:HasWeapon(D.class))
c.admin=true
admin('give',c,a:UserID());admin('give',c,a:UserID())
check(a:HasWeapon(D.class) and #a:GetWeapons()==1)
admin('anchor',c,'here');check(D.anchor==c.pos)
c.grounded=true
admin('anchor',c,'here','384');check(D.anchor.z==c.pos.z+24 and D.anchorSize==384)
c.grounded=false
admin('anchor',c,'here','900');check(D.anchorSize==384,'invalid dimension ignored')
admin('anchor',c,'auto');check(not D.anchor)
admin('debug',c,'1');check(D.debug)
admin('debug',c,'0');check(not D.debug)
admin('force',c,a:UserID(),d:UserID(),'bad')
check(not D.members[a])
admin('force',c,a:UserID(),d:UserID(),'wordwar');scan(a)
check(D.members[a].session.trial==D.WordTrial and not D.members[a].session.words)
admin('status',c);admin('end',c,d:UserID());clear()
admin('force',c,a:UserID(),d:UserID());scan(a)
check(D.members[d] and D.members[d].session==D.members[a].session)
admin('status',c)
admin('end',c,d:UserID());clear()
SWEP={}
dofile('lua/weapons/weapon_bz_dimension/shared.lua')
a:SelectWeapon(D.class);traceTarget=b
SWEP.PrimaryAttack(a.weapon)
recv('challenge',a,c:UserID())
check(not D.members[a] and not D.members[b],'mismatched click must not retarget')
recv('challenge',a,b:UserID(),true)
check(D.members[a].session.trial==D.WordTrial and D.members[b].session.wordwar)
admin('end',c,b:UserID());clear()
recv('challenge',a,b:UserID(),false)
check(not D.members[a].session.wordwar)
check(D.members[a] and D.members[b] and not D.members[d])
admin('cleanup',c);clear()
traceTarget=c;check(D.Target(a)==c)
traceTarget=nil;check(D.Target(a)==b)
los=v;check(not D.Target(a));los=nil
check(not D.Start(a,d,false))
-- Two connected humans on a two-slot server. An active simulated body
-- already occupies each available slot, so there is no fallback capacity.
capacity=2;humans[4]=nil;humans[3]=nil
c.valid,d.valid=false,false
hg.organism.list[c],hg.organism.list[d]=nil,nil
local boundWeapon=a:GetWeapon(D.class)
boundWeapon.weight=29
do
    local x,y,s=enter(a,b)
    local count=0
    for _ in pairs(hg.organism.list) do count=count+1 end
    check(s.before==2 and s.during==2 and #checkAlive()==2 and count==4)
    check(not a:IsBot() and not b:IsBot() and x.real.stamina~=x.temporary.stamina)
    check(boundWeapon.weight==0 and D.members[a].gear.keep[boundWeapon].weight==29)
    hg.BreakNeck(b)
    clear()
    check(D.last:find('players=2/2/2',1,true) and not a.deaths and not b.deaths)
    check(boundWeapon.weight==29 and b.organism.spine3==0)
    check(not IsValid(x.rag) and not IsValid(y.rag))
end
c.valid,d.valid=true,true
hg.organism.list[c],hg.organism.list[d]=c.organism,d.organism
humans[3]=c;humans[4]=d;capacity=4
check(player.GetCount()==game.MaxPlayers(),'run all paired scenarios on a full server')
full=true;check(D.Start(a,b,true));check(scan(a)>1 and D.last:find('pd.space',1,true));full=false
check(not a.FakeRagdoll and not b.FakeRagdoll)
check(D.Start(a,b,true));scan(a);advance(78);clear()
check(not a.FakeRagdoll and not b.FakeRagdoll,'camera handshake rollback')
local outside=a.organism
outside.blood=3870;outside.rarm=1;outside.rlegamputated=true
a.armors={torso='vest'};a.armors_health={torso=43};a:SetArmor(65);a:SetAmmo(75,2)
local prior=a:Give('weapon_bat')
local steal=a:Give('weapon_glock17')
local other=a:Give('weapon_knife')
a:SelectWeapon('weapon_bat')
a.CurAppearance={custom={hat=2}}
a:SetModel('outside');a:SetSubMaterial(0,'outer');a:SetBodygroup(0,1);a:SetSkin(3)
a:SetPlayerColor(Vector(1,1,1));a:SetMaterial('mat')
local x,y,s=enter(a,b)
a.CurAppearance.custom.hat=4
a:SetModel('inside');a:SetSubMaterial(0,'other');a:SetBodygroup(0,3);a:SetSkin(1)
a:SetPlayerColor(Vector(0,0,0));a:SetMaterial('')
for _,k in ipairs({'WoundsSend','Blood_burst','Blood_burst_input','dmgstack','send_info_org'}) do
    timer.Create(k..a:EntIndex(),.01,1,noop)
end
check(not D.Start(a,c,true) and not D.Start(d,b,true))
check(#checkAlive()==4 and #zb:CheckAlive()==4)
check(x.rag.inventory.Weapons.weapon_bat==prior and prior~=x.bat and x.rag.inventory.Weapons.weapon_glock17==steal)
check(a:Armor()==0 and not next(a.armors) and not next(a:GetAmmo()))
check(x.rag.armors.torso=='vest' and x.rag.armors_health.torso==43)
check(x.real.blood==3870 and not x.temporary.rlegamputated and x.temporary.rarm==0)
check(a.hidden[c] and not a.hidden[b] and x.bat.hidden[d] and s.panels[1].hidden[d])
check(hook.Run('PlayerCanHearPlayersVoice',a,b)==true and hook.Run('PlayerCanHearPlayersVoice',c,a)==false)
check(hook.Run('ZB_CanLootInventory',c,x.rag)==nil and hook.Run('PlayerCanPickupWeapon',c,x.bat)==false)
check(hook.Run('PlayerSwitchWeapon',a,x.bat,a:GetWeapon(D.class))==true)
check(hook.Run('PlayerCanLegAttack',a)==nil and not readers.bz_pd_input)
local before=#packets
check(hook.Run('EntityEmitSound',{Entity=a,SoundName='bat.wav'})==false)
check(#packets==before+1 and packets[#packets].to[1]==a and packets[#packets].to[2]==b)
check(hook.Run('EntityEmitSound',{Entity=x.rag,SoundName='drag.wav'})==nil)
do
    local prev=#packets
    check(hook.Run('HG_PlayerFootstep',a,a.pos,0,'step.wav',.5)==true)
    check(#packets==prev+1 and packets[#packets][3]=='zcitysnd/step.wav' and #packets[#packets].to==2)
    check(hook.Run('HG_PlayerFootstep',c,c.pos,0,'step.wav',.5)==nil)
    check(hook.Run('EntityEmitSound',{Entity=x.bat,SoundName='bat.wav',warp=true})==false)
    check(#packets==prev+2 and hook.Run('EntityEmitSound',{Entity=c,SoundName='outside.wav',warp=true}))
    check(x.bat:Attack(c)==nil and x.bat:Attack(b).Entity==b and x.bat:Attack(x.rag)==nil)
    x.bat:PlayEffects({Entity=s.panels[1]});check(not x.bat.traces)
    x.bat:PlayEffects({Entity=b});check(x.bat.traces==1)
    local f=ent('prop_physics')
    x.bat:SetFakeGun(f);check(f.hidden[c] and D.RoomOf(f)==s and f.BZPocket==s.id)
    f:Remove();x.bat:SetFakeGun()
    local count=0
    function AddOriginToPVS(pos) assert(pos);count=count+1 end
    hook.Run('SetupPlayerVisibility',c);check(count==0)
    hook.Run('SetupPlayerVisibility',a);check(count==7)
end
check(hook.Run('ShouldCollide',s.panels[1],c)==false and hook.Run('ShouldCollide',c,a)==false)
check(hook.Run('ShouldCollide',x.rag,c)==nil and hook.Run('ShouldCollide',s.panels[1],a)==nil)
check(a.custom and s.panels[1].custom and s.panels[1].invalidated)
check(a:GetWeapon(D.class).hidden[c] and not x.rag.hidden[c] and not prior.hidden[c])
do
    local child=ent('prop_dynamic')
    hook.Run('OnEntityCreated',child);advance(1)
    child.parent=x.bat;advance(1)
    check(child.hidden[c] and not child.hidden[b],'late bat attachment')
    child:Remove()
    local function effect(key,writer,source)
        net.Start(key);net[writer](source)
        check(net[writer]==write,'first field only')
    end
    effect('bloodsquirt2','WriteEntity',x.rag)
    check(net.Broadcast==noop,'outside wound untouched')
    net.Broadcast()
    effect('bloodsquirt','WriteEntity',a)
    net.Broadcast()
    check(#packets[#packets].to==2 and packets[#packets].to[2]==b)
    effect('hg_bloodimpact','WriteVector',s.center+vector_up*25)
    net.Broadcast()
    check(packets[#packets].to[1]==a and packets[#packets].to[2]==b)
    effect('bloody_decal_1','WriteEntity',x.bat)
    net.SendPVS(s.center)
    check(packets[#packets].to[1]==a and packets[#packets].to[2]==b)
    effect('organism_send','WriteTable',x.temporary)
    net.Send({GetPlayers=function() return {a,c} end})
    check(#packets[#packets].to==1 and packets[#packets].to[1]==a,'preserve native subset')
    effect('organism_send','WriteTable',x.temporary);net.Send(b)
    check(#packets[#packets].to==1 and packets[#packets].to[1]==b,'unicast')
    net.Start('zbNetVarSet');net.WriteUInt(a:EntIndex(),16);net.WriteString('wounds');net.Broadcast()
    check(packets[#packets].to[1]==a and packets[#packets].to[2]==b)
    net.Start('zbNetVarSet');net.WriteUInt(a:EntIndex(),16);net.WriteString('OtherAddon')
    check(net.Broadcast==noop and net.WriteString==write)
    net.Start('zbNetVarDelta');net.WriteUInt(a:EntIndex(),16);net.WriteString('Inventory');net.Send(c)
    check(#packets[#packets].to==0,'no private inventory to late joiner')
    net.Start('melee_attack');net.WriteTable({anim='swing'});net.WriteEntity(x.bat);net.SendPVS(s.center)
    check(#packets[#packets].to==2,'melee')
    net.Start('bloodsquirt2');net.Start('other')
    check(net.WriteEntity==write and net.Broadcast==noop,'interrupted packet')
end
local extra=ent('player');hook.Run('PlayerInitialSpawn',extra);check(a.hidden[extra] and x.bat.hidden[extra]);extra:Remove()
admin('status',c)
if z then
    local club=a:GetActiveWeapon()
    for k,v in pairs(nativeBat) do club[k]=v;y.bat[k]=v end
    club:PrimaryAttack()
    check(club:GetInAttack() and club.animation=='attack' and club:GetAttackLength()==65)
    club:PrimaryAttack();check(club.plays==1 and club:GetAttackWait()==.95)
    club:Attack(a,a,200,false,0)
    check(a.organism.stamina.subadd==10 and outside.stamina.subadd==0)
    b.keys=IN_ATTACK2;y.bat:CheckBlock(b);check(y.bat:GetBlocking())
    b.keys=0;y.bat:CheckBlock(b);check(not y.bat:GetBlocking())
    advance(12);x.temporary.larmamputated=true;club:PrimaryAttack()
    check(club.plays==1,'native two-handed restriction')
end
-- Loot, treatment, outside damage and a native temporary rag at the same time.
if loot then
    loot(c,x.rag,'weapon_glock17')
else
    x.rag.inventory.Weapons.weapon_glock17=nil;steal:SetParent(nil);c:PickupWeapon(steal)
end
check(not x.rag.inventory.Weapons.weapon_glock17 and c:GetWeapon('weapon_glock17')==steal)
x.rag.inventory.Ammo[2]=17;x.rag.armors.torso=nil
if transfuse then
    x.real.pulse=70
    transfuse({modeValues={1}},x.rag)
    check(x.real.blood==3895 and x.temporary.blood==5000,'native blood bag heals outside only')
else
    x.real.blood=x.real.blood+25
end
x.rag.organism.lleg=1
hit(x.rag,c,400)
check(hit(a,c,900)==true and hit(c,a,1000)==true and c.organism.blood==5000)
hit(a,b,3200);advance(2)
local inside=a.FakeRagdoll
check(inside~=x.rag and inside.organism==x.temporary and inside.BZPocket==s.id)
check(not hg.RagdollOwner(x.rag) and hg.RagdollOwner(inside)==a)
check(a.organism.blood==1800 and outside.blood==3495 and a.organism.otrub)
hit(inside,b,100);check(x.temporary.blood==1700 and x.real.blood==3495)
local moved=Vector(1500,-120,80);x.rag:SetPos(moved)
x.bat.fakeGun=ent('prop_physics')
hit(inside,b,5000);clear()
check(not a.deaths and not b.deaths and a.pos==moved and a.organism==outside and outside.blood==3495)
check(a.organism.lleg==1 and a.organism.rlegamputated and not a.organism.larmamputated)
check(not IsValid(x.bat) and not IsValid(x.bat.fakeGun) and not IsValid(inside))
check(a.CurAppearance.custom.hat==2 and a:GetModel()=='outside' and a:GetSkin()==3 and a:GetBodygroup(0)==1)
check(a:GetSubMaterial(0)=='outer' and a:GetMaterial()=='mat' and a:GetPlayerColor().x==1)
check(a.sentVar=='Inventory' and not a.custom and not b.custom,'inventory and collision baseline')
check(a:GetWeapon('weapon_bat')==prior and a.weapon==prior and not prior.NoDrop and not a.hidden[c])
check(a:GetWeapon('weapon_knife')==other and steal.owner==c and not a:HasWeapon('weapon_glock17'))
check(a:GetAmmo()[2]==17 and not a.armors.torso and not a:HasWeapon(D.hands))
outside.rlegamputated=nil;outside.blood=5000;advance(3)
if a.FakeRagdoll then hg.FakeUp(a) end
a:SetPos(Vector())
-- Failure before handoff must not kill a parked player or enable a
-- transfer with a partial client handshake.
do
    local function parking()
        check(D.Start(a,b,true));scan(a)
        local state=D.members[a].session
        recv('ack',a,state.id,0);recv('ack',b,state.id,0);advance(9)
        check(state.phase=='parking' and a.FakeRagdoll and b.FakeRagdoll)
        return state
    end
    local state=parking()
    a.FakeRagdoll:Remove();clear()
    check(a:Alive() and a.organism==outside and not a.BZPocketLink and not a.deaths)
    if a.FakeRagdoll then hg.FakeUp(a) end
    state=parking()
    recv('ack',a,state.id,4);recv('ack',b,state.id-1,4);clear()
    check(a:Alive() and not a.BZPocketLink and not b.BZPocketLink and not state.during)
    state=parking()
    local delayed='dmgstack'..a:EntIndex()
    timer.Create(delayed,1,1,noop)
    recv('ack',a,state.id,4);recv('ack',b,state.id,4);advance(2)
    check(not D.members[a].detached and a.organism==outside,'keep pending damage on real body')
    timer.Remove(delayed);advance(1);check(state.phase=='entering')
    recv('ack',a,state.id,1);recv('ack',b,state.id,1);advance(9)
    D.End(state,'admin');advance(8);check(D.members[a].link and state.phase=='returning')
    recv('ack',a,state.id,2);recv('ack',b,state.id,2);advance(1);check(not D.members[a])
    clear()
    local member,opponent,job=enter(a,b)
    local normal=D.Return
    D.Return=function(m,...) if m==member then error('forced return failure') end;return normal(m,...) end
    expectedError='forced return failure'
    D.End(job,'admin');clear()
    D.Return=normal
    check(not expectedError and not a.BZPocketLink and a.organism==outside and not a.deaths)
    check(a:GetWeapon('weapon_bat')==prior and not IsValid(member.bat))
    check(not a.FakeRagdoll and not b.FakeRagdoll,'wake after failed return')
end
-- Failure inside the second transfer, after the first has already moved.
do
    local old=D.Trial.Arm
    D.Trial.Arm=function(m) if m.p==b then error('injected second loadout failure') end;old(m) end
    expectedError='injected second loadout failure'
    check(D.Start(a,b,true));scan(a)
    local key=D.members[a].session.id
    recv('ack',a,key,0);recv('ack',b,key,0);advance(9)
    recv('ack',a,key,4);recv('ack',b,key,4);clear()
    check(not expectedError and a.organism==outside and a:GetWeapon('weapon_bat')==prior and not a.FakeRagdoll)
    check(not a.BZPocketLink and not b.BZPocketLink and not a.deaths and not b.deaths)
    D.Trial.Arm=old
end
do
    local getStored=weapons.GetStored
    weapons.GetStored=function(k) if k~='weapon_bat' then return getStored(k) end end
    local ok,why=D.Start(a,b,true)
    check(not ok and why=='pd.native' and not next(D.members))
    weapons.GetStored=getStored
    b:SetMoveType(MOVETYPE_NOCLIP);check(not D.Start(a,b,true));b:SetMoveType(MOVETYPE_WALK)
    BZ.Diver.active[b]={};check(not D.Start(a,b,true));BZ.Diver.active[b]=nil
    BZ.Suppressed=function(p) return p==a end
    check(not D.Start(a,b,true))
    BZ.Suppressed=function(p) return p==b end
    BZ.Axis.Active=function(p) return p==b end
    local real=b.organism
    for _,role in ipairs({'gladvalakas','vihorkov'}) do
        b.PlayerClassName=role
        local w=b:Give(role=='gladvalakas' and 'weapon_walkie_talkie' or 'weapon_vihorkov_hands')
        b:SetNWBool('OOSD_Levitating',true);b:SetMoveType(MOVETYPE_NOCLIP)
        local m,n,duel=enter(a,b)
        check(not b:GetNWBool('OOSD_Levitating',false) and b:GetMoveType()==MOVETYPE_WALK)
        check(b.PlayerClassName=='none' and n.rag.PlayerClassName==role and b:GetActiveWeapon()==n.bat)
        hit(a,b,5000);clear()
        check(b.organism==real and b.PlayerClassName==role and IsValid(w) and b:GetWeapon(w:GetClass())==w)
        b:SetMoveType(MOVETYPE_WALK);b:SetNWBool('OOSD_Levitating',false)
        b.PlayerClassName=nil;w:Remove()
    end
    BZ.Suppressed=no;BZ.Axis.Active=no
    local original=hg.Fake
    local tb={NW={Flying='TB_Flying'}}
    THEBOYS=tb
    local root=os.getenv('BZ_TB_ROOT')
    if root then
        local function read(name)
            local f=assert(io.open(root..'/autorun/server/sv_supe_'..name..'.lua'))
            local src=f:read('*a');f:close();return src
        end
        local env=setmetatable({TB=tb,NW=tb.NW,CT=CurTime},{__index=_G})
        local air=assert(read('organism'):match('function TB%.IsAirborneSuper%(p%)[^\n]*'))
        local wrap=assert(read('damage'):match('local function wrapFake%(%)%s*.-\nend'))
        assert(load(air..'\n'..wrap..'\nwrapFake()','The Boys','t',env))()
        print('The Boys native IsAirborneSuper + wrapFake loaded')
    else
        tb.FakeWrapped=function(p,...)
            if p.TB and not p.TBForceFake and (p.TB_Flying or (p.TB.flyOff or 0)>now
                or p.TBAT and (p.TBAT.safe or 0)>now) then return end
            return original(p,...)
        end
        hg.Fake=tb.FakeWrapped
    end
    function tb.StopStates(p) assert(p==b) end
    function tb.Clear(p) assert(p==b);p.TB=nil end
    for _,state in ipairs({'flying','landing','atrain'}) do
        local active={ability=state=='atrain' and 'atrain' or 'homelander',cooldown=now+60}
        local saved={ability=active.ability}
        b.TB,b.TBSaved=active,saved
        if state=='flying' then b.TB_Flying=true;b:SetMoveType(MOVETYPE_NOCLIP)
        elseif state=='landing' then b.TB.flyOff=now+1.5
        else b.TBAT={safe=now+1.5} end
        b.TBForceFake=false
        real.superfighter=true;b.god=true;b:SetHealth(2000);b:SetMaxHealth(2000);b:SetRunSpeed(1200)
        hg.Fake(b,nil,true);check(not IsValid(b.FakeRagdoll),'native veto '..state)
        local deadline=active.cooldown
        local m,n,duel=enter(a,b)
        check(not b.TB and not b.TBSaved and b.TBForceFake==false and real.superfighter)
        check(b:GetRunSpeed()==a:GetRunSpeed() and b:Health()==100 and not b:HasGodMode())
        hit(b,a,750);b:SetHealth(73);n.rag:SetHealth(1832)
        b.PlayerClassName='gladvalakas';b:SetArmor(80);b.organism.superfighter=true;b.TB={ability='kimiko'};b.TBSaved={}
        local extra=b:Give('weapon_vihorkov_hands')
        advance(1)
        check(n.link and real.otrub and not b.TB and not b.TBSaved)
        check(b.organism.blood==4250 and b:Health()==73 and b:Armor()==0)
        check(not IsValid(extra) and not b.organism.superfighter and b:GetActiveWeapon()==n.bat)
        hit(b,a,5000);clear()
        check(b.organism==real and b.TB==active and b.TBSaved==saved and real.superfighter and not b.BZPocketLink)
        check(b:Health()==1832 and b:HasGodMode() and b:GetRunSpeed()==1200 and b.TB.cooldown==deadline)
        b.TB,b.TBSaved,b.TBAT,b.TBForceFake,b.TB_Flying=nil,nil,nil,nil,nil
        b:SetMoveType(MOVETYPE_WALK);real.superfighter=nil;b.god=false;b:SetHealth(100);b:SetMaxHealth(100)
    end
    hg.Fake=original;THEBOYS=nil
end

-- Bounded async search, below an elevated playspace, plus stale cache.
D.ResetCache()
local saved=a.pos
a:SetPos(Vector(0,0,3200))
x,y,s=enter(a,b);check(s.search.kind=='below' and s.center.z+D.heights[s.size]<x.rag.pos.z)
local old=s.center
D.End(s,'admin');clear()
x,y,s=enter(a,b);check(s.search.kind=='cache' and s.center:DistToSqr(old)==0)
D.End(s,'admin');clear()
volume=function(v,h) return v.z>4800 end
x,y,s=enter(a,b);check(s.center.z>4500 and s.search.kind=='above')
D.End(s,'admin');clear()
a:SetPos(saved)
volume=function(v,h) return v.x>7100 and h.x<=276 end
x,y,s=enter(a,b);check(s.size==512 and s.search.kind=='remote' and s.center.x>7100)
check(s.panels[2].pos.z==s.center.z+256+8)
D.End(s,'admin');clear()
volume=function(v,h) return h.x<=212 and math.abs(v.z-120)<.1 end
brush=function(q) if q.endpos.z<0 then return {Hit=true,HitPos=Vector(0,0,0)} end;return {Hit=false} end
x,y,s=enter(a,b);check(s.size==384 and s.search.kind=='interior' and s.center.z==24)
check(s.panels[2].pos.z==s.center.z+192+8 and D.Inside(s,s.center+vector_up*191,0))
check(not D.Inside(s,s.center+vector_up*193,0))
D.End(s,'admin');clear()
-- Narrow, low indoor hall between samples. Include a non-valid
-- worldspawn handle with accessible map bounds, as on a Source server.
local boundCalls=0
game.GetWorld=function()
    return {GetModelBounds=function()
        boundCalls=boundCalls+1
        return Vector(-9800,-9200,-256),Vector(12300,15000,3900)
    end}
end
volume=function(v,h)
    return h.x==212 and v.x==saved.x+336 and v.y==saved.y+336 and math.abs(v.z-120)<.1
end
x,y,s=enter(a,b)
check(s.size==384 and s.search.kind=='interior' and s.center.x==saved.x+336 and boundCalls==1)
D.End(s,'admin');clear()
game.GetWorld=nil
volume,brush=nil,nil
admin('anchor',c,'900','-150','2500','512')
x,y,s=enter(a,b);check(s.size==512 and s.center.x==900 and s.search.total==1)
D.End(s,'admin');clear()
skyTest=ent('sky_camera',Vector(900,-150,5000))
skyTest.TestPVS=function() return true end
a.TestPVS=skyTest.TestPVS
check(D.Start(a,b,true));scan(a);check(not D.members[a] and D.lastSearch:find('skybox=1',1,true))
brush=function() return {Hit=true} end
occupants={ent('trigger_soundscape')}
x,y,s=enter(a,b);check(s.center.z==2500,'shared PVS behind real geometry')
D.End(s,'admin');clear()
occupants={ent('trigger_hurt')};skyTest,brush=nil,nil
check(D.Start(a,b,true));scan(a);check(not D.members[a] and D.lastSearch:find('trigger_hurt=1',1,true))
admin('anchor',c,'auto');occupants=nil
full=true;check(D.Start(a,b,true));advance(2);check(D.members[a].session.phase=='search')
hook.Run('PreCleanupMap');full=false;clear()
-- A late second ACK cannot put both real players to sleep after the
-- first client's camera has stopped responding.
check(D.Start(a,b,true));scan(a);s=D.members[a].session
recv('ack',a,s.id,0);advance(22)
recv('ack',b,s.id,0);advance(1);check(not s.linked and not a.FakeRagdoll and not b.FakeRagdoll)
D.Cleanup('admin_cleanup');clear()
x,y,s=enter(a,b)
x.real.blood=1300;advance(2)
D.End(s,'admin');clear()
check(a.organism.otrub and a.FakeRagdoll and a.organism.blood==1300,'natural coma')
a.organism.blood=4900;advance(3);hg.FakeUp(a)
x,y,s=enter(a,b)
local u,w,t=enter(c,d)
check(t.size==1000 and t.center:DistToSqr(s.center)>0)
check(hook.Run('PlayerCanHearPlayersVoice',b,c)==false)
check(hit(a,w.bat,300)==true and a.organism.blood==5000)
check(hook.Run('PlayerCanPickupWeapon',d,x.bat)==false)
D.End(s,'admin');advance(14);check(u.link and D.sessions[t.id]==t and not D.sessions[s.id])
check(net.Start~=originalStart and not a.hidden[c] and c.hidden[a])
net.Start('bloodsquirt2');net.WriteEntity(c);net.Broadcast()
check(packets[#packets].to[1]==c and packets[#packets].to[2]==d)
hook.Run('PreCleanupMap');clear()
x,y,s=enter(a,b)
D.End(s,'admin');advance(2)
local lastPacket=#packets
hook.Run('PlayerDisconnected',b);clear()
do
    local reset=false
    for i=lastPacket+1,#packets do
        local pkt=packets[i]
        if pkt[1]=='bz_pd_occlude' and pkt[2]==s.id and pkt[3]==y.uid and pkt[4]==false and pkt.to==c then reset=true end
    end
    check(reset and not a.hidden[c] and not b.hidden[c],'disconnect during return clears roster')
end
x,y,s=enter(a,b);x.rag:Remove();clear()
check(a.organism==x.real and a:Alive() and a:GetWeapon('weapon_bat')==prior and not a.BZPocketLink)
do
    local dropped=setmetatable({},{__mode='v'})
    local function cycle()
        local actor,opponent,job=enter(a,b)
        dropped[1],dropped[2],dropped[3]=actor,opponent,job
        D.End(job,'admin')
        clear()
    end
    cycle()
    collectgarbage('collect');collectgarbage('collect')
    check(next(dropped)==nil,'a closed duel retained its member or session')
end
x,y,s=enter(a,b);advance(125)
check(s.phase=='fight' and x.real.otrub and y.real.otrub and not a.organism.otrub,'parked bodies, no render heartbeat')
D.End(s,'admin');clear()
x,y,s=enter(a,b);s.panels[1]:SetPos(vector_origin);clear();check(D.last:find('panel_',1,true))
x,y,s=enter(a,b);hg.organism.list[a]=nil;clear();check(D.last:find('organism_changed',1,true))
x,y,s=enter(a,b);s.panels[2]:Remove();clear();check(D.last:find('panel_',1,true))
x,y,s=enter(a,b);a:SetPos(Vector(1,1,1));clear();check(D.last:find('escaped',1,true))
x,y,s=enter(a,b);a.organism.brain=.8;clear()
check(a.alive and not a.deaths and a.organism==x.real and D.last:find('temporary_death',1,true))
hg.Fake(a)
local wasDown=a.FakeRagdoll
x,y,s=enter(a,b);hg.Fake(a);hg.FakeUp(a);advance(1)
check(s.phase=='fight' and not a.FakeRagdoll)
D.End(s,'admin');clear()
check(a.FakeRagdoll==wasDown and wasDown.organism==outside);hg.FakeUp(a)
for i=1,5 do
    x,y,s=enter(b,d)
    if i==2 then b:KillSilent() elseif i==4 then b:Kill() else hook.Run('ZB_EndRound') end
    clear()
    check(not b.deaths and not d.deaths)
end
x,y,s=enter(a,c)
hit(x.rag,d,5000);hg.BreakNeck(y.rag)
check(y.real.spine3==1 and not y.real.alive and y.temporary.spine3==0)
clear()
check(a.deaths==1 and c.deaths==1 and not a:Alive() and not c:Alive())
check(a.RagdollDeath==x.rag and c.RagdollDeath==y.rag)
x,y,s=enter(b,d)
local org=x.real
org.o2={10};org.skull=0
local injury={34}
for i=1,1700 do
    if i%7==1 then
        recv('ack',b,s.id,1)
        recv('ack',d,s.id,1)
    end
    bleed(org,injury,.11)
    if org.blood<100 then
        org.o2[1]=0
        hypoxia(org,.11)
    end
    advance(1)
    if not b.alive then break end
    assert((s.phase=='fight' or s.phase=='returning') and x.real.otrub and x.temporary.blood==5000)
end
check(not b.alive and org.blood<100 and org.brain>=.7 and d.alive,'blood loss + simulated hypoxia')
clear()
check(D.last:find('real_death',1,true) and not b.alive)
check(nativeSteps>0)
print('POCKET DIMENSION server',checks,'checks (mock entities, traces, transport and damage)')
