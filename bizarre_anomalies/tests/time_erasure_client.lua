CLIENT=true; SERVER=false; BZ={}
dofile('tests/fixtures/locale.lua')

local now=20
function CurTime() return now end
function IsValid(v) return type(v)=='table' and not v.removed end
function isfunction(v) return type(v)=='function' end
function istable(v) return type(v)=='table' end
function math.Clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function noop() end
local p={custom=false,alive=true,nw={}}
local q={custom=true,alive=true,nw={}}
for _,v in ipairs({p,q}) do
    function v:Alive() return self.alive end; function v:IsPlayer() return true end
    function v:GetNWBool(k,d) return self.nw[k] or d end
    function v:GetNWFloat(k,d) return self.nw[k] or d end
    function v:GetCustomCollisionCheck() return self.custom end
    function v:SetCustomCollisionCheck(b) self.custom=b end
    v.CollisionRulesChanged=noop; function v:DrawShadow(on) self.shadow=on end
end
function LocalPlayer() return p end
BZ.PlayerOfBody=function(e) if IsValid(e) and e.IsPlayer and e:IsPlayer() then return e end end
local h,recv={},{}
hook={Add=function(e,id,f) h[e]=h[e] or {}; h[e][id]=f end,Remove=function(e,id) if h[e] then h[e][id]=nil end end}
local queue,i
net={Receive=function(n,f) recv[n]=f end}
for _,k in ipairs({'UInt','Float','Bool','Entity','Vector','Angle','String'}) do net['Read'..k]=function() local v=queue[i]; assert(v~=nil,'read past packet'); i=i+1; return v end end
local function deliver(n,values)
    queue=values; i=1; recv[n](); assert(i==#queue+1,'unconsumed payload')
end
local played,models,drawn={},0,0
local nativeDraws=0
local nativeRender=function() nativeDraws=nativeDraws+1 end
local nativeBones=function() nativeDraws=nativeDraws+1 end
local nativeEye=function() return {Entity=q} end
hg={renderOverride=nativeRender,eyeTrace=nativeEye}; DrawPlayerRagdoll=nativeBones
surface={PlaySound=function(s) played[#played+1]=s end,CreateFont=noop,SetMaterial=noop,SetDrawColor=noop,DrawTexturedRect=noop,DrawTexturedRectUV=function(_,_,_,_,u,v) cutFrames=(cutFrames or 0)+1; lastCut=math.floor(u*4)+math.floor(v*2048/288)*4 end,DrawRect=noop}
surface.DrawPoly=noop
local hud={}; draw={NoTexture=noop,SimpleText=function(s) hud[#hud+1]=s end}
function ScrW() return 1920 end; function ScrH() return 1080 end
function Color(...) return {...} end
TEXT_ALIGN_CENTER=1; RENDERGROUP_TRANSLUCENT=1
function Material() return {IsError=function() return false end} end
DrawColorModify=noop; DrawMaterialOverlay=noop
render={MaterialOverride=noop,SetBlend=noop,SetColorModulation=noop}
local ghosts={}
function ClientsideModel(model)
    local g={model=model}; models=models+1; ghosts[#ghosts+1]=g
    function g:Remove() self.removed=true end
    function g:DrawModel() drawn=drawn+1 end
    for _,k in ipairs({'SetNoDraw','SetPos','SetAngles','SetSkin','SetBodygroup','ResetSequence','SetCycle','SetPlaybackRate','SetupBones'}) do g[k]=noop end
    return g
end
local ambientCallback,channel
sound={PlayFile=function(path,flags,cb)
    assert(path:find('ambient.wav',1,true) and flags=='noplay')
    ambientCallback=cb
end}
local function audioChannel()
    local a={}
    function a:Stop() self.stopped=true end
    function a:Play() self.playing=true end
    function a:SetVolume(v) self.volume=v end
    function a:SetTime(v) self.time=v end
    return a
end
dofile('lua/bizarre/sh_erasure.lua'); dofile('lua/bizarre/cl_erasure.lua')
local ID='BZ.Erasure.Client'; local VID=ID..'.Visibility'
-- Legacy victim packets ignored: no visual, sound or active hooks.
deliver('bz_erasure_fx',{1,2}); now=20.2
assert(not next(h) and #played==0)
deliver('bz_erasure_fx',{1,0}); now=21.1; assert(not next(h) and #played==0)
-- Owner's private timer, muffling, silhouette and immediate cleanup.
deliver('bz_erasure_fx',{2,1,25,1,q,{x=100},{y=0},'models/player/kleiner.mdl',0,1,.4,1,0})
channel=audioChannel(); ambientCallback(channel); assert(channel.playing and channel.volume==0.65)
now=21.2; h.PostDrawTranslucentRenderables[ID](false,false); h.PostDrawTranslucentRenderables[ID](false,false)
assert(models==1 and drawn==2 and h.ModifyTinnitusFactor[ID](0)==38)
h.HUDPaint[ID](); BZ.Erasure.DrawWeaponHUD({}); assert(#hud==7 and hud[2]=='СТИРАНИЕ' and hud[3]=='ЗАВЕРШИТЬ' and hud[6]=='ЗАНЯТО' and hud[7]=='3.8' and not cutFrames and played[1]=='bizarre_anomalies/erasure/start.wav')
assert(h.PlayerBindPress[ID](p,'slot1') and h.OnContextMenuOpen[ID]()==false)
deliver('bz_erasure_fx',{99,0}); assert(not ghosts[1].removed)
deliver('bz_erasure_fx',{2,0}); assert(channel.stopped and ghosts[1].removed and not h.ModifyTinnitusFactor[ID] and not h.PlayerBindPress[ID])
assert(played[2]=='bizarre_anomalies/erasure/end.wav')
now=21.41; h.HUDPaint[ID](); assert(cutFrames==1 and lastCut==10)
now=21.61; h.HUDPaint[ID](); assert(lastCut==19)
now=21.62; h.Think[ID](); assert(not h.HUDPaint[ID] and #played==2)
-- Observer-side presence and custom collision are scoped.
deliver('bz_erasure_presence',{q,true})
assert(h.PrePlayerDraw[VID](q)==true and h.ShouldCollide[VID](p,q)==false and q.shadow==false and hg.eyeTrace()==nil)
hg.renderOverride(q,q); DrawPlayerRagdoll(q,q); assert(nativeDraws==0)
hg.renderOverride(p,p); DrawPlayerRagdoll(p,p); assert(nativeDraws==2)
local bullet={Attacker=p,Filter={p}}; h.EntityFireBullets[VID](p,bullet)
assert(not bullet.Filter(q) and not bullet.Filter(p))
deliver('bz_erasure_presence',{q,false}); assert(q.custom==true and not h.PrePlayerDraw[VID] and hg.renderOverride==nativeRender and DrawPlayerRagdoll==nativeBones and hg.eyeTrace==nativeEye and q.shadow==true)
deliver('bz_erasure_presence',{p,true}); assert(p.custom)
now=31; h.Think[VID](); assert(not p.custom and not h.PrePlayerDraw[VID])
deliver('bz_erasure_fx',{3,1,now+6,0}); local late=ambientCallback
deliver('bz_erasure_fx',{3,0}); local lateChannel=audioChannel(); late(lateChannel)
assert(lateChannel.stopped and not lateChannel.playing)
print('TIME ERASURE client: target has no timer, owner-only ghosts and timer, sound cues, menu guard, collision prediction, stale end and cleanup OK')

now=40; deliver('bz_erasure_fx',{4,3}); h.HUDPaint[ID](); assert(lastCut==0)
now=40.21; h.HUDPaint[ID](); assert(lastCut==10)
now=40.42; h.Think[ID](); assert(not h.HUDPaint[ID]); print('INSTANT ERASURE client one-shot cut and cleanup OK')

-- New dial: early exit, held state, and independent cooldowns. Include a
-- resize to ensure the geometry is rebuilt and stays inside the viewport.
local sw,sh=800,600
function ScrW() return sw end
function ScrH() return sh end
local marks=0
surface.DrawPoly=function(points)
    local area=0
    for i,pt in ipairs(points) do
        assert(pt.x>=0 and pt.x<=sw and pt.y>=0 and pt.y<=sh)
        local b=points[i%#points+1]
        area=area+pt.x*b.y-pt.y*b.x
    end
    assert(area>0,'HUD polygon winding')
    marks=marks+1
end
local function check(left,right,clock)
    hud={}; marks=0
    BZ.Erasure.DrawWeaponHUD(nil,true)
    assert(hud[3]==left and hud[5]=='ПРОПУСК 3 с' and hud[6]==right and hud[7]==clock and marks>=70,table.concat(hud,' '))
end
now=41; check('ГОТОВО','ГОТОВО  /  КД 25 с')
deliver('bz_erasure_fx',{5,1,now+6,0})
now=41.25; check('СТИРАЕТСЯ','ЗАНЯТО','5.8')
sw,sh=3440,1440
now=42; check('ЗАВЕРШИТЬ','ЗАНЯТО','5.0')
deliver('bz_erasure_fx',{5,0})
p.nw['BZ.Erasure.Ready']=72; p.nw['BZ.Erasure.SkipReady']=67
check('30.0 с','25.0 с')
now=52; check('20.0 с','15.0 с')
now=67; check('5.0 с','ГОТОВО  /  КД 25 с')
now=72; check('ГОТОВО','ГОТОВО  /  КД 25 с')
print('Dial: independent cooldowns, early exit, winding and resolution change OK')
