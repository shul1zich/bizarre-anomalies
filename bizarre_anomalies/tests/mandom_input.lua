-- Client input and server request gateway tests with Lua mocks (not GMod).
local function noop() end
local now=10; function RealTime() return now end; CurTime=RealTime
function IsValid(v) return type(v)=='table' and not v.invalid end
function Color(...) return {...} end; function Material(...) return {...} end
local p={}; function LocalPlayer() return p end
local held,focus,paused,console,chatOpen,predicted=false,nil,false,false,false,true
local cv={}; KEY_J=36
function CreateClientConVar(n,d) local c={n=tonumber(d)}; function c:GetInt() return self.n end; cv[n]=c; return c end
function IsFirstTimePredicted() return predicted end
input={IsKeyDown=function(k) return held and k==KEY_J end}
vgui={GetKeyboardFocus=function() return focus end}; gui={IsGameUIVisible=function() return paused end,IsConsoleVisible=function() return console end}
chat={IsChatOpen=function() return chatOpen end}; hg={}
local h,t,r,commands={},{},{},{}; local sent=0; local grant=true
hook={Add=function(e,id,f) h[e]=h[e] or {}; h[e][id]=f end,Remove=function(e,id) if h[e] then h[e][id]=nil end end,GetTable=function() return h end}
timer={Create=function(id,d,n,f) assert(d==.02 or d==.1 or d==.05); t[id]=f end,Remove=function(id) t[id]=nil end}
net={Receive=function(n,f) r[n]=f end,ReadBool=function() return grant end,Start=function(n) assert(n=='bz_mandom_request'); end,SendToServer=function() sent=sent+1 end}
concommand={Add=function(n,f) commands[n]=f end}; util={PrecacheSound=noop}
BZ={};
dofile('tests/fixtures/locale.lua')
 dofile('lua/bizarre/sh_mandom.lua'); dofile('lua/bizarre/cl_mandom.lua')
