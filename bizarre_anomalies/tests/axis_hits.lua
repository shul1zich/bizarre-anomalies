-- Real BZR combat adapter. Simulated Source vectors, traces, bones and calls.
-- BZ_ZCITY_FULL_ROOT optionally runs the installed Z-City Lua query blocks.
if os.getenv('BZ_FORM_I_ONLY') then return end
SERVER=true;CLIENT=false;BZ={}
local n,t=0,0
local function check(x,msg) n=n+1;assert(x,msg or debug.traceback()) end
local function yes() return true end
local function no() return false end
local function noop() end
local function step() t=t+1 end
function CurTime() return t/66 end
function GetConVar() return nil end
function IsValid(x) return type(x)=='table' and x.valid end
function isfunction(x) return type(x)=='function' end
function istable(x) return type(x)=='table' end
function ErrorNoHalt(e) error(e) end
math.Clamp=function(x,l,h) return math.max(l,math.min(x,h)) end
table.Copy=function(q) local copy={};for k,v in pairs(q) do copy[k]=v end;return copy end
table.IsEmpty=function(q) return not next(q) end
bit={band=function(a,b) return a&b end,bor=function(...) local x=0;for _,v in ipairs({...}) do x=x|v end;return x end}
DMG_BULLET,DMG_BUCKSHOT,DMG_SLASH,DMG_CLUB,DMG_BLAST=1,2,4,8,16
MASK_SHOT,CONTENTS_HITBOX,CONTENTS_MONSTER,MAT_FLESH=3,1,2,70
engine={TickInterval=function() return 1/66 end,TickCount=function() return t end}
local V={}
V.__index=function(v,k)
    if k==1 then return v.x elseif k==2 then return v.y elseif k==3 then return v.z end
    return V[k]
end
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__unm(a) return Vector(-a.x,-a.y,-a.z) end
function V.__mul(a,n) if type(a)=='number' then a,n=n,a end;return Vector(a.x*n,a.y*n,a.z*n) end
function V:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function V:Cross(v) return Vector(self.y*v.z-self.z*v.y,self.z*v.x-self.x*v.z,self.x*v.y-self.y*v.x) end
function V:LengthSqr() return self:Dot(self) end
function V:Length() return math.sqrt(self:LengthSqr()) end
function V:GetNormalized() return self*(1/math.max(self:Length(),1e-10)) end
function V:DistToSqr(b) return (self-b):LengthSqr() end
function V:Distance(b) return (self-b):Length() end
function V:Set(b) self.x,self.y,self.z=b.x,b.y,b.z end
function V:Normalize() self:Set(self:GetNormalized()) end
function V:Add(b) self:Set(self+b) end
function V:Mul(n) self:Set(self*n) end
function V:Sub(b) self:Set(self-b) end
function V:Div(d) self:Set(self*(1/d)) end
local X,Y,Z=Vector(1),Vector(0,1),Vector(0,0,1)
vector_up,vector_origin=Z,Vector()
local function axes(f,u)
    local right=f:Cross(u):GetNormalized()
    return {Forward=function() return f end,Up=function() return right:Cross(f) end,Right=function() return right end,y=0}
end
function V:AngleEx(u) return axes(self,u) end
function Angle() return axes(X,Z) end
angle_zero=Angle()
local function rotate(v,a) return a:Forward()*v.x-a:Right()*v.y+a:Up()*v.z end
local function inverse(v,a) return Vector(v:Dot(a:Forward()),-v:Dot(a:Right()),v:Dot(a:Up())) end
function V:Rotate(a) self:Set(rotate(self,a)) end
function LocalToWorld(v,a,o,b) return o+rotate(v,b),axes(rotate(a:Forward(),b),rotate(a:Up(),b)) end
function WorldToLocal(v,a,o,b) return inverse(v-o,b),axes(inverse(a:Forward(),b),inverse(a:Up(),b)) end
local events,commands={},{}
hook={GetTable=function() return events end,Add=function(k,id,f) events[k]=events[k] or {};events[k][id]=f end,
    Remove=function(k,id) if events[k] then events[k][id]=nil end end,Run=noop}
