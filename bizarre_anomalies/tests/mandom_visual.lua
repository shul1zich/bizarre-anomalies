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
BZ={};
dofile('tests/fixtures/locale.lua')
 dofile('lua/bizarre/sh_mandom.lua'); dofile('lua/bizarre/cl_mandom.lua')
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
hook.Add('RenderScene','jopa',noop)
hook.Add('CalcView','homigrad-view',noop)
net.ReadAngle=EyePos
function LerpAngle(k,b,v) return b end
LerpVector=LerpAngle
local renders=0
render.RenderView=function(view)
    renders=renders+1
    assert(renders==1 and p.norender and not view.drawviewer and view.drawhud)
    assert(h.RenderScene.jopa(nil,nil,90),'nested RenderScene was not consumed')
end
r.bz_mandom_camera()
assert(h.RenderScene.jopa(nil,nil,90) and not p.norender and renders==1 and not BZ.RenderingAbilityView)
render.RenderView=noop
now=8.675; check('ПЕРЕМОТКА','04')
r.bz_mandom_fx_end()
assert(h.RenderScene.jopa==noop and h.CalcView['homigrad-view']==noop)
function LerpVector(k,b,v) return Vector(b.x+(v.x-b.x)*k,0,b.z+(v.z-b.z)*k) end
LerpAngle=LerpVector
local eye=EyePos()
EyePos=function() return eye end
local move=0
local prop={IsPlayer=function() return false end,IsDormant=noop,GetNoDraw=noop,
    GetPos=function() return Vector(move,0,0) end}
prop.WorldSpaceCenter=prop.GetPos
local function actor(e,name)
    e.IsPlayer=function() return true end
    e.IsDormant=noop; e.GetNoDraw=noop; e.GetMaterial=function() return '' end
    e.GetSkin=noop; e.GetNumBodyGroups=function() return 0 end
    e.GetModel=function() return name end
    return e
end
local people={actor(p,'self'),actor({},'a'),actor({},'b'),actor({},'c')}
p.GetNoDraw=function() return true end
p.norender=true
local samples,blend
render.SetBlend=function(v) blend=v end
function ClientsideModel(model)
    built=built+1
    return {SetNoDraw=noop,SetPlaybackRate=noop,SetSkin=noop,SetAngles=noop,
        SetPos=function(g,x) g.x=x.x end,ResetSequence=function(g,s) g.seq=s end,
        SetCycle=function(g,v) g.phase=v end,LookupPoseParameter=function() return 0 end,
        SetPoseParameter=function(g,name,v) if name=='move_x' then g.move=v end end,
        InvalidateBoneCache=function(g) g.dirty=true end,
        SetupBones=function(g) assert(g.dirty); g.dirty=false end,
        DrawModel=function(g)
            assert(g.seq==42 and g.phase>=0 and g.phase<=1 and math.abs(g.move)<=1 and blend<0.5)
            if model=='self' then samples[#samples+1]={x=g.x,phase=g.phase,opacity=blend} end
            drawn=drawn+1
        end,Remove=function(g) g.removed=true; freed=freed+1 end}
end
-- First 0.1s stationary. A gap and a teleport must not form a trail.
local function packet()
    local fields,index={},0
    local function put(k,v) fields[#fields+1]={k,v} end
    local function read(k)
        index=index+1; local f=fields[index]; assert(f[1]==k); return f[2]
    end
    net.ReadUInt=read
    net.ReadEntity=function() return read('ent') end
    net.ReadVector=function() return read('pos') end
    net.ReadAngle=function() return read('angle') end
    net.ReadBool=function() return read('bool') end
    put('pos',eye); put(8,2); put('ent',prop); put('ent',p); put(3,4)
    for _,e in ipairs(people) do
        put('ent',e); put(7,71)
        for i=0,70 do
            put(13,i*100); put('bool',i~=40)
            if i~=40 then
                local x=120+math.max(i-6,0)*12+(i>=48 and 600 or 0)
                put('pos',Vector(x,0,0)); put('angle',Vector(i,0,0))
                put(16,42); put(8,(255-i*10)%256)
                for j=1,5 do put(8,128+i) end
            end
        end
    end
    r.bz_mandom_fx(); assert(index==#fields)
end
local id='BZ.Mandom.FX'
local dials,blur=0,0
function DrawMotionBlur(a,b,d) assert(a>0.8 and b<=0.075); blur=blur+1 end
surface.DrawPoly=function(points)
    dials=dials+1
    for _,v in ipairs(points) do assert(v.x<ScrW()*0.2 or v.x>ScrW()*0.8) end
end
local function frame(at)
    now=at; move=at*250; samples={}
    h.Think[id](); h.RenderScreenspaceEffects[id]()
    if rich then h.HUDPaintBackground[id](); h.PreDrawHalos[id]() end
    local prev,old=drawn,sparks
    local draw=h.PostDrawTranslucentRenderables[id]
    draw(true,false,false); draw(false,true,false); assert(drawn==prev)
    draw(false,false,false)
    assert(drawn-prev<=(rich and 32 or 12) and sparks-old<=48 and blend==1)
    return samples
end
for j=1,2 do
    rich=j==1; built=0; freed=0; passes=0
    local start=now
    packet()
    net.ReadUInt=function() return 2 end; net.ReadVector=EyePos; net.ReadAngle=EyePos
    r.bz_mandom_camera()
    assert(h.CalcView['homigrad-view'](p,nil,nil,90).fov==90)
    dials=0; blur=0
    frame(start+.05); assert(built==0)
    local first=frame(start+.52)
    local lens=h.CalcView['homigrad-view'](p,nil,nil,90).fov
    if rich then assert(lens>96 and lens<=99 and dials>300 and blur==2)
    else assert(lens==90 and dials==0 and blur==0) end
    assert(#first==(rich and 8 or 6) and first[1].opacity>first[#first].opacity)
    eye=Vector(-500,0,64)
    local same=frame(start+.52)
    assert(same[1].x==first[1].x)
    local nextFrame=frame(start+.523)
    assert(nextFrame[1].x>first[1].x and nextFrame[1].x-first[1].x<3)
    assert(nextFrame[1].phase~=first[1].phase)
    assert(built==(rich and 4 or 2) and passes==(rich and 4 or 0))
    assert(#frame(start+40.5*1.35/70)==0)
    for _,v in ipairs(frame(start+50*1.35/70)) do assert(v.x>=1224) end
    local nearEnd=frame(start+1.32)
    assert(nearEnd[1].opacity<first[1].opacity)
    if rich then r.bz_mandom_fx_end() else now=now+1; h.Think[id](); h.Think['BZ.Mandom.Camera']() end
    assert(h.RenderScene.jopa==noop and h.CalcView['homigrad-view']==noop)
    assert(freed==built and not h.HUDPaintBackground[id] and not h.Think[id] and not h.PostDrawTranslucentRenderables[id] and not h.PreDrawHalos[id])
end
assert(drawn>0 and sparks>0)
print('MANDOM: HUD, hidden self, interpolation, world coordinates, gaps, bounded models, lite mode, timeout and cleanup OK')
