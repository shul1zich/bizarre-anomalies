CLIENT=true; SERVER=false; BZ={}
local now=2
local function noop() end
local hooks,networks,timers,labels,queue={},{},{},{},{}
local w={valid=true}
local p={valid=true,Alive=function() return true end,GetActiveWeapon=function() return w end,
    GetWeapon=function() return w end}
w.GetOwner=function() return p end
w.SetClip1=function(self,n) self.clip=n end
function LocalPlayer() return p end
function IsValid(e) return type(e)=='table' and e.valid end
function CurTime() return now end
function math.Clamp(x,l,h) return math.max(l,math.min(h,x)) end
function Color(...) return {...} end
local sw,sh=1600,900
function ScrW() return sw end
function ScrH() return sh end
function Material(k) return k end
local drawCalls=0
surface={SetMaterial=noop,CreateFont=noop,SetDrawColor=noop,DrawPoly=noop,DrawLine=noop,
    DrawTexturedRect=function() drawCalls=drawCalls+1 end,
    DrawTexturedRectRotated=function() drawCalls=drawCalls+1 end}
draw={NoTexture=noop,SimpleText=function(s,_,x,y)
    assert(x>0 and x<sw and y>0 and y<sh)
    labels[#labels+1]=s
end}
timer={Create=function(id,_,_,fn) timers[id]=fn end,Remove=function(id) timers[id]=nil end}
hook={Add=function(k,_,fn) hooks[k]=fn end,Remove=function(k) hooks[k]=nil end}
net={Receive=function(k,fn) networks[k]=fn end}
for _,k in ipairs({'Bool','UInt','Float','Entity','Int','String'}) do
    net['Read'..k]=function() return table.remove(queue,1) end
end
local sounds={}
BZ.Audio={Stop=function(slot) sounds[slot]=nil end,Play=function(slot,path) sounds[slot]=path end}
file={Exists=function() return false end}
local function receive(id,...)
    queue={...}; networks['bz_wou_'..id]()
    assert(#queue==0,'extra data')
end
dofile('lua/bizarre/sh_wou.lua')
dofile('lua/bizarre/cl_wou.lua')
local W=BZ.WOU
W.DrawHUD()
assert(not next(labels))
receive('state',true,7,27,0,0,0,0,0)
hooks.HUDPaint()
assert(drawCalls==0,'empty omen gave false signal')
for _,size in ipairs({{800,600},{1366,768},{1920,1080},{3440,1440}}) do
    sw,sh=size[1],size[2]
    labels={}
    W.DrawHUD()
    assert(#labels==6 and labels[1]=='OMEN' and labels[3]=='CALAMITY MARK')
    assert(labels[5]=='WONDER OF U' and labels[6]=='CALAMITY')
end
now=3
receive('state',true,7,27,0,0,2,2,0)
hooks.HUDPaint()
assert(drawCalls==1,'one quadrant')
receive('state',true,7,27,13,53,4,3,33)
labels={}; W.DrawHUD()
assert(labels[3]=='INEVITABLE FATE' and labels[4]:find('10.0',1,true))
assert(labels[6]=='МЕТКА  30.0 с' and labels[7]=='МЕТКА НАЛОЖЕНА')
assert(W.FateLocked(p) and hooks.StartCommand)
local cmd={keys={[1]=true,[2]=true},RemoveKey=function(self,k) self.keys[k]=nil end,
    SelectWeapon=function(self,val) self.w=val end}
IN_ATTACK=1; IN_ATTACK2=2
hooks.StartCommand(p,cmd)
assert(cmd.keys[1] and not cmd.keys[2] and cmd.w==w)
now=14
hooks.HUDPaint()
assert(not W.FateLocked(p) and not hooks.StartCommand and not hooks.HUDPaint)
labels={}; W.DrawHUD()
assert(labels[2]:find('13.0',1,true) and labels[4]:find('39.0',1,true))
assert(labels[3]=='CALAMITY MARK' and labels[6]=='МЕТКА  19.0 с' and not labels[7])
receive('state',true,0,27,0,53,0,0,0)
labels={}; W.DrawHUD(); assert(labels[6]=='CALAMITY')
receive('effect','slow',15,0.5)
local mul={1}; hooks.HG_MovementCalc_2(mul,p)
assert(mul[1]==0.5)
receive('effect','slow',0,1)
assert(not hooks.HG_MovementCalc_2)
receive('weapon',w,16,false,12,8,1)
assert(w.clip==8 and w.drawBullet and hooks.StartCommand)
receive('weapon',w,0,false,12,8,1)
assert(not hooks.StartCommand)
w.LastReload=13; w.reload=20
receive('weapon',w,0,true,12,7,0)
assert(w.reload==20,'stale cancellation ignored')
receive('weapon',w,0,true,13,7,0)
assert(not w.reload and w.clip==7 and w.drawBullet==nil)
receive('cue','ambient')
assert(not next(sounds),'missing sound')
file.Exists=function() return true end
receive('cue','ambient')
assert(sounds.wou_ambient=='wou/calamity_ambient.wav')
receive('state',false)
assert(not next(sounds) and not hooks.HUDPaint)
receive('cue','critical')
receive('effect','slow',16,0.65)
hooks.PostCleanupMap()
assert(not next(timers) and not next(sounds) and not hooks.HG_MovementCalc_2 and not hooks.StartCommand)
print('WOU client OK / 4 resolutions, OMEN privacy, timed controls, ammo reconciliation, audio, cleanup')
