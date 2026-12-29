-- Run from the addon directory with texlua. No Source physics or network.
-- Optionally run Z-City's actual Org Think driver and knockout decisions
-- against the same controlled events (BZ_ZCITY_FULL_ROOT).
SERVER=true; CLIENT=false; BZ={}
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
bit={bor=function(...) local n=0;for _,k in ipairs({...}) do n=n|k end; return n end,band=function(a,b) return a&b end}
for i,k in ipairs({'IN_ATTACK','IN_ATTACK2','IN_RELOAD','IN_USE','IN_DUCK','IN_JUMP','IN_FORWARD','IN_BACK','IN_MOVELEFT',
    'IN_MOVERIGHT','IN_SPEED','IN_WALK','MASK_PLAYERSOLID','MASK_SOLID','MASK_WATER','CONTENTS_LADDER','MASK_SHOT','DMG_FALL','DMG_CRUSH',
    'MASK_SOLID_BRUSHONLY','MOVETYPE_WALK','COLLISION_GROUP_PLAYER','TEAM_SPECTATOR','DMG_CLUB'}) do _G[k]=1<<i end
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
function Angle(p,y,r) return {p=p,y=y,r=r,p,y,r} end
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
    WriteUInt=write,WriteBool=write,WriteVector=write,WriteString=write,ReadUInt=read,ReadInt=read,ReadBool=read,ReadVector=read}
