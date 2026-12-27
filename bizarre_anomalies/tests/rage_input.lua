-- Client mock: no idle polling, exact native screen callbacks, raw O input.
CLIENT=true; SERVER=false; BZ={}
dofile('tests/fixtures/locale.lua')
BZ.SetLanguage('en')

local function noop() end
local now=1; function CurTime() return now end
local frame=0; function FrameNumber() return frame end; function RealFrameTime() return 0.05 end
function math.Clamp(v,a,b) return math.max(a,math.min(b,v)) end
function ScrW() return 1920 end; function ScrH() return 1080 end
local draws,alpha,materials,lines,sounds=0,0,0,0,0; local labels={}
function Material(path,flags) assert(path=='bizarre_anomalies/rage/vignette.png' and flags=='smooth'); materials=materials+1; return {IsError=function() return false end} end
surface={CreateFont=noop,SetMaterial=noop,SetDrawColor=function(_,_,_,a) alpha=a or alpha end,DrawTexturedRect=function() draws=draws+1 end,DrawPoly=noop,DrawRect=noop,DrawLine=function() lines=lines+1 end,PlaySound=function(path) assert(path:match('^bizarre_anomalies/rage/')); sounds=sounds+1 end}
draw={NoTexture=noop,SimpleText=function(str) labels[str]=true end}
TEXT_ALIGN_LEFT=0; TEXT_ALIGN_TOP=0; TEXT_ALIGN_RIGHT=2; TEXT_ALIGN_CENTER=1
function IsValid(v) return type(v)=='table' and not v.invalid end
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
local held,grant,blocked,predicted=false,true,false,true
KEY_O=25
local p={organism={blood=5000},nw={['BZ.Anomaly.rage']=true,['BZ.Rage.Blood']=5000}}
function LocalPlayer() return p end; function p:Alive() return true end
function p:GetNWBool(k,d) local v=self.nw[k]; if v==nil then return d end; return v end; p.GetNWInt=p.GetNWBool; p.GetNWFloat=p.GetNWBool
function p:GetWeapon() return nil end; function p:EyePos() return {} end
local aimed,vehicle,ragged,external=false,false,false,false
function p:InVehicle() return vehicle end
function GetViewEntity() return external and {} or p end
function BZ.Body(pl) return ragged and {} or pl end
function IsAimingNoScope() return aimed end
function CreateClientConVar(_,d) return {GetInt=function() return tonumber(d) end} end
function IsFirstTimePredicted() return predicted end
input={IsKeyDown=function(k) return k==KEY_O and held end,GetKeyName=function() return 'o' end}; gui={IsGameUIVisible=function() return blocked end,IsConsoleVisible=function() return false end}; vgui={GetKeyboardFocus=function() return nil end}; chat={IsChatOpen=function() return false end}
local h,t,r={},{},{}; local sent,native=0,0
local target={Alive=function() return true end,WorldSpaceCenter=function() return {ToScreen=function() return {visible=true,x=900,y=400} end} end}
local obstruction=false; local traces=0; MASK_VISIBLE=1
util={TraceLine=function() traces=traces+1; return {Hit=obstruction} end}
hook={GetTable=function() return h end,Add=function(e,id,f) h[e]=h[e] or {}; h[e][id]=f end,Remove=function(e,id) if h[e] then h[e][id]=nil end end}
timer={Create=function(id,_,_,f) t[id]=f end,Remove=function(id) t[id]=nil end}
net={Receive=function(n,f) r[n]=f end,ReadBool=function() return grant end,ReadEntity=function() return target end,Start=function(n) assert(n=='bz_rage_sacrifice') end,SendToServer=function() sent=sent+1 end}
local original=function() native=native+1 end
local cons=function() return .4 end; hg={CalculateConsciousnessMul=cons}
hook.Add('Post Post Pre Post Processing','organism-effects',original); hook.Add('Post Post Processing','ItHurts',original)
dofile('lua/bizarre/sh_rage.lua'); local R=BZ.Rage; R.InstallMovement=noop; R.RemoveMovement=noop
dofile('lua/bizarre/cl_rage.lua')
local ID='BZ.Rage.Client'; assert(not next(t)); assert(h['Post Post Processing'].ItHurts==original)
r.bz_rage_owner(); assert(t[ID..'.Input'] and t[ID..'.Adapters']); assert(not h.RenderScreenspaceEffects and h.HG_CalcView[ID] and not h.EntityEmitSound)
local function poll() t[ID..'.Input']() end
local function tap() held=true; poll(); poll(); held=false; poll() end
tap(); assert(sent==1); held=true; h.PlayerButtonDown[ID](p,KEY_O); poll(); assert(sent==2); held=false; h.PlayerButtonUp[ID](p,KEY_O); poll()
blocked=true; tap(); assert(sent==2); blocked=false; predicted=false; h.PlayerButtonDown[ID](p,KEY_O); assert(sent==2); predicted=true; h.PlayerButtonDown[ID](p,KEY_O); h.PlayerButtonUp[ID](p,KEY_O); assert(sent==3)
-- Same physical key must never trigger OFF AXIS and self-harm together.
local conflict=0
BZ.Axis={ClaimsKey=function(k) return k==KEY_O end}
chat.AddText=function() conflict=conflict+1 end
tap();assert(sent==3 and conflict==1)
BZ.Axis=nil
-- Ready, not wounded: normal native visuals. In rage: both callbacks suppressed.
h['Post Post Processing'].ItHurts(); assert(native==1 and hg.CalculateConsciousnessMul()==.4)
p.nw['BZ.Rage.Phase']=1; p.nw['BZ.Rage.Level']=.1
h['Post Post Processing'].ItHurts(); h['Post Post Pre Post Processing']['organism-effects'](); assert(native==1 and hg.CalculateConsciousnessMul()==.4)
p.nw['BZ.Rage.Level']=.20; assert(hg.CalculateConsciousnessMul()==1); p.nw['BZ.Rage.Level']=.1
-- Native mutable camera offset: additive, smooth once per frame, scoped to owner.
local function camera(base)
    local f={base}; h.HG_CalcView[ID](p,nil,nil,f); return f[1]