timer={Create=noop,Exists=no,Remove=noop}
net={WriteUInt=noop,WriteVector=noop,WriteAngle=noop,WriteBool=noop,Start=noop,Send=noop}
concommand={Add=function(k,f) commands[k]=f end}
function include() end
dofile('lua/bizarre/sh_axis.lua')
local A=BZ.Axis
local actor={valid=true,IsAdmin=yes,PrintMessage=noop}
local p={valid=true,pos=Vector(90,88,7),organism={},InVehicle=no,Alive=yes,EyeAngles=Angle,GetAngles=Angle,UserID=function() return 42 end}
local base={Z*66,Z*49,Z*35,Z*50+Y*15,Z*50-Y*15,Z*15+Y*6,Z*15-Y*6}
local bones={['ValveBiped.Bip01_Head1']=1,['ValveBiped.Bip01_Pelvis']=3,
    ['ValveBiped.Bip01_L_Foot']=6,['ValveBiped.Bip01_R_Foot']=7}
for i=1,7 do bones['test'..i]=i end
function p:LookupBone(k) return bones[k] end
function p:GetBoneMatrix(b)
    local ang=self.raw or angle_zero
    return {GetTranslation=function() return self.pos+rotate(base[b],ang) end,GetAngles=function() return ang end}
end
function p:GetPos() return self.pos*1 end
function p:GetModel() return 'dummy' end
function p:GetHitBoxCount() return 7 end
function p:GetHitBoxBone(i) return i+1 end
function p:GetHitBoxHitGroup(i) return i+1 end
function p:GetBoneName(i) return 'test'..i end
function p:GetHitBoxBounds() return Vector(-4,-3,-5),Vector(4,3,5) end
function p:TranslateBoneToPhysBone(i) return i+7 end
function p:OBBCenter() return Z*36 end
function BZ.Body(who) return who.FakeRagdoll or who end
local rawBlock,barrier,called,obstacle
local function ignore(q,e)
    if type(q.filter)=='function' then return not q.filter(e) end
    if q.filter==e then return true end
    if type(q.filter)=='table' then for _,ent in ipairs(q.filter) do if ent==e then return true end end end
end
local world={}
local function source(q)
    called=(called or 0)+1
    local f,ent=1,nil
    if barrier then f=barrier;ent=obstacle or world end
    if rawBlock and not ignore(q,p) and rawBlock<f then f=rawBlock;ent=p end
    return {Entity=ent,Hit=ent~=nil,Fraction=f,StartPos=q.start,HitPos=q.start+(q.endpos-q.start)*f,HitGroup=3}
end
util={TraceLine=source,TraceHull=source,QuickTrace=source,AddNetworkString=noop,GetSurfaceIndex=function() return 17 end}
function util.IntersectRayWithOBB(start,delta,o,a,lo,hi)
    local v,d=inverse(start-o,a),inverse(delta,a)
    local near,far=0,1
    for i=1,3 do
        if math.abs(d[i])<1e-8 then
            if v[i]<lo[i] or v[i]>hi[i] then return end
        else
            local x,y=(lo[i]-v[i])/d[i],(hi[i]-v[i])/d[i]
            near=math.max(near,math.min(x,y));far=math.min(far,math.max(x,y))
        end
    end
    if near<=far then return start+delta*near,-delta:GetNormalized(),near end
end
local class,meta={},{}
function FindMetaTable() return meta end
local weapon={valid=true,GetOwner=function() return actor end,GetClass=function() return 'test_wfa_knife' end}
function weapon:GetTable() return self end
function weapon:Attack(q)
    if q.fault then error('expected callback error') end
    return util.TraceLine(q)
