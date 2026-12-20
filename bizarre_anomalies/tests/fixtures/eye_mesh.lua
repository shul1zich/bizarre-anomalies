-- Exercise entity rendering and lifetime without claiming Source rasterisation.
local function noop() end
local function no() return false end
local V={}
V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V.__mul(a,k) return Vector(a.x*k,a.y*k,a.z*k) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return a+b*(-1) end
function V:Up() return Vector(0,0,1) end
function V:Right() return Vector(0,1,0) end
function V:Forward() return Vector(1,0,0) end
local surfaces,draws,channels,stack,vertices=0,0,0,0,0
function Mesh()
    surfaces=surfaces+1
    return {Draw=function() draws=draws+1 end,Destroy=function() surfaces=surfaces-1 end}
end
function Matrix() return {SetTranslation=noop,SetAngles=noop,SetScale=noop} end
mesh.Begin=function(_,_,n) vertices=n*3 end
mesh.AdvanceVertex=function() vertices=vertices-1 end
mesh.End=function() assert(vertices==0) end
render.DrawSprite=noop; render.StartBeam=noop; render.AddBeam=noop; render.EndBeam=noop
cam={PushModelMatrix=function() stack=stack+1 end,PopModelMatrix=function() stack=stack-1 end}
function Material(path)
    assert(io.open('materials/'..path,'rb')):close()
    return {GetTexture=function() return {GetName=function() return path end} end}
end
function CreateSound()
    return {SetSoundLevel=noop,PlayEx=function() channels=channels+1 end,Stop=function() channels=channels-1 end}
end
local E={IsDormant=no,SetRenderBounds=noop,GetNWEntity=no,SetNextClientThink=noop}
function E:GetPos() return Vector() end
function E:GetAngles() return Vector() end
function E:GetNWInt() return self.side end
function E:GetNWFloat(k) return k=='birth' and CurTime()-2 or self.launch end
include('bizarre/revenant/cl_eyes.lua')(E)
for i=1,2 do
    local e=setmetatable({side=i,launch=0},{__index=E})
    e:Initialize(); e:Think(); e:DrawTranslucent()
    assert(channels==0)
    e.launch=CurTime()-.1
    e:Think(); e:Think(); e:DrawTranslucent()
    assert(channels==1)
    e:OnRemove()
    assert(channels==0 and stack==0)
end
assert(surfaces==2 and draws>=4)
hook.GetTable().OnReloaded['BZ.Abyss.Release']()
assert(surfaces==0)
print('EYES OF THE ABYSS two shared meshes, depth flags, closed geometry, loop and reload cleanup (mock)')