local function recv(k,p,...) inbox={...};readers['bz_pd_'..k](0,p) end
local function voice() return false,true end
hook.Add('PlayerCanHearPlayersVoice','RealisticVoice',voice)
local E={};E.__index=E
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
function E:SetPreventTransmit(p,on) self.hidden[p]=on end
function E:SetArmor(v) self.armor=v end
function E:Armor() return self.armor end
function E:GetWeapons() return self.items end
function E:GetActiveWeapon() return self.weapon end
function E:GetWeapon(k) for _,v in ipairs(self.items) do if v.class==k then return v end end end
function E:HasWeapon(k) return self:GetWeapon(k)~=nil end
function E:Give(k)
    local w=ent(k,self.pos)
    w.owner=self;self.items[#self.items+1]=w;hook.Run('WeaponEquip',w,self)
    return w
end
function E:StripWeapon(k)
    assert(self.bot and k~='weapon_hands_sh')
    for i,w in ipairs(self.items) do
        if w:GetClass()==k then w:Remove();table.remove(self.items,i);return end
    end
end
function E:SelectWeapon(k) self.weapon=self:GetWeapon(k) end
function E:LegAttack() self.kicks=(self.kicks or 0)+1 end
function E:Remove() self.valid=false;hook.Run('EntityRemoved',self) end
function E:GetNWEntity(k) return self[k] end
function E:Kill(quiet)
    self.alive=false
    local r=self.FakeRagdoll or ent('prop_ragdoll',self.pos)
    self.RagdollDeath=r
    hook.Run('Ragdoll_Create',self,r)
    hook.Run(quiet and 'PlayerSilentDeath' or 'PlayerDeath',self)
    self.FakeRagdoll=nil
    hook.Run('RagdollDeath',self,r)
end
function E:KillSilent() self:Kill(true) end
function E:Kick() assert(self.bot and not self.alive);hook.Run('PlayerDisconnected',self);self:Remove() end
function E:Spawn() assert(self.bot);self.alive=true;hook.Run('PlayerSpawn',self) end
function E:GetVelocity() return vector_origin end
function E:Health() return 100 end
function E:IsAdmin() return self.admin or false end
for _,k in ipairs({'PrintMessage','SetTeam','Activate','SetLocalVelocity','UnSpectate','SetNetVar','SetMaxHealth',
    'Freeze','GodDisable','RemoveAllAmmo','SyncArmor','SetCollisionGroup'}) do E[k]=noop end
for _,k in ipairs({'IsMotionEnabled','IsNPC','IsNextBot','InVehicle','HasGodMode','IsFrozen'}) do E[k]=no end
local nativeSteps=0
local function metabolism() nativeSteps=nativeSteps+1 end
hg={organism={list={},module={metabolism={noop,metabolism}},fake_spine1=.5,fake_spine2=.5,fake_spine3=.5},
    CreateInv=function(b) assert(b.bot);b.inventory={} end,likely_to_phrase=function() return 0 end}
function hg.organism.Clear(o)
    o.alive=true;o.blood=5000;o.stamina={180,max=180,subadd=0};o.otrub=false;o.canmove=true
    o.pulse=70;o.brain=0;o.stun=0;o.lightstun=0;o.bleed=0;o.spine1=0;o.spine2=0;o.spine3=0
    o.heart=0;o.berserk=0;o.noradrenaline=0;o.assimilated=0;o.thiamine=0;o.liver=0
    o.lungsL={0};o.lungsR={0};o.stomach=0;o.intestines=0;o.healthRegen=math.huge
end
function hg.Fake(p)
    if p.FakeRagdoll then return end
    local r=ent('prop_ragdoll',p.pos)
    p.FakeRagdoll=r;r.organism=p.organism
    hook.Run('Ragdoll_Create',p,r)
    hook.Run('Fake',p,r)
end
function hg.FakeUp(p,forced)
    if not forced and (p.organism.otrub or p.organism.fake or hook.Run('Should Fake Up',p)~=nil) then return false end
    local r=p.FakeRagdoll;p.pos=r.pos;p.FakeRagdoll=nil
    OverrideSpawn=true;hook.Run('PlayerSpawn',p);OverrideSpawn=nil
    r:Remove();return true
end
function BZ.Body(p) if IsValid(p) then return p.FakeRagdoll or p end end
function BZ.PlayerOfBody(e) return e and (e:IsPlayer() and e or e.organism and e.organism.owner) end
BZ.Notify=noop;BZ.Console=noop;BZ.Axis={Active=no};BZ.Diver={active={}};BZ.Suppressed=no
BZ.Paradox={Protected=no};BZ.TimeStop={Frozen=no}
local function patient(bot,name,pos)
    local p=ent('player',pos);p.name=name;p.bot=bot;p.alive=true;p.inventory={meds=2}
    local o={owner=p};p.organism=o;hg.organism.list[p]=o;hg.organism.Clear(o)
    if not bot then humans[#humans+1]=p end
    return p
end
local failsAt,count
player={GetHumans=function() return humans end,GetCount=function() return #humans end}
function player.CreateNextBot(name)
    count=(count or 0)+1
    if failsAt==count then return end
    local b=patient(true,name)
    hook.Run('PlayerInitialSpawn',b);b.initialspawn=true;b:Spawn()
    if b.initialspawn then b:KillSilent() end
    if count%2==0 then b.given=b:Give('weapon_hands_sh') end
    b:Give('extra_item')
    return b
end
local D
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
E.SetModel=noop;E.DrawShadow=noop;E.Sleep=noop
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
    if d.n>=5000 then o.owner:Kill() end
end
hook.Add('EntityTakeDamage','homigrad-damage',nativeDamage)
include('bizarre/sv_damage.lua')
include('bizarre/dimension/sh_config.lua')
D=BZ.Dimension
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
include('bizarre/dimension/sv_session.lua')
local function hit(e,attacker,n)
    local dmg={n=n,GetAttacker=function() return attacker end,GetInflictor=function() return attacker end,
        SetDamageForce=noop,SetDamage=function(d,num) d.n=num end,IsDamageType=no}
    return hooks.EntityTakeDamage['homigrad-damage'](e,dmg)
end
local function nativeTick(p,o)
    o.needotrub=o.blood<2200 or o.brain>=.3
    hg.organism.module.metabolism[2](p,o,.1)
    o.otrub=o.needotrub
    o.canmove=not o.otrub
    if o.otrub then hg.Fake(p) end
    if o.brain>=.7 then p:Kill() end
end
-- Isolate blood loss and terminal hypoxia from the engine's wound/blood
-- particle system. Oxygen depletion itself is an injected test condition.
local function bleed(o,wound,dt)
    o.blood=math.max(o.blood-wound[1]*dt*4.5*math.max(o.pulse,20)/80,1)
end
local function hypoxia(o,dt)
    o.brain=math.min(o.brain+dt/(o.brain<.3 and 300 or 120),1)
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
        local lua=script:gsub('//','--'):gsub('!=','~='):gsub('!','not ')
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
    glua(driver,{module=m,send_organism=noop,send_bareinfo=noop})
    -- Source hit traces are unavailable here. Exercise the
    -- native fists state machine down to the server's AttackFront call
    -- and the kick's real admission checks up to scheduling animation.
    local hands=slice(file('../weapons/weapon_hands_sh'),'function SWEP:PrimaryAttack(forcespecial)','local concrete = {')
    util.SharedRandom=function() return 1 end
    E.GetNetVar=function(_,_,fallback) return fallback end
    E.SetNextPrimaryFire=function(w,t) w.nextPrimary=t end
    E.SetNextDown=function(w,t) w.down=t end
    E.GetNextDown=function(w) return w.down or 0 end
    E.SetFists=function(w,v) w.fists=v end
    E.GetFists=function(w) return w.fists end
    E.GetBlocking=no; E.KeyDown=no; E.Crouching=no
    E.SetNextSecondaryFire=noop;E.UpdateNextIdle=noop;E.SetLastShootTime=noop
    E.DoBFSAnimation=function(w,anim) w.animation=anim end
    E.AttackFront=function(w) w.attacks=(w.attacks or 0)+1 end
    glua(hands,{SWEP=E,clawClasses={},sound={Play=noop},IsFirstTimePredicted=function() return true end})
    local kick=slice(file('dynamic_anims_util/animations/legkick/sv_legkick'),'function PLAYER:LegAttack()', 'self:PlayCustomAnims(anim, true')
    E.GetNWBool=no;E.IsSprinting=no;E.IsBerserk=no;E.EmitSound=noop
    E.GetNWFloat=function() return 0 end
    E.IsOnGround=function() return true end
    E.PlayCustomAnims=function(p,anim)
        p.kicks=(p.kicks or 0)+1
        p.animation=anim
    end
    hg.GetCurrentCharacter=BZ.Body
    glua(kick..'self:PlayCustomAnims(anim) end',{PLAYER=E})
    nativeTick=hooks['Org Think'].Main
    check(file('organism/tier_0/sv_tier_0'):find('ragdoll.organism = ply.organism',1,true))
    check(file('fake/sv_tier_0'):find('hg.OverrideSpawn(ply)',1,true))
    check(file('dynamic_anims_util/animations/legkick/sv_legkick'):find('function PLAYER:LegAttack()',1,true))
    check(file('cl_camera'):find('hook.Add("RenderScene", "jopa"',1,true))
    print('Z-City Org Think driver + native blood knockout and brain death branches loaded (other modules stubbed)')
end
local function advance(n)
    for i=1,n do
        now=now+.11
        for p,o in pairs(hg.organism.list) do
            if p.valid and p.alive then nativeTick(p,o,.11) end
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
local function clear()
    advance(24)
    check(not next(D.sessions) and not next(D.members) and not next(D.actors) and not next(D.waking),'registries')
    check(not next(hooks.Tick) and not next(hooks.StartCommand) and not next(timers),'scoped hooks')
    check(hooks.PlayerCanHearPlayersVoice.RealisticVoice==voice and hg.organism.module.metabolism[2]==metabolism)
    check(hooks.EntityTakeDamage['homigrad-damage']==nativeDamage and zb.CheckAlive==checkAlive)
    for _,e in ipairs(objects) do assert(not e.valid or not e.BZPocket,'leaked '..e.class) end
end
local function enter(p,q)
    local ok,reason=D.Start(p,q,true)
    check(ok,reason)
    local x,y=D.members[p],D.members[q];local s=x.session
    scan(p)
    check(s.phase=='waiting' and not x.link and not y.link,'room preflight')
    recv('ready',p,s.id,true,false);advance(1);check(not x.link,'one client is not enough')
    recv('ready',q,s.id,true,false);advance(6)
    check(s.phase=='fight' and x.link and y.link,s.phase..' '..tostring(s.reason))
    check(x.bot:GetPos():DistToSqr(y.bot:GetPos())==math.min(500,s.size-128)^2)
    local given=x.bot.given and x or y
    check(given.bot.given==given.hands and #x.bot.items==1 and #y.bot.items==1)
    check(x.bot.organism~=y.bot.organism and x.bot.organism~=p.organism and x.bot.organism.blood==5000)
    check(p.organism.otrub and q.organism.otrub and x.rag.organism==p.organism)
    return x,y,s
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
admin('force',c,a:UserID(),d:UserID());scan(a)
check(D.members[d] and D.members[d].session==D.members[a].session)
admin('status',c)
admin('end',c,d:UserID());clear()
SWEP={}
dofile('lua/weapons/weapon_bz_dimension/shared.lua')
a:SelectWeapon(D.class);traceTarget=b
SWEP.PrimaryAttack(a.weapon)
check(D.members[a] and D.members[b] and not D.members[d])
admin('cleanup',c);clear()
traceTarget=c;check(D.Target(a)==c)
traceTarget=nil;check(D.Target(a)==b)
los=v;check(not D.Target(a));los=nil
check(not D.Start(a,d,false))
capacity=5;check(not D.Start(a,b,true));capacity=32
full=true;check(D.Start(a,b,true));check(scan(a)>1 and D.last:find('pd.space',1,true));full=false
check(not a.FakeRagdoll and not b.FakeRagdoll)
failsAt=2;count=0;check(D.Start(a,b,true));scan(a);failsAt=nil
clear();check(not a.FakeRagdoll and D.last:find('pd.actor',1,true))
check(D.Start(a,b,true));capacity=5;scan(a);capacity=32
clear();check(not a.FakeRagdoll and D.last:find('pd.slots',1,true))
D.anchor=Vector(0,0,8950);check(D.Start(a,b,true));scan(a);check(not D.members[a]);D.anchor=nil
check(D.Start(a,b,true))
scan(a);advance(78);clear();check(not a.FakeRagdoll and not b.FakeRagdoll,'camera handshake rollback')
blocked=true
local x,y,s=enter(a,b)
check(s.size==768 and D.heights[s.size]==320);blocked=false
check(#zb:CheckAlive()==4 and #checkAlive()==6,'spectator isolation')
local outsider={origin=s.center+vector_up*30,GetOrigin=function(q) return q.origin end,
    SetOrigin=function(q,v) q.origin=v end,SetVelocity=function(q,v) q.velocity=v end}
hook.Run('FinishMove',c,outsider)
check(outsider.origin==c:GetPos() and outsider.velocity==vector_origin)
local extra=ent('player')
hook.Run('PlayerInitialSpawn',extra)
check(x.bot.hidden[extra] and x.hands.hidden[extra])
extra:Remove()
check(not D.Start(c,b,true))
check(x.bot.hidden[c] and not x.bot.hidden[b] and s.panels[1].hidden[c])
check(hook.Run('PlayerCanHearPlayersVoice',a,b)==true)
check(hook.Run('PlayerCanHearPlayersVoice',c,a)==false)
check(hook.Run('PlayerCanHearPlayersVoice',a,c)==false)
check(hook.Run('ZB_CanLootInventory',c,x.rag)==nil)
check(hook.Run('PlayerCanPickupWeapon',c,x.hands)==false)
check(hook.Run('Should Fake Up',a)==false)
local before=#packets
check(hook.Run('EntityEmitSound',{Entity=x.bot,SoundName='impact.wav'})==false)
check(#packets==before+1 and packets[#packets].to[1]==a and packets[#packets].to[2]==b)
check(hook.Run('EntityEmitSound',{Entity=x.rag,SoundName='drag.wav'})==nil)
local cmd={ClearMovement=function(k) k.f=0 end,ClearButtons=function(k) k.keys=0 end,SetImpulse=noop,SetViewAngles=noop,
    SetButtons=function(k,n) k.keys=n end,SetForwardMove=function(k,n) k.f=n end,SetSideMove=noop}
local keys=bit.bor(IN_ATTACK,IN_DUCK,IN_JUMP)
recv('input',a,s.id,1,140,124,808,200,keys)
recv('input',a,s.id,0,0,0,0,0,0)
recv('input',b,s.id+1,2,0,0,1,1,keys)
D.Command(x.bot,cmd);check(cmd.keys==keys and cmd.f==808)
D.Command(a,cmd);check(cmd.keys==0 and cmd.f==0)
advance(3);D.Command(x.bot,cmd);check(cmd.keys==0,'stale buttons')
if z then
    local fists=x.bot:GetActiveWeapon()
    fists:PrimaryAttack()
    check(fists.fists and fists.animation=='fists_draw' and not fists.attacks)
    advance(4)
    check(CurTime()>=fists.nextPrimary)
    fists:PrimaryAttack()
    check(fists.attacks==1 and fists.animation=='fists_right')
end
recv('action',a,s.id,1);check(x.bot.kicks==1)
if z then
    check(x.bot.animation=='kick_pistol_base' and x.temporary.stamina.subadd>0)
    check(a.organism.stamina.subadd==0)
end
recv('action',a,s.id,2);check(IsValid(x.bot.FakeRagdoll))
recv('action',a,s.id,2);check(not x.bot.FakeRagdoll and x.link)
local inv=a.inventory;inv.meds=1
local pos=Vector(1500,-120,80)
x.rag:SetPos(pos)
check(hit(x.bot,c,100)==true and x.temporary.blood==5000)
check(hit(d,x.bot,100)==true and d.organism.blood==5000)
hit(x.rag,c,700);check(x.real.blood==4300 and x.temporary.blood==5000)
x.real.blood=x.real.blood+200
x.real.bleed=3
hit(y.bot,x.bot,3300);y.temporary.rarm=1;advance(2)
check(y.temporary.otrub and y.bot.FakeRagdoll and not b.organism.rarm)
hit(y.bot.FakeRagdoll,x.bot,5000);clear()
check(a.alive and b.alive and a.pos==pos and a.organism.blood==4500 and a.organism.bleed==3)
check(not a.organism.otrub and a.inventory==inv and a.inventory.meds==1)
-- Bounded async search, below an elevated playspace, plus stale cache.
D.ResetCache()
local saved=a.pos
a:SetPos(Vector(0,0,3200))
x,y,s=enter(a,b);check(s.search.kind=='below' and s.center.z+D.heights[s.size]<a.pos.z)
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
recv('ready',a,s.id,true,false);advance(22)
recv('ready',b,s.id,true,false);advance(1);check(not s.linked and not a.FakeRagdoll and not b.FakeRagdoll)
D.Cleanup('admin_cleanup');clear()
x,y,s=enter(a,b)
a.organism.blood=1300;advance(2)
D.End(s,'admin');clear()
check(a.organism.otrub and a.FakeRagdoll and a.organism.blood==1300,'natural coma')
a.organism.blood=4900;advance(3);hg.FakeUp(a)
x,y,s=enter(a,b)
local u,w,t=enter(c,d)
check(t.size==1000 and t.center:DistToSqr(s.center)>0)
check(hook.Run('PlayerCanHearPlayersVoice',b,c)==false)
check(hit(x.bot,w.bot,300)==true and x.temporary.blood==5000)
D.End(s,'admin');advance(5);check(u.link and D.sessions[t.id]==t)
hook.Run('PreCleanupMap');clear()
x,y,s=enter(a,b)
hook.Run('PlayerDisconnected',b);clear()
x,y,s=enter(a,b)
recv('ready',a,s.id-1,false);check(s.phase=='fight')
recv('ready',a,s.id,false);clear();check(D.last:find('camera',1,true))
x,y,s=enter(a,b)
advance(52);clear();check(D.last:find('camera',1,true),'heartbeat timeout')
x,y,s=enter(a,b)
s.panels[1]:SetPos(vector_origin);clear();check(D.last:find('panel_',1,true))
x,y,s=enter(a,b)
hg.organism.list[x.bot]=nil;clear();check(D.last:find('temporary_physiology',1,true))
x,y,s=enter(a,b)
s.panels[2]:Remove();clear();check(D.last:find('panel_',1,true))
x,y,s=enter(a,b)
x.bot:SetPos(Vector(1,1,1));clear();check(D.last:find('escaped',1,true))
x,y,s=enter(a,b)
x.real.brain=.8;advance(1);clear()
check(not a.alive and b.alive and D.last:find('real_death',1,true))
x,y,s=enter(b,c)
hit(y.rag,d,5000);clear()
check(not c.alive and b.alive)
for i=1,5 do
    x,y,s=enter(b,d)
    if i%2==0 then x.bot:Kill() else hook.Run('ZB_EndRound') end
    clear()
end
x,y,s=enter(b,d)
local org=x.real
org.o2={10};org.skull=0
local injury={34}
for i=1,1700 do
    if i%7==1 then
        recv('ready',b,s.id,true,true,x.spawn)
        recv('ready',d,s.id,true,true,y.spawn)
    end
    bleed(org,injury,.11)
    if org.blood<100 then
        org.o2[1]=0
        hypoxia(org,.11)
    end
    advance(1)
    if not b.alive then break end
    assert(s.phase=='fight' and b.organism.otrub and x.temporary.blood==5000)
end
check(not b.alive and org.blood<100 and org.brain>=.7 and d.alive,'blood loss + simulated hypoxia')
clear()
check(D.last:find('real_death',1,true) and not b.alive)
check(nativeSteps>0)
print('POCKET DIMENSION server',checks,'checks (mock entities, traces, transport and damage)')
