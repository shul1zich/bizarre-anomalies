-- Replay the actual packet readers and HUD. These are conservative text
-- metrics, not a claim about a particular GMod renderer or installed font.
SERVER=false; CLIENT=true; BZ={}
local locale=dofile('tests/fixtures/locale.lua')
BZ.SetLanguage('en')

local function no() return false end
local function yes() return true end
local function noop() end
local events,receive,actions,labels={},{},{},{}
local now=100
function include(n) return dofile('lua/'..n) end
function CreateMaterial(name,_,values)
    if name=='bz_requiem_warp' then return {SetTexture=noop} end
    assert(values['$ignorez']=='0'); return {} end
function CurTime() return now end
function IsValid(x) return type(x)=='table' end
function Color(r,g,b,a) return {r,g,b,a or 255} end
local width,height=1280,720
function ScrW() return width end
function ScrH() return height end
function IsFirstTimePredicted() return true end
function math.Clamp(x,l,h) return math.min(h,math.max(l,x)) end
KEY_LALT=81; MOUSE_WHEEL_UP=112; MOUSE_WHEEL_DOWN=113; TEXT_ALIGN_LEFT=0; TEXT_ALIGN_RIGHT=2
local p={Alive=yes}
local cylinders={}
function p:GetWeapon(class) return cylinders[class] end
local function gun(class)
    local w={GetOwner=function() return p end,SetClip1=function(self,n) self.clip=n end,
        SetDrum=function(self,d) self.chambers=d end}
    cylinders[class]=w
    return w
end
local rag
BZ.Body=function(q) return rag or q end
function LocalPlayer() return p end
function p:SetEyeAngles(v) self.angle=v end
local function key(k,id)
    if k=='Think' or k=='CreateMove' or id=='BZ.Schultz.Blood' then return id end
    return k
end
local all={}
hook={GetTable=function() return all end}
function hook.Add(k,id,f)
    all[k]=all[k] or {}; all[k][id]=f
    events[key(k,id)]=f
end
function hook.Remove(k,id)
    if all[k] then all[k][id]=nil end
    events[key(k,id)]=nil
