-- Client lifecycle and input mocks. Render/pose quality is a real GMod test.
CLIENT=true; SERVER=false; BZ={}; local now=10; function CurTime() return now end
dofile('tests/fixtures/locale.lua')
BZ.SetLanguage('en')

local function noop() end
function IsValid(x) return type(x)=='table' and not x.invalid end
function math.Clamp(v,a,b) return math.max(a,math.min(b,v)) end
function Lerp(t,a,b) return a+(b-a)*t end
function Color(...) return {...} end
function ScrW() return 1920 end; function ScrH() return 1080 end
TEXT_ALIGN_LEFT=0; TEXT_ALIGN_TOP=1; TEXT_ALIGN_CENTER=2; TEXT_ALIGN_RIGHT=3
KEY_LALT=26; IN_ATTACK=1; IN_ATTACK2=2
local p={phase=0,deadline=0,hits=0}; function p:Alive() return not self.dead end
function p:GetNWInt(k,d) if k=='BZ.Evade.Phase' then return self.phase elseif k=='BZ.Evade.Hits' then return self.hits end return d end
function p:GetNWFloat() return self.deadline end
function p:EyeAngles() return {p=0,y=0,r=0} end
function GetViewEntity() return p end; function GetConVar() end
function LocalPlayer() return p end; BZ.Body=function(e) return e.rag or e end
local physical,menu,predicted=false,false,true
function CreateClientConVar(_,d) return {GetInt=function() return tonumber(d) end} end
function IsFirstTimePredicted() return predicted end
input={IsKeyDown=function(k) return k==KEY_LALT and physical end,GetKeyName=function() return 'alt' end}
gui={IsGameUIVisible=function() return menu end,IsConsoleVisible=function() return false end}; vgui={GetKeyboardFocus=function() return nil end}; chat={IsChatOpen=function() return false end}
local h,t,r,labels={},{},{},{}; local sent=0; local polyCount,rectCount,textureCount=0,0,0; local granted,idx,actor,stamp,first=true,1,p,10,true
hook={Add=function(e,id,f) h[e]=h[e] or {}; h[e][id]=f end,Remove=function(e,id) if h[e] then h[e][id]=nil end end}
timer={Create=function(id,_,_,f) t[id]=f end,Remove=function(id) t[id]=nil end}
net={Receive=function(n,f) r[n]=f end,ReadBool=function() if readingPose then return first end return granted end,ReadEntity=function() return actor end,ReadUInt=function() return idx end,ReadVector=function() return {} end,ReadFloat=function() return stamp end,Start=function(n) assert(n=='bz_evade_request') end,SendToServer=function() sent=sent+1 end}
function Material(path) assert(path=='bizarre_anomalies/evade_vignette.png'); return {IsError=function() return false end} end
surface={CreateFont=noop,SetDrawColor=noop,SetMaterial=noop,DrawTexturedRect=function(x,y,w,h) assert(x==0 and y==0 and w==ScrW() and h==ScrH()); textureCount=textureCount+1 end,DrawPoly=function() polyCount=polyCount+1 end,DrawRect=function() rectCount=rectCount+1 end}; draw={NoTexture=noop,SimpleText=function(text) labels[text]=true end}
dofile('lua/bizarre/sh_evade.lua'); dofile('lua/bizarre/cl_evade.lua')
local ID='BZ.Evade.Client'; assert(not next(t) and not next(h))
r.bz_evade_owner(); assert(t[ID..'.Input'] and h.HUDPaint[ID] and not h.Think)
local function poll() t[ID..'.Input']() end
physical=true; poll(); poll(); assert(sent==1); physical=false; poll()
physical=true; h.PlayerButtonDown[ID](p,KEY_LALT); poll(); assert(sent==2); physical=false; h.PlayerButtonUp[ID](p,KEY_LALT); poll()
menu=true; physical=true; poll(); assert(sent==2); physical=false; poll(); menu=false
predicted=false; h.PlayerButtonDown[ID](p,KEY_LALT); assert(sent==2); predicted=true
local cmd={n=0,RemoveKey=function(self) self.n=self.n+1 end}; h.StartCommand[ID](p,cmd); assert(cmd.n==0)
p.phase=1; p.deadline=11; h.StartCommand[ID](p,cmd); assert(cmd.n==2); h.HUDPaint[ID](); assert(labels['TIMING WINDOW'])
p.phase=2; p.hits=4; labels={}; h.HUDPaint[ID](); assert(labels['EVADE CHAIN  /  4'])
readingPose=true; r.bz_evade_pose(); readingPose=false; assert(h.Think[ID..'.FX'] and h.CoolPostDrawAppearance[ID..'.FX']); labels={}; local oldRects=rectCount; h.HUDPaint[ID](); assert(labels['STYLISH EVADE!'] and labels['SUCCESSFUL EVADE'] and textureCount==1 and rectCount>=oldRects+3)
local oldNow=now; now=now+.04
local angles={p=0,y=0,r=0}
local lens={0}
h.HG_CalcView[ID..'.FX'](p,nil,angles,lens)
assert(math.abs(angles.r)>0 and math.abs(angles.r)<=2.1 and angles.y==0 and angles.p==0 and lens[1]>0)
local oldPolys=polyCount; h.HUDPaint[ID](); assert(polyCount==oldPolys+6)
IsAimingNoScope=function() return true end
local aimed={p=0,r=0,y=0}; h.HG_CalcView[ID..'.FX'](p,nil,aimed)
assert(math.abs(aimed.r)<math.abs(angles.r)*0.3)
IsAimingNoScope=nil
now=oldNow+.2; local settled={p=0,y=0,r=0}; h.HG_CalcView[ID..'.FX'](p,nil,settled)
assert(settled.r==0 and settled.y==0 and settled.p==0)
now=oldNow
-- A second actor is independently tracked and survives another actor's cancellation.
local q={Alive=function() return true end,EyeAngles=function() return {y=90} end}; actor=q; idx=2; first=false; r.bz_evade_pose(); actor=p; idx=0; r.bz_evade_pose(); assert(h.Think[ID..'.FX'])
now=11; h.Think[ID..'.FX'](); assert(not h.Think[ID..'.FX'] and not h.PostDrawTranslucentRenderables[ID..'.FX'])
-- A late packet must not create rendering work.
idx=3; stamp=10; r.bz_evade_pose(); assert(not h.Think[ID..'.FX'])
-- Removal clears all owner-only work.
granted=false; r.bz_evade_owner(); assert(not next(t) and not h.HUDPaint[ID] and not h.StartCommand[ID] and not h.PlayerButtonDown[ID])
granted=true; r.bz_evade_owner(); assert(t[ID..'.Input'] and h.HUDPaint[ID]); granted=false; r.bz_evade_owner(); assert(not next(t))
-- Captured shooter need not own the anomaly; death/timeout or release removes hooks.
local capID=ID..'.Capture'; granted=true; actor=q; stamp=20; r.bz_evade_capture(); assert(h.StartCommand[capID] and h['HG.InputMouseApply'][capID]); granted=false; r.bz_evade_capture(); assert(not h.StartCommand[capID] and not h.Think[capID]); granted=true; r.bz_evade_capture(); p.dead=true; h.Think[capID](); assert(not h.StartCommand[capID]); p.dead=false
print('STYLISH EVADE client: raw Alt edge, UI guard, predicted attack lock, HUD states, event-only visual hooks, independent actors, stale event rejection and cleanup OK')