end
local function nextFrame() frame=frame+1 end
nextFrame(); local low=camera(2); assert(low>2 and low<3.2 and camera(2)==low)
p.nw['BZ.Rage.Level']=1
for i=1,50 do nextFrame(); camera(0) end
assert(math.abs(camera(2)-14)<0.001)
h.HUDPaint[ID](); assert(draws==1 and materials==1 and alpha==52)
h.HUDPaint[ID](); assert(draws==2 and materials==1)
aimed=true; assert(camera(2)==2); h.HUDPaint[ID](); assert(alpha==18); aimed=false
vehicle=true; assert(camera(2)==2); h.HUDPaint[ID](); assert(draws==3); vehicle=false
ragged=true; assert(camera(2)==2); h.HUDPaint[ID](); assert(draws==4); ragged=false
external=true; assert(camera(2)==2); external=false
local other={}; h.HG_CalcView[ID](other,nil,nil,{0}); h.HG_CalcView[ID](p,nil,nil,90)
p.nw['BZ.Rage.Level']=0; assert(camera(2)==2); p.nw['BZ.Rage.Phase']=0; labels={}; h.HUDPaint[ID](); assert(draws==4 and labels['STANDBY  //  READY'] and labels['BLOOD RAGE']); p.nw['BZ.Rage.Phase']=1
-- Same neon layout below and above 2%; sound cues are once per phase, no mark through walls.
p.nw['BZ.Rage.Level']=.019; labels={}; h.HUDPaint[ID](); assert(labels['ADRENALINE  //  RISING'] and labels['BLOOD RAGE'])
p.nw['BZ.Rage.Level']=.02; labels={}; h.HUDPaint[ID](); assert(labels['ADRENALINE  //  RISING'])
p.nw['BZ.Rage.Phase']=2; p.nw['BZ.Rage.Level']=1; r.bz_rage_hunter(); labels={}; now=5; h.HUDPaint[ID](); assert(labels['OVERDRIVE  //  NO PAIN'] and labels.AGGRESSOR and sounds==1 and lines>0 and traces==1)
h.HUDPaint[ID](); assert(sounds==1 and traces==1)
obstruction=true; now=5.2; labels={}; h.HUDPaint[ID](); assert(not labels.AGGRESSOR and traces==2)
p.nw['BZ.Rage.Phase']=3; p.nw['BZ.Rage.End']=8.7; p.nw['BZ.Rage.FadeFrom']=1; p.nw['BZ.Rage.FadeDuration']=3.5; labels={}; h.HUDPaint[ID](); assert(labels['CRASH  //  PAYBACK'] and sounds==2 and not labels.AGGRESSOR); h.HUDPaint[ID](); assert(sounds==2)
p.nw['BZ.Rage.Phase']=4; p.nw['BZ.Rage.Level']=0; h['Post Post Processing'].ItHurts(); h['Post Post Pre Post Processing']['organism-effects'](); assert(native==3 and hg.CalculateConsciousnessMul()==.4)
-- Music stage threshold and cleanup, with no additional timer.
local played,stopped,volumes={},0,{}
BZ.Audio={Play=function(slot,path,volume,loop) assert(slot=='rage' and loop); played[#played+1]=path end,Stop=function(slot) assert(slot=='rage'); stopped=stopped+1 end,Volume=function(slot,v) assert(slot=='rage'); volumes[#volumes+1]=v end,RageBeat=function() return 1 end}
p.nw['BZ.Rage.Phase']=1; p.nw['BZ.Rage.Level']=.74; poll(); assert(played[1]=='rage/charge.mp3'); poll(); assert(#played==1)
p.nw['BZ.Rage.Level']=.75; poll(); assert(played[2]=='rage/overdrive.mp3'); for i=1,40 do nextFrame(); h.HUDPaint[ID]() end; assert(alpha>60); p.nw['BZ.Rage.Level']=1; poll(); assert(volumes[#volumes]>.7); ragged=true; local was=draws; h.HUDPaint[ID](); assert(draws==was+1 and alpha>60); ragged=false; p.nw['BZ.Rage.Phase']=3; poll(); assert(#played==2)
p.nw['BZ.Rage.Phase']=4; poll(); assert(stopped==1); poll(); assert(stopped==1)
-- Check both the beat response and the late crash using captured HUD geometry.
local strength,outer,top,first,deep=0,0,0,true,0
BZ.Audio.RageBeat=function() return strength end
surface.DrawPoly=function(points)
    local height=points[3].y-points[1].y
    assert(height>0)
    if first then outer=height; top=points[1].y; first=false end
    if math.abs(points[2].x-points[4].x-15)<0.001 then deep=math.max(deep,height) end
end
local function readHUD()
    first=true; deep=0; nextFrame(); h.HUDPaint[ID]()
    return outer,top,deep
end
p.nw['BZ.Rage.Phase']=2; p.nw['BZ.Rage.Level']=1; poll()
for i=1,20 do readHUD() end
local height,baseline,rest=readHUD()
strength=1
local _,kicked,crest=readHUD()
assert(kicked<baseline and crest>rest+6)
p.nw['BZ.Rage.Phase']=3; p.nw['BZ.Rage.End']=now+3.5; readHUD()
now=now+3.4
local folded,dropped,flat=readHUD()
assert(folded<height-10 and dropped>baseline+12 and flat<rest*0.4)
p.nw['BZ.Rage.Phase']=4; poll()
grant=false; r.bz_rage_owner(); assert(not next(t)); assert(h['Post Post Processing'].ItHurts==original and h['Post Post Pre Post Processing']['organism-effects']==original and hg.CalculateConsciousnessMul==cons); assert(not h.PlayerButtonDown[ID] and not h.PlayerButtonUp[ID] and not h.HUDPaint[ID] and not h.HG_CalcView[ID])
print('RAGE client: O edge/poll, no duplicates, UI guard, both native effects suppressed, native additive FOV, light vignette, continuous neon HUD, phase sound cues, visible attacker only, fast crash, full cleanup OK')