end
local wheelUses,zoom,alt,step=0,0,false,false
local function selector() wheelUses=wheelUses+1 end
local function optics() zoom=zoom+1 end
hook.Add('PlayerBindPress','WeaponSelector_PlayerBindPress',selector)
hook.Add('HG.InputMouseApply','ChangeZoom',optics)
input={IsKeyDown=function(code) return code==KEY_LALT and alt end,WasMousePressed=function() return step end}
local triggered,played=0,{}
file={Exists=function(path,where)
    assert(where=='GAME')
    return path=='sound/weapons/easternfront/ptrd41/ptrd41_fp.wav' or path=='sound/m4a1/m4a1_dist.wav'
end}
sound={Play=function(path) played[#played+1]=path end}
util={PrecacheSound=function(path) assert(path=='schultz/quickdraw_trigger.wav') end}
concommand={Add=function(k,f) actions[k]=f end,GetTable=function() return actions end}
local data={}
local function read() assert(#data>0,'packet overread'); return table.remove(data,1) end
local sent,previous
net={Receive=function(k,f) receive[k]=f end,ReadBool=read,ReadVector=read,ReadEntity=read,WriteBool=function(v) previous=v end,ReadAngle=read,ReadUInt=read,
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
surface={PlaySound=function(path) if path=='schultz/quickdraw_trigger.wav' then triggered=triggered+1 end end,CreateFont=function(id,f) fonts[id]=f end,SetFont=function(id) selected=id end,
    GetTextSize=function(str) return measure(str,selected) end,SetDrawColor=noop,DrawPoly=noop,DrawRect=noop}
draw={NoTexture=noop,SimpleText=function(s,id,x,y,_,align,valign)
    local w,h=measure(s,id)
    if valign==1 then y=y-h*.5 end
    if align==TEXT_ALIGN_RIGHT then x=x-w end
    assert(x>=0 and x+w<=width and y>=0 and y+h<=height,'offscreen '..s)
    for _,q in ipairs(boxes) do
        assert(x+w<=q.x or x>=q.x+q.w or y+h<=q.y or y>=q.y+q.h,'overlap '..q.s..' and '..s..' @ '..width..' '..x..','..y..' vs '..q.x..','..q.y..' w '..q.w..' h '..q.h)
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
    if all.DrawOverlay and all.DrawOverlay['BZ.Revenant'] then all.DrawOverlay['BZ.Revenant']() end
end
local sizes={{640,480},{800,600},{1024,768},{1280,720},{1366,768},{1920,1080},{2560,1440},{3440,1440},{3840,2160}}
local f=BZ.Schultz.Forms[1]
local formOne=gun(BZ.Schultz.C.class)
assert(not events['BZ.Schultz.Hawk'] and not events.PostDrawTranslucentRenderables)
local layouts=0
local function russian(...)
    BZ.SetLanguage('ru')
    hud()
    for _,key in ipairs({...}) do
        assert(labels[BZ.L('schultz.'..key)],'missing RU '..key..' at '..width)
    end
    layouts=layouts+1
    BZ.SetLanguage('en')
end
for _,res in ipairs(sizes) do
    width,height=res[1],res[2]
    for i,id in ipairs(f.order) do
        packet('state',1,i,0,0,0,0,0,0,false,false,false,'',false,1,-1,1,-1,1,0)
        assert(formOne.clip==3 and formOne.chambers[2]==-1 and formOne.chambers[6]==0)
        formOne.chambers[1]=-1 -- simulated prediction must not change HUD count
        hud(); layouts=layouts+1
        assert(labels[f.names[id]] and labels['INACTIVE'] and labels.READY and labels['3'] and labels['∞'] and labels[f.name])
        assert(labels['SCHULTZ'] and labels[f.passive] and labels['ALT + WHEEL — SELECT'] and labels['E — USE'])
        russian('inactive','ready','wheel','use')
        for n=1,6 do
            now=now+.2
            packet('state',1,i,0,now+34,0,now+20,0,2^n-1,true,false,false,'',true,1,1,1,1,1,1)
            hud(); layouts=layouts+1
            assert(labels['ACTIVE'] and labels['SHOTS · '..n])
            assert(labels[f.names[id]] and labels['QUICK DRAW'] and labels.RICOCHET)
            if id=='pipe' then assert(labels['COOLDOWN  34.0s']) end
        end
        packet('state',1,i,0,0,0,0,0,0,false,false,false,'schultz.reload',false,0,0,0,0,0,0)
        hud(); layouts=layouts+1
        assert(labels['0'] and labels['RELOAD REQUIRED'])
        russian('reload')
        packet('state',1,i,0,0,now+40,0,0,0,false,false,false,'schultz.target',false,1,1,1,1,1,1)
        hud(); layouts=layouts+1
        assert(labels['COOLDOWN  40.0s'] and labels['NO VISIBLE TARGET'])
        russian('target')
        now=now+1.5; hud(); layouts=layouts+1
        assert(not labels['NO VISIBLE TARGET'])
        rag={}
        packet('state',1,i,0,0,0,0,0,0,false,true,false,'',false,1,1,1,1,1,1)
        hud(); layouts=layouts+1
        assert(labels['E ×2 — USE'] and labels.RAGDOLL and labels['RAGDOLL LOCKED'])
        assert(labels.CHARGED and labels['SIX IN ONE'])
        if id=='ricochet' then assert(labels['AMMO MODE CONFLICT']) end
        russian('rag','double','ragLock','charged')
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
packet('turn',42,false); assert(p.angle==42)
assert(not events.PlayerButtonDown)
local id='BZ.Schultz.Response'
local bind=all.PlayerBindPress[id]
local weps=all.PlayerBindPress.WeaponSelector_PlayerBindPress
local function wheelTest()
    local delta=1
    local cmd={GetMouseWheel=function() return delta end,SetMouseWheel=function(_,v) delta=v end}
    weps(p,'invnext',true); assert(wheelUses==1)
    alt=true; step=true
    assert(bind(p,'invnext',true,MOUSE_WHEEL_DOWN) and sent=='bz_schultz_cycle' and previous==false)
    assert(weps(p,'invprev',true,MOUSE_WHEEL_UP) and previous and wheelUses==1)
    assert(bind(p,'invprev',true,MOUSE_WHEEL_DOWN) and previous==false)
    all['HG.InputMouseApply'].ChangeZoom({cmd=cmd})
    assert(zoom==0 and delta==0,'no zoom')
    step=false; all['HG.InputMouseApply'].ChangeZoom({cmd=cmd}); assert(zoom==1)
    assert(not bind(p,'+use',true))
    delta=-1; events[id..'.Wheel'](cmd); assert(delta==0)
    alt=false; delta=1; events[id..'.Wheel'](cmd)
    assert(delta==1 and not bind(p,'invprev',true))
    weps(p,'invprev',true); assert(wheelUses==2)
end
wheelTest()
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
assert(triggered==0,'stance, switching, old instant turn and manual deploy are quiet')
do
    function FrameTime() return .016 end
    function math.NormalizeAngle(v) return (v+180)%360-180 end
    function math.AngleDifference(a,b) return math.NormalizeAngle(a-b) end
    BZ.Erasure={IsActive=no}
    local yaw=170
    local function point(x)
        return setmetatable({x=x},{__sub=function() return {Angle=function() return {p=5,y=yaw} end} end,
            __index={DistToSqr=function(a,b) return (a.x-b.x)^2 end}})
    end
    function p:EyePos() return point(0) end
    local a={Alive=yes,GetNoDraw=no,GetMaterial=no,IsDormant=no,LookupBone=no,WorldSpaceCenter=function() return point(20) end}
    local view={p=0,y=-175}
    local command={GetViewAngles=function() return {p=view.p,y=view.y} end,SetViewAngles=function(_,v) view=v end}
    local wall=false
    util.TraceLine=function() return {Hit=true,Entity=not wall and a or nil} end
    packet('turn',43,true); assert(p.angle==43 and triggered==1)
    packet('assist',true,a,now)
    assert(triggered==1 and events[id])
    events[id](command)
    assert(triggered==1 and view.p==5 and view.y==yaw,'first command snaps to torso')
    local mouse={cmd=command,angle={p=0,y=0}}
    all['HG.InputMouseApply'][id](mouse)
    assert(mouse.override_angle and mouse.angle.y==yaw,'native camera receives aim')
    packet('assist',true,a,now)
    now=now+.2; yaw=149; events[id](command)
    assert(triggered==1 and math.abs(math.AngleDifference(yaw,view.y))<30)
    now=now+.449; events[id](command)
    local final=view
    now=now+.0011; events[id](command)
    assert(not events[id] and not all['HG.InputMouseApply'][id] and view==final and triggered==1,'no snap back, no restart')
    packet('assist',true,a,now-.6501)
    assert(not events[id],'duplicate start rejected')
    packet('turn',44,true)
    packet('assist',true,a,now); events[id](command)
    wall=true; events[id](command); assert(not events[id] and triggered==2)
    now=now+1; wall=false
    packet('assist',true,a,now); packet('assist',false)
    assert(not events[id] and triggered==2,'assist without a confirmed turn is quiet')
    now=now+1; packet('assist',true,a,now)
    p.organism={otrub=true}; events[id](command)
    assert(not events[id] and triggered==2)
    p.organism=nil
    now=now+2; packet('assist',true,a,now-1)
    assert(not events[id],'late assist stays expired')
    packet('assist',true,a,now-.4)
    now=now+.251; events[id](command)
    assert(not events[id],'arrival delay cannot extend the 650ms server window')
end
-- Simulate the short PVS delay, a transition to a ragdoll and render cleanup.
local lit,drawn,blend,ignore,depth,lighting,override={},0,1,false,false,false
local victim={Alive=yes,IsPlayer=yes,IsDormant=yes,UserID=function() return 55 end}
local body={IsDormant=no}
local current=victim
function Entity(id) assert(id==7); return victim end
function GetViewEntity() return p end
BZ.Body=function(q) if q==victim then return current end return rag or q end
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
assert(all.PlayerBindPress.WeaponSelector_PlayerBindPress==selector and all['HG.InputMouseApply'].ChangeZoom==optics)
assert(not all.PlayerBindPress[id] and not events[id..'.Wheel'])
-- Predicted primary returns silently. Only the server receipt spends the
-- local drum and invokes B32 recoil. A remote report cannot alter it.
SWEP={}
dofile('lua/weapons/weapon_bz_schultz/shared.lua')
local shot={Drum={1,1,1,1,1,1},n=6,GetNWBool=yes,GetOwner=function() return p end,
    GetClass=function() return BZ.Schultz.C.class end,Primary={Wait=.2,Ammo='.357 Magnum'},
    SetClip1=function(self,n) self.n=n end,SetDrum=function(self,d) self.netDrum=d end}
setmetatable(shot,{__index=SWEP})
local recoil=0
weapons={GetStored=function(name)
    if name=='weapon_ptrs' then return {Primary={Damage=320,Force=320},SprayRand={}} end
    return {CanUse=yes,PrimarySpread=function(w)
        assert(w.Primary.Ammo=='14.5x114mm B32' and w.RecoilMul==.8 and w.addSprayMul==1)
        recoil=recoil+1
    end}
end}
function table.Copy(t) local r={} for k,v in pairs(t) do r[k]=v end return r end
assert(shot:Shoot()==false and #played==0 and shot.n==6)
do
    local function unload(w)
        if w:CanUse() then w:SetClip1(0); w.drawBullet=nil end
    end
    actions.hg_unload_ammo=unload
    unload(shot)
    assert(shot.n==6 and shot:CanUse(),'blocked HG UNLOAD may not zero the local clip')
    if os.getenv('BZ_FORM_I_ONLY')~='1' then
        local first,ang=SWEP,Angle
        SWEP={}; Angle=noop
        dofile('lua/weapons/weapon_bz_schultz_ii/shared.lua')
        local second=setmetatable({n=5,SetClip1=shot.SetClip1},{__index=SWEP})
        unload(second)
        assert(second.n==5 and second:CanUse(),'REQUIEM local UNLOAD')
        SWEP=first; Angle=ang
    end
    actions.hg_unload_ammo=nil
end
packet('six',shot,{x=10})
assert(shot.n==0 and BZ.Schultz.Count(shot.netDrum)==0 and recoil==1 and shot.RecoilMul==.4 and shot.Primary.Ammo=='.357 Magnum')
assert(#played==1 and played[1]==BZ.Schultz.C.sixNear)
packet('six',false,{x=4000})
assert(#played==2 and played[2]=='m4a1/m4a1_dist.wav' and recoil==1)
assert(triggered==2)
packet('state',0); hud(); assert(not next(labels))
assert(not events['BZ.Schultz.Hawk'] and not events.PostDrawTranslucentRenderables)
assert(not actions.bz_schultz_menu)
print('SCHULTZ HUD bounds, labels and non-overlap at 9 sizes / '..layouts..' mocked layouts, ALT wheel, timed assist, owner cue, B32 prediction, fallback audio, BLOOD HUNTER cleanup')

if os.getenv('BZ_FORM_I_ONLY')=='1' then return end
-- Separate reliable channel, wheel guards, native Q menu and funeral card.
function math.Round(x,n) local f=10^(n or 0); return math.floor(x*f+.5)/f end
function CreateClientConVar(_,value) return {GetFloat=function() return tonumber(value) end} end
function p:GetActiveWeapon() return nil end
local atlas=dofile('lua/bizarre/revenant/cl_lettering.lua')
local lookup={}
for name,g in pairs(atlas) do lookup[g[1]*1024+g[2]]=name end
local texture
local blurAmount,colourAmount=0,0
function Material(path)
    if path=='pp/blurscreen' then return {SetFloat=function(_,k,v) assert(k=='$blur'); blurAmount=v end,Recompute=noop} end
    return path:match('/([^/]+)%.png$') or {}
end
function file.Find(path,where)
    assert(path=='materials/bizarre_anomalies/mori/*.png' and where=='GAME')
    local out={}
    for id in ('anatomy bezel bloom boss brass charged clasp cracks cross crown dial drum duel etch eye gleam arc slit seal hour icon1 icon2 icon3 icon4 icon5 icon6 icon7 icon8 iris lettering loader mark minute palm palm0 palm1 patina pointer pupil rimlight runes scroll shadow skull slash smoke socket spent star ticks tube'):gmatch('%S+') do
        assert(io.open('materials/bizarre_anomalies/mori/'..id..'.png','rb')):close()
        out[#out+1]=id..'.png'
    end
    return out,{}
end
function surface.SetMaterial(m) texture=m end
function surface.DrawTexturedRectRotated(x,y,w,h,ang) labels[texture]=true end
function surface.DrawTexturedRectUV(x,y,w,h,u,v)
    assert(texture=='lettering')
    local name=assert(lookup[u*2048*1024+v*1024])
    labels[name]=true
    boxes[#boxes+1]={s=name,x=x,y=y,w=w,h=h}
end
hg={radialOptions={}}
TEXT_ALIGN_CENTER=1
Vector=Vector or function() return {} end
include('bizarre/sh_revenant.lua')
include('bizarre/cl_revenant.lua')
local formTwo=gun(BZ.Revenant.C.class)
dofile('tests/fixtures/mori.lua')
local function revenant(slot,death,active,mask,cd)
    data={true,slot,active,death,mask,cd,cd,cd,cd,cd,cd,cd,now+4,slot==6 and now+3 or 0,0,slot,1,1,-1,0,1,0,0,0,0,0,0,0,0,100}
    receive.bz_rev_state()
    if death==0 then assert(formTwo.clip==3 and #formTwo.chambers==5 and formTwo.chambers[3]==-1) end
    assert(#data==0)
end
-- Cyrillic labels use the runtime font, English labels retain the original atlas.
locale.width=function(s) return measure(s,selected) end
function draw.SimpleTextOutlined(name,id,x,y)
    local w,h=measure(name,id)
    local k=locale.pushed and locale.scale or 1
    labels[name]=true
    boxes[#boxes+1]={s=name,x=x-w*k/2,y=y-h*k/2,w=w*k,h=h*k}
end
local seen=0
for _,pair in ipairs(sizes) do
    width,height=pair[1],pair[2]
    for _,language in ipairs({'ru','en'}) do
        BZ.SetLanguage(language)
        for stance=1,2 do
            rag=stance==2 and {} or nil
            for slot=1,#BZ.Revenant.C.order do
                for _,cd in ipairs({0,now+30}) do
                    revenant(slot,0,cd==0,cd==0 and 1 or 0,cd)
                    hud()
                    now=now+.25
                    hud()
                    local rev=BZ.Revenant.C
                    local active='!'..rev.names[rev.order[slot]]
                    assert(labels['THE REVENANT'] and labels[active] and labels.bezel and labels.socket,active)
                    if slot==1 and rag then assert(labels[BZ.L('mori.rag')]) end
                    for _,box in ipairs(boxes) do
                        assert(box.y+box.h<height*.82 and box.y>0,box.s..' leaves safe area')
                        assert(box.x>=0 and box.x+box.w<=width,box.s..' clipped')
                        if box.s==active then
                            assert(box.x+box.w*.02>=width*.018+211*math.max(.59,math.min(width/1920,height/1080)),'title behind drum')
                        end
                    end
                    seen=seen+1
                end
            end
        end
    end
    rag=nil
    local released=0
    function p:ConCommand(k) assert(k=='soundfade 0 1'); released=released+1 end
    revenant(2,now+2,false,0,0)
    p.Alive=no
    now=now+.7
    labels={}; boxes={}
    all.DrawOverlay['BZ.Revenant']() -- no HUDPaint during Z-City death veto
    assert(labels['!REINCARNATION'] and labels.dial and labels.minute and not labels.socket)
    now=now+1.6; hud(); assert(labels.RETURNING)
    events.radialOptions()
    assert(#hg.radialOptions==0)
    p.Alive=no
    fakeTimer=now+30
    revenant(1,0,false,0,0); hud()
    assert(labels.RETURNING and fakeTimer and released==0,'early packet must not beat engine spawn')
    p.Alive=yes; hud()
    assert(not fakeTimer and labels.dial and released==1,'live return starts closing clock')
    now=now+.7; hud(); assert(labels.socket and not labels.dial and not all.DrawOverlay['BZ.Revenant'])
    assert(released==1)
    seen=seen+1
end
p.ConCommand=function() error('cannot unmute a fresh blackout') end
p.new_organism={otrub=true}
revenant(1,now+2,false,0,0)
now=now+2; revenant(1,0,false,0,0); hud()
p.new_organism=nil
p.ConCommand=nil
now=now+.7; hud()
revenant(1,0,true,0,0)
events.radialOptions()
assert(#hg.radialOptions==1 and hg.radialOptions[1][2]:find('REINCARNATION'))
hg.radialOptions[1][1]()
assert(sent=='bz_rev_return')
alt=true
assert(events.PlayerBindPress(p,'invnext',true,MOUSE_WHEEL_DOWN) and sent=='bz_rev_cycle')
rag={}
now=now+.1
sent=nil
local turn={GetMouseWheel=function() return 1 end,SetMouseWheel=function(self,x) self.delta=x end}
all.CreateMove['BZ.Revenant.Wheel.Wheel'](turn)
assert(turn.delta==0 and sent=='bz_rev_cycle')
sent=nil
events.PlayerBindPress(p,'invprev',true,MOUSE_WHEEL_UP)
assert(not sent,'duplicate wheel command')
rag=nil
data={true,victim,false,{p=0,y=0},now+.6}
receive.bz_rev_assist()
assert(triggered==3 and events['BZ.Revenant'])
now=now+.61
events['BZ.Revenant']({})
assert(not events['BZ.Revenant'])
data={false}
receive.bz_rev_state()
assert(not events.radialOptions and not all.HUDPaint['BZ.Revenant'])
assert(all.PlayerBindPress.WeaponSelector_PlayerBindPress==selector and all['HG.InputMouseApply'].ChangeZoom==optics)
print('REVENANT HUD + countdown',seen,'mock layouts, private Q action, ALT wheel, camera and cleanup')
local id='BZ.Revenant.Vision'
local R=BZ.Revenant
local stopped,plays,cuts=0,0,0
local score='schultz/requiem/descent.wav'
local exists=file.Exists
function file.Exists(path,where)
    return path=='sound/'..score or exists(path,where)
end
function CreateSound(q,name)
    if name==score then
        assert(q==p)
        return {SetSoundLevel=noop,PlayEx=function() plays=plays+1 end,Stop=function() cuts=cuts+1 end}
    end
    return {PlayEx=noop,ChangeVolume=noop,ChangePitch=noop,Stop=function() stopped=stopped+1 end}
end
data={now+30,p,now}; receive.bz_rev_visions()
assert(R.silenced and all.Think[id] and all.PostDrawTranslucentRenderables[id])
data={true,p}; receive.bz_rev_shade()
all.Think[id]()
local film='BZ.Revenant.Descent'
local warps,painted=0,{}
cam.Start2D=noop; cam.End2D=noop; surface.DrawTexturedRect=noop
render=render or {}
render.SetMaterial=noop
mesh={Begin=noop,End=noop,Position=noop,Color=noop,TexCoord=noop,AdvanceVertex=noop}
render.GetScreenEffectTexture=noop
render.UpdateScreenEffectTexture=function() warps=warps+1 end
surface.DrawTexturedRectUV=noop
surface.DrawTexturedRectRotated=function(x,y,w,h,ang)
    assert(x==x and y==y and ang==ang and w>0 and h>0)
    painted[texture]=true
end
function DrawColorModify(t) colourAmount=t['$pp_colour_colour']; assert(t['$pp_colour_colour']>=0 and t['$pp_colour_colour']<=1) end
local start=now
local function frame(sec)
    now=start+sec
    painted={}
    all.RenderScreenspaceEffects[film]()
    all.DrawOverlay[film]()
end
frame(.18); assert(warps==1)
frame(.84); assert(painted.chasm and painted.ember)
local fx={SoundName='outside',Volume=1}
assert(all.EntityEmitSound[film](fx) and fx.Volume<.22)
assert(not all.EntityEmitSound[film]({SoundName=score}))
data={now+30,p,now}; receive.bz_rev_visions()
frame(2.42); assert(plays==1 and painted.current and painted.honey and painted.glaze)
frame(3.78); assert(painted.chasm)
frame(4.3); assert(painted.ember and painted.pupil and painted.glaze)
frame(4.58); assert(not painted.rift and painted.ember and warps>1)
local oldBlur,oldColour=blurAmount,colourAmount
local oldVolume=0
for _,sec in ipairs({4.8,5.2,5.65,6,6.21}) do
    frame(sec)
    local env={SoundName='outside',Volume=1}
    all.EntityEmitSound[film](env)
    assert(not painted.rift and blurAmount<oldBlur and colourAmount>oldColour)
    assert(env.Volume>oldVolume and env.Volume<=1)
    oldBlur,oldColour,oldVolume=blurAmount,colourAmount,env.Volume
end
frame(6.48); assert(not next(painted) and colourAmount>.999 and oldVolume>.93)
data={0}; receive.bz_rev_visions()
assert(not R.silenced and not all.PostDrawTranslucentRenderables[id] and all.Think[id])
data={false}; receive.bz_rev_shade()
all.Think[id]()
assert(not all.Think[id] and cuts==1 and not all.DrawOverlay[film] and not all.EntityEmitSound[film])
data={now+30,p,now}; receive.bz_rev_visions()
now=now+6.5
local orig=util.TraceLine
local oldRand=math.Rand
local oldAngle=Angle
local vec={}; setmetatable(vec,{__add=function() return vec end,__mul=function() return vec end})
function p:EyePos() return vec end
function p:EyeAngles() return {y=0} end
function p:GetAimVector() return vec end
getmetatable(vec).__sub=getmetatable(vec).__add
math.Rand=function(a,b) return a end
Angle=function() return {Forward=function() return vec end} end
util.TraceLine=function() return {StartSolid=true} end
all.Think[id]()
util.TraceLine=orig; math.Rand=oldRand; Angle=oldAngle
assert(cuts==2 and not all.DrawOverlay[film] and R.silenced and all.PostDrawTranslucentRenderables[id])
all.ZB_EndRound[id]()
assert(not R.silenced and not all.Think[id])
data={now+30,p,now}; receive.bz_rev_visions()
p.Alive=no; all.Think[id](); p.Alive=yes
assert(cuts==3 and not R.silenced and not all.Think[id] and not all.RenderScreenspaceEffects[film])
data={now+30,p,now}; receive.bz_rev_visions()
now=now+30
all.Think[id]()
assert(not R.silenced and not all.Think[id] and not all.PostDrawTranslucentRenderables[id])
print('REVENANT victim shade, independent cancellation, exact expiry and cleanup')
do
    local sprites,warps,maxWidth=0,0,0
    local project=include('bizarre/revenant/cl_descent.lua')
    local drawScene=project({capture=noop,veil=function(q) assert(q>=0 and q<=1) end,
        sprite=function(k,x,y,w,h,ang,a)
            assert(x==x and y==y and ang==ang and w>0 and h>0 and a>0 and a<=1)
            assert(math.abs(x)+math.abs(y)+w+h<maxWidth*64)
            sprites=sprites+1
        end,
        warp=function(t,w,h,f) assert(f>=0 and f<=1); warps=warps+1 end
    })
    local frames=0
    for _,pair in ipairs(sizes) do
        maxWidth=pair[1]
        local count={}
        for _,lite in ipairs({false,true}) do
            sprites=0; warps=0
            drawScene(-1,pair[1],pair[2],lite)
            drawScene(6.5,pair[1],pair[2],lite)
            assert(sprites==0 and warps==0)
            for i=0,389 do
                drawScene(i/60,pair[1],pair[2],lite)
                frames=frames+1
            end
            count[lite]=sprites
            assert((warps==0)==lite)
        end
        assert(count[true]>0 and count[true]<count[false]*.5)
    end
    print('FINAL REQUIEM projection',frames,'sampled frames, full/lite, bounded sprites, no lite distortion')
end

do
    local v,h,other={},{},{}
    local killed={}
    OOSDSound={Play=function(ent,k) return k end,Stop=function(k) killed[k]=true end}
    OOSDUnion={CEvent={val=v,vih=h}}
    local original=OOSDSound.Play
    R.WatchUnion()
    local callback=assert(load('return function(ent) local x=OOSDSound.Play(ent,91); return x end','@addons/OOSD/lua/oosd_union/cl_union.lua'))()
    assert(callback(v)==91 and OOSDSound.Play(v,92)==92)
    data={other,h}; receive.bz_rev_ritual_stop()
    assert(OOSDUnion.CEvent and not next(killed))
    data={v,h}; receive.bz_rev_ritual_stop()
    assert(not OOSDUnion.CEvent and killed[91] and not killed[92])
    R.UnwatchUnion()
    assert(original==OOSDSound.Play)
    print('OOSD client contract / matched CEvent and ritual sound only')
end

do
    local sight='BZ.Revenant.Sight'
    math.Rand=function(lo,hi) return (lo+hi)*.5 end
    local q={IsPlayer=yes,Alive=yes,UserID=function() return 10 end,IsDormant=no}
    local shown=0
    Entity=function(i) assert(i==19);return q end
    BZ.Body=function(a) return a end
    halo={Add=function(group,_,_,_,_,_,through)
        assert(group[1]==q and #group==1 and through)
        shown=shown+1
    end}
    data={19,10,now+1}; receive.bz_rev_aura()
    all.PreDrawHalos[sight](); now=now+1; all.PreDrawHalos[sight]()
    assert(shown==1 and not all.PreDrawHalos[sight])
    data={19,10,-1}; receive.bz_rev_aura()
    now=now+2; all.PreDrawHalos[sight]()
    data={19,10,0}; receive.bz_rev_aura()
    all.PreDrawHalos[sight]()
    assert(shown==2 and not all.PreDrawHalos[sight])
    data={true,p}; receive.bz_rev_shade()
    all.Think[id]()
    assert(all.PostDrawTranslucentRenderables[id] and not R.silenced and not all.DrawOverlay[film])
    data={false}; receive.bz_rev_shade()
    assert(not all.Think[id])
    data={77,now+4,2}; receive.bz_rev_grip()
    data={78,now+3,1}; receive.bz_rev_grip()
    data={77,0,0}; receive.bz_rev_grip()
    local lines=0
    draw.SimpleTextOutlined=function() lines=lines+1 end
    surface.DrawTexturedRect=noop
    all.HUDPaint[sight](); now=now+3; all.HUDPaint[sight]()
    assert(lines==1 and not all.HUDPaint[sight])
    print('REVENANT healing, barrel, passive vision and concurrent victim packets')
end
dofile('tests/fixtures/eye_mesh.lua')
