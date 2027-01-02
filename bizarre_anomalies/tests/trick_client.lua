-- Simulate private packets, interrupted audio loads and late joins without a renderer.
local function noop() end
local function no() return false end
local now,rx,op,stamp=20
local hooks,job,packet,wires,icons,labels,queue={},nil,{},0,0,{},{}
local p={}
function Vector(x,y,z) return {x=x,y=y,z=z} end
function IsValid(e) return type(e)=='table' end
function CurTime() return now end
function LocalPlayer() return p end
function FrameTime() return .016 end
function math.Clamp(n,a,b) return math.max(a,math.min(b,n)) end
function math.Round(n) return math.floor(n+.5) end
function math.Rand(a,b) return a*.7+b*.3 end
function Lerp(n,a,b) return a+n*(b-a) end
function ScrW() return 1366 end
function ScrH() return 768 end
function Color(...) return {...} end
function EyePos() return 100 end
function EyeAngles() return {Forward=function() return 1 end,Right=function() return 0 end} end
function Material(path) return path end
surface={SetMaterial=noop,SetDrawColor=noop,CreateFont=noop,DrawRect=noop,
    DrawTexturedRect=function(x,y,w,h) assert(x>0 and y>0 and y+h<ScrH()*.67);icons=icons+1 end}
local function write(x) packet[#packet+1]=x end
net={Receive=function(_,fn) rx=fn end,ReadUInt=function() return op end,ReadFloat=function() return stamp end,
    Start=function(k) assert(k=='bz_trick_view');packet={} end,
    WriteInt=write,WriteBool=write,SendToServer=function() wires=wires+1 end}
timer={Create=function(_,dt,n,fn) assert(not job and dt==.1 and n==0);job=fn end,Remove=function() job=nil end}
hook={Add=function(k,_,fn) hooks[k]=fn end,Remove=function(k) hooks[k]=nil end}
sound={PlayFile=function(path,options,callback)
    assert(options:find('3d') and options:find('noplay'))
    assert(io.open(path,'rb')):close()
    queue[#queue+1]={callback,path}
end}
local function finish(cue)
    local pair=assert(table.remove(queue,1))
    assert(pair[2]:find(cue,1,true))
    local ch={Stop=function(self) self.off=true end,SetVolume=function(self,v) self.vol=v end,
        SetPos=function(_,pos) assert(pos==76) end,Play=function(self) self.played=true end,
        Set3DFadeDistance=noop,GetState=function() return 1 end}
    pair[1](ch)
    return ch
end
dofile('lua/bizarre/sh_config.lua')
local T=BZ.Trick
BZ.AnomalyActive=no
BZ.DrawLabel=function(_,k) labels[k]=true end
BZ.L=function(k) return k end
dofile('lua/bizarre/cl_trick.lua')
local function deliver(code,val) op,stamp=code,val;rx() end
local function idle() assert(not job and not next(hooks) and #queue==0) end
idle()
deliver(T.ON);deliver(T.ON)
for _=1,300 do job() end
assert(wires==0 and not hooks.HUDPaint and not hooks.Think)
amtflashed=1;job();assert(wires==1 and packet[1])
LookX,LookY,amtflashed=60,-66,0;job()
assert(wires==2 and packet[2]==220 and packet[3]==-180 and not packet[1])
LookX,LookY=0,0;job();job();assert(wires==3)
deliver(T.GAIN,now+10)
hooks.HUDPaint()
assert(labels['ct.warning'] and labels['ct.safe'] and icons==2)
deliver(T.CLEAR)
local late=finish('whisper');assert(late.off and not late.played)
assert(not hooks.HUDPaint and not hooks.Think)
deliver(T.RESUME,now+10)
now=now+11;hooks.Think()
assert(#queue==0)
deliver(T.WATCH,now)
now=now+.74;hooks.Think()
local ch=finish('creep')
now=now+.6;hooks.Think();hooks.HUDPaint()
assert(icons==6 and ch.vol>.4)
deliver(T.WATCH,-1);hooks.Think()
assert(ch.off)
for _=1,80 do hooks.Think() end
hooks.HUDPaint();assert(icons==8)
deliver(T.TEAR)
assert(not hooks.HUDPaint)
local tear=finish('tear');assert(tear.played)
now=now+1.1;hooks.Think();assert(tear.off and not hooks.Think)
deliver(T.OFF);idle()
for i=1,50 do
    deliver(T.ON);deliver(T.GAIN,now+10)
    local first=finish('whisper')
    now=now+30;hooks.Think()
    assert(first.off)
    hooks.PreCleanupMap();local lost=finish('.wav')
    assert(lost.off and not lost.played)
    idle()
end
print('CHEAP TRICK client: quiet observers, camera leases, private HUD, threat, tear, 50 late audio cancellations OK')