-- Living ragdolls bypass HG_CalcView in the real Z-City camera.
local vec={}; vec.__index=vec
local function vector(x,y,z) return setmetatable({x=x,y=y,z=z},vec) end
function vec.__sub(a,b) return vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function vec:Angle() return {p=self.z,y=self.y,r=0} end
function FrameTime() return .016 end
function LerpAngle(f,a,b) return {p=Lerp(f,a.p,b.p),y=Lerp(f,a.y,b.y),r=0} end
p.rag={}
q.rag={WorldSpaceCenter=function() return vector(10,50,5) end}
granted=true; actor=q; stamp=20; r.bz_evade_capture()
local view={origin=vector(0,0,0),angles={p=0,y=0,r=22}}
assert(h.PostHGCalcView[capID])
h.PostHGCalcView[capID](p,view)
assert(view.angles.y>0 and view.angles.p>0 and view.angles.r==0)
granted=false; r.bz_evade_capture()
assert(not h.PostHGCalcView[capID]); p.rag=nil; q.rag=nil
print('Z-City living ragdoll PostHGCalcView and camera release OK')

-- Captured shooter cannot reopen either sandbox menu or weapon selector.
local closed=0
g_SpawnMenu={Close=function() closed=closed+1 end,IsVisible=function() return true end}
g_ContextMenu={Close=function() closed=closed+1 end,IsVisible=function() return true end}
granted=true; actor=q; stamp=20; r.bz_evade_capture()
assert(closed==2 and h.SpawnMenuOpen[capID]()==false and h.ContextMenuOpen[capID]()==false)
assert(h.PlayerBindPress[capID](p,'+menu',true)==true and h.PlayerBindPress[capID](p,'+menu_context',true)==true)
assert(h.PlayerBindPress[capID](p,'slot2',true)==true and h.PlayerBindPress[capID](p,'say',true)==nil)
h.Think[capID](); assert(closed==4)
granted=false; r.bz_evade_capture()
assert(not h.SpawnMenuOpen[capID] and not h.ContextMenuOpen[capID] and not h.PlayerBindPress[capID])
print('STYLE capture: both sandbox menus close, Q/C and weapon binds blocked, release removes hooks OK')

