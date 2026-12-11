-- MANDOM client visuals. No renderer required.
local now=0
local function noop() end
RealTime=function() return now end; CurTime=RealTime
function math.Clamp(x,a,b) return math.min(b,math.max(a,x)) end
local V={}
function V:DistToSqr(b) return (self.x-b.x)^2+(self.z-b.z)^2 end
function V.__add(a,b) return Vector(a.x+b.x,0,a.z+b.z) end
function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},{__index=V,__add=V.__add}) end
function EyePos() return Vector(0,0,0) end
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
function Material(n) return n end
local h,r={},{}
local rich=true
function CreateClientConVar() return {GetInt=function() return 36 end,GetBool=function() return rich end} end
hook={Add=function(e,id,f) h[e]=h[e] or {}; h[e][id]=f end,Remove=function(e,id) if h[e] then h[e][id]=nil end end,GetTable=function() return h end}
net={Receive=function(n,f) r[n]=f end,ReadBool=function() return true end,ReadVector=EyePos,ReadAngle=noop}
input={IsKeyDown=noop,GetKeyName=function() return 'j' end}
timer={Create=noop,Remove=noop}; util={}; concommand={Add=noop}
function IsValid(v) return type(v)=='table' and not v.removed end
function ErrorNoHalt(s) error(s) end
function ScrW() return 1920 end; function ScrH() return 1080 end
local alive,death,cd,ready=true,0,0,true
local p={GetNWBool=function() return ready end,Alive=function() return alive end,
GetNWFloat=function(_,k) if k=='BZ.Mandom.Death' then return death else return cd end end}
function LocalPlayer() return p end
local hud={}
surface={SetDrawColor=noop,DrawPoly=function(points)
    for _,v in ipairs(points) do assert(v.x>=1524 and v.x<=1896 and v.y>=756 and v.y<=904) end
end,CreateFont=noop,SetMaterial=noop,DrawTexturedRect=noop}
draw={NoTexture=noop,SimpleText=function(s) hud[s]=true end}
DrawColorModify=noop
local built,drawn,sparks,freed,passes=0,0,0,0,0
render={SetMaterial=noop,SetColorModulation=noop,SetBlend=noop,SuppressEngineLighting=noop,MaterialOverride=noop,DrawSprite=function() sparks=sparks+1 end}
halo={Add=function(group) assert(#group<=8); passes=passes+1 end}
function ClientsideModel()
    built=built+1
    return {SetNoDraw=noop,SetPlaybackRate=noop,SetSkin=noop,SetPos=noop,SetAngles=noop,SetSequence=noop,SetCycle=noop,SetupBones=noop,
    DrawModel=function() drawn=drawn+1 end,Remove=function(g) g.removed=true; freed=freed+1 end}
end
BZ={}; dofile('lua/bizarre/sh_mandom.lua'); dofile('lua/bizarre/cl_mandom.lua')
r.bz_mandom_owner()
local function check(text,num)
    hud={}; h.PostRenderVGUI['BZ.Mandom.HUD'](); assert(hud[text] and hud[num])
end
check('ГОТОВ К ОТКАТУ','07')
alive=false; death=1; now=6
check('МОЖНО ВОСКРЕСНУТЬ','02')
now=8; check('ОКНО ЗАКРЫТО','--')
alive=true; cd=20; check('ПЕРЕЗАРЯДКА','12')
net.ReadFloat=function() return 1.35 end
net.ReadUInt=function() return 2 end
r.bz_mandom_camera(); now=8.675; check('ПЕРЕМОТКА','04')
r.bz_mandom_fx_end()
local move=0
net.ReadUInt=function() return 90 end
local index
net.ReadEntity=function()
    index=index+1; local n=index
    local function pos() return Vector(move+n,0,0) end
    return {GetPos=pos,WorldSpaceCenter=pos,IsDormant=noop,GetNoDraw=noop,GetAngles=noop,GetCycle=noop,GetSequence=noop,
        IsPlayer=function() return n>75 end,GetSkin=noop,GetNumBodyGroups=function() return 0 end,GetModel=function() return 'test' end}
end
local id='BZ.Mandom.FX'
surface.DrawPoly=function(points)
    for _,v in ipairs(points) do assert(v.x<ScrW()*0.2 or v.x>ScrW()*0.8) end
end
local function frame()
    h.Think[id](); h.RenderScreenspaceEffects[id]()
    if h.HUDPaintBackground then if h.HUDPaintBackground[id] then h.HUDPaintBackground[id]() end end
    if h.PreDrawHalos[id] then h.PreDrawHalos[id]() end
    local prev,old=drawn,sparks
    h.PostDrawTranslucentRenderables[id](false,false,false)
    assert(drawn-prev<=(rich and 32 or 8) and sparks-old<=48)
end
for j=1,2 do
    rich=j==1; index=0; built=0; freed=0; passes=0
    r.bz_mandom_fx(); assert(index==90)
    for i=1,4 do now=now+.08; frame() end
    assert(built==0)
    for i=1,11 do move=move+20; now=now+.08; frame() end
    assert(built==(rich and 8 or 4) and passes==(rich and 11 or 0))
    if rich then r.bz_mandom_fx_end() else now=now+1; h.Think[id]() end
    assert(freed==built and not h.HUDPaintBackground[id] and not h.Think[id] and not h.PostDrawTranslucentRenderables[id] and not h.PreDrawHalos[id])
end
assert(drawn>0 and sparks>0)
print('MANDOM: HUD bounds and states, stationary actors, bounded echoes, lite mode, timeout and cleanup OK')
