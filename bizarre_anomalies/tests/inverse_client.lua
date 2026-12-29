-- Execute the actual INVERSE draw callbacks. This checks layout bounds,
-- locales, state changes and the FX budget, not engine rendering.
BZ={}; CLIENT=true; SERVER=false
function include(path) return dofile('lua/'..path) end
local lang='en'
local texts={en=include('bizarre/locale/en.lua'),ru=include('bizarre/locale/ru.lua')}
function BZ.L(k,...)
    local text=assert(texts[lang][k],k)
    return select('#',...)>0 and text:format(...) or text
end
function BZ.Language() return lang end
local active={}
function BZ.AnomalyActive(p,id) return active[id] end
local function noop() end
local time,width,height=50,1920,1080
function CurTime() return time end
local dt=.25
function FrameTime() return dt end
function ScrW() return width end
function ScrH() return height end
function math.Clamp(n,a,b) return math.max(a,math.min(n,b)) end
function math.Approach(n,target,d) return n+math.Clamp(target-n,-d,d) end
function math.Round(n) return math.floor(n+.5) end
function Lerp(f,a,b) return a+(b-a)*f end
function Material(n) return n end
function CreateMaterial(n) return n end
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
function IsValid(ent) return type(ent)=='table' end
local w={GetClass=function() return 'weapon_bz_inverse' end}
local p={GetActiveWeapon=function(self) return self.weapon end}
function p:GetNWBool(key) return self[key] end
function LocalPlayer() return p end
hg={chat={GetPos=function() return width*.02,height*.67 end,
    GetWide=function() return width*.3 end,GetTall=function() return height*.2 end}}
local funcs,readers,data={},{},{}
hook={Add=function(e,k,f) funcs[e]=funcs[e] or {}; funcs[e][k]=f end,
    Remove=function(e,k) if funcs[e] then funcs[e][k]=nil end end}