end
local fists={valid=true,GetOwner=weapon.GetOwner,GetTable=weapon.GetTable,
    GetClass=function() return 'weapon_hands_sh' end}
function fists:AttackFront(q) return util.TraceHull(q) end
local nativeFist=fists.AttackFront
weapons={IsBasedOn=yes}
function actor:GetActiveWeapon() return weapon end
player={GetAll=function() return {actor} end}
local hits,bone,orgHit,amount,blast=0,nil,nil,0,nil
local organs={}
for i=1,7 do organs['test'..i]={{'organ'..i,0,vector_origin,angle_zero,Vector(2,2,2)}} end
hg={PhysBullet={Class_Bullet=class},organism={},amputeetable={test4='larm'}}
function hg.organism.ShootMatrix(e)
    local dst={}
    for i=1,7 do
        local m=e:GetBoneMatrix(i)
        dst[i]={m:GetTranslation(),m:GetAngles(),Vector(-2,-2,-2),Vector(2,2,2),m:GetTranslation(),'test'..i,1}
    end
    return dst,e:GetPos()+e:OBBCenter(),64
end
local driver=os.getenv('BZ_ZCITY_FULL_ROOT')
local lastWound
local function addWound(e,tr,phys,d,at,bleed,input,output)
    local m=e:GetBoneMatrix(phys-7)
    lastWound=WorldToLocal(input[1],angle_zero,m:GetTranslation(),m:GetAngles())
end
hg.organism.AddWound=addWound
local function clinical(e,d)
    hits=hits+1
    amount=d:GetDamage()
    local items,c,r=hg.organism.ShootMatrix(e,organs)
    if d:IsDamageType(DMG_BLAST) then
        for _,box in ipairs(items) do if box[6]=='test1' then blast=box[1] end end
        if hg.organism.BlastTrace then hg.organism.BlastTrace(d.pos,1,100,items,organs,function() return 0 end) end
        return
    end
    local tr=util.QuickTrace(d.pos,X*100)
    bone=tr.PhysicsBone
    local entry={d.pos};hg.organism.AddWound(e,tr,bone,d,d.pos,4,entry,{})
    check(entry[1]==d.pos,'wound modified public impact point')
    local function record(b) orgHit=b[6] end
    if hg.organism.Trace then
        hg.organism.Trace(d.pos,X*40,1,0,items,c,r,organs,false,record)
    else
        for _,box in ipairs(items) do
            if util.IntersectRayWithOBB(d.pos-X*10,X*80,box[1],box[2],box[3],box[4]) then record(box) end
        end
    end
end
hook.Add('EntityTakeDamage','homigrad-damage',clinical)
dofile('lua/bizarre/sv_damage.lua')
-- Use the shared kick guard, including windup and teardown.
BZ.Evade={};BZ.EvadeConfig={SoundMono='-',SoundMaster='-'}
resource={AddFile=noop};net.Receive=noop
p.IsPlayer=yes
BZ.PlayerOfBody=function(e) if e==p then return p end end
dofile('lua/bizarre/sv_evade.lua')
local function kickEnabled() return events.CalcMainActivity and events.CalcMainActivity['BZ.Evade.Kick'] end
-- INVERSE identifies the current physical projectile from the Think frame.
local identify
do
    local f=assert(io.open('lua/bizarre/inverse/sv_hits.lua'))
    local src=f:read('*a');f:close()
    identify=assert(load(src:match('(local function flying.-\nend)')..' return flying'))()
end
local seenProjectile
local dm={}
function DamageInfo() return setmetatable({},{__index=dm}) end
function dm:SetDamage(n) self.power=n end
function dm:GetDamage() return self.power end
function dm:SetDamageType(n) self.kind=n end
function dm:IsDamageType(m) return self.kind&m~=0 end
function dm:SetDamagePosition(pos) self.pos=pos end
function dm:GetDamagePosition() return self.pos end
function dm:SetAttacker(e) self.actor=e end
function dm:GetAttacker() return self.actor end
dm.SetDamageForce=noop;dm.SetInflictor=noop
function p:DispatchTraceAttack(d,tr,dir)
    seenProjectile=identify(self,d:GetAttacker())
    events.EntityTakeDamage['homigrad-damage'](self,d)
