-- Exercise Z-City's draw order against the real grip correction. Planar
-- transforms cover local joint offsets, a rotating wrist and angle wrap.
CLIENT=true; SERVER=false
BZ={Inverse={}}
local I=BZ.Inverse
local now,frame=0,5
function RealTime() return now end
function FrameNumber() return frame end
function IsValid(v) return type(v)=='table' and not v.removed end
function math.Clamp(x,l,h) return math.min(math.max(x,l),h) end
function math.AngleDifference(x,y) return (x-y+180)%360-180 end
local function near(x,y) assert(math.abs(x-y)<.0001,tostring(x)..' vs '..y) end
local A={}; A.__index=A
function Angle(p,y,r) return setmetatable({p=p,y=y,r=r},A) end
function A:IsEqualTol(v,e) return math.abs(math.AngleDifference(self.y,v.y))<e end
function LerpAngle(f,a,b) return Angle(0,a.y+f*math.AngleDifference(b.y,a.y),0) end
local M={}; M.__index=M
local function mat(x,y,deg) return setmetatable({x=x,y=y,angle=deg},M) end
function M:GetAngles() return Angle(0,self.angle,0) end
function M:SetAngles(a) self.angle=a.y end
function M:GetScale() return 1 end
function M:SetScale(s) assert(s==1) end
function M.__mul(a,b)
    local th=math.rad(a.angle)
    local c,s=math.cos(th),math.sin(th)
    return mat(a.x+c*b.x-s*b.y,a.y+s*b.x+c*b.y,a.angle+b.angle)
end
function M:GetInverse() return mat(0,0,-self.angle)*mat(-self.x,-self.y,0) end
local callbacks={}
hook={Add=function(e,id,f) callbacks[e]=f end}
hg={ShouldTPIK=function(p) return not p.far end}
dofile('lua/bizarre/inverse/cl_grip.lua')
local pre,post=callbacks.CoolPostDrawAppearance,callbacks.PostDrawAppearance
local parents={[31]=30,[32]=31,[30]=1,[41]=40,[42]=41,[40]=1}
local bot={}
local function rig()
    local p={model='base',bones={},writes=0}
    function p:Alive() return not self.dead end
    function p:GetModel() return self.model end
    function p:GetNetVar() return self.cuffed end
    function p:GetActiveWeapon() return self.weapon end
    function p:GetBoneParent(b) return parents[b] end
    function p:LookupBone(name)
        if self.missing then return end
        local digit=assert(name:match('R_Finger(%d+)$'))
        return #digit==1 and tonumber(digit)*10 or tonumber(digit)
    end
    function p:GetBoneMatrix(b) return self.bones[b] end
    function p:SetBoneMatrix(b,v)
        assert(b==40 or b==41 or b==42,'changed an unrelated bone')
        self.writes=self.writes+1;self.bones[b]=v
    end
    function p:setup(yaw,delta)
        local a=self.bones
        a[1]=mat(32,11,yaw)
        a[30]=a[1]*mat(3,0,-12)
        a[31]=a[30]*mat(2,0,-22)
        a[32]=a[31]*mat(1,0,-28)
        a[40]=a[1]*mat(3,1,-12+delta)
        a[41]=a[40]*mat(1.8,0,-22+delta)
        a[42]=a[41]*mat(.8,0,-28-delta)
    end
    local w={BZIModel=p.model,BZIBones={0,1},BZIFrame=frame}
    p.weapon=w;p:setup(180,65)
    I.PrepareGrip(w,p)
    return p,w
end
local p,w=rig()
pre(p,p);assert(p.writes==0)
local function check(yaw,f)
    local b=p.bones
    local a=b[1]:GetInverse()*b[40]
    local m=b[40]:GetInverse()*b[41]
    local d=b[41]:GetInverse()*b[42]
    near(a.x,3);near(a.y,1);near(a.angle,-12+65+(8-65)*f)
    near(m.x,1.8);near(m.y,0);near(m.angle,-22+65+(5-65)*f)
    near(d.x,.8);near(d.y,0);near(d.angle,-28-65+(65-5)*f)
    near(b[1].angle,yaw)
end
for i=1,90 do
    now=i*.08;frame=frame+1
    w.BZIFrame=frame
    local yaw=i*7-180
    p:setup(yaw,65)
    pre(p,p);check(yaw,i==1 and .5 or 1)
    pre(p,p);check(yaw,i==1 and .5 or 1)
    post(p,p);check(yaw,0)
end
local before=p.writes
p:setup(0,3);pre(p,p);post(p,p);assert(p.writes==before)
p:setup(0,65)
for _,key in ipairs({'FakeRagdoll','FakeRagdollOld','OldRagdoll','dead','cuffed','far'}) do
    p[key]={};pre(p,p);post(p,p);p[key]=nil
    assert(p.writes==before,key)
end
p.organism={rarmamputated=true};pre(p,p);p.organism=nil
p.weapon=bot;pre(p,p);p.weapon=w
p.bones[42]=nil;pre(p,p);assert(p.writes==before)
p:setup(87,65)
local q,qw=rig()
pre(q,q);now=now+.16
pre(q,q);pre(p,p);check(87,1)
I.ReleaseGrip(w);check(87,0)
assert(q.writes==3)
callbacks.PostCleanupMap();assert(q.writes==6)
q.missing=true;q.model='no digits';qw.BZIModel=q.model
I.PrepareGrip(qw,q);pre(q,q);post(q,q);assert(q.writes==6)
local z=os.getenv('BZ_ZCITY_FULL_ROOT')
if z then
    local function source(path)
        local file=assert(io.open(z..'/lua/homigrad/'..path..'.lua'))
        local text=file:read('*a');file:close();return text
    end
    local function ordered(text,...)
        local offset=1
        for _,value in ipairs({...}) do
            offset=assert(text:find(value,offset,true),value)+#value
        end
    end
    ordered(source('fake/sh_render'),'hg.MainTPIKFunction(ent, ply, wep)','wep:DrawWorldModel2()')
    ordered(source('sh_utility'),'DrawPlayerRagdoll(ent, self)','hook_Run("CoolPostDrawAppearance", ent, self)',
        'ent:DrawModel()','hook_Run("PostDrawAppearance", ent, self)')
end
print('INVERSE grip: 90 rotating poses, repeated passes, holster, two owners, missing bones and cleanup (mock matrices)')
