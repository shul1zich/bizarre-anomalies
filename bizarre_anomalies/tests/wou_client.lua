CLIENT=true; SERVER=false; BZ={}
dofile('tests/fixtures/locale.lua')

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
w.ishgweapon=true; w.GetTable=function() return w end; w.FireBullet=noop
w.Reload=noop
receive('weapon',w,now+8,false,13,0,2,true)
assert(w:Reload()==false,'manual jam suppresses predicted reload')
receive('weapon',w,0,false,13,0,2,false)
assert(w.Reload==noop,'manual jam restores reload')
local shots=0
w.PrimaryAttack=function() shots=shots+1 end
w.Shoot=w.PrimaryAttack
receive('gate',true); w:PrimaryAttack(); w:Shoot()
assert(shots==0,'suppress local prediction')
w.PrimaryShoot=function(self) shots=shots+1; self.clip=self.clip-1 end
receive('weapon',w,0,false,13,6,1,false,true)
assert(shots==1 and w.clip==6,'one local presentation and authoritative clip')
receive('weapon',w,now+0.55,false,13,6,1,false,false)
assert(shots==1 and w.clip==6,'blocked attack has no local presentation')
receive('weapon',w,0,false,13,6,1,false,false)
receive('gate',false); w:PrimaryAttack()
assert(shots==2 and not hooks.Think,'restore original primary')
net.ReadVector=net.ReadString
local audio,flash=0,0
local ear,source,heard={},{},nil
p.EyePos=function() return ear end
sound={Play=function(_,pos) audio=audio+1; heard=pos end}
util={Effect=function() flash=flash+1 end}
function EffectData() return {SetOrigin=noop,SetAngles=noop,SetScale=noop} end
receive('discharge',source,{Angle=noop},'test.wav',true)
assert(audio==1 and flash==1 and heard==ear,'one personal discharge')
receive('discharge',source,{Angle=noop},'test.wav',false)
assert(audio==2 and flash==2 and heard==source,'one spatial discharge')
receive('cue','mark')
assert(not next(sounds),'missing sound')
file.Exists=function() return true end
receive('cue','grant')
assert(sounds.wou_grant=='wou/first_grant.wav','private first grant resource')
receive('cue','mark')
assert(sounds.wou_mark=='wou/calamity_mark.wav')
receive('state',false)
assert(not next(sounds) and not hooks.HUDPaint)
receive('cue','awaken')
receive('effect','slow',16,0.65)
hooks.PostCleanupMap()
assert(not next(timers) and not next(sounds) and not hooks.HG_MovementCalc_2 and not hooks.StartCommand)
-- Native default HUD must see the empty acknowledgement even if Think
-- reapplied a stale replicated Clip1 between the packet and DrawHUD.
local shown
p.GetAmmoCount=function() shown=w.clip; return 7 end
w.Drum={1,-1,1,0,0,0}; w.reload=nil; w.LastReload=13
receive('weapon',w,0,false,13,0,2,false,false)
w.clip=6
methods.Default(w)
assert(shown==0 and w.drawBullet==false and w.Drum[1]==0 and w.Drum[2]==-1 and w.Drum[3]==0,'stale clip/drum at inspection')
w.LastReload=now; w.clip=4; methods.Default(w)
assert(shown==4,'new reload is never overwritten by the empty snapshot')
-- An already wrapped HG drawing method must observe confirmations from
-- the freshly reloaded receiver without nesting wrappers or retaining state.
local defaultHUD=methods.Default
receive('weapon',w,0,false,now,0,2,false,false)
dofile('lua/bizarre/cl_wou.lua')
w.clip=4; methods.Default(w)
assert(shown==4 and methods.Default==defaultHUD,'old acknowledgement or duplicate HUD wrapper after reload')
receive('weapon',w,0,false,now,0,2,false,false)
w.clip=4; methods.Default(w)
assert(shown==0,'confirmation after hot reload')
hooks.PostCleanupMap()
w.clip=4; methods.Default(w)
assert(shown==4,'stale acknowledgement after map cleanup')
local c={n=1,angle={p=0,y=0},CommandNumber=function(self) return self.n end,
    GetViewAngles=function(self) return self.angle end,SetViewAngles=function(self,v) self.angle=v end}
for _,mode in ipairs({'hand_spasm','dizziness'}) do
    local duration=mode=='hand_spasm' and 2 or 5
    receive('effect',mode,now+duration,duration)
    now=now+.45
    hooks.CreateMove(c)
    if mode=='dizziness' then
        local view={angles={r=0}}
        hooks.PostPostHGCalcView(p,view)
        assert(math.abs(view.angles.r)>2 and math.abs(view.angles.r)<10,'camera roll on HG normal view')
    end
    local offset=c.angle.y
    assert(math.abs(offset)>.05 and math.abs(offset)<3,'bounded visible command drift')
    hooks.CreateMove(c); assert(c.angle.y==offset,'prediction replay')
    receive('effect',mode,0,0)
    assert(not hooks.PostPostHGCalcView and not hooks.PostHGCalcView and not hooks.CreateMove and not timers['BZ.WOU.symptom'],'early symptom cancellation')
    c.n=c.n+1; c.angle={p=0,y=0}
end
receive('effect','blackout',now+1.25,1.25)
assert(hooks.HUDPaint and not hooks.CreateMove)
hooks.PostCleanupMap()
assert(not hooks.HUDPaint and not next(timers))
print('WOU client OK / 4 resolutions, OMEN privacy, timed controls, ammo reconciliation, audio, cleanup')