end
local function fire(tr,kind)
    if tr.Entity~=p then return end
    local d=DamageInfo()
    d:SetDamagePosition(tr.HitPos);d:SetDamage(31);d:SetDamageType(kind or DMG_BULLET);d:SetAttacker(actor)
    p:DispatchTraceAttack(d,tr,X)
end
local function pellet(i,vNewSrc,vEnd,Filter,iMask)
    local q={start=vNewSrc,endpos=vEnd,filter=Filter,mask=iMask,mins=-X-Y-Z,maxs=X+Y+Z}
    return i%2==0 and util.TraceHull(q) or util.TraceLine(q)
end
function meta:FireLuaBullets(info)
    for i=1,info.Num do fire(pellet(i,info.Src,info.End,info.Filter,info.Mask),DMG_BUCKSHOT) end
end
function class:Think()
    local q={start=self.Pos,endpos=self.Pos+self.Vel,filter=self.TraceFilter,mask=self.TraceMask}
    q.mins,q.maxs=self.SizeMins,self.SizeMaxs
    local hit=self.Size>0 and util.TraceHull(q) or util.TraceLine(q)
    if not self.PenetratingMaterial then fire(hit) end
    return hit
end
if driver then
    local function read(f)
        local file=assert(io.open(driver..'/lua/homigrad/'..f..'.lua'))
        local text=file:read('*a');file:close()
        return text:gsub('/%*.-%*/',''):gsub('//[^\n]*',''):gsub('!=','~='):gsub('!','not ')
    end
    local function slice(text,a,b)
        local i=assert(text:find(a,1,true),a)
        return text:sub(i,assert(text:find(b,i,true),b)-1)
    end
    local function glua(lua) return assert(load(lua,'Z-City','t',_G))() end
    local matrix=slice(read('organism/tier_0/sh_hitboxorgans'),'hg.organism =','local util_IntersectRayWithOBB')
    glua(matrix:gsub('continue','error("unexpected missing bone")'))
    local trace=read('organism/tier_0/sv_hitboxorgans'):gsub('continue','goto skipbox')
    trace=trace:gsub('\n\t\tend%s+frac = math.max','\n ::skipbox::\n end\n frac = math.max',1)
    glua(trace)
    local physics=read('phys_bullets/sh_plugin')
    local query=slice(physics,'local hull_trace = {}\n\t\t\tlocal move_vector','trace_hit = trace.Hit')
    local dispatch=slice(physics,'if(SERVER and IsValid(trace.Entity))then','if(trace_hit)then')
    class.Think=glua('return function(self) local interval=1; local vel_vector=self.Vel; local dir=vel_vector:GetNormalized(); local len_before=self.StartLen; '..query..' if self.PenetratingMaterial then return trace end '..dispatch..' return trace end')
    local pellets=slice(read('sh_luabullets'),'local tr = bHullTrace and iShot % 2 == 0','local tries = 50')
    pellet=glua('return function(iShot,vNewSrc,vEnd,Filter,iMask) local bHullTrace=true;local vFireBulletMin,vFireBulletMax=Vector(-1,-1,-1),Vector(1,1,1); '..pellets..' return tr end')
    print('Z-City physical query and damage dispatch, pellet queries, ShootMatrix, Trace and BlastTrace loaded')
