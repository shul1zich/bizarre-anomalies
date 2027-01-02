-- Simulate actual net receivers and client callbacks, including HG rendering.
CLIENT=true;SERVER=false;BZ={}
local lang=dofile('tests/fixtures/locale.lua')
local function noop() end
local function no() return false end
function isfunction(f) return type(f)=='function' end
function IsValid(e) return type(e)=='table' and not e.removed end
local t,width,height=100,1920,1080
function CurTime() return t end
function FrameTime() return 1/60 end
function ScrW() return width end
function ScrH() return height end
function Vector() return {x=0,y=0,z=0} end
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
function math.Clamp(x,min,max) return math.min(max,math.max(min,x)) end
function math.Round(x) return math.floor(x+.5) end
OBS_MODE_NONE=0
local ents,patches,rx,timers,hooks,queue={},{},{},{},{},{}
function Entity(i) return ents[i] end
function LocalPlayer() return Entity(1) end
local function entity(i,player)
    local e={id=i,uid=i+10,player=player,children={},shadow=true,nodraw=false}
    function e:IsPlayer() return self.player end
    function e:Alive() return not self.dead end
    function e:GetObserverMode() return 0 end
    e.IsRagdoll=no
    function e:EntIndex() return i end
    function e:UserID() return self.uid end
    function e:GetActiveWeapon() return self.weapon end
    function e:DrawShadow(on) self.shadow=on end
    function e:GetChildren() return self.children end
    function e:GetParent() return self.parent end
    function e:GetNoDraw() return self.nodraw end
    function e:SetNoDraw(on) self.nodraw=on end
    function e:GetInternalVariable() return not self.shadow end
    function e:GetEyeTrace() return {Entity=ents[2]} end
    function e:GetCustomCollisionCheck() return self.custom end
    function e:SetCustomCollisionCheck(on) self.custom=on end
    e.GetNWEntity=no;e.GetNWBool=no;e.KeyDown=no;e.CollisionRulesChanged=noop
    ents[i]=e
    return e
