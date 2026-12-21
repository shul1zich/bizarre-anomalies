-- Rigid-transform mock for the actual client pose/afterimage code. This does
-- not emulate Source rendering, but exercises IK and snapshot immutability.
CLIENT=true; SERVER=false; BZ={}; local now=10; function CurTime() return now end
dofile('tests/fixtures/locale.lua')

local function noop() end
function IsValid(x) return type(x)=='table' and not x.invalid end
function math.Clamp(x,a,b) return math.max(a,math.min(b,x)) end
function Lerp(t,a,b) return a+(b-a)*t end
function Color(...) return {...} end
local V={}; V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__unm(a) return Vector(-a.x,-a.y,-a.z) end
function V.__mul(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
function V:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function V:Cross(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function V:LengthSqr() return self:Dot(self) end
function V:Length() return math.sqrt(self:LengthSqr()) end
function V:DistToSqr(b) return (self-b):LengthSqr() end
function V:Normalize() local n=self:Length(); self.x,self.y,self.z=self.x/n,self.y/n,self.z/n end
function LerpVector(t,a,b) return a+(b-a)*t end
local function eye() return {Vector(1,0,0),Vector(0,1,0),Vector(0,0,1)} end
local function rotate(r,v) return r[1]*v.x+r[2]*v.y+r[3]*v.z end
local function prod(a,b) return {rotate(a,b[1]),rotate(a,b[2]),rotate(a,b[3])} end
local function trans(r) return {Vector(r[1].x,r[2].x,r[3].x),Vector(r[1].y,r[2].y,r[3].y),Vector(r[1].z,r[2].z,r[3].z)} end
local function angle(r)
    local a={r=r or eye(),y=0}
    function a:RotateAroundAxis(axis,deg)
        local c,s=math.cos(math.rad(deg)),math.sin(math.rad(deg))
        local function rot(v) return v*c+axis:Cross(v)*s+axis*(axis:Dot(v)*(1-c)) end
        self.r={rot(self.r[1]),rot(self.r[2]),rot(self.r[3])}
    end
    function a:Forward() return self.r[1] end; function a:Right() return -self.r[2] end; function a:Up() return self.r[3] end
    return a
end
function Angle(_,y) local a=angle(); a:RotateAroundAxis(Vector(0,0,1),y or 0); a.y=y or 0; return a end
local M={}; M.__index=M
function Matrix() return setmetatable({r=eye(),v=Vector()},M) end
function M:Set(o) self.r=prod(eye(),o.r); self.v=o.v+Vector() end
function M:GetTranslation() return self.v+Vector() end
function M:SetTranslation(v) self.v=v+Vector() end
function M:GetAngles() return angle(prod(eye(),self.r)) end
function M:SetAngles(a) self.r=prod(eye(),a.r) end
function M:GetScale() return Vector(1,1,1) end; function M:SetScale() end
function M:GetInverse() local m=Matrix(); m.r=trans(self.r); m.v=rotate(m.r,-self.v); return m end
function M.__mul(a,b) local m=Matrix(); m.r=prod(a.r,b.r); m.v=a.v+rotate(a.r,b.v); return m end
local function clone(m) local n=Matrix(); n:Set(m); return n end
local p={model='test.mdl',bones={},children={},ids={},native={},pos=Vector()}
local function bone(n,parent,x,y,z)
    local i=#p.bones; p.ids[n]=i; local m=Matrix(); m:SetTranslation(Vector(x,y,z)); p.bones[i+1]=m; p.native[i]=clone(m)
    if parent then local j=p.ids[parent]; p.children[j]=p.children[j] or {}; table.insert(p.children[j],i) end
end
bone('Pelvis',nil,0,0,39); bone('Spine','Pelvis',0,0,43); bone('Spine1','Spine',0,0,50); bone('Spine2','Spine1',0,0,54); bone('Spine4','Spine2',0,0,58); bone('Neck1','Spine4',0,0,62); bone('Head1','Neck1',0,0,68)
for _,side in ipairs({'L','R'}) do local sign=side=='L' and 1 or -1
    bone(side..'_UpperArm','Spine4',0,sign*7,57); bone(side..'_Forearm',side..'_UpperArm',0,sign*13,45); bone(side..'_Hand',side..'_Forearm',5,sign*13,35)
    bone(side..'_Thigh','Pelvis',0,sign*5,39); bone(side..'_Calf',side..'_Thigh',3,sign*6,21); bone(side..'_Foot',side..'_Calf',0,sign*7,3); bone(side..'_Toe',side..'_Foot',5,sign*7,2)
end
function p:Alive() return not self.dead end; function p:GetModel() return self.model end; function p:LookupBone(n) return self.ids[n:gsub('ValveBiped.Bip01_','')] end
function p:GetChildBones(i) return self.children[i] or {} end; function p:GetBoneMatrix(i) return clone(self.bones[i+1]) end
function p:SetBoneMatrix(i,m) self.bones[i+1]=clone(m) end; function p:GetBoneCount() return #self.bones end
function p:GetVelocity() return self.velocity or Vector() end
function p:GetPos() return self.pos+Vector() end; function p:EyeAngles() return Angle(0,0,0) end; function p:IsOnGround() return true end
function p:IsDormant() return false end; function p:GetSkin() return 0 end; function p:GetModelScale() return 1 end; function p:GetNumBodyGroups() return 0 end
local viewer={GetPos=function() return Vector(100,0,0) end}
function LocalPlayer() return viewer end; function GetViewEntity() return viewer end; function GetConVar() return nil end
BZ.Body=function(e) return e end
KEY_LALT=26; function CreateClientConVar() return {} end
local hooks,netRx={},{}; hook={Add=function(e,id,f) hooks[e]=hooks[e] or {}; hooks[e][id]=f end,Remove=function(e,id) if hooks[e] then hooks[e][id]=nil end end}
local idx,first=1,true; net={Receive=function(n,f) netRx[n]=f end,ReadEntity=function() return p end,ReadUInt=function() return idx end,ReadFloat=function() return now end,ReadVector=function() return p:GetPos() end,ReadBool=function() return first end}
local created,removed,drawn=0,0,{}; local alpha,override,lighting=1,nil,false; local tint={1,1,1}
function Material(n) return n end; RENDERGROUP_TRANSLUCENT=1; RENDERMODE_TRANSALPHA=1
render={MaterialOverride=function(m) override=m end,SuppressEngineLighting=function(v) lighting=v end,SetBlend=function(v) alpha=v end,SetColorModulation=function(r,g,b) tint={r,g,b} end,DrawBeam=function() error('beam must be absent') end}
function ClientsideModel(model)
    created=created+1; local g={model=model,matrices={}}
    function g:GetModel() return self.model end; function g:Remove() self.invalid=true; removed=removed+1 end
    function g:AddCallback(_,f) self.callback=f end; function g:SetBoneMatrix(i,m) self.matrices[i]=clone(m) end
    function g:SetupBones() self.callback(self) end
    function g:DrawModel()
        assert(alpha>0 and alpha<=0.62 and override and (not lighting or alpha<=0.16))
        local head=self.matrices[p.ids.Head1]:GetTranslation()
        table.insert(drawn,{head=head,alpha=alpha,tint={tint[1],tint[2],tint[3]}})
    end
    g.SetNoDraw=noop; g.SetRenderMode=noop; g.SetSkin=noop; g.SetModelScale=noop; g.SetPos=noop; g.SetAngles=noop; g.InvalidateBoneCache=noop
    return g
end
dofile('lua/bizarre/sh_evade.lua'); dofile('lua/bizarre/cl_evade_motion.lua'); dofile('lua/bizarre/cl_evade.lua')
local FX='BZ.Evade.Client.FX'
local function frame(at)
    now=at; hooks.CoolPostDrawAppearance[FX](p,p)
    local foot=p:GetBoneMatrix(p.ids.L_Foot):GetTranslation(); local head=p:GetBoneMatrix(p.ids.Head1):GetTranslation()
    assert(foot:DistToSqr(p.native[p.ids.L_Foot]:GetTranslation())<4,'support foot drift')
    hooks.PostDrawAppearance[FX](p,p)
    for i,m in pairs(p.native) do assert(p:GetBoneMatrix(i):GetTranslation():DistToSqr(m:GetTranslation())<1e-8,'native restore') end
    hooks.PostDrawTranslucentRenderables[FX](false,false)
    assert(alpha==1 and override==nil and lighting==false,'render state restoration')
    return head
end
netRx.bz_evade_pose(); local base=frame(10.03); local bent=frame(10.09); assert(base:DistToSqr(bent)>1)
frame(10.15); first=false; idx=2; now=10.16; netRx.bz_evade_pose(); frame(10.19); frame(10.25); frame(10.31)
assert(created<=5 and created>=2 and #drawn>=3)
local distinct=false; for i=2,#drawn do if drawn[i].head:DistToSqr(drawn[1].head)>1 then distinct=true end end; assert(distinct,'each ghost must retain a distinct previous pose')
-- Confirm rendering is capped and released even after a model change.
local oldCreated=created; p.model='other.mdl'; idx=3; now=10.32; netRx.bz_evade_pose(); frame(10.38); frame(10.44); assert(removed==oldCreated)
idx=0; netRx.bz_evade_pose(); assert(removed==created and not hooks.Think[FX])
print('STYLE render mock: rigid branch transforms, planted support ankle, frozen distinct world matrices, 5-model pool, restore and model-change cleanup OK')

-- Inspect all 12 target poses at near-full weight on the same test skeleton.
local heads={}; local n=0
for id,recipe in ipairs(BZ.EvadePoses) do
    now=20+id; idx=id; first=true; netRx.bz_evade_pose()
    now=now+0.07; hooks.CoolPostDrawAppearance[FX](p,p)
    local head=p:GetBoneMatrix(p.ids.Head1):GetTranslation()
    local foot=p:GetBoneMatrix(p.ids[recipe.support..'_Foot']):GetTranslation()
    assert(head.x==head.x and head.y==head.y and head.z==head.z and foot:DistToSqr(p.native[p.ids[recipe.support..'_Foot']]:GetTranslation())<4,recipe.name)
    for _,h in ipairs(heads) do if head:DistToSqr(h)>16 then n=n+1 end end
    heads[#heads+1]=head
    hooks.PostDrawAppearance[FX](p,p)
    idx=0; netRx.bz_evade_pose()
end
assert(n>=45,'12 poses should produce visibly different head positions in the mock')
-- Rapid changing pose stream uses at most five live models. Final packet
-- must not replace the shot immediately; it runs after the 85 ms delay.
now=40; idx=10; first=true; netRx.bz_evade_pose(); first=false
local pool=created
for i=1,16 do
    now=40+i*0.06; idx=10+i%3; netRx.bz_evade_pose(); frame(now+0.04)
end
assert(created-pool<=5 and created-pool>=4,'bounded active trail pool')
local start=now; idx=16+11; netRx.bz_evade_pose(); local earlier=frame(start+0.035); local later=frame(start+0.16)
assert(earlier:DistToSqr(later)>1,'final stance must change pose after last bullet')
now=start+1.0; hooks.Think[FX](); assert(removed==created and not hooks.Think[FX])
print('STYLE render mock: all 12 poses, directional support, five reusable ghosts, delayed final and expiry OK')

-- No forced elbow direction, native joint lengths are preserved. Running
-- never changes the pelvis or leg cycle and ends the pose at 120 ms.
now=50; p.velocity=Vector(220,0,0); first=true; idx=10; netRx.bz_evade_pose()
now=50.04; hooks.CoolPostDrawAppearance[FX](p,p)
for _,n in ipairs({'Pelvis','L_Thigh','L_Calf','L_Foot','R_Thigh','R_Calf','R_Foot'}) do
    local i=p.ids[n]; assert(p:GetBoneMatrix(i):GetTranslation():DistToSqr(p.native[i]:GetTranslation())<1e-8,'run leg touched')
end
local shoulder=p:GetBoneMatrix(p.ids.L_UpperArm):GetTranslation()
local elbow=p:GetBoneMatrix(p.ids.L_Forearm):GetTranslation()
assert(math.abs((shoulder-elbow):Length()-(p.native[p.ids.L_UpperArm]:GetTranslation()-p.native[p.ids.L_Forearm]:GetTranslation()):Length())<1e-6)
hooks.PostDrawAppearance[FX](p,p)
now=50.13; hooks.CoolPostDrawAppearance[FX](p,p)
for i,m in pairs(p.native) do assert(p:GetBoneMatrix(i):GetTranslation():DistToSqr(m:GetTranslation())<1e-8,'run pose overstayed') end
hooks.PostDrawAppearance[FX](p,p); idx=0; netRx.bz_evade_pose(); p.velocity=nil
local hues={}; for _,d in ipairs(drawn) do
    local c=d.tint; local max=math.max(c[1],c[2],c[3]); local k=string.format('%.1f/%.1f/%.1f',c[1]/max,c[2]/max,c[3]/max); hues[k]=true
end
local count=0; for _ in pairs(hues) do count=count+1 end; assert(count>=4)
assert(#BZ.EvadeMotion==12 and BZ.EvadeMotion[3].source=='Amod_Mixamo_Pose_MaleDance_01')
print('STYLE: ActMod-derived 12 motion curves, native running legs, 120ms pose expiry, joint lengths, diverse trail palette OK')

-- Remote actor remains visible even when the camera's view entity is the
-- actor. Missing custom appearance hooks have a world-pass trail fallback.
function GetViewEntity() return p end
now=60; first=true; idx=12; netRx.bz_evade_pose()
now=60.06; hooks.PrePlayerDraw[FX](p)
assert(p:GetBoneMatrix(p.ids.Head1):GetTranslation():DistToSqr(p.native[p.ids.Head1]:GetTranslation())>1)
hooks.PostPlayerDraw[FX](p)
local beforeDraw=#drawn
p.RenderOverride=function() end
p.SetupBones=function() end
for i=1,5 do now=60.06+i*.05; hooks.PostDrawTranslucentRenderables[FX](false,false) end
assert(#drawn>beforeDraw)
for i,m in pairs(p.native) do assert(p:GetBoneMatrix(i):GetTranslation():DistToSqr(m:GetTranslation())<1e-8) end
idx=0; netRx.bz_evade_pose()
assert(removed==created and not hooks.PrePlayerDraw[FX] and not hooks.PostPlayerDraw[FX])
p.RenderOverride=nil; p.SetupBones=nil
print('STYLE: remote-camera view entity, normal player render fallback, custom renderer trail fallback and cleanup OK')

-- Simulate native DrawModel rebuilding bones after the appearance hook.
local callbacks,serial={},0
function p:AddCallback(event,fn) assert(event=='BuildBonePositions'); serial=serial+1; callbacks[serial]=fn; return serial end
function p:RemoveCallback(event,id) callbacks[id]=nil end
function p:GetCallbacks(event) return callbacks end
local rendered
local function nativeDraw(self)
    for i,m in pairs(self.native) do self:SetBoneMatrix(i,m) end
    for _,fn in pairs(callbacks) do fn(self) end
    rendered=self:GetBoneMatrix(self.ids.Head1):GetTranslation()
end
p.DrawModel=nativeDraw
function p:GetTable() return self end
now=70; first=true; idx=10; netRx.bz_evade_pose()
now=70.08; hooks.CoolPostDrawAppearance[FX](p,p)
local posed=p:GetBoneMatrix(p.ids.Head1):GetTranslation()
assert(p.DrawModel~=nativeDraw and posed:DistToSqr(p.native[p.ids.Head1]:GetTranslation())>1)
p:DrawModel()
assert(rendered:DistToSqr(posed)<1e-8,'native rebuild must retain actual main model pose')
hooks.PostDrawAppearance[FX](p,p)
for i,m in pairs(p.native) do assert(p:GetBoneMatrix(i):GetTranslation():DistToSqr(m:GetTranslation())<1e-8) end
-- Different client renderer skips appearance hooks, but calls Lua DrawModel.
now=70.12; p:DrawModel()
assert(rendered:DistToSqr(p.native[p.ids.Head1]:GetTranslation())>1,'DrawModel bridge poses the live model')
for i,m in pairs(p.native) do assert(p:GetBoneMatrix(i):GetTranslation():DistToSqr(m:GetTranslation())<1e-8) end
idx=0; netRx.bz_evade_pose(); assert(p.DrawModel==nativeDraw and not next(callbacks))
print('STYLE: actual model draw bridge, native bone rebuild reapply, and scoped restoration OK')