end
if os.getenv('BZ_WFA_ROOT') then
    for _,name in ipairs({'ptrs','ak12','ak102'}) do
        local f=assert(io.open(os.getenv('BZ_WFA_ROOT')..'/weapons/weapon_'..name..'.lua'))
        local text=f:read('*a'); f:close()
        check(text:find('SWEP.Base = "homigrad_base"',1,true) and not text:find('function SWEP:FireLuaBullets',1,true))
    end
end
local originalThink,originalLua,originalAttack,originalMatrix=class.Think,meta.FireLuaBullets,weapon.Attack,hg.organism.ShootMatrix
dofile('lua/bizarre/axis/sv_hitboxes.lua')
dofile('lua/bizarre/axis/sv_hit_debug.lua')
dofile('lua/bizarre/axis/sv_ballistics.lua')
local H=A.Hits
local s={p=p,up=Z,active=true}
A.owners[p]=s
local function aim(g,offset)
    local v=p.pos+rotate(base[g],axes(X,s.up))+(offset or vector_origin)
    return {start=v-X*100,endpos=v+X*100,mask=MASK_SHOT,filter={actor}}
end
local function physical(q,penetrating)
    local shot={HG_IsBullet=true,Shooter=actor,TraceMask=q.mask,TraceFilter=q.filter,Pos=q.start,Vel=q.endpos-q.start,
        Force=1,ForceMul=1,AmmoForce=1,Size=q.size or 0,SizeMins=q.mins,SizeMaxs=q.maxs,Damage=31,StartLen=800,Die=function(b) b.dead=true end,PenetratingMaterial=penetrating}
    local tr=class.Think(shot)
    if driver and shot.dead then check(shot.AttackedEnts[p] and seenProjectile==shot,'INVERSE lost physical projectile') end
    return tr
end
local function orient(deg,aligned)
    step()
    s.up=A.Rotate(Z,-X,math.rad(deg))
    s.modelAngle=axes(X,s.up)
    p.raw=aligned and s.modelAngle or angle_zero
    H.Track(s)
end
orient(0)
check(not H.live and meta.FireLuaBullets==originalLua,'floor left native')
-- Native floor registration, including the initial hit location.
rawBlock=.48
local floor=aim(1)
local tr=source(floor)
check(class.Think==originalThink and tr.Entity==p and tr.Fraction==.48)
rawBlock=nil
for _,mode in ipairs({false,true}) do
    for _,deg in ipairs({45,90,180,270,315}) do
        orient(deg,mode)
        check(H.live and kickEnabled() and events.PlayerSwitchWeapon)
        for g=1,7 do
            local q=aim(g)
            local before=hits
            orgHit,bone=nil,nil
            physical(q)
            check(hits==before+1 and amount==31,'one shot '..deg..'/'..g)
            check(bone==g+7 and orgHit=='test'..g,'organ '..deg..'/'..g..' got '..tostring(orgHit))
            check(hg.organism.ShootMatrix==originalMatrix and util.QuickTrace==source and hg.organism.AddWound==addWound)
            check(lastWound:DistToSqr(-X*4)<.00001,'bone-local wound offset')
        end
    end