end
local p,q,w,a,b,z=entity(1,true),entity(2,true),entity(3),entity(4),entity(5),entity(6,true)
q.weapon=w;q.children={a,b};a.parent=q;b.parent=q;b.nodraw=true;b.shadow=false
local function read()
    assert(#queue>0,'net underflow')
    return table.remove(queue,1)
end
local reports,values=0,{}
net={Receive=function(k,f) rx[k]=f end,ReadBool=read,ReadString=read,ReadUInt=read,ReadFloat=read,ReadEntity=read,
    Start=function(k) assert(k=='bz_hitman_vision' or k=='bz_hitman_reveal');values={} end,WriteUInt=function(n) values[#values+1]=n end,
    SendToServer=function() reports=reports+1 end}
local function deliver(k,...)
    queue={...};rx['bz_'..k]();assert(#queue==0,k)
end
local function presence(e,mode)
    deliver('hitman_presence',e.id,e.uid,mode)
end
local function state(x,n,hidden,ends,mask)
    deliver('hitman_state',false,x*2,n,3,1,t+59,hidden or false,ends or 0,mask~=nil,mask)
end
timer={Create=function(k,dt,n,fn) timers[k]=fn end,Remove=function(k) timers[k]=nil end}
hook={Add=function(k,id,f) hooks[k]=hooks[k] or {};hooks[k][id]=f end,
    Remove=function(k,id) if hooks[k] then hooks[k][id]=nil end end}
local function event(k,...)
    for _,f in pairs(hooks[k] or {}) do
        local r=f(...)
        if r~=nil then return r end
    end
end
local loaded,vertices,labels,arcs,remaining=0,0,{},0,0
function Material(k) loaded=loaded+1;return k end
function CreateSound(e,path)
    assert(e==p)
    local item={started=0}
    function item:PlayEx(vol) self.active=true;self.started=self.started+1;self.volume=vol end
    function item:IsPlaying() return self.active end
    function item:ChangeVolume(vol) self.volume=vol end
    function item:Stop() self.active=false end
    patches[path]=item
    return item
end
surface={CreateFont=noop,SetMaterial=noop,SetDrawColor=noop,DrawTexturedRect=noop,DrawLine=noop,
    DrawPoly=function(quad) assert(#quad==4);arcs=arcs+1 end}
draw={NoTexture=noop,SimpleTextOutlined=function(text,_,x,y)
    assert(x>=0 and x<width and y>0 and y<height*.67)
    labels[#labels+1]=text
end}
BZ.DrawLabel=function(_,name,font,x,y) draw.SimpleTextOutlined(name,font,x,y) end
TEXT_ALIGN_CENTER=1;MATERIAL_QUADS=7
render={SetMaterial=noop}
mesh={Begin=function(kind,n) assert(kind==MATERIAL_QUADS and remaining==0);remaining=n*4 end,
    Position=function(v) assert(v.x>=0 and v.x<width and v.y>=0 and v.y<height*.67) end,
    TexCoord=function(_,u,v) assert(u>=0 and u<=1 and v==v) end,Color=noop,
    AdvanceVertex=function() vertices=vertices+1;remaining=remaining-1 end,
    End=function() assert(remaining==0) end}
local native=function() return true end
local nativeEye=function() return {Hit=true,Entity=q} end
hg={eyeTrace=nativeEye,renderOverride=native}
DrawPlayerRagdoll=native
dofile('lua/bizarre/sh_config.lua')
BZ.AnomalyActive=no
dofile('lua/bizarre/sh_erasure.lua')
dofile('lua/bizarre/cl_erasure.lua')
dofile('lua/bizarre/hitman/sh_hitman.lua')
dofile('lua/bizarre/hitman/cl_watcher.lua')
dofile('lua/bizarre/hitman/cl_hitman.lua')
local H=BZ.Hitman
SWEP={}
function include(n) return dofile('lua/weapons/'..H.class..'/'..n) end
include('cl_init.lua')
assert(SWEP.Instructions==BZ.L('weapon.hitman') and SWEP:PreDrawViewModel())
local function quiet()
    assert(not next(timers) and not H.hudPass)
    assert(hg.eyeTrace==nativeEye and hg.renderOverride==native and DrawPlayerRagdoll==native)
    for k,set in pairs(hooks) do assert(not next(set),k) end
    for name,item in pairs(patches) do assert(not item.active,name) end
end
local corpse=entity(9)
corpse.IsRagdoll=function() return true end
corpse.GetClass=function() return 'prop_ragdoll' end
corpse.GetNWEntity=function(_,key) if key=='ply' then return q end end
corpse.GetNWString=function() return 'Alias' end
q.GetNWEntity=function(_,key) if key=='RagdollDeath' then return corpse end end
local function frames(n)
    for i=1,n do
        t=t+FrameTime();labels={};arcs=0;vertices=0
        event('HUDPaint')
    end
end
-- roles
quiet()
assert(loaded==0 and not next(patches))
presence(q,3)
local sample=assert(timers[H.id..'.Vision'])
sample();sample()
assert(reports==1 and values[1]==31 and values[2]==178)
amtflashed=.8;sample();assert(values[1]==0)
amtflashed=.4;sample();assert(values[1]==16)
amtflashed=0;sample();assert(values[1]==31)
p.Blinking=1;sample();assert(values[1]==0);p.Blinking=0
assert(not hooks.HUDPaint and loaded==0 and not next(patches))
presence(q,2)
assert(not q.nodraw and w.nodraw and a.nodraw and not q.shadow)
assert(not hg.renderOverride(q,q) and not DrawPlayerRagdoll(q,q) and hg.renderOverride(p,p))
assert(event('HUDDrawTargetID')==false and event('PrePlayerDraw',q)==true)
assert(hg.eyeTrace().Entity==q)
event('PreDrawHUD');assert(not hg.eyeTrace().Hit);event('PostDrawHUD')
assert(hg.eyeTrace().Entity==q)
assert(not hooks.ShouldCollide and not hooks.EntityFireBullets)
assert(event('EntityEmitSound',{Entity=q,SoundName='breathing/inhale/female/inhale_01.wav'})==false)
assert(event('EntityEmitSound',{Entity=q,SoundName='doors/door2_open.wav'})==nil)
q.weapon=nil;q.bandagesModel=entity(7)
sample();assert(not w.nodraw and q.bandagesModel.nodraw)
deliver('erasure_presence',z,true)
presence(q,0)
assert(not hg.renderOverride(z,z) and hg.renderOverride(q,q))
assert(not q.bandagesModel.nodraw and not a.nodraw and b.nodraw and not b.shadow and q.shadow and a.shadow)
deliver('erasure_presence',z,false)
quiet()
for _,size in ipairs({{800,600},{1366,768},{1920,1080},{3440,1440}}) do
    width,height=size[1],size[2]
    for _,language in ipairs({'en','ru'}) do
        lang.manualChoice(language)
        presence(p,3);state(0,0);frames(1)
        assert(not next(timers) and vertices>0 and labels[1]==BZ.L('hit.unseen'))
        presence(p,4);state(30,1);frames(20)
        local before=vertices
        assert(labels[1]:find(BZ.L('hit.seen'),1,true))
        state(100,5);frames(40)
        assert(patches[H.sounds.notice].started==1 and patches[H.sounds.pressure].active)
        assert(vertices>before and labels[1]:find(BZ.L('hit.critical'),1,true))
        local world={SoundName='ambient/wind.wav',Volume=1,Channel=2}
        assert(event('EntityEmitSound',world)==true and world.Volume<.7)
        presence(p,2);state(87,0,true,t+15);frames(45)
        assert(arcs==64 and vertices==0 and labels[1]=='15')
        assert(not event('PrePlayerDraw',p))
        presence(p,1);deliver('hitman_state',true)
        assert(not next(hooks.HUDPaint) and not patches[H.sounds.pressure].active)
        presence(p,4);state(12,0,false,t+35);frames(80)
        assert(arcs==0 and labels[2]:find('VANISH',1,true))
        local probes=0
        hg.eyeTrace=function()
            probes=probes+1
            return {Hit=true,Entity=corpse}
        end
        p.weapon={BZHitmanControl=true}
        frames(60)
        assert(labels[3]==BZ.L('hit.copy') and probes>=7 and probes<=9)
        p.weapon=nil
        hg.eyeTrace=nativeEye
        presence(p,5);state(99,4,false,0,'Alias');frames(50)
        assert(arcs==12 and vertices==0 and labels[1]==BZ.L('hit.disguised') and labels[2]=='Alias')
        assert(not patches[H.sounds.pressure].active and not patches[H.sounds.pulse].active)
        hg.radialOptions={}
        event('radialOptions')
        assert(#hg.radialOptions==1 and hg.radialOptions[1][2]==BZ.L('hit.unmask'))
        local prev=reports
        hg.radialOptions[1][1]();assert(reports==prev+1)
        presence(p,3);state(0,0);frames(3);assert(arcs==12)
        frames(30);assert(arcs==0 and vertices>0 and not next(hooks.radialOptions))
        hg.radialOptions[1][1]();assert(reports==prev+1)
        presence(p,0);quiet()
    end
end
for j=1,100 do
    presence(p,4);state(99,3)
    presence(q,2);frames(2)
    presence(p,5);state(99,3,false,0,'Alias');frames(2)
    if j%2==0 then event('PreCleanupMap') else presence(p,0);presence(q,0) end
    quiet()
end
print('HITMAN client: RU/EN HUD, four sizes, observer flash, HG visibility, stacked erasure, sound and 100 release cycles OK')
