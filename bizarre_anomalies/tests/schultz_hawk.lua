-- Real client sampling and rendering callbacks, scripted GMod visibility and
-- optional native Z-City GetTrace and predicted Deploy methods.
SERVER=false; CLIENT=true; BZ={}; SWEP={}; MASK_SHOT=1
local now=1
function CurTime() return now end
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
local rays,cover,hit,wall=0,false,nil,100
local normal=Vector(0,-1,0)
util={TraceLine=function(tr)
    rays=rays+1
    assert(tr.mask==MASK_SHOT)
    if tr.start.x==0 then
        local hidden=cover==true or cover=='muzzle' and tr.endpos.y==2
        return {Hit=hidden,StartSolid=false}
    end
    assert(tr.endpos.y==8002 and tr.endpos.x==tr.start.x,'gun pose, not camera')
    assert(tr.filter[1]~=players[1],'the owner can intercept a beam')
    return {Hit=true,HitPos=Vector(tr.start.x,wall,0),Entity=hit,HitNormal=normal}
end}
local fixture=os.getenv('BZ_ZCITY_FIXTURE')
if fixture then dofile(fixture) end
player={GetAll=function() return players end}
local function actor(x)
    local p={pos=Vector(x,0,0),Alive=yes,IsDormant=no,GetNoDraw=no,GetMaterial=no,IsNPC=no,
        GetPos=function(self) return self.pos end,GetAimVector=function() return Vector(1,0,0) end,
        EyePos=function(self) return self.pos end,WorldSpaceCenter=function(self) return self.pos end,
        GetActiveWeapon=function(self) return self.weapon end}
    local model={GetPos=function() return p.pos end,GetAngles=Angle}
    p.weapon={GetClass=function() return 'test' end,ishgweapon=true,GetOwner=function() return p end,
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
assert(not events.Think and not events.PostDrawTranslucentRenderables)
S.Hawk(true)
local function frame(dt)
    now=now+(dt or .06)
    draws={}; rays=0
    events.Think()
    events.PostDrawTranslucentRenderables(false,false,false)
end
frame(); frame()
assert(rays==3 and #draws==2 and draws[1].src.y==2 and draws[1].dst.y==100)
local alpha=draws[2].col[4]
frame(.01); assert(rays==0 and draws[2].col[4]>alpha)
q.weapon.desiredPos=Vector(32,0,0)
frame(); frame(.025); assert(math.abs(draws[1].src.x-26)<.01,'interpolated muzzle')
wall=12; frame(); assert(draws[1].dst.y==12,'closer obstruction immediately clips')
cover=true; frame(); assert(#draws==0 and rays==2,'hidden actor')
cover='muzzle'; frame(); assert(#draws==0 and rays==2,'occluded muzzle')
cover=false; hit=me; frame(); frame(); assert(draws[2].col[2]==96)
q.Alive=no; frame(); assert(rays==0 and #draws==0)
q.Alive=yes; q.IsDormant=yes; frame(); assert(rays==0 and #draws==0)
q.IsDormant=no; BZ.Erasure.IsActive=yes; frame(); assert(rays==0 and #draws==0)
BZ.Erasure.IsActive=no; q.weapon.Heal=yes; frame(); assert(rays==0)
q.weapon.Heal=nil; q.weapon.GetTrace=function() error('temporarily no model') end
frame(); assert(#draws==0)
for i=1,64 do actor(100+i) end
for i=1,12 do frame(); assert(rays<=4*S.C.eyeBudget and #draws<=64*2) end
draws={}; events.PostDrawTranslucentRenderables(true,false); events.PostDrawTranslucentRenderables(false,true)
assert(#draws==0)
S.Hawk(false); assert(not next(events))
if fixture then
    local gun={CooldownDeploy=1,Ergonomics=.9,Deploy_End=BZNativeDeploy_End,
        GetDeploy=function(w) return w.delay end,SetDeploy=function(w,n) w.delay=n end}
    BZClientDeploy(gun); assert(gun.deploy>now)
    S.FinishDraw(gun); BZNativeStep_HolsterDeploy(gun,now)
    assert(not gun.deploy and gun.delay==0)
    BZClientDeploy(gun); assert(gun.deploy>now,'no permanent instant deploy')
end
print('HAWK EYE: direction, interpolation, cover, occlusion, tint, sampling budget, cleanup',fixture and '(native GetTrace + client Deploy / mock engine)' or '(mock)')