end
orient(180)
local q=aim(1)
local saved=hits
barrier=.2
physical(q)
check(hits==saved,'wall before head')
barrier=nil
q.filter={p,actor};physical(q);check(hits==saved,'ignore target')
q.filter=function(e) return e~=p end;physical(q);check(hits==saved,'function filter')
q.filter={actor};physical(q,true);check(hits==saved,'reverse penetration')
rawBlock=.15
local empty={start=p.pos+Z*65-X*100,endpos=p.pos+Z*65+X*100,mask=MASK_SHOT,filter={actor}}
check(not physical(empty).Hit and hits==saved,'phantom upright body')
barrier=.8;check(physical(empty).Entity==world and hits==saved,'occulted wall preserved')
barrier=.31;physical(q);check(hits==saved,'false vertical hit cannot erase cover')
barrier=nil;rawBlock=nil
meta.FireLuaBullets(weapon,{Attacker=actor,Filter={actor},Src=q.start,End=q.endpos,Mask=q.mask,Num=8})
check(hits==saved+8 and bone==8,'one dispatch per pellet')
q.mins=Vector(-.15,-.15,-.15);q.maxs=-q.mins
local trace=weapon:Attack(q)
check(trace.Entity==p and trace.HitGroup==1)
fire(trace,DMG_SLASH);check(bone==8 and hits==saved+9)
-- Scope restores both util functions even on an exception. No second attack.
local ok=pcall(weapon.Attack,weapon,{fault=true})
check(not ok and util.TraceLine==source and util.TraceHull==source)
local blastDamage=DamageInfo()
blastDamage:SetDamage(120);blastDamage:SetDamageType(DMG_BLAST);blastDamage:SetDamagePosition(p.pos+X*9)
events.EntityTakeDamage['homigrad-damage'](p,blastDamage)
check(blast:DistToSqr(p.pos-Z*66)<.0001 and amount==120,'blast organs')
local big=Vector(5,5,5)
local edge=aim(1,Y*6)
check(not physical(edge).Hit,'clean miss outside the head')
edge.size=1;edge.mins=-big;edge.maxs=big
local beforeEdge=hits;physical(edge)
check(hits==beforeEdge+1 and bone==8,'wide physical trace at edge')
edge.mask=4;check(not physical(edge).Hit,'world-only mask skipped')
edge.mask=MASK_SHOT
barrier=.3
check(physical(edge).Entity==world,'wide shot blocked by cover')
barrier=nil
events.WeaponEquip['BZ.Axis.Combat'](fists,actor)
local punch=aim(2)
punch.filter={actor,actor};punch.mins=-big;punch.maxs=big
punch.start=punch.start+X*62;punch.endpos=punch.start+X*55
local punched=fists:AttackFront(punch)
check(punched.Entity==p and punched.HitGroup==2,'fists')
fire(punched,DMG_CLUB)
check(bone==9,'native club contact')
actor.GetNWString=function() return 'kick_pistol_base' end
local function leg()
    local tr=util.TraceHull(punch)
    fire(tr,DMG_CLUB)
end
actor.CustomAnimCallbacks={[.33]=leg}
kickEnabled()(actor)
local beforeKick=hits
actor.CustomAnimCallbacks[.33](actor)
check(hits==beforeKick+1 and bone==9 and util.TraceHull==source,'shared kick path')
barrier=.2;actor.CustomAnimCallbacks[.33](actor);barrier=nil
check(hits==beforeKick+1,'kick stopped by obstacle')
-- Two owners on one ray. A third, ordinary entity must also win at shorter range.
local p2=setmetatable({pos=p.pos-X*23,organism={}},{__index=p})
local s2={p=p2,active=true,up=s.up,modelAngle=s.modelAngle}
A.owners[p2]=s2;H.Track(s2)
local pair=aim(3)
check(H.Trace(source,pair,false,actor).Entity==p2,'nearest owner')
barrier=.18; obstacle={valid=true}
check(H.Trace(source,pair,false,actor).Entity==obstacle,'ordinary player in front')
barrier=nil;obstacle=nil
pair.filter={p2,actor}
check(H.Trace(source,pair,false,actor).Entity==p,'filtered owner')
s2.active=false;H.Track(s2);A.owners[p2]=nil;check(H.live and not H.targets[p2])
q=aim(4)
p.organism.larmamputated=true;step()
check(not physical(q).Hit,'amputated limb')
p.organism.larmamputated=nil
p.FakeRagdoll={valid=true}
H.Track(s);check(not H.live and not kickEnabled() and meta.FireLuaBullets==originalLua)
check(actor.CustomAnimCallbacks[.33]==leg)
check(fists.AttackFront==nativeFist and class.Think==originalThink and weapon.Attack==originalAttack and events.EntityTakeDamage['homigrad-damage']==clinical)
p.FakeRagdoll=nil
-- Full lap, changing origin (including airborne positions), both skeleton conventions.
local original=p.pos
for i=1,119 do
    p.pos=original+X*(i*2)+Z*(math.sin(i/120*math.pi)*30)
    orient(i*3,i%2==0)
    local count=hits
    physical(aim(1))
    check(hits==count+1 and bone==8,'loop '..i)