-- Delivery, channel state, failover and cancellation without a persistent poll.
local requests,played,spatial={},0,0
local args,at
RealTime=CurTime
GMOD_CHANNEL_PLAYING=1
net.ReadEntity=function() local v=args[at]; at=at+1; return v end
net.ReadVector=net.ReadEntity; net.ReadUInt=net.ReadEntity
local cfg=BZ.EvadeConfig
local sid=ID..'.Audio'
sound={PlayFile=function(path,flags,cb)
    assert(path=='sound/'..cfg.SoundMaster and flags=='noplay')
    requests[#requests+1]=cb
end,Play=function(path,pos)
    assert(path==cfg.SoundMono and pos.x==1)
    spatial=spatial+1
end}
surface.PlaySound=function(path) assert(path==cfg.SoundMono); played=played+1 end
local function deliverAudio(owner,attacker,count)
    args={owner,attacker,vector(1,2,3),count}; at=1; r.bz_evade_sound(); assert(at==5)
end
local function audioChannel()
    local a={}; function a:SetVolume(v) self.volume=v end
    function a:Play() self.playing=true end
    function a:Stop() self.stopped=true end
    function a:GetState() return self.playing and 1 or 0 end
    return a
end
deliverAudio(p,q,3); assert(#requests==1 and h.Think[sid])
local a=audioChannel(); requests[1](a)
assert(a.playing and a.volume==1)
h.Think[sid](); now=now+.26; a.playing=false; h.Think[sid]()
assert(a.stopped and not h.Think[sid] and played==0)
deliverAudio(q,q,1); assert(spatial==1 and not h.Think[sid])
deliverAudio(q,p,1); requests[2](nil,1,'missing asset'); assert(played==1)
deliverAudio(p,q,1); now=now+.17; h.Think[sid]()
local b=audioChannel(); requests[3](b)
assert(b.stopped and not b.playing and played==2)
deliverAudio(p,q,1); local c=audioChannel(); requests[4](c); c.playing=false
now=now+.06; h.Think[sid](); assert(played==3 and c.stopped)
deliverAudio(p,q,1); h.PostCleanupMap[sid]()
local late=audioChannel(); requests[5](late)
assert(late.stopped and not late.playing and played==3 and not h.Think[sid])
print('STYLE: master, observer PCM, timeouts, failed start, no double playback and cleanup OK')
