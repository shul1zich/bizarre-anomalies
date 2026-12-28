-- Real shared, server and client modules over a synthetic world of BSP
-- slabs. This does not emulate the Source BSP tree, PVS or damage model.
if os.getenv('BZ_FORM_I_ONLY') then return end
SERVER=true; CLIENT=false
bit=bit32
local function yes() return true end
local function no() return false end
local function noop() end
local now,dt,count=2,1/66,0
local function check(v,label) count=count+1; assert(v,label or debug.traceback()) end
function CurTime() return now end
function FrameTime() return dt end
function IsValid(x) return type(x)=='table' and x.valid end
function include(name) return dofile('lua/'..name) end
function math.Clamp(x,l,h) return math.min(h,math.max(l,x)) end
function math.Round(x) return math.floor(x+.5) end
function IsFirstTimePredicted() return true end
engine={TickInterval=FrameTime}
local mt={}
mt.__index=function(v,k) if k==1 then return v.x elseif k==2 then return v.y elseif k==3 then return v.z end return mt[k] end
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},mt) end
function isvector(v) return getmetatable(v)==mt end
function mt.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function mt.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function mt.__unm(a) return Vector(-a.x,-a.y,-a.z) end
function mt.__mul(a,n) if type(a)=="number" then a,n=n,a end return Vector(a.x*n,a.y*n,a.z*n) end
function mt.__div(a,n) return a*(1/n) end
function mt:Cross(v) return Vector(self.y*v.z-self.z*v.y,self.z*v.x-self.x*v.z,self.x*v.y-self.y*v.x) end
function mt:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
mt.DotProduct=mt.Dot
function mt:Length2DSqr() return self.x^2+self.y^2 end
function mt:LengthSqr() return self:Dot(self) end
function mt:Length() return math.sqrt(self:LengthSqr()) end
function mt:Length2D() return math.sqrt(self.x^2+self.y^2) end
function mt:GetNormalized() return self*(1/math.max(self:Length(),1e-8)) end
function mt:DistToSqr(b) return (self-b):LengthSqr() end
function mt:Distance(b) return (self-b):Length() end
local V=Vector
local X,Y,Z=V(1,0,0),V(0,1,0),V(0,0,1)
local zero=V()
vector_origin=zero; vector_up=Z
function Angle(p,y) return {y=y,Forward=function() return V(math.cos(math.rad(y)),math.sin(math.rad(y)),0) end} end
IN_FORWARD=1;IN_BACK=2;IN_JUMP=4;IN_DUCK=8;IN_SPEED=16;IN_ATTACK=32;IN_ATTACK2=64;IN_USE=128;IN_MOVELEFT=256;IN_MOVERIGHT=512
CONTENTS_WINDOW=32;CONTENTS_MOVEABLE=64;COLLISION_GROUP_NONE=0
MASK_PLAYERSOLID=121;MASK_SOLID_BRUSHONLY=2;MASK_PLAYERSOLID_BRUSHONLY=3
CONTENTS_GRATE=16;CONTENTS_SLIME=1;CONTENTS_WATER=2;CONTENTS_LADDER=4;CONTENTS_PLAYERCLIP=8
MOVETYPE_WALK=2;MOVETYPE_NOCLIP=8;COLLISION_GROUP_PLAYER_MOVEMENT=8
local hooks,packets,rx,cmd={},{},{},{}
hook={Add=function(e,id,f) hooks[e]=hooks[e] or {};hooks[e][id]=f end,Remove=function(e,id) hooks[e][id]=nil end}
local function run(e,...)
    local handlers=hooks[e]
    for _,fn in pairs(handlers or {}) do
        local result=fn(...)
        if result~=nil then return result end
    end
