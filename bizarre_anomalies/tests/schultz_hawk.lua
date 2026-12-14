-- Real client sampling and rendering callbacks, scripted GMod visibility and
-- optional native Z-City GetTrace and predicted Deploy methods.
SERVER=false; CLIENT=true; BZ={}; SWEP={}; MASK_SHOT=1; MASK_VISIBLE=2
local now=1
function CurTime() return now end
SysTime=CurTime
local function no() return false end
local function yes() return true end
function IsValid(x) return type(x)=='table' and x.valid~=false end
local V={}
V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V.__mul(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V:Dot(v) return self.x*v.x+self.y*v.y+self.z*v.z end
function V:DistToSqr(v) local d=self-v; return d:Dot(d) end
function V:Forward() return self end
function Angle() return Vector(1,0,0) end
function isvector(v) return getmetatable(v)==V end
isangle=isvector
function LerpVector(k,a,b) return a+(b-a)*k end
function LocalToWorld(pos,_,origin,ang) return origin+pos,ang end
function math.Clamp(n,a,b) return math.max(a,math.min(b,n)) end
function Color(r,g,b,a) return {r,g,b,a} end
local events,draws,players={},{},{}
hook={Add=function(k,_,fn) events[k]=fn end,Remove=function(k) events[k]=nil end}
function CreateMaterial(_,_,m) assert(m['$ignorez']=='0'); return {} end
render={SetMaterial=function() end,DrawBeam=function(src,dst,width,_,_,col)
    assert(width<2)
    draws[#draws+1]={src=src,dst=dst,col=col}
end}
local rays,cover,hit,wall,solid=0,false,nil,100,false
local serverRead,clientRead,request,reply,wire
local function read() return table.remove(wire,1) end
local function write(v) wire[#wire+1]=v end
net={
    Receive=function(name,fn)
        assert(name=='bz_schultz_hawk')
        if SERVER then serverRead=fn else clientRead=fn end
    end,
    Start=function(name,unreliable) assert(name=='bz_schultz_hawk' and unreliable); wire={} end,
    WriteUInt=write,WriteBool=write,WriteFloat=write,WriteVector=write,
    ReadUInt=read,ReadBool=read,ReadFloat=read,ReadVector=read,
    SendToServer=function() request=wire end,
    Send=function(p) assert(p==players[1]); reply=wire end
}
local normal=Vector(0,-1,0)
util={TraceLine=function(tr)
    rays=rays+1
    if tr.start.x==0 then
        assert(SERVER and tr.mask==MASK_VISIBLE,'local ray never tests actor/muzzle visibility')
        if cover=='slit' then return {Hit=math.abs(tr.endpos.y-2420)>25} end
        return {Hit=cover==true or cover=='door' and (tr.endpos.y<38 or tr.endpos.y>65)}
    end
    assert(tr.mask==MASK_SHOT)
    assert(tr.endpos.y==8002 and tr.endpos.x==tr.start.x,'gun pose, not camera')
    assert(tr.filter[1]~=players[1],'the owner can intercept a beam')
    return {Hit=true,StartSolid=solid,HitPos=Vector(tr.start.x,wall,0),Entity=hit,HitNormal=normal}
end}
local fixture=os.getenv('BZ_ZCITY_FIXTURE')
if fixture then dofile(fixture) end
local unknown=false
player={GetAll=function() return unknown and {players[1]} or players end,GetCount=function() return #players end}
game={MaxPlayers=function() return #players end}
function Entity(id) if SERVER or not unknown or id==1 then return players[id] end end
local function actor(x)
    local slot=#players+1
    local p={IsPlayer=yes,EntIndex=function() return slot end,pos=Vector(x,0,0),Alive=yes,IsDormant=no,GetNoDraw=no,GetMaterial=no,IsNPC=no,
        GetPos=function(self) return self.pos end,GetAimVector=function() return Vector(1,0,0) end,
        EyePos=function(self) return self.pos end,WorldSpaceCenter=function(self) return self.pos end,
        GetActiveWeapon=function(self) return self.weapon end}
    local model={GetPos=function() return p.pos end,GetAngles=Angle}
    p.organism={owner=p,alive=true}
    p.weapon={IsDormant=no,WorldModel_Transform=function(w) return w.desiredPos,w.desiredAng end,GetClass=function() return 'test' end,ishgwep=true,GetOwner=function() return p end,
        desiredPos=p.pos,desiredAng=Vector(0,1,0),LocalMuzzlePos=Vector(0,2,0),LocalMuzzleAng=Angle(),
        GetWeaponEntity=function() return model end,ShouldUseFakeModel=no,
        GetTrace=BZNativeTrace or function(self,cache,_,_,skip)
            assert(cache and skip)
            return self.desiredPos+self.LocalMuzzlePos,self.desiredAng
        end}
    players[#players+1]=p
    return p
end
local me,q=actor(0),actor(20)
function LocalPlayer() return me end
GetViewEntity=LocalPlayer
BZ.Body=function(p) return p end
BZ.Erasure={IsActive=no}
dofile('lua/bizarre/sh_schultz.lua')
dofile('lua/bizarre/cl_schultz_hawk.lua')
local S=BZ.Schultz
S.owners={[me]={}}
SERVER=true; CLIENT=false
dofile('lua/bizarre/schultz/sv_hawk.lua')
SERVER=false; CLIENT=true
local function answer(viewer,msg)
    SERVER=true; CLIENT=false
    reply=nil
    wire=msg or assert(request)
    serverRead(4+8*(#wire-1),viewer or me)
    if not msg then request=nil end
    SERVER=false; CLIENT=true
    return reply
end
local function deliver(msg)
    wire=msg
    clientRead()
    assert(#wire==0,'packet fields match')
end
assert(not events.Think and not events.PostDrawTranslucentRenderables)
S.Hawk(true)
local function frame(dt)
    now=now+(dt or .06)
    draws={}; rays=0
    events.Think()
    events.PostDrawTranslucentRenderables(false,false,false)
end
local cached={'shot','origin','angles'}
q.weapon.cache_trace=cached
frame(); frame()
assert(q.weapon.cache_trace==cached and cached[2]=='origin' and cached[3]=='angles','native shot cache intact')
assert(not request and rays==1 and #draws==2 and draws[1].src.y==2 and draws[1].dst.y==100)
local alpha=draws[2].col[4]
frame(.01); assert(rays==0 and draws[2].col[4]>alpha)
q.weapon.desiredPos=Vector(32,0,0)
frame(); frame(.025); assert(math.abs(draws[1].src.x-26)<.01,'interpolated muzzle')
wall=12; frame(); assert(draws[1].dst.y==12,'closer obstruction immediately clips')
cover='door'; wall=100; frame()
assert(#draws==2 and rays==1 and draws[1].src.y==2 and draws[1].dst.y==100,'beam spans doorway despite cover')
solid=true; frame(); assert(#draws==0 and not request,'solid muzzle cannot project through wall')
solid=false
cover=false; hit=me; frame(); frame(); assert(draws[2].col[2]==96)
q.Alive=no; frame(); assert(rays==0 and #draws==0)
q.Alive=yes; q.IsDormant=yes; frame(); assert(rays==0 and #draws==0)
assert(request[1]==1 and request[2]==2)
assert(not answer(q,{1,2}),'non-owner request')
assert(not answer(me,{7,2,2,2,2,2,2,2}),'oversized request')
cover='door'; hit=nil
local packet=assert(answer())
assert(packet[3].y>=38 and packet[4].y<=65 and packet[4].y-packet[3].y>24,'only doorway segment sent')
assert(not answer(me,{1,2}),'server rate limit')
deliver(packet)
frame(.06); assert(#draws==2 and draws[1].src.y>=38 and draws[1].dst.y<=65,'dormant fallback')
cover=true; frame(.11); assert(not answer(),'no fully occluded segment')
frame(.11); assert(#draws==0,'stale packet expired')
cover='door'; q.IsDormant=no; q.weapon.IsDormant=yes
frame(.11); local delayed=assert(answer())
q.weapon.IsDormant=no; frame(); deliver(delayed); frame()
assert(#draws==2 and draws[1].src.y==2,'fresh local ray wins over late response')
unknown=true; frame(.11); deliver(assert(answer())); frame(.06)
assert(#draws==2 and draws[1].src.y>=38,'slot never transmitted')
unknown=false; q.IsDormant=yes; BZ.Erasure.IsActive=function(p) return p==q end
frame(.11); assert(not answer(),'no server beam for erasure')
q.IsDormant=no; BZ.Erasure.IsActive=yes; frame(); assert(rays==0 and #draws==0)
BZ.Erasure.IsActive=no; q.weapon.Heal=yes; frame(); assert(rays==0)
q.weapon.Heal=nil; local trace=q.weapon.GetTrace
q.weapon.GetTrace=function(w,...) if CLIENT then error('temporarily no model') end; return trace(w,...) end
frame(.11); assert(#draws==0)
deliver(assert(answer())); frame(.06); assert(#draws==2,'missing client pose')
q.weapon.GetTrace=trace
q.weapon.last_transform=now-1
frame(.11); deliver(assert(answer())); frame(.06)
assert(#draws==2 and draws[1].src.y>=38 and cached[2]=='origin','stale client transform uses isolated server pose')
q.weapon.last_transform=nil
q.IsDormant=yes; me.pos=Vector(0,2420,0); cover='slit'; wall=6000
frame(.11)
local slit=assert(answer(), 'narrow opening on long beam')
assert(slit[3].y>=2395 and slit[4].y<=2445 and slit[4].y-slit[3].y>45,'tight visible bounds')
me.pos=Vector(); wall=100
q.pos=Vector(6001,0,0); q.IsDormant=yes
frame(.11); assert(not answer(),'range enforced on server')
q.IsDormant=no; cover=false
for i=1,64 do actor(100+i) end
for i=1,12 do frame(); assert(rays<=S.C.eyeBudget and #draws<=64*2) end
draws={}; events.PostDrawTranslucentRenderables(true,false); events.PostDrawTranslucentRenderables(false,true)
assert(#draws==0)
for _,other in ipairs(players) do other.IsDormant=yes end
frame(.11); assert(request[1]==S.C.eyeBatch and #request==1+S.C.eyeBatch,'bounded requests')
S.Hawk(false); assert(not next(events))
wire=packet; clientRead(); assert(not next(events),'late reply after removal')
if fixture then
    SWEP={}
    dofile('lua/weapons/weapon_bz_schultz/shared.lua')
    local gun={CooldownDeploy=SWEP.CooldownDeploy,Ergonomics=.9,Deploy_End=BZNativeDeploy_End,
        GetDeploy=function(w) return w.delay end,SetDeploy=function(w,n) w.delay=n end}
    BZClientDeploy(gun); assert(math.abs(gun.deploy-now-.27/.9)<1e-6,'client draw duration')
    S.FinishDraw(gun); BZNativeStep_HolsterDeploy(gun,now)
    assert(not gun.deploy and gun.delay==0)
    BZClientDeploy(gun); assert(gun.deploy>now,'no permanent instant deploy')
end
print('HAWK EYE: muzzle, interpolation, doorway, depth flag, tint, PVS packets, limits, cleanup',fixture and '(native GetTrace + client Deploy / mock engine)' or '(mock)')
