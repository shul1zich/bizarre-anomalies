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
local yaw,lines=0,{}
function EyeAngles() return {y=yaw} end
function math.AngleDifference(a,b) return (a-b+180)%360-180 end
local drawCalls=0
surface={SetMaterial=noop,CreateFont=noop,SetDrawColor=noop,DrawPoly=noop,DrawLine=function(...) lines[#lines+1]={...} end,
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
local hudCalls=0
local methods={Default=function(wep) hudCalls=hudCalls+1; return wep:GetOwner():GetAmmoCount(1) end}
weapons={GetStored=function() return {DrawAmmoMetods=methods} end}
dofile('lua/bizarre/cl_wou.lua')
local invalidOwner={valid=true}; local loose={valid=true,GetOwner=function() return invalidOwner end}
methods.Default(loose); assert(hudCalls==0,'NPC owner ammo HUD guard')
invalidOwner.GetAmmoCount=function() return 12 end; assert(methods.Default(loose)==12 and hudCalls==1,'normal ammo HUD intact')
local W=BZ.WOU
W.DrawHUD()
assert(not next(labels))
local once=methods.Default
hooks.OnReloaded()
assert(once==methods.Default,'no nested ammo wrapper after reload')
receive('state',true,7,27,0,0,0,0,0)
hooks.HUDPaint()
assert(drawCalls==0,'empty omen gave false signal')
for _,size in ipairs({{800,600},{1366,768},{1920,1080},{3440,1440}}) do
    sw,sh=size[1],size[2]
    labels={}
    W.DrawHUD()
    assert(#labels==6 and labels[1]=='OMEN' and labels[3]=='CALAMITY MARK')
    assert(labels[5]=='WONDER OF U' and labels[6]=='ТИШИНА')
end
now=3
receive('state',true,7,27,0,0,2,0,90)
local function point()
    lines={}; hooks.HUDPaint()
    assert(#lines==100)
    local tip=lines[#lines-1]
    return tip[3]-sw/2,tip[4]-sh/2
end
local x,y=point()
assert(x<0 and math.abs(y)<1,'left')
yaw=90; x,y=point(); assert(y<0 and math.abs(x)<1,'ahead')
yaw=180; x,y=point(); assert(x>0 and math.abs(y)<1,'right')
yaw=-90; x,y=point(); assert(y>0 and math.abs(x)<1,'behind')
receive('state',true,7,27,0,0,0,0,0)
now=3.5; lines={}; hooks.HUDPaint()
assert(#lines==0,'lost target fades completely')
receive('state',true,7,27,13,53,3,33,-90)
now=3
labels={}; W.DrawHUD()
assert(labels[3]=='INEVITABLE FATE' and labels[4]:find('10.0',1,true))
assert(labels[6]=='ПРЕДЧУВСТВИЕ' and not labels[7])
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
assert(labels[3]=='CALAMITY MARK' and labels[6]=='СКРЫТАЯ МЕТКА' and not labels[7])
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