local function fire(e,...) for _,f in pairs(funcs[e] or {}) do f(...) end end
local function pop() assert(#data>0); return table.remove(data,1) end
net={Receive=function(k,f) readers[k]=f end,ReadUInt=pop,ReadInt=pop,ReadFloat=pop,ReadBool=pop,ReadVector=pop}
local function msg(k,...) data={...}; readers['bz_inverse_'..k](); assert(#data==0) end
local alpha,cells,frames=1,0,0
local color,track,rail,split,edge,outline
local fonts,seen={},{}
TEXT_ALIGN_LEFT=0; TEXT_ALIGN_CENTER=1; TEXT_ALIGN_RIGHT=2
draw={NoTexture=noop}
local function inside(x,y)
    assert(x>=0 and x<=width and y>=height*.60 and y<=height,('offscreen: %.1f, %.1f'):format(x,y))
end
surface={
    SetDrawColor=function(r,g,b,a) color={r,g,b,a} end,SetMaterial=noop,
    SetAlphaMultiplier=function(n) assert(n>=0 and n<=1); alpha=n end,
    CreateFont=function(k,f) assert(f.extended); fonts[k]=f.size end,
    DrawPoly=function(points)
        for _,v in ipairs(points) do inside(v.x,v.y) end
        local span=points[2].x-points[1].x
        if not outline then
            outline=points[3].x-points[4].x
            assert(points[1].y>height*.87 or points[4].x>width*.32,'overlap with Z-City chat')
        end
        if color[1]==185 and color[4]==55 then track=span
        elseif color[1]==78 or color[1]==255 and color[2]==68 then
            assert(not rail and track,'more than one progress bar')
            rail={ratio=span/track,green=color[1]==78,x=points[1].x}
        end
    end,
    DrawTexturedRect=function(x,y,b,h) inside(x,y); inside(x+b,y+h) end,
    DrawTexturedRectUV=function(x,y,b,h,u,v,r,t)
        local index=math.floor(u*4)+math.floor(v*2)*4+1
        if index==cells then
            assert(not split and edge.x==x and edge.r==u and edge.c[1]>color[1],'UV join or brightness')
            split=index
        else cells=cells+1 end
        assert(index==cells and u<r and r<=1 and v<t and t<=1)
        edge={x=x+b,r=r,c=color}
        inside(x,y); inside(x+b,y+h)
    end
}
function BZ.DrawLabel(limit,str,font,x,y,col,align)
    assert(fonts[font] and limit>0 and #str>0)
    inside(x-limit*align/2,y); inside(x+limit*(1-align/2),y)
    seen[str]=true
end
include('bizarre/inverse/sh_rules.lua')
include('bizarre/inverse/cl_inverse.lua')
local function frame(hidden)
    seen={}; cells=0; rail=nil; split=nil; track=nil; outline=nil
    fire('HUDPaint')
    assert(alpha==1 and cells==(hidden and 0 or 8))
    if hidden then assert(not outline and not next(seen)) end
    frames=frames+1
end
local C=BZ.Inverse.config
assert(not funcs.HUDPaint)
for _,res in ipairs({{800,600},{1280,720},{1366,768},{1920,1080},{2560,1440},{3440,1440},{3840,2160}}) do
    width,height=res[1],res[2]
    active.off_axis=width==1280; active.schultz_ii=width==1366
    for _,l in ipairs({'en','ru'}) do
        lang=l; fire('BZRLanguageChanged')
        for i=1,8 do
            time=time+2
            msg('state',i,0,0,i==1 and 0 or time+8,false)
            p.weapon=nil
            frame()
            assert(seen[BZ.L(C.names[i])] and not seen[BZ.L('inverse.raise')])
            p.weapon=w
            msg('state',i,i==8 and -1 or 1,time-.7,i==1 and 0 or time+7,false)
            time=time+.4
            frame()
            assert(seen[BZ.L('inverse.raise')] and seen[BZ.L('inverse.lower')] and seen['×0'])
            for _,key in ipairs(C.short) do assert(seen[BZ.L(key)]) end
            assert(seen[lang=='en' and '×1.25' or '×1,25'])
            msg('feedback',i,0); frame()
            msg('feedback',1,i-1); frame()
        end
    end
end
msg('state',8,0,0,time+6,true); frame(); assert(seen[BZ.L('inverse.muted')])
-- A kill and the last fracture message can arrive together.
msg('state',0); time=time+.12; frame()
time=time+.5; fire('HUDPaint')
assert(not next(funcs.HUDPaint) and not next(funcs.BZRLanguageChanged))
msg('state',1,0,0,0,false); msg('state',0); assert(not next(funcs.HUDPaint))
-- Smooth resizing and precise deadlines. Both bright and dim slices
-- must join at one UV edge on the destination (up) or current tier (down).
width,height=1920,1080
msg('state',4,1,time,time+9,false)
p.weapon=nil;frame()
local old=outline
p.weapon=w;dt=1/60
for n=1,15 do time=time+dt;frame();assert(outline>=old); old=outline end
p.weapon=nil
for n=1,15 do time=time+dt;frame();assert(outline<=old); old=outline end
p.weapon=w;dt=.25
for _,dir in ipairs({1,-1,0}) do
    local start=time
    msg('state',4,dir,start,start+9,false)
    local left
    for j=1,9 do
        time=start+(dir==0 and 9 or dir==1 and 3 or 1.5)*j/10
        frame()
        assert(split==(dir==1 and 5 or 4))
        assert(rail.green==(dir==1) and math.abs(rail.ratio-(dir==1 and j or 10-j)*.1)<1e-6)
        assert(not left or left==rail.x);left=rail.x
    end
end
msg('state',4,1,time,time+.6,false)
frame();assert(not rail.green and split==4 and math.abs(rail.ratio-.6/9)<1e-6)
for _,class in ipairs({'weapon_bz_wou','weapon_bz_erasure','weapon_bz_mirror'}) do
    p.weapon={GetClass=function() return class end}
    frame(true);time=time+1
    msg('state',3,0,0,time+8,false);frame(true)
    p.weapon=nil;time=time+3.5;frame()
    assert(seen[BZ.L(C.names[3])] and math.abs(rail.ratio-.5)<1e-6)
end
p['BZ.Puppet.Busy']=true;frame(true);p['BZ.Puppet.Busy']=false
p['BZ.Erasure.Active']=true;frame(true);p['BZ.Erasure.Active']=false
BZ.DuelHUDVisible=function() return true end;frame(true);BZ.DuelHUDVisible=nil
active.time_stop=true;active.mandom=true
p.weapon={GetClass=function() return 'weapon_bz_puppet' end};frame()
msg('state',0)
local V={}
V.__index=V
local function vec(x,y,z) return setmetatable({x,y,z},V) end
function V.__sub(a,b) return vec(a[1]-b[1],a[2]-b[2],a[3]-b[3]) end
function V.__add(a,b) return vec(a[1]+b[1],a[2]+b[2],a[3]+b[3]) end
function V.__mul(a,k) return vec(a[1]*k,a[2]*k,a[3]*k) end
function V:Dot(b) return self[1]*b[1]+self[2]*b[2]+self[3]*b[3] end
function V:LengthSqr() return self:Dot(self) end
function V:DistToSqr(b) return (self-b):LengthSqr() end
function V:GetNormalized() return self*(1/math.sqrt(self:LengthSqr())) end
function EyePos() return vec(0,0,0) end
function EyeAngles() return {Right=function() return vec(0,1,0) end,Up=function() return vec(0,0,1) end,Forward=function() return vec(1,0,0) end} end
local copies,shards,sprites=0,0,0
render={SetMaterial=noop,UpdateRefractTexture=function() copies=copies+1 end,
    DrawSprite=function() sprites=sprites+1 end,DrawQuad=function() shards=shards+1 end}
local frameNo,beams=1,0
function FrameNumber() return frameNo end
function p:GetModel() return self.model end
function p:GetBoneParent() return -1 end
function p:LookupBone(name)
    if self.model=='standard' then return name:find('_L_',1,true) and 1 or 2 end
end
function p:GetBoneMatrix(n)
    return {GetTranslation=EyePos,GetAngles=EyeAngles}
end
render.DrawBeam=function() beams=beams+1 end
SWEP={}
local original=include
function include(name) return original('weapons/weapon_bz_inverse/'..name) end
original('weapons/weapon_bz_inverse/cl_init.lua')
include=original
function SWEP:GetOwner() return p end
p.weapon=SWEP
p.model='standard'
SWEP:DrawWorldModel();SWEP:DrawWorldModel2();SWEP:DrawWorldModelTranslucent()
assert(beams==10 and SWEP.Instructions==BZ.L('weapon.inverse'))
frameNo=2; p.model='no hands'; SWEP:DrawWorldModel();assert(beams==10)
frameNo=3; p.model='standard'; p.FakeRagdoll={}; SWEP:DrawWorldModel();assert(beams==10)
p.FakeRagdoll=nil; SWEP:DrawWorldModel(); assert(beams==20)
msg('impact',vec(2000,0,0),0); assert(not funcs.Think)
for i=1,25 do msg('impact',vec(100,0,0),0) end
time=time+.1
fire('PostDrawTranslucentRenderables',true); assert(copies==0)
fire('PostDrawTranslucentRenderables'); assert(copies==1 and shards==70 and sprites==10)
time=time+1; fire('Think')
assert(not next(funcs.Think) and not next(funcs.PostDrawTranslucentRenderables))
msg('state',1,0,0,0,false); msg('impact',vec(100,0,0),7); fire('PostCleanupMap')
assert(not next(funcs.Think) and not next(funcs.HUDPaint) and not next(funcs.PostDrawTranslucentRenderables))
print('INVERSE client',frames,'HUD frames, 7 resolutions, RU/EN, impact cap and cleanup (mock draw API)')
