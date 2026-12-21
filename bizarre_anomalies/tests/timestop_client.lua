-- Simulate state/phase packets, predicted input, shell motion and lost release.
if os.getenv('BZ_FORM_I_ONLY') then return end
BZ={}; CLIENT=true; SERVER=false
dofile('tests/fixtures/locale.lua')

local now=100
local function noop() end
local function yes() return true end
local function no() return false end
local checks=0
local function check(x,msg) assert(x,msg); checks=checks+1 end
function ErrorNoHalt(msg) error(msg) end
function include(name) dofile('lua/'..name) end
function CurTime() return now end
function math.Clamp(x,a,b) return math.min(b,math.max(x,a)) end
function IsValid(e) return type(e)=='table' and e.valid end
function isfunction(f) return type(f)=='function' end
function isnumber(n) return type(n)=='number' end
function istable(t) return type(t)=='table' end
Vector,Angle,Color,Material=noop,noop,noop,noop
local hooks,recv,pack={},{}
hook={
    Add=function(k,id,f) hooks[k..id]=f end,
    Remove=function(k,id) hooks[k..id]=nil end
}
local presses=0
local function read() return table.remove(pack,1) end
net={Receive=function(id,fn) recv[id]=fn end,ReadBool=read,ReadUInt=read,ReadVector=read,ReadFloat=read,
    Start=function(k) assert(k=='bz_ts_press'); presses=presses+1 end,SendToServer=noop}
local function send(k,...) pack={...}; recv['bz_ts_'..k](); assert(#pack==0) end
function CreateClientConVar() return {GetInt=function() return 0 end} end
KEY_J=2;KEY_NONE=0
concommand={Add=noop}
local down=false
input={LookupKeyBinding=function(k) if k==1 then return 'hg_kick' end end,
    GetKeyName=function(k) return k==KEY_J and 'j' or '?' end,
    IsKeyDown=function(k) return k==2 and down end}
vgui={CursorVisible=no};gui={IsGameUIVisible=no}
local vm={valid=true,rate=1,GetPlaybackRate=function(self) return self.rate end,SetPlaybackRate=function(self,r) self.rate=r end}
local lp={valid=true,Alive=yes,IsTyping=no,EntIndex=function() return 2 end,
    GetActiveWeapon=noop,EyeAngles=function() return 9 end,GetViewModel=function() return vm end,
    rate=1,GetPlaybackRate=vm.GetPlaybackRate,SetPlaybackRate=vm.SetPlaybackRate}
function LocalPlayer() return lp end
function Entity() return nil end
local phys={valid=true,moving=true,IsMotionEnabled=function(self) return self.moving end,EnableMotion=function(self,b) self.moving=b end,
    IsAsleep=no,GetVelocity=function() return 8 end,GetAngleVelocity=function() return 1 end,
    SetVelocity=function(self,v) self.v=v end,AddAngleVelocity=noop,Wake=noop}
hg_shelles={{valid=true,GetPhysicsObject=function() return phys end}}
local sounds={}
function CreateSound(_,path)
    local k=path:match('([^/]+)%.wav')
    return {SetSoundLevel=noop,Stop=noop,FadeOut=noop,PlayEx=function() sounds[k]=(sounds[k] or 0)+1 end}
end
include('bizarre/sh_timestop.lua')
include('bizarre/cl_timestop.lua')
local T=BZ.TimeStop
local function advance(dt)
    now=now+dt
    local fn=hooks['ThinkBZ.TS']
    if fn then fn() end
end
local used={}
local api={text=function(v) used[v]=true end,image=noop,bar=noop}
function ScrW() return 1280 end
function ScrH() return 720 end
function GetConVar() return {GetString=function() return 'ru' end} end
local dial=T.Dial
T.Dial=function(_,...) used={};dial(api,...) end
local function hud(text) hooks['HUDPaintBZ.TS']();check(used[text],text) end
send('state',true,0,0,0)
down=true
local inputTick=hooks['ThinkBZ.TS.Input']
inputTick();inputTick();inputTick()
check(presses==1,'one rising edge')
hud('J')
down=false;inputTick();down=true;inputTick()
check(presses==2,'repress')
send('state',true,45,0,0);send('state',true,47,0,0)
check(sounds.ascend==1,'one level cue')
send('phase',1,2,100,100.8,1)
advance(.35);hud('ПОДГОТОВКА')
send('state',true,47,110.35,100.35);send('phase',3)
hud('ПРЕРВАНО');check(sounds.slip==1 and not hooks['ThinkBZ.TS'],'abort cleanup')
advance(2);hud('ОТКАТ')
now=120;send('phase',2,1,now,126,1,1,126,2,123,0)
advance(1); hud('ПАУЗА')
check(not phys.moving and vm.rate==1 and not hooks['InputMouseApplyBZ.TS'](),'counter can act')
advance(2.1);hud('ЗАМЕР')
check(vm.rate==0 and hooks['InputMouseApplyBZ.TS'](),'local view held')
hooks['UpdateAnimationBZ.TS'](lp);check(lp.rate==0,'native pose paused')
advance(2);advance(.12)
check(sounds.escapement==1,'single warning')
send('phase',0);send('phase',0)
check(vm.rate==1 and lp.rate==1 and phys.moving and phys.v==8,'view, model and brass restored')
check(sounds.release==1 and not hooks['InputMouseApplyBZ.TS'](),'single release')
advance(.6)
check(not hooks['CreateMoveBZ.TS'] and not hooks['ThinkBZ.TS'],'no local hooks remain')
send('phase',2,1,now,now+2,1,1,now+2,0)
advance(.2);check(vm.rate==0,'second session')
advance(2.5)
check(vm.rate==1 and phys.moving and not hooks['CreateMoveBZ.TS'],'lost end watchdog')
send('state',false)
check(not hooks['HUDPaintBZ.TS'] and not hooks['ThinkBZ.TS.Input'],'unassigned')
T.Reset()
print('TIME STOP client checks',checks,'mock network, input, weapon view, brass and HUD')