end
concommand={Add=function(n,f) cmd[n]=f end}
local buf,idx
local function write(x) assert(x~=nil);buf[#buf+1]=x end
local function read() idx=idx+1;assert(idx<=#buf);return buf[idx] end
net={Start=function(k) buf={name=k} end,Receive=function(k,f) rx[k]=f end,
    WriteFloat=write,WriteUInt=write,WriteVector=write,WriteNormal=write,ReadFloat=read,ReadUInt=read,ReadVector=read,ReadNormal=read,
    WriteEntity=write,ReadEntity=read,WriteString=write,ReadString=read,Send=function(who) assert(who);buf.to=who;packets[#packets+1]=buf end}
function RecipientFilter() return {AddPVS=noop} end

local boxes,contents,bound,triggers,probes={},0,500,{},0
local function box(lo,hi,ent)
    local b={lo=lo,hi=hi,prop=ent}
    boxes[#boxes+1]=b
    return b
end
local function inside(v,lo,hi)
    return v.x>lo.x and v.x<hi.x and v.y>lo.y and v.y<hi.y and v.z>lo.z and v.z<hi.z
end
local function slab(q,lo,hi)
    local first,last,normal=-math.huge,math.huge
    for i,k in ipairs({X,Y,Z}) do
        local x=q.start[i]
        local d=q.endpos[i]-x
        if math.abs(d)<.0000001 then
            if x<=lo[i] or x>=hi[i] then return end
        else
            local a,b=(lo[i]-x)/d,(hi[i]-x)/d
            local n=-k
            if a>b then a,b=b,a;n=k end
            if a>first then first=a;normal=n end
            last=math.min(last,b)
        end
    end
    if first>last or last<=0 or first>1 then return end
    return first,last,normal
end
local function trace(q)
    if not q.shadow then probes=probes+1 end
    local tr={Hit=false,HitPos=q.endpos,Fraction=1}
    for _,b in ipairs(boxes) do
        local filtered=b.ent and type(q.filter)=='function' and not q.filter(b.ent)
        if b.contents==CONTENTS_PLAYERCLIP and q.mask==bit.band(MASK_PLAYERSOLID,bit.bnot(CONTENTS_PLAYERCLIP)) then filtered=true end
        if not filtered and (not q.ignoreworld or b.ent) and (not b.prop or q.mask==MASK_PLAYERSOLID) then
            local lo=b.lo-(q.maxs or zero)
            local hi=b.hi-(q.mins or zero)
            local first,last,n=slab(q,lo,hi)
            if first and first<tr.Fraction then
                local start=first<0
                tr={Hit=true,HitWorld=not b.prop,Entity=b.ent,StartSolid=start,HitNormal=n,HitSky=b.sky,
                    HitTexture=b.texture or 'brick/stone',HitNoDraw=b.nodraw,Contents=b.contents,
                    HitPos=q.start+(q.endpos-q.start)*math.max(0,first),Fraction=math.max(0,first),
                    FractionLeftSolid=start and (b.unknown and 0 or math.min(1,last)) or 0,
                    AllSolid=start and last>=1}
            end
        end
    end
    return tr
end
util={AddNetworkString=noop,TraceLine=trace,TraceHull=trace,PointContents=function(v) return v.x>0 and contents or 0 end,
    IsInWorld=function(pos)
        if pos.x>bound or pos.z< -16384 then return false end
        for _,b in ipairs(boxes) do if not b.prop and inside(pos,b.lo,b.hi) then return false end end
        return true
    end}
ents={FindInBox=function(lo,hi)
    local a={}
    for _,e in ipairs(triggers) do if inside(e.pos,lo,hi) then a[#a+1]=e end end
    return a
end}
local function room(depth,height)
    boxes={};contents=0;bound=500;triggers={}
    box(V(-500,-500,-120),V(0,500,0))
    local wall=box(V(0,-500,-110),V(depth,500,240))
    if height then box(V(depth,-500,-120),V(500,500,height)) end
    return wall
end
local mv
local function player(y)
    local p={valid=true,pos=V(-10.1,y or 0,.1),hull=10,vel=zero,mode=MOVETYPE_WALK,live=true,
        IsWeapon=no,InVehicle=no,Crouching=no,OnGround=yes,IsBot=no,WaterLevel=function() return 0 end,GetActiveWeapon=function(self) return self.gun end,
        SetGroundEntity=function(self,v) assert(not v);self.falling=true end,
        GetCustomCollisionCheck=function(self) return self.custom or false end,
        SetCustomCollisionCheck=function(self,v) self.custom=v end,
        CollisionRulesChanged=function(self) self.changes=(self.changes or 0)+1 end,
        SetMoveType=function(self,v) self.mode=v end,GetVelocity=function(self) return self.vel end,GetMoveType=function(self) return self.mode end,GetPos=function(self) return self.pos end,
        SetPos=function(self,pos) self.pos=pos;self.warps=self.warps+1 end,warps=0,
        GetHull=function(self) return V(-self.hull,-self.hull,0),V(self.hull,self.hull,72) end,
        Alive=function(self) return self.live end,SetLocalVelocity=function(self,v) self.vel=v end}
    p.GetCurrentCommand=function() return mv end
    p.organism={owner=p,alive=true,hp=56,blood=3010}
    return p
end
mv={angle=0,keys=IN_FORWARD,
    GetViewAngles=function(self) return Angle(0,self.angle) end,
    CommandNumber=function(self) return self.number or 0 end,
    ClearMovement=function(self) self.raw=0 end,
    SetForwardSpeed=function(self,v) self.forward=v end,SetSideSpeed=function(self,v) self.side=v end,
    SetUpSpeed=function(self,v) self.up=v end,GetOrigin=function(self) return self.pos end,SetOrigin=function(self,v) self.pos=v end,
    SetVelocity=function(self,v) self.vel=v end,SetFinalJumpVelocity=noop,GetMaxSpeed=function() return 160 end,GetForwardSpeed=function(self) return self.speed or 160 end,
    GetMoveAngles=function(self) return Angle(0,self.angle) end,
    KeyDown=function(self,k) return bit.band(self.keys,k)~=0 end,
    RemoveKey=function(self,k) self.keys=bit.band(self.keys,bit.bnot(k)) end}
BZ={Axis={owners={}},Schultz={Live=function(p) return p.valid and p.live and p.organism.owner==p end},
    Suppressed=function(p) return p.suppressed end,WOU={Forced=function(p) return p.frozen end,
    Immobile=function(p) return p.organism.otrub or p.FakeRagdoll end,FateLocked=no},
    SetAnomalyActive=function(p,id,v) assert(id=='diver_down');p.granted=v end}
include('bizarre/sh_diver.lua')
include('bizarre/sv_diver.lua')
local D=BZ.Diver
local function tick(p,keys,angle)
    now=now+dt
    mv.keys=keys or IN_FORWARD;mv.angle=angle or 0;mv.pos=p.pos;mv.vel=p.vel
    run('Tick')
    mv.pos=p.pos
    mv.number=(mv.number or 0)+1
    mv.raw=100;mv.up=400;mv.forward=400;mv.side=500
    run('StartCommand',p,mv)
    run('SetupMove',p,mv,mv)
    if D.active[p] then
        assert(mv.raw==0 and mv.forward==0 and mv.up==0 and mv.side==0,'unrestricted input')
    end
    if run('Move',p,mv) then
        run('FinishMove',p,mv)
        -- Emulate the walking shadow rejecting an origin in solid.
        -- Never accept a release that still intersects the wall.
        if p.mode==MOVETYPE_WALK then
            local lo,hi=p:GetHull()
            assert(not util.TraceHull({start=mv.pos,endpos=mv.pos,mins=lo,maxs=hi,mask=MASK_PLAYERSOLID,shadow=true}).StartSolid,
                'walking shadow would roll the player back')
        end
        p.pos=mv.pos;p.vel=mv.vel
    end
    assert(p.mode==(D.active[p] and MOVETYPE_NOCLIP or MOVETYPE_WALK) and p.organism.hp==56 and p.organism.blood==3010)
end
local function start(p)
    if not D.owners[p] then check(D.Apply(p) and p.granted) end
    local before=probes
    for i=1,24 do
        tick(p)
        if D.active[p] then
            check(probes-before<=85,'too many traces on admission '..(probes-before)..debug.traceback())
            return D.active[p]
        end
    end
    error('no start, hint '..D.owners[p].hint..' '..tostring(D.owners[p].last)..debug.traceback())
end
local function stop(p)
    check(D.Remove(p) and p.mode==MOVETYPE_WALK and not D.owners[p] and not D.active[p] and not p.granted)
end
local function rejected(label,p)
    p=p or player()
    assert(D.Apply(p))
    local old=p.pos
    for _=1,36 do tick(p) end
    check(not D.active[p] and old==p.pos and D.owners[p].hint==2,label)
    stop(p)
end
do
    local p=player()
    room(10,0)
    for _=1,200 do tick(p) end
    check(probes==0,'unowned')
    D.Apply(p)
    for _=1,200 do tick(p,0) end
    check(probes==0 and not D.Apply(p),'idle')
    BZ.Axis.owners[p]={active=true}
    for _=1,15 do tick(p) end
    check(probes==0,'axis')
    BZ.Axis.owners[p]=nil;p.gun={valid=true,SpoonTime=12}
    for _=1,15 do tick(p) end
    check(probes==0,'primed grenade')
    p.gun=nil;p.InLegKick=now+1
    for _=1,15 do tick(p) end
    check(probes==0,'kick in progress')
    p.InLegKick=nil;mv.speed=0
    for _=1,15 do tick(p) end
    check(probes==0,'suppressed movement')
    mv.speed=nil
    for _=1,15 do tick(p,IN_FORWARD+IN_ATTACK) end
    check(probes==0,'attack')
    stop(p)
end
local openPacket,entryWave
for _,hz in ipairs({33,66,100}) do
    dt=1/hz
    for _,depth in ipairs({1,4,24,96,160}) do
        for _,height in ipairs({-28,0,16}) do
            room(depth,height)
            local p=player()
            local q=start(p)
            if depth==24 and height==0 then openPacket=packets[#packets-1];entryWave=packets[#packets] end
            local t=now-dt
            local probesBefore=probes
            while D.active[p] and now<t+5 do
                local old=p.pos
                tick(p,IN_FORWARD+IN_SPEED+IN_ATTACK+IN_ATTACK2+IN_JUMP+IN_USE)
                assert(mv.keys==IN_FORWARD)
                assert(p.pos.x>old.x and p.pos:Distance(old)<=math.sqrt(q.length^2+(1.5*(q.b.z-q.a.z))^2)*dt/4+.001)
            end
            check(math.abs(now-t-4)<.0001 and p.pos:Distance(q.b)<.01 and p.warps==0,'duration or position')
            check((height>=0 or p.falling) and math.abs(q.ground.z-height)<.4,'floor or fall')
            check(probes-probesBefore<=48,'unbounded movement scans '..(probes-probesBefore))
            stop(p)
        end
    end
end
dt=1/66
room(161,0);rejected('too thick')
room(5);rejected('no exit floor')
room(5,33);rejected('high exit')
room(5,-65);do local p=player(); local q=start(p);check(q.drop>64,'high wall');stop(p) end
room(5,0);bound=3;rejected('out of world')
room(5,0);contents=CONTENTS_SLIME;rejected('slime')
room(5,0).sky=true;rejected('sky')
room(5,0).texture='TOOLS/TOOLSNODRAW';rejected('tool face')
room(5,0).unknown=true;do local p=player();local q=start(p);check(math.abs(q.depth-5)<.01,'missing fraction '..q.depth);stop(p) end
room(5,0).contents=CONTENTS_PLAYERCLIP;rejected('player clip')
room(5,0).prop=true;rejected('entity wall')
room(16,0);box(V(16,-50,60),V(100,50,240));rejected('low ceiling')
room(16,0);box(V(45,-50,0),V(80,50,120));rejected('sealed gap')
room(16,0);box(V(19,-3,0),V(31,6,40),true);rejected('movable obstruction')
room(16,0);triggers={{pos=V(23,0,4),GetClass=function() return 'trigger_hurt' end}};rejected('trigger')
room(16,0);boxes[1].lo.y=-2;rejected('missing return floor')
print('DIVER DOWN geometry and timed movement',count,probes)

local function advance(p,ticks,keys,yaw)
    for i=1,ticks do tick(p,keys,yaw) end
end
do
    room(68,0)
    local p=player()
    local q=start(p)
    advance(p,101)
    local pos=p.pos
    advance(p,24,0)
    check(D.active[p] and p.pos:Distance(pos)<.001,'short stop')
    advance(p,16,IN_BACK)
    check(p.pos.x<pos.x,'reverse progress')
    advance(p,16)
    check(p.pos:Distance(pos)<.001,'resume')
    advance(p,110,IN_FORWARD,180)
    check(not D.active[p] and p.pos:Distance(q.a)<.3 and p.warps==0 and p.granted,'turn around')
    q=start(p)
    advance(p,66)
    advance(p,150,0)
    check(not D.active[p] and p.pos:Distance(q.a)<.3 and p.warps==0 and p.granted,'idle return')
    q=start(p)
    advance(p,65)
    for i=1,1150 do
        tick(p,math.floor(i/50)%2==0 and IN_FORWARD or IN_BACK)
        if not D.active[p] then break end
    end
    check(not D.active[p] and now-q.started>=12 and now-q.started<16.1,'stall deadline')
    stop(p)
end
do
    room(48,0)
    local p=player()
    local q=start(p)
    advance(p,80)
    box(V(49,-25,1),V(82,25,58),true)
    advance(p,190)
    check(D.active[p] and q.force==-1 and p.pos.x<q.b.x,'exit blocked')
    advance(p,265)
    check(not D.active[p] and p.pos:Distance(q.a)<.3 and p.warps==0,'smooth reversal')
    stop(p)
    room(48,0)
    p=player();q=start(p)
    advance(p,101)
    box(V(-25,-20,3),V(-1,20,68),true)
    advance(p,110,IN_BACK)
    check(q.force==1,'blocked entrance')
    advance(p,270,IN_BACK)
    check(not D.active[p] and p.pos:Distance(q.b)<.3,'exit on blocked return')
    stop(p)
    room(48,0)
    p=player();q=start(p)
    advance(p,170)
    box(V(-24,-18,4),V(-1,18,50),true)
    box(V(49,-18,4),V(76,18,50),true)
    advance(p,355)
    check(not D.active[p] and D.Landing(q,p.pos),'both ends occupied')
    stop(p)
end
do
    room(48,0)
    local a,b,c=player(),player(55),player(2)
    local q=start(a)
    start(b)
    D.Apply(c);advance(c,20)
    check(not D.active[c] and D.owners[c].hint==2,'crossing lane reservation')
    for _=1,50 do tick(a);tick(b) end
    check(D.active[b] and D.active[a])
    check(run('PlayerCanLegAttack',a)==false and run('PlayerCanLegAttack',c)==nil,'kick while crossing')
    check(run('PlayerUse',a)==false and run('PlayerUse',c)==nil,'use while crossing')
    local viewOrigin
    function AddOriginToPVS(pt) viewOrigin=pt end
    run('SetupPlayerVisibility',c)
    check(not viewOrigin,'bystander PVS')
    run('SetupPlayerVisibility',a)
    check(viewOrigin and viewOrigin.x==q.a.x,'entry PVS')
    for _=1,110 do tick(a);tick(b) end
    run('SetupPlayerVisibility',a)
    check(viewOrigin and viewOrigin.x==q.b.x,'exit PVS')
    local gun={valid=true,IsWeapon=yes,GetOwner=function() return a end}
    local incoming={valid=true,IsWeapon=yes,GetOwner=function() return c end}
    check(run('EntityFireBullets',a)==false and run('EntityFireBullets',gun)==false)
    check(run('EntityFireBullets',incoming)==nil and run('EntityTakeDamage',a,{})==nil)
    local function blockTest(p,w)
        local bullet={Shooter=p,Inflictor=w,Remove=function(self) self.Removed=true end}
        run('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',bullet)
        local blocked=run('HG.Plugin.List[PhysBullet].Hooks[BulletThink]',bullet)
        return bullet.Removed and bullet.NoNetwork and blocked==false
    end
    check(blockTest(a,gun) and not blockTest(c,incoming) and not blockTest(a,{valid=true,IsWeapon=no}),'selective HG round suppression')
    check(run('HG.Plugin.List[PhysBullet].Hooks[BulletThink]',{Shooter=a,Inflictor=gun})==nil,'earlier bullet')
    stop(a)
    check(D.active[b] and run('EntityFireBullets',a)==nil,'independent release')
    check(run('PlayerCanLegAttack',a)==nil and run('PlayerCanLegAttack',b)==false,'independent kick release')
    start(c)
    run('PlayerDisconnected',c)
    check(not D.owners[c] and c.mode==MOVETYPE_WALK and D.active[b] and c.warps==0,'disconnect')
    run('ZB_EndRound')
    check(not next(D.active) and not next(D.owners) and not b.granted,'round')
    check(not next(hooks.SetupPlayerVisibility) and not next(hooks.PlayerUse) and not next(hooks.PlayerCanLegAttack),'extra hooks cleared')
end
local function fake(p)
    local parts={}
    local rag={valid=true,GetPhysicsObjectNum=function(_,i) return parts[i+1] end,
        GetPhysicsObjectCount=function() return #parts end}
    for _,offset in ipairs({Z*36,Y*5+Z*60,X*8+Z*25}) do
        parts[#parts+1]={valid=true,origin=p.pos+offset,offset=offset,GetPos=function(self) return self.origin end,
            SetPos=function(self,x) self.origin=x end,Wake=function(self) self.awake=true end}
    end
    run('Ragdoll_Create',p,rag)
    p.FakeRagdoll=rag
    run('Fake',p,rag)
    for _,part in ipairs(parts) do
        check(part.awake and (part.origin-p.pos):Distance(part.offset)<.01 and util.IsInWorld(part.origin),'rag pose')
    end
end
for _,event in ipairs({'PlayerDeath','PlayerSilentDeath','Fake','unconscious','otrubEvent','removed','suppression','spawn','nocmd','map','frozen','reload'}) do
    room(72,0)
    local p=player()
    local q=start(p)
    advance(p,115)
    check(not util.IsInWorld(p.pos),'fixture enters geometry')
    if event=='PlayerDeath' then
        p.live=false;fake(p);run(event,p)
    elseif event=='PlayerSilentDeath' then
        p.live=false;run(event,p)
    elseif event=='Fake' then
        fake(p)
        OverrideSpawn=true;run('PlayerSpawn',p);OverrideSpawn=nil
        check(p.granted and p.warps==1,'technical fake spawn')
    elseif event=='removed' then check(D.Remove(p,player()))
    elseif event=='suppression' then
        p.suppressed=true;D.Suppress(p);advance(p,14)
        check(p.granted and not D.active[p],'suppressed')
    elseif event=='otrubEvent' then run('HG_OnOtrub',p)
    elseif event=='unconscious' then p.organism.otrub=true;tick(p)
    elseif event=='spawn' then
        p.pos=V(200,50,.2);run('PlayerSpawn',p);check(p.warps==0,'old route pulled new spawn')
    elseif event=='nocmd' then now=now+3;run('Tick')
    elseif event=='map' then run('PreCleanupMap');run('PostCleanupMap')
    elseif event=='frozen' then p.frozen=true;tick(p)
    elseif event=='reload' then run('OnReloaded') end
    check(not D.active[p] and p.mode==MOVETYPE_WALK and D.Landing(q,p.pos,p.FakeRagdoll),'evacuation '..event)
    if D.owners[p] then stop(p) end
    check(not next(D.owners) and not next(hooks.Tick) and not next(hooks.StartCommand)
        and not next(hooks.PlayerNoClip) and not next(hooks.SetupMove) and not next(hooks.FinishMove)
        and not next(hooks.PlayerFootstep),'cleanup '..event)
end
print('DIVER DOWN server checks',count)

-- Project the brush fixture into a different compass frame, including a
-- diagonal. The player's real movement hull stays world-axis aligned.
for _,yaw in ipairs({45,90,160,180,235,270}) do
    room(32,0)
    local f=Angle(0,yaw):Forward()
    local right=f:Cross(Z)
    local function localSpace(a) return V(f:Dot(a),right:Dot(a),a.z) end
    local function worldSpace(a) return f*a.x+right*a.y+Z*a.z end
    local worldCheck=util.IsInWorld
    util.IsInWorld=function(pos) return worldCheck(localSpace(pos)) end
    local function rotated(q)
        local t={start=localSpace(q.start),endpos=localSpace(q.endpos),mask=q.mask,shadow=q.shadow,filter=q.filter,ignoreworld=q.ignoreworld}
        if q.maxs then
            local radius=(math.abs(f.x)+math.abs(f.y))*q.maxs.x
            t.mins=V(-radius,-radius,q.mins.z)
            t.maxs=V(radius,radius,q.maxs.z)
        end
        local h=trace(t)
        h.HitPos=worldSpace(h.HitPos)
        if h.HitNormal then h.HitNormal=worldSpace(h.HitNormal) end
        return h
    end
    util.TraceLine=rotated;util.TraceHull=rotated
    local p=player()
    p.pos=-f*((math.abs(f.x)+math.abs(f.y))*p.hull+.1)+Z*.1
    D.Apply(p)
    advance(p,20,IN_FORWARD,yaw)
    check(D.active[p] and D.active[p].dir:Dot(f)>.999,'yaw '..yaw)
    advance(p,270,IN_FORWARD,yaw)
    check(not D.active[p] and p.pos:Dot(f)>42 and p.warps==0,'diagonal exit')
    stop(p)
    util.TraceLine=trace;util.TraceHull=trace;util.IsInWorld=worldCheck
end
room(16,0)
do
    local p=player()
    p.pos=V(-150,0,.1)
    D.Apply(p)
    local old=probes
    advance(p,660)
    check(probes-old<=84 and D.owners[p].hint==0,'distant scan budget')
    p.pos=V(-25,0,.1);advance(p,24)
    check(D.owners[p].hint==1 and not D.active[p],'availability without contact')
    tick(p,0)
    check(D.owners[p].hint==0,'hint cleared')
    stop(p)
end

-- Thirty-two independent lanes, one admission and one release per owner.
-- Keep simultaneous owners on the same server clock (Tick, then Move).
do
    room(66,0)
    boxes[1].lo.y=-1000;boxes[1].hi.y=1000
    boxes[2].lo.y=-1000;boxes[2].hi.y=1000
    boxes[3].lo.y=-1000;boxes[3].hi.y=1000
    local players={}
    for i=1,32 do
        local p=player((i-16)*38);D.Apply(p);players[i]=p
    end
    local n,events,peak=probes,#packets,0
    for i=1,300 do
        now=now+dt
        run('Tick')
        local base=probes
        for _,p in ipairs(players) do
            mv.keys=IN_FORWARD;mv.angle=0;mv.pos=p.pos;mv.vel=p.vel;mv.number=0
            run('StartCommand',p,mv)
            if run('Move',p,mv) then p.pos=mv.pos;p.vel=mv.vel end
        end
        peak=math.max(peak,probes-base)
    end
    check(not next(D.active) and not next(hooks.Tick),'stale route')
    for _,p in ipairs(players) do
        check(p.pos.x>=80 and p.warps==0 and D.owners[p].last=='crossed')
    end
    check(#packets-events<=32*6,'owner snapshots every tick')
    check(peak<=32*42 and probes-n<32*110,'trace budget')
    print(('32 routes: peak %d synthetic traces, %d packets sent in 300 ticks'):format(peak,#packets-events))
    D.Reset()
end
-- Entry health gates, malformed routes and aborts must not grant noclip.
do
    room(32,0)
    local p=player()
    D.Apply(p)
    p.OnGround=no
    advance(p,20)
    p.OnGround=yes
    advance(p,20,IN_FORWARD+IN_DUCK)
    advance(p,20,IN_FORWARD+IN_JUMP)
    advance(p,20,IN_FORWARD,65)
    check(not D.active[p] and p.warps==0,'air, duck, jump or grazing angle')
    local q=start(p)
    check(q and p.granted)
    local log
    p.IsAdmin=no;p.PrintMessage=function(_,_,x) log=x end
    cmd.bz_diver_status(p,nil,{})
    check(not log,'admin only')
    p.IsAdmin=yes
    cmd.bz_diver_status(p,nil,{})
    check(log:find('depth=32.0',1,true),'status')
    p.pos=V(-200,0,.2)
    tick(p)
    check(not D.active[p] and p.pos.x==-200 and p.warps==0,'external teleport')
    stop(p)
end

-- Simulate Source snapping a walking player's origin back to the last
-- free point. The old algorithm never got past step one on this input.
local liveDiag,deniedDiag
do
    room(70,0)
    local p=player()
    local calls=0
    local plan=D.Plan
    D.Plan=function(...) calls=calls+1;return plan(...) end
    local q=start(p)
    local admissions=calls
    check(q.mode==MOVETYPE_WALK and p.mode==MOVETYPE_NOCLIP and run('PlayerNoClip',p,true)==false,'segment not locked')
    local saved=q.k
    local stale
    run('Move',p,mv)
    check(q.k==saved,'first command replay')
    advance(p,22)
    saved=q.k
    stale=p.pos
    run('StartCommand',p,mv)
    run('SetupMove',p,mv,mv)
    run('Move',p,mv)
    check(q.k==saved and mv.pos:Distance(stale)<.001,'duplicate authoritative command')
    mv.pos=V(999,500,700)
    run('FinishMove',p,mv)
    check(mv.pos:Distance(stale)<.001,'finish lost segment')
    for _=1,62 do
        p.pos=q.a
        local k=q.k
        tick(p)
        assert(q.k>k and p.pos:Distance(D.Point(q,q.k))<.001,'rollback poisoned progress')
    end
    check(q.corrections>=60 and q.k>.3,'correction counter')
    local k=q.k
    advance(p,8,IN_FORWARD+IN_MOVERIGHT+IN_JUMP+IN_SPEED)
    check(q.k>k and p.pos.y==0 and p.pos.z<1,'free flight escaped path')
    -- Simulate Z-City zeroing the movement buttons after StartCommand.
    k=q.k;mv.number=mv.number+1;mv.keys=IN_BACK;mv.pos=p.pos
    run('StartCommand',p,mv)
    mv.keys=0
    run('SetupMove',p,mv,mv)
    run('Move',p,mv)
    check(q.k<k,'lost back input after HG')
    advance(p,190)
    check(not D.active[p] and p.pos:Distance(q.b)<.3 and p.mode==MOVETYPE_WALK and calls==admissions,'replanned or stuck')
    check(not run('PlayerNoClip',p,false) and not run('PlayerFootstep',p),'mode release')
    stop(p)
    D.Plan=plan
end
do
    room(12,0)
    local p=player()
    start(p)
    advance(p,100)
    p.mode=0
    run('Tick')
    check(not D.active[p] and p.mode==0 and util.IsInWorld(p.pos),'overrode external movement mode')
    p.mode=MOVETYPE_WALK
    stop(p)
end
-- Explicit non-world hit entities. No guessed class from the material.
local function wallEntity(b,class,moving,loose)
    b.prop=true
    b.ent={valid=true,IsWorld=no,GetInternalVariable=function() return b.state end,GetClass=function() return class end,
        GetVelocity=function() return moving and X*8 or zero end,
        GetPhysicsObject=function() return {valid=true,IsMotionEnabled=function() return loose end} end}
end
for _,class in ipairs({'prop_door_rotating','func_door','func_door_rotating','func_wall',
    'prop_dynamic','prop_physics','prop_physics_multiplayer','prop_physics_override','func_brush'}) do
    local b=room(3,0)
    b.unknown=true
    b.texture='**studio**'
    wallEntity(b,class)
    local p=player()
    local q=start(p)
    check(q.barrier==b.ent and math.abs(q.depth-3)<.01,'entity pass '..class)
    b.lo.y=20 -- door opened after admission
    advance(p,266)
    check(not D.active[p] and p.pos:Distance(q.b)<.01,'moving door invalidated route')
    stop(p)
end
wallEntity(room(4,0),'prop_physics',false,true);rejected('loose prop')
wallEntity(room(4,0),'prop_door_rotating',true);rejected('moving door')
do
    local b=room(4,0)
    wallEntity(b,'prop_door_rotating');b.state=1;rejected('rotating hinge')
    wallEntity(b,'func_door_rotating');b.state=3;rejected('moving brush')
end
BZ.Doors={Manages=yes}
wallEntity(room(4,0),'func_door');rejected('managed door')
BZ.Doors=nil
for _,material in ipairs({'brick/wall','concrete/plaster','metal/fence','metal/grate'}) do
    local b=room(32,0);b.texture=material;b.unknown=true
    if material:find('metal') then b.hi.z=28 end
    local p=player()
    local q=start(p)
    advance(p,266)
    check(q.depth==32 and p.mode==MOVETYPE_WALK and p.pos:Distance(q.b)<.02,material)
    stop(p)
end
do
    -- A central ray and the lower ray pass through this grate.
    local b=room(2,0)
    b.lo.y=-8;b.hi.y=-6;b.contents=CONTENTS_GRATE
    local p=player()
    D.Apply(p)
    advance(p,36)
    check(D.active[p] and math.abs(D.active[p].depth-2)<.01,'narrow fence bar')
    advance(p,268)
    check(p.pos.x>14 and p.mode==MOVETYPE_WALK,'bar exit')
    stop(p)
end
do
    local b=room(160,0);b.unknown=true
    local p=player()
    p.hull=16;p.pos=V(-16.1,0,.1)
    local before=probes
    D.Apply(p)
    advance(p,11)
    check(D.active[p] and math.abs(D.active[p].depth-160)<.01 and probes-before<120,'bounded fallback span')
    stop(p)
    room(10,0).unknown=true
    box(V(12,-110,0),V(24,110,107)).unknown=true
    local p=player();local q=start(p);check(q.depth>23,'short seam without fraction');stop(p)
end
-- The exit spans two stair treads. Old centre-only fit intersected the
-- upper tread and the spare test demanded a level second landing.
do
    room(24,0)
    box(V(42,-200,0),V(60,200,7))
    box(V(60,-200,0),V(120,200,14))
    local p=player()
    local q=start(p)
    check(q.b.z>7 and q.b.z<8 and q.spare.z>14,'stair landing')
    advance(p,270)
    check(p.mode==MOVETYPE_WALK and p.pos.z>7,'step revalidation')
    stop(p)
end
do
    local b=room(60,0)
    local p=player()
    p.PrintMessage=noop;p.IsAdmin=no
    D.Apply(p)
    for _,pkt in ipairs(packets) do assert(pkt.name~='bz_diver_diag','diagnostic leaked while off') end
    cmd.bz_diver_debug(p,nil,{'1'})
    local q=start(p)
    local countBefore=#packets
    advance(p,100)
    local last
    for i=countBefore+1,#packets do
        if packets[i].name=='bz_diver_diag' then
            assert(packets[i].to==p and (not last or i>last),'wrong debug recipient')
            last=i
        end
    end
    liveDiag=packets[last]
    check(liveDiag and liveDiag[2]:find('plan=',1,true) and liveDiag[3]==1 and liveDiag[4]==2
        and liveDiag[5].x==0 and liveDiag[6].x==q.b.x and #packets-countBefore<=10,'diagnostic route')
    advance(p,115,IN_BACK)
    check(p.mode==MOVETYPE_WALK and not D.active[p],'diagnostic affected controls')
    table.remove(boxes,3)
    advance(p,28)
    deniedDiag=packets[#packets-1]
    check(deniedDiag.name=='bz_diver_diag' and deniedDiag[2]:find('no floor',1,true) and deniedDiag[3]==2,'diagnostic reason')
    cmd.bz_diver_debug(p,nil,{'0'})
    check(not D.owners[p].diag and packets[#packets][1]==0,'diagnostic off')
    stop(p)
end

-- Complex faces and fences: width matters even if all thin rays miss.
local function passed(label,verify)
    local p=player()
    local q=start(p)
    if verify then verify(q) end
    for _=1,267 do tick(p) end
    check(not D.active[p] and p.pos:Distance(q.b)<.3 and p.mode==MOVETYPE_WALK and p.warps==0,label)
    stop(p)
end
room(16,0);box(V(16,6,2),V(80,20,32))
passed('clear shoulder',function(q) check(q.b.y< -4 and q.b.y>=-16,'offset exit') end)
room(16,0);box(V(18,-50,-100),V(42,50,110))
passed('composite wall',function(q) check(q.depth>41 and q.b.x>55.9,'outer face '..q.depth..' '..q.b.x) end)
room(16,0).hi.y=7;passed('edge of wall')
room(16,0);boxes[3].hi.y=4
passed('partial support',function(q) check(q.b.y+9.4<4 and q.b.y>=-16,'found footing') end)
room(16,0);boxes[3].hi.y=-23;rejected('no reachable support')
room(16,0);box(V(27,-110,0),V(42,110,107));rejected('separated walls')
room(32,0);box(V(-6,3,14),V(0,7,67));box(V(31,-4,12),V(41,14,66))
do
    local p=player()
    p.pos=V(-16.1,0,.1)
    local q=start(p)
    check(q.near<11 and q.b.x>51,'column and trim')
    stop(p)
end
do
    local b=room(1,0)
    b.lo.y=1.5;b.hi.y=2.5;b.lo.z=44;b.hi.z=48;b.contents=CONTENTS_GRATE
    passed('narrow mesh outside old ray samples')
    wallEntity(b,'prop_dynamic')
    passed('model with only a narrow colliding bar')
end
do
    local b=room(28,0)
    local function angled(t)
        local tr=trace(t)
        if tr.Hit and tr.HitPos.z>1 and tr.HitNormal and tr.HitNormal.x~=0 then
            tr.HitNormal=tr.HitNormal*.8+Z*.6
        end
        return tr
    end
    util.TraceHull=angled
    passed('angled surface')
    util.TraceHull=trace
end
for _,h in ipairs({32,-64,-48,25}) do
    room(24,h)
    local p=player()
    local q=start(p)
    check(math.abs(q.ground.z-h)<.4 and math.abs(q.b.z-math.max(h,0))<.4,'release above drop')
    advance(p,129)
    check(math.abs(p.pos.z-math.max(h/2,0))<.8,'vertical profile')
    advance(p,140)
    check(p.mode==MOVETYPE_WALK and not D.active[p] and (h>0 or p.falling)
        and p.vel.z==0 and p.organism.hp==56,'Source handles fall')
    stop(p)
end
room(24,-48);box(V(24,-150,38),V(220,150,144));rejected('drop under low ceiling')
local function crate(lo,hi)
    local b=box(lo,hi,true);wallEntity(b,'prop_physics',false,true)
    return b
end
local propPacket
do
    room(16,0)
    local b=crate(V(17,-19,0),V(52,19,80))
    local unrelated=crate(V(18,30,0),V(30,45,88))
    local p,other=player(),player(70)
    local q=start(p)
    check(q.b.x>62 and q.extension>0 and p.custom,'clear furniture')
    check(run('ShouldCollide',p,b.ent)==false and run('ShouldCollide',b.ent,p)==false
        and run('ShouldCollide',other,b.ent)==nil and run('ShouldCollide',p,unrelated.ent)==nil,'isolated pair')
    for _,pkt in ipairs(packets) do
        if pkt.name=='bz_diver_props' and pkt.to==p then propPacket=pkt end
    end
    check(propPacket and propPacket[1]==1 and propPacket[2]==b.ent,'private pair state')
    advance(p,160)
    check(run('ShouldCollide',p,b.ent)==false and p.pos.x>17 and p.pos.x<52,'inside cupboard')
    advance(p,117)
    check(not p.custom and not D.active[p] and p.pos.x>62 and b.lo.x==17 and b.hi.x==52,'cleared prop untouched')
    stop(p)
end
for _,event in ipairs({'removed','fake','death','reverse','unconscious','relocated','disconnect','exit moves','round'}) do
    room(16,0)
    local b=crate(V(17,-27,0),V(52,27,84))
    local p=player();p.custom=event=='reverse'
    local q=start(p)
    advance(p,160)
    if event=='removed' then D.Remove(p)
    elseif event=='fake' then fake(p)
    elseif event=='death' then p.live=false;fake(p);run('PlayerDeath',p)
    elseif event=='unconscious' then run('HG_OnOtrub',p)
    elseif event=='reverse' then advance(p,180,IN_BACK)
    elseif event=='relocated' then b.lo.y=150;b.hi.y=190;advance(p,130)
    elseif event=='disconnect' then run('PlayerDisconnected',p)
    elseif event=='exit moves' then b.lo.x=45;b.hi.x=92;advance(p,416)
    elseif event=='round' then run('ZB_EndRound') end
    run('Tick')
    check(not D.active[p] and p.custom==(event=='reverse') and not next(hooks.ShouldCollide)
        and p.mode==MOVETYPE_WALK,'cleanup '..event)
    if event~='disconnect' then
        check(not D.Obstacle(q,p.pos,p.pos),'intersecting object on exit '..event)
    end
    if D.owners[p] then stop(p) end
end

-- Two owners can intersect the same large prop without changing any
-- other pair. A queued release must wait for the real position to clear.
do
    room(24,0)
    local b=crate(V(25,-96,0),V(47,96,78))
    local one,two=player(-32),player(32)
    local qa,qb=start(one),start(two)
    for _=1,130 do tick(one);tick(two) end
    check(run('ShouldCollide',one,b.ent)==false and run('ShouldCollide',two,b.ent)==false,'two owners')
    local insidePoint=one.pos
    D.Remove(one)
    local safe=one.pos
    one.pos=insidePoint
    run('Tick')
    check(run('ShouldCollide',one,b.ent)==false,'early pair release before SetPos commit')
    one.pos=safe
    run('Tick')
    check(run('ShouldCollide',one,b.ent)==nil and run('ShouldCollide',two,b.ent)==false,'independent cleanup')
    b.ent.valid=false
    advance(two,15)
    check(not two.custom and not next(hooks.ShouldCollide),'prop removed in flight')
    stop(two)
end
do
    room(40,0)
    local p=player()
    local o=crate(V(41,28,2),V(43,38,38))
    local q=start(p)
    check(not p.custom,'nearby prop excluded')
    advance(p,147)
    o.lo.y=-10;o.hi.y=10
    advance(p,29)
    check(run('ShouldCollide',p,o.ent)==false,'prop moved into route')
    o.lo.y=22;o.hi.y=45
    advance(p,18)
    check(not p.custom and run('ShouldCollide',p,o.ent)==nil,'prop moved clear')
    advance(p,82)
    check(not D.active[p] and p.pos:Distance(q.b)<.3,'moved prop did not reset')
    stop(p)
end
-- An exemption for an exit prop must not spread to the entrance if a
-- different item moves into the vacated space behind the player.
do
    room(72,0)
    local b=crate(V(73,-19,0),V(84,19,80))
    local p=player()
    local q=start(p)
    local other=crate(V(-14,-18,0),V(-4,18,40))
    advance(p,60)
    check(run('ShouldCollide',p,b.ent)==false and run('ShouldCollide',p,other.ent)==nil,'exit corridor only')
    advance(p,218)
    check(not D.active[p] and not p.custom and p.pos:Distance(q.b)<.3,'independent entrance prop')
    stop(p)
end
for _,class in ipairs({'prop_physics_multiplayer','prop_physics_override'}) do
    room(24,18)
    local b=box(V(25,-40,18),V(40,40,90),true)
    wallEntity(b,class,false,true)
    passed('ascending past '..class,function(q)
        check(run('ShouldCollide',q.p,b.ent)==false and q.b.z>18,'ascending pair')
    end)
end
-- Profiles at different heights, ledges behind furniture and second walls.
room(24,0);box(V(21,-40,60),V(32,40,120));passed('rear high moulding')
room(18,0);crate(V(19,-40,0),V(130,40,90));rejected('oversized furniture')
room(18,0);crate(V(19,-40,0),V(64,40,90));box(V(52,-40,0),V(58,40,130))
rejected('furniture before separate wall')
room(18,0);boxes[3].hi.x=48;crate(V(19,-40,0),V(64,40,90));rejected('furniture over void')
room(12,0);boxes[2].hi.y=3;boxes[2].lo.y=1
passed('BSP bars not detected by eye ray')

-- Simulate actual input edges, Move, FinishMove and native fall handoff.
local downPacket,downWave,warningPacket
local function flat(lo,hi) return box(V(-250,-250,lo),V(250,250,hi)) end
local function storey(thickness,height)
    boxes={};triggers={};bound=500;contents=0
    local entry=flat(-thickness,0)
    if height then flat(-height-24,-height) end
    return entry
end
local function tap(p)
    tick(p,IN_DUCK);tick(p,0);tick(p,IN_DUCK)
    return D.active[p]
end
local function floorPlayer()
    local p=player(); assert(D.Apply(p)); return p
end
local function unsafeFloor(label)
    local p=floorPlayer()
    local n=probes
    check(not tap(p) and D.owners[p].hint==2 and p.mode==MOVETYPE_WALK,label)
    check(probes-n<90,'floor denial work '..label)
    advance(p,70,0)
    check(not D.active[p] and D.owners[p].hint==0,'short rejection '..label)
    stop(p)
end
do
    storey(16,144)
    local p=floorPlayer()
    local before=probes
    tick(p,IN_DUCK)
    check(mv:KeyDown(IN_DUCK),'single crouch forwarded')
    advance(p,42,IN_DUCK)
    check(mv:KeyDown(IN_DUCK) and not D.active[p] and before==probes,'held crouch')
    tick(p,0);tick(p,IN_DUCK);advance(p,21,0);tick(p,IN_DUCK)
    check(not D.active[p] and probes==before,'late second press')
    advance(p,32,0);tick(p,IN_DUCK);tick(p,0)
    p.Crouching=yes;tick(p,IN_DUCK)
    check(not D.active[p] and not mv:KeyDown(IN_DUCK),'wait for standing hull')
    p.Crouching=no;tick(p,IN_DUCK)
    check(D.active[p] and D.active[p].vertical,'admitted after standing')
    stop(p)
end
for _,h in ipairs({1,4,11,24,71,112,160}) do
    storey(h,h+124)
    local p=floorPlayer(); local n=probes
    local q=tap(p)
    check(q and q.vertical and math.abs(q.depth-h)<.3,'floor '..h..' '..tostring(D.owners[p].last))
    check(probes-n<83,'floor admission budget')
    local started=now
    n=probes
    while D.active[p] and now-started<5 do
        local last=p.pos
        tick(p,IN_DUCK+IN_FORWARD+IN_SPEED+IN_MOVERIGHT)
        assert(p.pos.z<last.z and p.pos.x==last.x and p.pos.y==last.y,'vertical axis drift')
    end
    check(probes-n<24,'floor transfer budget')
    check(not D.active[p] and p.falling and p.vel:LengthSqr()==0 and p.mode==MOVETYPE_WALK
        and math.abs(now-started-4)<.04 and math.abs(p.pos.z+h+75)<.05,'gravity handoff')
    -- Simulate engine landing. Held duck may not cause a second descent.
    p.pos=q.ground
    flat(-h-279,-h-255)
    advance(p,55,IN_DUCK)
    check(not D.active[p] and p.pos==q.ground,'no auto chain')
    tick(p,0)
    local nextFloor=tap(p)
    check(nextFloor and math.abs(nextFloor.ground.z+h+255)<.3,'second floor requires new double press')
    stop(p)
end
do
    storey(13,312); flat(-26,-16)
    box(V(-17,-8,-38),V(-10,7,-21))
    local p=floorPlayer()
    local q=tap(p)
    check(q and math.abs(q.depth-38)<.3 and q.drop>190,'layered slab with beam')
    downPacket=packets[#packets-1];downWave=packets[#packets]
    check(downPacket[1]==6 and downPacket.to==p and downWave[2].z==1,'private descent')
    advance(p,167,0)
    local low=p.pos.z
    tick(p,IN_JUMP)
    check(q.force==-1 and p.pos.z>low and not mv:KeyDown(IN_JUMP),'jump cancel')
    advance(p,176,0)
    check(not D.active[p] and p.pos:Distance(q.a)<.3 and not p.falling and p.warps==0,'reversed to top')
    stop(p)
end
storey(12,104)
box(V(-19,4,-114),V(-11,6,-6))
flat(-310,-281)
unsafeFloor('pillar cannot hide a storey')
do
    storey(20,99)
    local p=floorPlayer()
    local old=mv.GetMaxSpeed
    mv.GetMaxSpeed=function() return 0 end
    check(tap(p) and D.active[p].vertical,'stationary HG command with zero inertia')
    mv.GetMaxSpeed=old
    stop(p)
end
-- HG filters the second crouch from Move. Exercise the wire path
-- even when an extra hook also strips it from the server CUserCmd.
do
    storey(16,164)
    local p=floorPlayer()
    p.Crouching=yes
    tick(p,IN_DUCK)
    local n=mv.number
    tick(p,0)
    p.Crouching=no
    buf={n,n+2};idx=0;rx.bz_diver_duck(64,p)
    tick(p,0)
    check(D.active[p] and D.active[p].vertical,'paired command filtered by HG')
    tick(p,IN_JUMP)
    advance(p,4,0)
    buf={n,n+2};idx=0;rx.bz_diver_duck(64,p)
    advance(p,4,0)
    check(not D.active[p] and p.mode==MOVETYPE_WALK,'replayed crouch signal')
    stop(p)
    local raw=util.TraceHull
    util.TraceHull=function(q)
        local tr=raw(q)
        if tr.HitNormal and tr.HitNormal.z<-.9 then tr.HitNoDraw=true;tr.HitTexture='tools/toolsnodraw' end
        return tr
    end
    p=floorPlayer()
    local q=tap(p)
    check(q and q.vertical and q.drop>60,'unrendered underside of slab')
    advance(p,266,0)
    check(p.falling and not D.active[p],'gravity on release')
    stop(p)
    util.TraceHull=raw
end
storey(12); unsafeFloor('foundation over void')
storey(166,270); unsafeFloor('deep foundation')
storey(16,82); unsafeFloor('low room')
storey(16,160);flat(-48,-34);unsafeFloor('do not skip intermediate cavity')
storey(16,160);boxes[2].sky=true;unsafeFloor('sky under floor')
storey(16,160);boxes[2].texture='tools/toolsnodraw';unsafeFloor('technical floor')
storey(16,160);boxes[2].hi.y=3;unsafeFloor('insufficient footing')
storey(16,160);box(V(-24,4,-140),V(20,18,-65));unsafeFloor('shoulder in wall')
storey(16,160);crate(V(-14,-3,-120),V(5,20,-72));unsafeFloor('crate on descent')
storey(16,160);triggers={{pos=V(-10,0,-45),GetClass=function() return 'trigger_hurt' end}};unsafeFloor('hurt trigger')
for _,mode in ipairs({'axis','air','unconscious','dive','shoot','use','lost ground'}) do
    storey(16,164)
    local p=floorPlayer()
    if mode=='axis' then BZ.Axis.owners[p]={active=true}
    elseif mode=='air' then p.OnGround=no
    elseif mode=='unconscious' then p.organism.needotrub=true end
    tick(p,IN_DUCK);tick(p,0)
    if mode=='lost ground' then p.OnGround=no;tick(p,0);p.OnGround=yes end
    tick(p,IN_DUCK+(mode=='dive' and IN_JUMP or mode=='shoot' and IN_ATTACK or mode=='use' and IN_USE or 0))
    check(not D.active[p] and p.mode==MOVETYPE_WALK,'no descent '..mode)
    BZ.Axis.owners[p]=nil;stop(p)
end
for _,kind in ipairs({'fake','unconscious','death','suppressed','remove','disconnect','axis','lost exit'}) do
    storey(50,340)
    local p=floorPlayer(); local q=tap(p); advance(p,155,0)
    if kind=='fake' then fake(p)
    elseif kind=='unconscious' then run('HG_OnOtrub',p)
    elseif kind=='death' then p.live=false; fake(p);run('PlayerDeath',p)
    elseif kind=='suppressed' then D.Suppress(p)
    elseif kind=='remove' then D.Remove(p)
    elseif kind=='axis' then BZ.Axis.owners[p]={active=true};run('Tick');BZ.Axis.owners[p]=nil
    elseif kind=='disconnect' then run('PlayerDisconnected',p)
    else table.remove(boxes,2);advance(p,390,0) end
    check(not D.active[p] and p.mode==MOVETYPE_WALK and (kind=='disconnect' or p.pos:Distance(q.a)<.3),'clear floor '..kind)
    if D.owners[p] then stop(p) end
end
do
    storey(18,156)
    local p,other=floorPlayer(),floorPlayer()
    check(tap(p) and not tap(other) and D.owners[other].last=='occupied route','overlapping descents')
    stop(p);stop(other)
end
local function street(h)
    room(24)
    return box(V(24,-350,-h-40),V(440,350,-h))
end
for _,h in ipairs({65,170,643,1216,4992}) do
    street(h)
    local p=player();p.pos=V(-21,0,.1)
    D.Apply(p);tick(p)
    warningPacket=packets[#packets]
    check(warningPacket[1]==7 and warningPacket.to==p and math.abs(warningPacket[2]-h)<.4,'warning on approach')
    p.pos=V(-10.1,0,.1)
    local q=start(p)
    check(q.b.z==q.a.z and math.abs(q.ground.z+h)<.4 and math.abs(q.drop-h)<.4,'street depth')
    advance(p,266)
    check(not D.active[p] and p.falling and p.mode==MOVETYPE_WALK and p.vel.z==0
        and p.pos.z==q.a.z and p.warps==0,'free fall, no street warp')
    stop(p)
end
do
    for _,class in ipairs({'func_breakable_surf','func_breakable','func_window','func_physbox',
        'func_physbox_multiplayer','prop_static','prop_dynamic_override','prop_physics_respawnable'}) do
        street(556)
        local b=boxes[2]
        b.lo.z=55; b.hi.z=118; b.contents=CONTENTS_WINDOW
        wallEntity(b,class)
        local p=player()
        local q=start(p)
        check(q.drop>550 and q.barrier==b.ent,'high pane '..class)
        advance(p,266)
        check(p.falling and p.pos.z==q.a.z and p.mode==MOVETYPE_WALK and b.ent.valid,'pass intact '..class)
        stop(p)
    end
    street(630)
    local b=boxes[2]
    b.contents=CONTENTS_WINDOW;b.nodraw=true;b.texture='tools/toolsnodraw'
    box(V(24,-80,-54),V(37,80,-25))
    local p=player()
    local q=start(p)
    check(q.b.x>47 and q.drop>625,'sill in shaft')
    stop(p)
    b=room(2,0)
    b.hi.z=69;b.lo.z=62;b.contents=CONTENTS_GRATE;b.texture='tools/toolsnodraw'
    b.lo.y=3;b.hi.y=5
    passed('high grate without centre ray')
    b=room(6,0)
    b.lo.x=4;b.contents=CONTENTS_GRATE
    box(V(0,-99,0),V(5,99,97)).contents=CONTENTS_PLAYERCLIP
    passed('real mesh enclosed in a thin player clip')
    b=room(15,0)
    b.lo.x=13;b.contents=CONTENTS_WINDOW
    box(V(0,-99,0),V(5,99,97)).contents=CONTENTS_PLAYERCLIP
    rejected('glass too far behind player clip')
    b=room(4,0)
    wallEntity(b,'prop_physics',false,true)
    b.ent.GetPhysicsObject=function() return {valid=true,IsMotionEnabled=yes,IsAsleep=yes} end
    p=player();q=start(p)
    check(run('ShouldCollide',p,b.ent)==false and run('ShouldCollide',player(),b.ent)==nil,'physical barrier pair')
    advance(p,270)
    check(not p.custom and b.ent.valid,'restored physical barrier pair')
    stop(p)
end
street(768).sky=true;rejected('sky street')
street(768).contents=CONTENTS_PLAYERCLIP;rejected('clip street')
street(768).texture='tools/toolsinvisible';rejected('technical street')
street(768);triggers={{pos=V(38,0,-336),GetClass=function() return 'trigger_teleport' end}};rejected('portal in drop')
street(768);box(V(24,-80,-280),V(200,80,-266)).sky=true;rejected('no hunting through sky')
street(768);ents.FindByClass=function(name)
    assert(name=='sky_camera')
    return {{valid=true,TestPVS=function(_,point) return point.z< -500 end}}
end
rejected('isolated 3D sky room')
ents.FindByClass=nil
do
    street(1260)
    local p=player();local q=start(p)
    advance(p,149)
    table.remove(boxes,3)
    advance(p,417,IN_FORWARD)
    check(not D.active[p] and p.pos:Distance(q.a)<.3 and not p.falling,'street removed after admission')
    stop(p)
end
do
    street(843)
    local p=player();local q=start(p)
    advance(p,178)
    run('HG_OnOtrub',p)
    check(not D.active[p] and p.pos:Distance(q.a)<.3,'no free landing on interruption')
    stop(p)
end

-- Load the optional Z-City module in an isolated environment. Drive its
-- real landing callback with sample speeds after DIVER restores movement.
-- This does not simulate Source fall damage or integration of acceleration.
do
    local source=os.getenv('BZ_ZCITY_FULL_ROOT')
    if source then
        local landed,stunned
        local env={
            hook={Add=function(event,id,fn)
                if event=='OnPlayerHitGround' and id=='fallStun' then landed=fn end
            end},
            concommand={Add=noop},IsValid=IsValid,vector_up=Z,
            util={TraceHull=function() return {Entity={IsPlayer=no}} end},
            hg={LightStunPlayer=function(p,duration) stunned={p,duration} end}
        }
        local file=source..'/lua/homigrad/fake/sv_input.lua'
        assert(loadfile(file,'t',env))()
        for _,down in ipairs({true,false}) do
            local p=floorPlayer()
            if down then storey(16,832);assert(tap(p)) else street(832);start(p) end
            advance(p,265,down and 0 or IN_FORWARD)
            check(not D.active[p] and p.falling and p.mode==MOVETYPE_WALK,'normal fall handoff')
            p.IsBerserk=no; stunned=nil
            landed(p,false,false,240);check(not stunned,'native short fall')
            landed(p,false,false,815);check(stunned and stunned[1]==p and stunned[2]==2,'native high fall')
            stop(p)
        end
    end
end

-- Replay the actual owner packet on the client. The observer packet
-- contains a surface point/normal only. Verify disposal and draw bounds.
SERVER=false;CLIENT=true
local me=player()
function me:GetViewOffset() return Z*64 end
function me:GetVelocity() return self.vel end
function LocalPlayer() return me end
GetViewEntity=LocalPlayer
local width,height=1920,1080
function ScrW() return width end
function ScrH() return height end
function EyePos() return V(-135,0,48) end
function EyeAngles() return Angle(0,mv.angle) end
function mt:ToScreen() return {visible=true,x=width/2+self.y*2,y=height/2-self.z*2} end
local function readPacket(packet)
    buf=packet;idx=0;rx[packet.name]()
    assert(idx==#buf,'wire mismatch')
end
local function state(code) readPacket({name='bz_diver_state',code}) end
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a} end
CHAN_VOICE=2;TEXT_ALIGN_CENTER=1;TEXT_ALIGN_LEFT=0;TEXT_ALIGN_RIGHT=2
local function unit(u,v) assert(u>=0 and u<=1.00001 and v>=0 and v<=1.00001,'bad UV') end
local function screen(x,y,w,h)
    assert(x>=0 and y>=0 and w>=0 and h>=0 and x+w<=width and y+h<=height,'HUD bounds')
end
local mat={IsError=no,GetName=function() return 'screen' end}
function Material() return mat end
function CreateMaterial() return mat end
local copies,verts,draws,labels=0,0,0,{}
render={SetMaterial=noop,UpdateScreenEffectTexture=function() copies=copies+1 end,GetScreenEffectTexture=function() return mat end}
MATERIAL_QUADS=7
mesh={Begin=function(mode,n) assert(verts==0 and mode==MATERIAL_QUADS);verts=n*4 end,
    Position=function(pt) assert(isvector(pt)) end,Color=noop,TexCoord=function(_,u,v) unit(u,v) end,
    AdvanceVertex=function() verts=verts-1 end,End=function() assert(verts==0);draws=draws+1 end}
surface={CreateFont=noop,SetMaterial=noop,SetDrawColor=noop,DrawLine=noop,DrawRect=screen,
    DrawPoly=function(quad)
        for _,a in ipairs(quad) do screen(a.x,a.y,0,0);unit(a.u,a.v) end
    end,
    DrawTexturedRectUV=function(x,y,w,h,u,v,u2,v2) screen(x,y,w,h);unit(u,v);unit(u2,v2) end}
draw={RoundedBox=function(_,x,y,w,h) screen(x,y,w,h) end}
BZ.DrawLabel=function(w,text,_,x,y,_,align)
    screen(align==TEXT_ALIGN_RIGHT and x-w or x,y,w,0)
    labels[text]=true
end
local soundCalls={plays=0,stops=0}
BZ.Audio={Play=function(slot,path,gain,loop)
    assert(slot=='diver' and path=='diver/passage.wav' and gain==0 and loop)
    soundCalls.plays=soundCalls.plays+1
end,Volume=function(_,gain) soundCalls.volume=gain end,Stop=function() soundCalls.stops=soundCalls.stops+1 end}
include('bizarre/sh_diver.lua');include('bizarre/cl_diver.lua')
do
    local sent={}
    function me:GetNWBool(k) return k=='BZ.Anomaly.diver_down' end
    net.SendToServer=function() sent[#sent+1]=buf end
    for i,keys in ipairs({IN_DUCK,IN_DUCK,0,IN_DUCK,IN_DUCK,IN_DUCK,0}) do
        mv.number=i;mv.keys=keys
        run('CreateMove',mv);run('CreateMove',mv)
        check(keys==mv.keys,'mutated native duck')
    end
    check(#sent==1 and sent[1].name=='bz_diver_duck' and sent[1][1]==1 and sent[1][2]==4,'client duck pair')
end
D=BZ.Diver
for _,language in ipairs({'en','ru'}) do
    local strings=include('bizarre/locale/'..language..'.lua')
    BZ.L=function(k,...) return string.format(assert(strings[k]),...) end
    for _,res in ipairs({{640,480},{1280,720},{1920,1080},{3440,1440}}) do
        width,height=res[1],res[2]
        run('OnScreenSizeChanged')
        labels={}
        state(1);run('HUDPaint');state(2);run('HUDPaint')
        check(labels[strings['diver.ready']] and labels[strings['diver.blocked']],'hint')
        readPacket(warningPacket)
        run('HUDPaint')
        check(labels[BZ.L('diver.drop',4992)],'street warning '..language)
        readPacket(downPacket)
        local vert=D.active[me]
        check(vert and vert.vertical and vert.dir.z==-1,'descent packet')
        mv.pos=vert.a;mv.keys=0
        run('Move',me,mv)
        check(mv.pos.z<vert.a.z and mv.pos.x==vert.a.x,'descent prediction')
        for i=0,100 do
            me.pos=D.Point(vert,i/100)
            local view={origin=me.pos+Z*64+Z*4}
            run('PostHGCalcView',me,view)
            run('PostPostHGCalcView',me,view)
            assert(view.origin.z>=vert.a.z+1 or view.origin.z<=vert.a.z-vert.far-1,'camera inside floor')
            local n=copies
            run('HUDPaintBackground');run('HUDPaint')
            assert(copies-n<=1)
        end
        local tip=BZ.L('diver.drop',199)..'   /   '..BZ.L('diver.cancel')
        check(labels[tip],'vertical hint '..language)
        labels={}
        state(4);run('HUDPaint')
        check(not labels[tip] and labels[strings['diver.back']],'no warning returning')
        mv.pos=D.Point(vert,.75)
        run('Move',me,mv)
        check(D.Progress(vert,mv.pos)<.75,'vertical prediction reverse')
        state(0)
        readPacket(openPacket)
        local q=D.active[me]
        check(q and math.abs(q.far-q.near-24)<.01)
        local elsewhere=V(333,-100,24)
        mv.pos=elsewhere;mv.keys=IN_FORWARD
        check(not run('Move',me,mv) and mv.pos==elsewhere,'stale segment after relocation')
        mv.pos=q.a;mv.angle=0;mv.keys=IN_FORWARD
        local first=mv.pos
        run('Move',me,mv)
        local predicted=mv.pos
        mv.pos=first
        run('Move',me,mv)
        check(mv.pos:Distance(predicted)<.001,'prediction replay advanced twice')
        mv.pos=D.Point(q,.5);mv.keys=IN_BACK
        run('Move',me,mv)
        check(D.Progress(q,mv.pos)<.5,'client reverse')
        for i=0,100 do
            me.pos=D.Point(q,i/100)
            local view={origin=me.pos+Z*64+Y*6}
            run('PostHGCalcView',me,view)
            assert(view.origin.x<=-4.99 or view.origin.x>=28.99,'camera in wall')
            local copy=copies
            run('HUDPaintBackground')
            assert(copies-copy<=1 and (i~=50 or copies==copy),'screen copies')
            run('HUDPaint')
        end
        me.pos=D.Point(q,.5)
        local sound={Volume=.65,SoundLevel=70}
        run('EntityEmitSound',sound)
        check(sound.Volume==.65 and run('PreDrawViewModel')==true and run('PlayerFootstep',me)==true)
        check(not run('EntityEmitSound',{Channel=CHAN_VOICE,Volume=1,SoundLevel=70}))
        mv.keys=0;run('Move',me,mv);run('HUDPaint')
        state(5);run('HUDPaint')
        state(4);run('HUDPaint')
        check(labels[strings['diver.pause']] and labels[strings['diver.back']] and labels[strings['diver.forward']])
        state(0)
        check(not D.active[me] and not next(hooks.HUDPaint) and not next(hooks.EntityEmitSound or {}) and not next(hooks.PlayerFootstep)
            and not next(hooks.PostHGCalcView) and not next(hooks.PreDrawViewModel),'client release')
    end
end
-- Replay the actual collision message for the owner and the real
-- BZ.Audio adapter against a BASS channel fixture.
readPacket(propPacket)
check(me.custom and run('ShouldCollide',me,propPacket[2])==false,'owner pair message')
readPacket({name='bz_diver_props',0})
check(not me.custom and not next(hooks.ShouldCollide),'owner release')
now=now+.5; run('Think')
check(soundCalls.stops==1 and not next(hooks.Think),'fade cleanup after menu checks')
include('bizarre/cl_audio.lua')
local paths,channel={},nil
sound={PlayFile=function(path,flags,cb)
    assert(path=='sound/bizarre_anomalies/diver/passage.wav' and flags:find('noblock'))
    paths[#paths+1]=path
    channel={valid=true,EnableLooping=function(self,v) self.looping=v end,
        SetVolume=function(self,v) self.gain=v end,Play=function(self) self.started=true end,
        Stop=function(self) self.stopped=true end}
    cb(channel)
end}
readPacket(openPacket)
check(channel.gain==0 and channel.started and channel.looping,'loop started silently')
local function audioFrames(n,key)
    for _=1,n do
        mv.keys=key;mv.pos=me.pos;now=now+1/100
        run('Move',me,mv)
        run('Think')
    end
end
audioFrames(42,IN_FORWARD)
local full=channel.gain
check(full>.3 and full<=.32,'fade in')
audioFrames(20,0)
check(channel.gain<full and channel.gain>.19,'idle volume')
audioFrames(50,IN_BACK)
check(math.abs(channel.gain-full)<.01 and #paths==1,'reverse continues same loop')
state(0);now=now+.2;run('Think')
check(channel.gain>.1 and channel.gain<.21 and not channel.stopped,'fade midway')
readPacket(openPacket)
audioFrames(30,IN_FORWARD)
check(#paths==1 and not channel.stopped,'reentry during fade')
state(0)
now=now+.41;run('Think')
check(channel.stopped and not next(hooks.Think),'end loop')

local marks=0
render.DrawLine=noop
render.DrawWireframeSphere=function() marks=marks+1 end
readPacket(liveDiag)
run('HUDPaint')
run('PostDrawTranslucentRenderables',false,false,false)
check(marks==2 and labels['DIVER DOWN    Опора на выходе  +     move / active'],'active diagnostics display')
readPacket(deniedDiag)
run('HUDPaint')
check(labels['DIVER DOWN    Опора на выходе  −     deny / exit / no floor'],'rejection diagnostics display')
readPacket({name='bz_diver_diag',0})
check(not next(hooks.HUDPaint) and not next(hooks.PostDrawTranslucentRenderables),'debug hooks')
copies=0;draws=0
readPacket(downWave)
run('PostDrawTranslucentRenderables',false,false,false)
check(copies==1 and draws==2,'floor ripple')
now=now+1;run('Think')
copies=0;draws=0
for _=1,9 do readPacket(entryWave) end
run('PostDrawTranslucentRenderables',true,false,false)
check(draws==0,'depth')
run('PostDrawTranslucentRenderables',false,false,false)
check(copies==1 and draws==12,'wave budget')
now=now+1;run('Think')
check(not next(hooks.Think) and not next(hooks.PostDrawTranslucentRenderables),'wave expiry')
readPacket(openPacket);readPacket(entryWave);run('PreCleanupMap')
check(not next(D.active) and not next(hooks.Think) and not next(hooks.HUDPaint),'map cleanup')
local function contract(var,path,needles)
    local root=os.getenv(var)
    if not root then return end
    local f=assert(io.open(root..path));local src=f:read('*a');f:close()
    for _,needle in ipairs(needles) do check(src:find(needle,1,true),path..' missing '..needle) end
end
local z='BZ_ZCITY_FULL_ROOT'
contract(z,'/lua/homigrad/fake/sv_tier_0.lua',{'hook_Run("Ragdoll_Create", ply, ragdoll)','hook_Run("Fake", ply, ragdoll','ply:GetPos() - ply:GetBoneMatrix(0):GetTranslation() + vector_up * 36','hook.Add("DoPlayerDeath", "Fake"'})
contract(z,'/lua/homigrad/organism/tier_1/sv_organism.lua',{'hook.Run("HG_OnOtrub", owner); hook.Run("PlayerDropWeapon", owner)'})
contract(z,'/lua/homigrad/dynamic_anims_util/animations/legkick/sv_legkick.lua',{'hook.Run( "PlayerCanLegAttack", self ) == false','self.InLegKick = CurTime()'})
contract(z,'/lua/homigrad/movement/sh_inertia.lua',{'if (ply:GetMoveType() == MOVETYPE_NOCLIP) then','mv:SetMaxSpeed(inertia_len)','cmd:KeyDown(IN_JUMP)'})
contract(z,'/lua/homigrad/fake/sv_input.lua',{'hook.Add("OnPlayerHitGround","fallStun"','if speed > 600 then'})
contract(z,'/lua/homigrad/organism/tier_1/sv_input.lua',{'DMG_CRUSH + DMG_FALL'})
contract(z,'/lua/homigrad/cl_camera.lua',{'hook_Run("PostHGCalcView", ply, view)','hook_Run("PostPostHGCalcView", ply, view)'})
contract(z,'/lua/weapons/homigrad_base/sh_bullet.lua',{'bullet.Attacker = owner','bullet.Inflictor = self'})
contract(z,'/lua/homigrad/phys_bullets/sh_plugin.lua',{'PLUGIN:RunHook("BulletPostSetup", bullet)','PLUGIN:RunHook("BulletThink", self) == false','function PLUGIN.Class_Bullet:Remove()'})
contract('BZ_WFA_ROOT','/weapons/weapon_aa12.lua',{'SWEP.Base = "homigrad_base"'})
print(('DIVER DOWN: %d checks, %d synthetic traces. No Source server.'):format(count,probes))