end
-- A real eased BZR corner and a free turn during a jump, including airborne translation.
for _,free in ipairs({false,true}) do
    s.turn=A.Turn(Z,Y,X,CurTime(),195)
    s.turn.free=free
    for i=1,16 do
        step()
        p.pos=original+X*(2*i)+Z*(free and i*(20-i)*.3 or 0)
        s.up=A.Up(s,CurTime())
        s.modelAngle=axes(X,s.up)
        H.Track(s)
        local before=hits
        physical(aim(6))
        check(hits==before+1 and bone==13,'corner/jump '..i)
    end
    s.turn=nil
end
-- Source has already rewound the origin. Choose the matching older frame.
p.pos=original;orient(90)
local past=aim(1)
p.pos=original+X*4;orient(115)
p.pos=original
check(H.Boxes(s).up:Dot(Y)>.9999,'lag compensated normal')
physical(past);check(bone==8)
-- Server and client packet contract, admin scoping, shapes, hit label and expiry.
do
    local admin=actor
    local receivers,packet,name={},{}
    local function write(v) packet[#packet+1]=v end
    local function read() return table.remove(packet,1) end
    net.WriteUInt,net.WriteBool,net.WriteVector,net.WriteAngle=write,write,write,write
    net.ReadUInt,net.ReadBool,net.ReadVector,net.ReadAngle=read,read,read,read
    function net.Receive(k,f) receivers[k]=f end
    function net.Start(k) name=k end
    function net.Send(viewers)
        check(#viewers==1 and viewers[1]==admin)
        receivers[name]()
        check(#packet==0)
    end
    local now,boxes,lines,dots,label=0,0,0,0
    function RealTime() return now end
    function Color(r,g,b) return {r,g,b} end
    function BZ.L(key) return key end
    function V:ToScreen() return {x=1,y=12,visible=true} end
    function Player(id) if id==42 then return p end end
    render={DrawWireframeBox=function() boxes=boxes+1 end,DrawLine=function() lines=lines+1 end,
        DrawWireframeSphere=function() dots=dots+1 end}
    draw={SimpleTextOutlined=function(text) label=text end}
    dofile('lua/bizarre/axis/cl_hit_debug.lua')
    local id='BZ.Axis.HitDebug'
    commands.bz_axis_hitbox_debug({valid=true,IsAdmin=no},nil,{'1'})
    check(not H.Watching(p),'debug is admin only')
    commands.bz_axis_hitbox_debug(admin,nil,{'1','42'})
    orient(180);events.Tick[id]()
    check(H.Watching(p))
    physical(aim(1))
    events.PostDrawTranslucentRenderables[id](false,false)
    events.HUDPaint[id]()
    check(boxes==14 and lines==1 and dots==3 and label=='axis.head','pair, ray, raw endpoint, contact and native receipt')
    commands.bz_axis_hitbox_debug(admin,nil,{'0'})
    check(not H.Watching(p) and not events.Tick[id])
    now=now+1.5;events.PostDrawTranslucentRenderables[id](false,false)
    check(not events.PostDrawTranslucentRenderables[id] and not events.HUDPaint[id])
end
s.active=false;H.Track(s)
check(not H.live and not next(H.targets) and class.Think==originalThink)
check(util.TraceLine==source and util.TraceHull==source)
-- Simulate the HG hand transform, then compose the model and local
-- barrel. A remote eye has no replicated roll. Don't inject shot data.
do
    function math.AngleDifference(a,b) return (a-b+180)%360-180 end
    local function orientation(f,up,r)
        local m=axes(f,up)
        m.r,m.p,m.Normalize=r or 0,0,noop
        return m
    end
    function V:Angle() return orientation(self,Z) end
    function V:AngleEx(u) return orientation(self,u) end
    function Angle(pitch,yaw,roll)
        local f=A.Rotate(X,Z,math.rad(yaw or 0))
        f=A.Rotate(f,f:Cross(Z),-math.rad(pitch or 0))
        local up=A.Rotate(f:Cross(Z):Cross(f):GetNormalized(),f,math.rad(roll or 0))
        return orientation(f,up,roll)
    end
    dofile('lua/bizarre/axis/sh_body.lua')
    dofile('lua/bizarre/axis/sh_weapon.lua')
    local shooter={valid=true,InVehicle=no,GetPos=function() return Vector(9,8,7) end}
    local state={p=shooter,active=true,eye=Z*64,lowEye=Z*28}
    A.owners[shooter]=state
    local weapon={valid=true,ishgweapon=true,GetOwner=function() return shooter end}
    function weapon:GetTable() return self end
    function shooter:GetActiveWeapon() return self.gun end
    function shooter:EyeAngles() return self.eyes end
    function shooter:GetAimVector() return self.eyes:Forward() end
    shooter.gun=weapon
    local calls=0
    local function original(w,who)
        calls=calls+1
        local f=who:GetAimVector()
        local roll=90+who.eyes.r
        w.fuckingfuckpos=who:GetPos()+state.up*64-f:Angle():Up()
        w.fuckingfuckangle=orientation(f,A.Rotate(f:Angle():Up(),f,math.rad(roll)),roll)
        return LocalToWorld(w.hand,w.kick,w.fuckingfuckpos,w.fuckingfuckangle)
    end
    weapon.PosAngChanges=original
    local total=0
    for _,tilt in ipairs({0,22.5,45,68,90,120,135,174,180}) do
        local rad=math.rad(tilt)
        state.up=A.Rotate(Z,X,rad)
        for _,ads in ipairs({true,false}) do
            for _,remote in ipairs({true,false}) do
                local pitch=math.rad(ads and 12 or -20)
                local dir=X*math.cos(pitch)+state.up*math.sin(pitch)
                shooter.eyes=orientation(dir,state.up,remote and 0 or tilt)
                weapon.hand=ads and Vector(10,-1,0) or Vector(9,-6,4)
                weapon.kick=Angle(-3,2,1)
                A.BindGun(state);A.BindGun(state)
                local point,angles=weapon:PosAngChanges(shooter)
                local muzzle=Vector(24,0,0)
                local actual,shot=LocalToWorld(muzzle,angle_zero,point,angles)
                local camera=orientation(dir,state.up)
                local ref=orientation(dir,A.Rotate(camera:Up(),dir,math.pi/2))
                local hand,aim=LocalToWorld(weapon.hand,weapon.kick,
                    shooter:GetPos()+state.up*64-camera:Up(),ref)
                local expected,ray=LocalToWorld(muzzle,angle_zero,hand,aim)
                check(actual:Distance(expected)<.00001,'barrel displacement '..tilt)
                check(shot:Forward():Dot(ray:Forward())>.999999,'rotated barrel '..tilt)
                check(shot:Forward():Dot(dir)<.9999,'keep off-axis recoil')
                total=total+1
            end
        end
    end
    check(total==calls,'exactly one native transform per pose')
    shooter.gun=nil;A.BindGun(state)
    check(weapon.PosAngChanges==original and not state.gunLink,'weapon switch')
    shooter.gun=weapon;A.BindGun(state);A.ReleaseGun(state)
    check(weapon.PosAngChanges==original and not state.gunLink,'ability removal')
    A.owners[shooter]=nil
end
print('OFF AXIS combat',n,'checks with synthetic player models, world and trace transport')