local frame,edge=0,false
function FrameNumber() return frame end
input.WasKeyPressed=function(k) return edge and k==KEY_J end
local id='BZ.Mandom.Input'
local function poll() h.Think[id](); frame=frame+1; edge=false end
local function tap() held=true; poll(); held=false; poll() end
local function event(e,k) h[e][id](p,k) end
assert(not t[id]); r.bz_mandom_owner(); assert(h.Think[id] and not t[id])
-- READY false and dead do not block a request; no NW/alive methods needed.
tap(); assert(sent==1)
held=true; event('PlayerButtonDown',KEY_J); poll(); poll(); assert(sent==2)
held=false; event('PlayerButtonUp',KEY_J); poll()
-- No event delivered (another hook consumed it), raw key still activates.
focus={}; tap(); assert(sent==3)
-- Inactive native chat may leave stale keyboard focus.
local entry={GetCaretPos=noop,GetText=noop,SetText=noop}; hg.chat={entry=entry,GetActive=function() return chatOpen end}; focus=entry
tap(); assert(sent==4)
chatOpen=true; tap(); assert(sent==4); chatOpen=false
focus={GetCaretPos=noop,GetText=noop,SetText=noop}; tap(); assert(sent==4)
focus=nil; paused=true; tap(); assert(sent==4); paused=false
console=true; tap(); assert(sent==4); console=false
-- Predicted duplicate ignored; actual fast tap works even between polls.
predicted=false; event('PlayerButtonDown',KEY_J); assert(sent==4); predicted=true
event('PlayerButtonDown',KEY_J); event('PlayerButtonUp',KEY_J); assert(sent==5)
cv.bz_mandom_key.n=0; poll(); tap(); assert(sent==5)
cv.bz_mandom_key.n=KEY_J; poll(); tap(); assert(sent==6)
-- Remap + press before the next poll. Fast tap with both hooks consumed.
cv.bz_mandom_key.n=0; poll(); cv.bz_mandom_key.n=KEY_J
held=true; edge=true; event('PlayerButtonDown',KEY_J); poll(); assert(sent==7)
for i=1,20 do poll() end; assert(sent==7)
-- Release and re-press before the next sample, with a stale down latch.
edge=true; event('PlayerButtonDown',KEY_J); poll(); assert(sent==8)
held=false; poll(); edge=true; poll(); assert(sent==9)
chatOpen=true; held=true; edge=true; poll(); chatOpen=false; poll(); assert(sent==9)
held=false; poll(); tap(); assert(sent==10)
-- Mouse remap and the opposite order of the raw and predicted callbacks.
MOUSE_FIRST=107; MOUSE_LAST=113; cv.bz_mandom_key.n=110
input.IsMouseDown=function(k) return k==110 and held end
input.WasMousePressed=function(k) return k==110 and edge end
held=true; edge=true; h.Think[id](); event('PlayerButtonDown',110); poll(); assert(sent==11)
held=false; poll()
grant=false; r.bz_mandom_owner(); assert(not h.Think[id] and not t[id] and not h.PlayerButtonDown[id] and not h.PlayerButtonUp[id] and not h.PostRenderVGUI['BZ.Mandom.HUD'])
-- Server: same owner, timing, and diagnostics gate for network and console.
net.Start=noop; net.WriteBool=noop; net.Send=noop; util.AddNetworkString=noop; resource=nil
function ErrorNoHalt(e) error(e) end
local lines={}; local pos={}; function p:Alive() return true end; function p:WorldSpaceCenter() return pos end; function p:IsBot() return true end
p.organism={}; p.nw={}; function p:SetNWBool(k,v) self.nw[k]=v end; p.SetNWFloat=p.SetNWBool; function p:PrintMessage(_,s) lines[#lines+1]=s end
function p:GetPos() return pos end; HUD_PRINTCONSOLE=2
hg.FakeUp=noop; player={GetAll=function() return {p} end,GetHumans=function() return {} end}; ents={FindInSphere=function() return {} end}
function p:InVehicle() return false end; function p:GetMaterial() return '' end; function p:IsFrozen() return false end; function p:HasGodMode() return false end
function p:Freeze(v) self.frozen=v end; function p:GodEnable() self.god=true end; function p:GodDisable() self.god=false end
function p:IsRagdoll() return false end; function p:IsWeapon() return false end
local packet,starts,fields=nil,0,{}
net.Start=function(name) packet=name end
net.Send=function(who)
    if packet=='bz_mandom_fx' then assert(who==p); starts=starts+1 end
    packet=nil
end
net.WriteUInt=function(value,bits)
    assert(value>=0 and value<2^bits and value%1==0)
    if packet=='bz_mandom_fx' then
        local list=fields[bits] or {}; list[#list+1]=value; fields[bits]=list
    end
end
net.WriteVector=noop; net.WriteFloat=noop; net.WriteAngle=noop
net.WriteEntity=function(e) assert(e==p) end
player.GetHumans=function() return {p} end
function p:GetModel() return 'test' end
function Vector() return pos end
local vec={__add=function(v) return v end}
function vec:DistToSqr(b) return (self.x-b.x)^2 end
vec.__index=vec
util.TraceHull=function() return {} end
BZ.MandomState={Body=function(x) return x end,Pos=function() return pos end,Player=function(x,at,epoch)
    return {t=at,alive=true,epoch=epoch,weapons={},pos=setmetatable({x=at*50},vec),model=x:GetModel(),ang={},camPos=pos,camAng={},
        pose={seq=42,cycle=14,128,128,128,128,128}}
end,Pose=noop}
dofile('lua/bizarre/sv_mandom.lua')
BZ.TimeStop={owners={[p]=true}}
assert(not BZ.Mandom.Apply(p) and not BZ.Mandom.Has(p))
BZ.TimeStop=nil
r.bz_mandom_request(0,p); commands.bz_mandom_status(p); assert(#lines==0)
assert(BZ.Mandom.Apply(p)); r.bz_mandom_request(0,p); commands.bz_mandom_status(p); assert(lines[#lines]:find('last rejection=history',1,true))
-- The console bind uses the same eligibility checks.
commands.bz_mandom(p); commands.bz_mandom_status(p); assert(lines[#lines]:find('last rejection=history',1,true))
-- The real activation function accepts valid recorded history even if the
-- networked ready flag is deliberately stale. No player snapshots are restored
-- in this mock; we exercise transaction start and cleanup, not Source physics.
for i=1,69 do now=10+i/10; t['BZ.Mandom.Record']() end
assert(starts==0 and not fields[13])
-- A press 50ms early must not lock out the first valid activation.
now=16.95; r.bz_mandom_request(0,p); assert(starts==0)
now=17; p.nw['BZ.Mandom.Ready']=false; r.bz_mandom_request(0,p)
assert(t['BZ.Mandom.Play'] and BZ.Mandom.IsProtected(p) and p.nw['BZ.Mandom.Cooldown']==37)
assert(starts==1 and fields[3][1]==1 and fields[7][1]==71)
assert(#fields[13]==71 and #fields[16]==71 and #fields[8]==1+71*6)
for i,ms in ipairs(fields[13]) do assert(ms==(i-1)*100 and fields[16][i]==42) end
assert(p.frozen and p.god)
commands.bz_mandom(p); assert(starts==1)
-- Roll back the mocked play stage. Keep the real cooldown and re-record.
BZ.Mandom.Suppress(p)
assert(not t['BZ.Mandom.Play'] and not p.frozen and not p.god)
for i=1,199 do now=17+i/10; t['BZ.Mandom.Record']() end
now=36.95; commands.bz_mandom(p); commands.bz_mandom_status(p)
assert(starts==1 and lines[#lines]:find('last rejection=cooldown',1,true))
now=37; r.bz_mandom_request(0,p)
assert(starts==2 and t['BZ.Mandom.Play'] and p.nw['BZ.Mandom.Cooldown']==57)
assert(BZ.Mandom.Remove(p)); assert(not t['BZ.Mandom.Record'] and not t['BZ.Mandom.Play'] and not p.frozen and not p.god); r.bz_mandom_request(0,p)
print('MANDOM input / shared server gateway tests OK')
