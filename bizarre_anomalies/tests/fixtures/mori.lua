-- Replay the shared renderer against a recording surface. No game engine.
local R=BZ.Revenant
local C,cue=R.C,R.cue
local atlas=dofile('lua/bizarre/revenant/cl_lettering.lua')
local uv,seen,first,tones={},{},{},{}
for name,g in pairs(atlas) do uv[g[1]*1024+g[2]]=name end
local api={}
function api.type(u,v) seen[assert(uv[u*1024+v])]=1 end
function api.sprite(name,x,y,w,h,ang,c,a)
    assert(w>0 and h>0 and a>0 and a<=1 and ang==ang,name)
    first[name]=first[name] or {x=x,y=y,w=w,h=h,r=ang}
    seen[name]=(seen[name] or 0)+1
end
function api.sound(name,gain)
    assert(gain>0 and gain<=1)
    tones[name]=(tones[name] or 0)+1
end
function api.rect() end
local hud=dofile('lua/bizarre/revenant/cl_mori.lua')(api,C,atlas,cue)
local snap,n={},0
local function check(ok,msg)
    assert(ok,msg)
    n=n+1
end
local function start()
    hud.reset()
    snap={drum={1,1,1,1,1},choice=1,mask=0,quick=false,shot=0,dead=false,ends=0,cd={},
        cloneEnd=0,aim=0,hp=100,eyeEnd=0,phase=0,left=0,right=0,manual=0,finalEnd=0,serial=255}
    tones={}
    hud.push(0,snap,0,0)
end
local function push(t,changes,event,shift)
    local s={}
    for k,v in pairs(snap) do s[k]=v end
    for k,v in pairs(changes) do s[k]=v end
    snap=s
    hud.push(t,s,event or 0,shift or 0)
end
local function frame(t,phase,id)
    seen,first={},{}
    hud.draw(t,1920,1080,1,.018,.62,false,false,phase,id)
end
start()
push(1,{drum={1,1,1,1,-1}},0,1)
frame(1)
check(not seen.gleam and seen.spent==1,'no muzzle flash on rotation alone')
push(1.01,{serial=0})
frame(1.011)
check(seen.brass==5 and seen.gleam and first.drum.r==72,'primer at serial wrap')
frame(1.051)
check(seen.brass==4 and seen.spent==1 and first.drum.r==72,'spent before rotation')
frame(1.12)
local previous=first.drum.r
check(previous>0 and previous<72,'eased intermediate angle')
push(1.12,{serial=1,drum={1,1,1,-1,-1}},0,1)
frame(1.12)
check(math.abs(first.drum.r-72-previous)<.001,'rapid fire preserves residual angle')
frame(1.30)
check(first.drum.r<0,'mechanical overshoot')
frame(1.35)
check(seen.spent==2 and first.drum.r==0 and tones.latch==1,'settles once')
push(2,{drum={0,-1,0,0,0}})
push(2.1,{drum={-1,0,0,0,0}},cue.dry,1)
frame(2.12)
check(not seen.gleam and seen.EMPTY and seen.spent==1 and not seen.brass,'dry fire')
frame(2.5)
push(3,{drum={1,-1,-1,0,1}})
frame(3,.16,3);frame(3.81,.38,3)
check(seen.RELOADING and seen.spent==2,'WFA extraction')
frame(4.5,.57,3)
check(seen.loader and not seen.spent and seen.brass==2,'guide is not ammunition')
frame(4.6)
check(not seen.loader and not seen.RELOADING and seen.spent==2,'interrupted reload')
frame(6,.16,6);frame(6.7,.39,6);frame(8,.81,6)
check(not seen.spent and seen.brass==2 and not seen.loader,'skipped extraction frame')
frame(9,1.14,6);frame(9.1)
check(not seen.spent and seen.brass==2,'wait for InsertAmmo')
push(9.11,{drum={1,1,1,1,1}},cue.seated)
frame(9.15,1.14,6)
check(seen.brass==5 and not seen.RELOADING and seen.rimlight,'authoritative seat')
frame(9.4)
check(first.drum.r==0 and not seen.loader,'reload latch')
start()
push(1,{quick=true})
frame(1.4)
local pupil=first.pupil.w
hud.threat(1.4);frame(1.41)
check(first.pupil.w<pupil and tones.eye_open==1,'threat')
push(2,{choice=5,eyeEnd=3.2,phase=1,right=1,left=1})
frame(2.6)
check(seen.arc==18 and seen.slit==6 and seen.ACQUIRING,'paired lids and reticle')
push(3.2,{phase=2,left=2,right=2,eyeEnd=9.2})
frame(3.25)
check(seen.HUNTING and seen.arc==12,'two hunting')
push(3.3,{choice=7,finalEnd=33,cloneEnd=13,hp=65,aim=2,left=4})
frame(3.8)
check(seen.eye and seen.icon5 and seen.HP and seen.duel and first.bezel,'overlapping timers')
push(3.9,{choice=5,phase=3,right=3,eyeEnd=7.9})
frame(4.12)
check(seen.DRAGGING and seen.dial and seen.arc==6,'single survivor')
push(4.17,{phase=0,left=0,right=0,eyeEnd=0})
push(4.2,{cloneEnd=0,aim=0},cue.shatter)
frame(4.3)
check(seen.slash and not seen.HP,'broken clone')
push(5,{choice=6})
for n=1,5 do
    hud.seals(5+n*.45,n,n); frame(5.1+n*.45)
    check(seen.seal==5 and not seen.anatomy and not seen.skull,'mark stage '..n)
end
hud.seals(9,0,0)
push(10,{shot=2})
frame(10.01)
check(seen.skull==2 and seen['!JUDGEMENT'] and not seen.eye and seen.slash==2 and tones.judgement==1,'judgement')
push(11,{shot=6})
push(11.01,{shot=0})
frame(11.1)
check(seen.slash==10 and seen.anatomy,'confirmed fifth')
frame(12)
check(not seen.anatomy and seen.eye,'restore eye')
frame(12.1,.16,12);frame(12.5,.3,12)
check(not seen.eye and seen.icon7,'reload masks eye')
frame(13);frame(13.4)
check(seen.eye,'restore eye after interruption')
push(14,{finalEnd=0,quick=false},cue.death)
frame(14.4)
check(not seen.eye and not seen.icon7 and seen.cross,'target death')
push(15,{choice=2,cd={pipe=55}})
frame(15.27)
check(seen.tube==3 and seen.smoke and seen.COOLDOWN,'triple pipe')
push(16,{choice=3,mask=21})
frame(16.24)
check(seen.charged==3 and seen.runes==3 and seen.CHARGED,'non-contiguous chambers')
push(17,{choice=8,cd={pipe=55,disarm=37}})
frame(17.23)
check(seen.palm0 and seen.palm1 and seen.slash,'split palm')
frame(37.01);frame(37.02)
check(tones.ready==1 and seen.READY,'one completion cue')
push(38,{},cue.miss)
frame(38.1)
check(seen['NO TARGET'],'miss cue')
push(39,{dead=true,ends=41})
frame(39.8)
check(seen.minute and seen.hour and seen.cracks and not seen.socket,'death')
local angle=first.minute.r
frame(42)
check(seen.RETURNING and first.minute.r<angle and not seen.RELOADING,'delayed return')
push(42.4,{dead=false,ends=0,mask=0})
frame(43.1)
check(seen.cross and seen.socket==5 and not seen.minute,'rebuild')
hud.reset();frame(43.2)
check(not next(seen),'no drawing after reset')
print('MEMENTO MORI renderer',n,'event and timing checks (simulated)')
