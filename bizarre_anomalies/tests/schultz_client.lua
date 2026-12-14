-- Replay the actual packet readers and HUD. These are conservative text
-- metrics, not a claim about a particular GMod renderer or installed font.
SERVER=false; CLIENT=true; BZ={}
local function no() return false end
local function yes() return true end
local function noop() end
local events,receive,actions,labels={},{},{},{}
local now=100
function include(n) dofile('lua/'..n) end
function CreateMaterial(_,_,values) assert(values['$ignorez']=='0'); return {} end
function CurTime() return now end
function IsValid(x) return type(x)=='table' end
function Color(r,g,b,a) return {r,g,b,a or 255} end
local width,height=1280,720
function ScrW() return width end
function ScrH() return height end
function IsFirstTimePredicted() return true end
function math.Clamp(x,l,h) return math.min(h,math.max(l,x)) end
MOUSE_MIDDLE=109; TEXT_ALIGN_LEFT=0; TEXT_ALIGN_RIGHT=2
local p={Alive=yes}
local rag
BZ.Body=function(q) return rag or q end
function LocalPlayer() return p end
function p:SetEyeAngles(v) self.angle=v end
local function key(k,id) return (k=='Think' or id=='BZ.Schultz.Blood') and id or k end
hook={Add=function(k,id,f) events[key(k,id)]=f end,Remove=function(k,id) events[key(k,id)]=nil end}
concommand={Add=function(k,f) actions[k]=f end}
local data={}
local function read() assert(#data>0,'packet overread'); return table.remove(data,1) end
local sent
net={Receive=function(k,f) receive[k]=f end,ReadBool=read,ReadAngle=read,ReadUInt=read,
    ReadInt=read,ReadFloat=read,ReadString=read,WriteUInt=noop,Start=function(id) sent=id end,SendToServer=noop}
local function packet(k,...)
    data={...}
    receive['bz_schultz_'..k]()
    assert(#data==0,'unread owner state')
end
local fonts,selected={},nil
local boxes={}
local function measure(s,id)
    local f=fonts[id]
    local n=utf8.len(s)
    return math.ceil(f.size*.61*n),f.size
end
surface={PlaySound=noop,CreateFont=function(id,f) fonts[id]=f end,SetFont=function(id) selected=id end,
    GetTextSize=function(str) return measure(str,selected) end,SetDrawColor=noop,DrawPoly=noop,DrawRect=noop}
draw={NoTexture=noop,SimpleText=function(s,id,x,y,_,align)
    local w,h=measure(s,id)
    if align==TEXT_ALIGN_RIGHT then x=x-w end
    assert(x>=0 and x+w<=width and y>=0 and y+h<=height,'offscreen '..s)
    for _,q in ipairs(boxes) do
        assert(x+w<=q.x or x>=q.x+q.w or y+h<=q.y or y>=q.y+q.h,'overlap '..q.s..' and '..s)
    end
    boxes[#boxes+1]={s=s,x=x,y=y,w=w,h=h}
    labels[s]=true
end}
game={SinglePlayer=no}; gui={IsGameUIVisible=no}; vgui={CursorVisible=no}
dofile('lua/bizarre/sh_schultz.lua')
dofile('lua/bizarre/cl_schultz.lua')
local function hud()
    labels={}; boxes={}
    events.HUDPaint()
end
local sizes={{640,480},{800,600},{1024,768},{1280,720},{1366,768},{1920,1080},{2560,1440},{3440,1440},{3840,2160}}
local f=BZ.Schultz.Forms[1]
assert(not events['BZ.Schultz.Hawk'] and not events.PostDrawTranslucentRenderables)
local layouts=0
for _,res in ipairs(sizes) do
    width,height=res[1],res[2]
    for i,id in ipairs(f.order) do
        packet('state',1,i,0,0,0,0,0,0,false,false,false,'',false,1,-1,1,-1,1,0)
        hud(); layouts=layouts+1
        assert(labels[f.names[id]] and labels['INACTIVE'] and labels.READY and labels['3'] and labels['∞'] and labels[f.name])
        assert(labels['SCHULTZ'] and labels[f.passive] and labels['СКМ   ВЫБОР'] and labels['E — ПРИМЕНИТЬ'])
        for n=1,6 do
            now=now+.2
            packet('state',1,i,0,now+34,0,now+20,0,2^n-1,true,false,false,'',true,1,1,1,1,1,1)
            hud(); layouts=layouts+1
            assert(labels['ACTIVE'] and labels['ACTIVE · '..n..(n==1 and ' SHOT' or ' SHOTS')])
            assert(labels[f.names[id]] and labels['QUICK DRAW'] and labels.RICOCHET)
            if id=='pipe' then assert(labels['COOLDOWN  34.0s']) end
        end
        packet('state',1,i,0,0,0,0,0,0,false,false,false,'RELOAD REQUIRED',false,0,0,0,0,0,0)
        hud(); layouts=layouts+1
        assert(labels['0'] and labels['RELOAD REQUIRED'])
        packet('state',1,i,0,0,now+40,0,0,0,false,false,false,'NO VISIBLE TARGET',false,1,1,1,1,1,1)
        hud(); layouts=layouts+1
        assert(labels['COOLDOWN  40.0s'] and labels['NO VISIBLE TARGET'])
        now=now+1.5; hud(); layouts=layouts+1
        assert(not labels['NO VISIBLE TARGET'])
        rag={}
        packet('state',1,i,0,0,0,0,0,0,false,true,false,'',false,1,1,1,1,1,1)
        hud(); layouts=layouts+1
        assert(labels['E ×2 — ПРИМЕНИТЬ'] and labels.RAGDOLL and labels['RAGDOLL LOCKED'])
        assert(labels.CHARGED and labels['SIX IN ONE'])
        if id=='ricochet' then assert(labels['AMMO MODE CONFLICT']) end
        rag=nil
        if id=='six' then
            packet('state',1,i,0,0,0,0,0,0,false,false,false,'',false,1,1,0,1,1,1)
            hud(); layouts=layouts+1
            assert(labels['FULL DRUM REQUIRED'])
            packet('state',1,i,0,0,0,0,now+30,0,false,false,false,'',false,-1,-1,-1,-1,-1,-1)
            hud(); layouts=layouts+1; assert(labels['COOLDOWN  30.0s'])
        end
    end
end
packet('turn',42); assert(p.angle==42)
events.PlayerButtonDown(p,MOUSE_MIDDLE); assert(sent=='bz_schultz_cycle')
actions.bz_schultz_activate(); assert(sent=='bz_schultz_activate')
local held
function p:GetActiveWeapon() return held end
packet('state',1,1,0,0,0,0,0,0,false,false,true,'',false,1,1,1,1,1,1)
assert(events['BZ.Schultz.Draw'])
held={GetClass=function() return BZ.Schultz.C.class end,deadline=12,deploy=12,
    GetDeploy=function(w) return w.deadline end,SetDeploy=function(w,n) w.deadline=n end,
    Deploy_End=function(w) w:SetDeploy(0); w.deploy=nil end}
events['BZ.Schultz.Draw']()
assert(not held.deploy and held.deadline==0 and not events['BZ.Schultz.Draw'])
assert(events['BZ.Schultz.Hawk'] and events.PostDrawTranslucentRenderables)
-- Simulate the short PVS delay, a transition to a ragdoll and render cleanup.
local lit,drawn,blend,ignore,depth,lighting,override={},0,1,false,false,false
local victim={Alive=yes,IsPlayer=yes,IsDormant=yes,UserID=function() return 55 end}
local body={IsDormant=no}
local current=victim
function Entity(id) assert(id==7); return victim end
function GetViewEntity() return p end
BZ.Body=function(q) if q==victim then return current end return q end
function Material() return {} end
cam={IgnoreZ=function(v) ignore=v end}
render={GetColorModulation=function() return 1,1,1 end,GetBlend=function() return blend end,
    SetColorModulation=noop,SetBlend=function(v) blend=v end,OverrideDepthEnable=function(v) depth=v end,
    SuppressEngineLighting=function(v) lighting=v end,MaterialOverride=function(v) override=v end}
local function drawing(e)
    assert(e==current and ignore and depth and lighting and override)
    drawn=drawn+1; lit[drawn]=blend
end
body.DrawModel=drawing; victim.DrawModel=drawing
local blood='BZ.Schultz.Blood'
packet('blood',7,55,now+.5)
events[blood](false,false,false)
assert(drawn==0)
victim.IsDormant=no
now=now+.04; events[blood](false,false,false)
current=body
now=now+.38; events[blood](false,false,false)
assert(drawn==2 and lit[1]>lit[2] and blend==1 and not ignore and not depth and not lighting and not override)
now=now+.081; events[blood](false,false,false)
assert(not events[blood] and drawn==2 and events.PostDrawTranslucentRenderables)
packet('blood',7,55,now+.5)
packet('state',0)
assert(not events[blood],'owner reset clears reveal')
-- Client prediction spends five additional chambers, delegates exactly
-- one to native PrimaryShoot, and never invokes the ordinary bullet path.
SWEP={}
dofile('lua/weapons/weapon_bz_schultz/shared.lua')
local shot={Drum={-1,1,1,1,1,1},n=6,GetNWBool=yes,GetNWInt=function() return 0 end,
    SetClip1=function(self,n) self.n=n end,SetDrum=function(self,d) self.netDrum=d end}
setmetatable(shot,{__index=SWEP})
weapons={GetStored=function() return {ShiftDrum=noop,FireBullet=function() error('extra predicted bullet') end} end}
shot:ShiftDrum(1); shot:FireBullet()
assert(shot.n==1 and BZ.Schultz.Count(shot.netDrum)==0 and not shot.BZShotSix)
packet('state',0); hud(); assert(not next(labels))
assert(not events['BZ.Schultz.Hawk'] and not events.PostDrawTranslucentRenderables)
assert(not actions.bz_schultz_menu)
print('SCHULTZ HUD bounds, labels and non-overlap at 9 sizes / '..layouts..' mocked layouts, controls, delayed deploy, prediction, BLOOD HUNTER cleanup')
