local R,C=BZ.Rage,BZ.RageConfig
local ID='BZ.Rage.Client'; local granted=false; local hands={}; local down=false
local key=CreateClientConVar('bz_rage_key',tostring(KEY_O),true,false,'BLOOD RAGE wound key (ButtonCode)',0,159)
local scale,bucket
local hotPink=Color(255,69,155); local cyan=Color(54,229,237); local yellow=Color(255,213,112)
local purple=Color(94,38,122); local hotDark=Color(25,12,37,240); local shadow=Color(11,7,21,230)
local warmWhite=Color(255,239,219); local dim=Color(178,156,184); local crash=Color(255,95,85)
local hunter,seenHunter,nextSight=nil,false,0
local previousPhase,trail,lastR=0,0,0
local hudEnergy,shownR,impact=0,0,0
local basePink=Color(147,78,126); local baseCyan=Color(79,144,157); local basePanel=Color(49,30,60)
local phaseAt=0
local musicStage=0
local function stopMusic()
    if BZ.Audio then BZ.Audio.Stop('rage') end
    musicStage=0
end
local viewStrength,viewFrame=0,-1; local vignette
local MAX_FOV,MAX_EDGE_ALPHA=12,52
local effectAdapters={}; local consciousnessNative,consciousnessWrapper
local effectTargets={{"Post Post Pre Post Processing","organism-effects"},{"Post Post Processing","ItHurts"}}
local function fonts()
    local n=math.floor(math.Clamp(math.min(ScrH()/1080,ScrW()/1280),0.50,1.35)*100+0.5)
    if n==bucket then return scale end
    bucket=n; scale=n/100
    for name,v in pairs({Small={13,650}}) do
        surface.CreateFont(ID..name,{font='Roboto',size=math.max(9,math.floor(v[1]*scale)),weight=v[2],italic=v[3] or false,extended=true,antialias=true})
    end
    for name,v in pairs({Neon={30,1000},NeonValue={31,1000},NeonSmall={14,900},Hunter={17,900}}) do
        surface.CreateFont(ID..name,{font='Trebuchet MS',size=math.max(10,math.floor(v[1]*scale)),weight=v[2],italic=true,extended=true,antialias=true})
    end
    return scale
end
local function active()
    local p=LocalPlayer(); return granted and IsValid(p) and p:Alive() and not p:GetNWBool('BZ.Puppet.Busy',false) and p or nil
end
-- Use the existing owner-only input poll; no extra timer or audio FFT.
local function updateMusic()
    if not BZ.Audio then return end
    local p=active()
    local phase=p and p:GetNWInt('BZ.Rage.Phase',0) or 0
    if phase~=1 and phase~=2 and phase~=3 then if musicStage~=0 then stopMusic() end; return end
    local r=R.Level(p)
    local wanted=phase==3 and musicStage or (r>=0.75 and 2 or 1)
    if wanted==0 then return end
    local volume=phase==3 and (0.20+0.58*r) or (wanted==2 and (0.53+0.25*math.Clamp((r-0.75)/0.25,0,1)) or (0.16+0.32*r/0.75))
    if wanted==musicStage then if BZ.Audio.Volume then BZ.Audio.Volume('rage',volume) end; return end
    musicStage=wanted
    BZ.Audio.Play('rage',wanted==2 and 'rage/overdrive.mp3' or 'rage/charge.mp3',volume,true)
end
-- Native Z-City first-person FOV accumulator. No replacement camera or extra render pass.
local function visualLevel(p)
    local r=p and math.Clamp(R.Level(p),0,1) or 0
    if r<=0 then viewStrength=0; viewFrame=-1; return 0 end
    local frame=FrameNumber()
    if viewFrame~=frame then
        viewFrame=frame
        local t=1-math.exp(-8*math.Clamp(RealFrameTime(),0,0.1))
        viewStrength=viewStrength+(r-viewStrength)*t
    end
    return viewStrength
end
local function aiming(p)
    return type(IsAimingNoScope)=='function' and IsAimingNoScope(p)
end
local function ownView(p)
    return p and GetViewEntity()==p and not p:InVehicle() and BZ.Body(p)==p
end
local function addFOV(p,_,__,fov)
    -- In Z-City's standing camera the fourth parameter is a mutable table.
    -- Spectator/ragdoll paths may instead pass a number; leave them untouched.
    local owner=active()
    if p~=owner or not ownView(owner) or type(fov)~='table' or type(fov[1])~='number' then return end
    local r=visualLevel(owner)
    if r<=0 or aiming(owner) then return end
    fov[1]=fov[1]+MAX_FOV*r
end
local function drawVignette(p,beat)
    -- Own ragdoll view is still the owner's perspective; never paint a spectator's view.
    local body=BZ.Body(p); local view=GetViewEntity()
    if (view~=p and view~=body) or p:InVehicle() then return end
    local r=visualLevel(p); if r<=0 then return end
    -- One ordinary HUD quad; no framebuffer sampling, blur, color grading or shake.
    vignette=vignette or Material('bizarre_anomalies/rage/vignette.png','smooth')
    if vignette:IsError() then return end
    surface.SetMaterial(vignette)
    surface.SetDrawColor(255,255,255,math.floor((MAX_EDGE_ALPHA*r+34*beat)*(aiming(p) and 0.35 or 1)+0.5))
    surface.DrawTexturedRect(0,0,ScrW(),ScrH())
end
local function mix(c1,c2,t)
    return Color(math.floor(c1.r+(c2.r-c1.r)*t),math.floor(c1.g+(c2.g-c1.g)*t),math.floor(c1.b+(c2.b-c1.b)*t),255)
end
local function markAttacker(p,s,now)
    if not IsValid(hunter) or not hunter:Alive() or not ownView(p) then return end
    local body=BZ.Body(hunter); if not IsValid(body) then return end
    local pos=body:WorldSpaceCenter()
    if now>=nextSight then
        nextSight=now+0.12
        local tr=util.TraceLine({start=p:EyePos(),endpos=pos,filter=p,mask=MASK_VISIBLE})
        seenHunter=not tr.Hit or tr.Entity==body or tr.Entity==hunter
    end
    if not seenHunter then return end
    local screen=pos:ToScreen(); if not screen.visible then return end
    local x,y=screen.x,screen.y-28*s
    if x<24*s or x>ScrW()-24*s or y<28*s or y>ScrH()-20*s then return end
    local d=(10+1.5*math.sin(now*5))*s
    local function diamond(radius,co,dx,dy)
        surface.SetDrawColor(co); dx,dy=dx or 0,dy or 0
        local a,b=x+dx,y+dy
        surface.DrawLine(a,b-radius,a+radius,b); surface.DrawLine(a+radius,b,a,b+radius)
        surface.DrawLine(a,b+radius,a-radius,b); surface.DrawLine(a-radius,b,a,b-radius)
    end
    diamond(d+2*s,shadow,1,1); diamond(d,hotPink); diamond(d*0.63,cyan)
    draw.SimpleText('AGGRESSOR',ID..'Hunter',x+1,y-d-20*s+1,shadow,TEXT_ALIGN_CENTER,TEXT_ALIGN_TOP)
    draw.SimpleText('AGGRESSOR',ID..'Hunter',x,y-d-20*s,warmWhite,TEXT_ALIGN_CENTER,TEXT_ALIGN_TOP)
end
local function drawHUD()
    local p=active(); if not p then visualLevel(nil); return end
    local s=fonts(); local now=CurTime(); local phase=p:GetNWInt('BZ.Rage.Phase',0)
    local left=math.max(0,p:GetNWFloat('BZ.Rage.End',0)-now)
    local blood=p:GetNWFloat('BZ.Rage.Blood',5000); local r=math.Clamp(R.Level(p),0,1)
    if phase~=previousPhase then
        phaseAt=now
        if phase==2 or phase==3 then impact=1 end
        if phase==2 then surface.PlaySound('bizarre_anomalies/rage/peak.wav') end
        if phase==3 then surface.PlaySound('bizarre_anomalies/rage/crash.wav'); trail=math.max(lastR,r) end
        if phase==0 or phase==4 then trail=0 end
        previousPhase=phase
    end
    if r>=C.StableAt and lastR<C.StableAt then impact=math.max(impact,0.65)
    elseif r>lastR+0.03 and r>=C.AwakenAt then impact=math.max(impact,math.min(0.6,(r-lastR)*2)) end
    if r>=0.75 and lastR<0.75 and phase~=3 then impact=1.35 end
    lastR=r
    local age=math.max(0,now-phaseAt)
    local fade=phase==3
    local dt=math.Clamp(RealFrameTime(),0,0.1)
    local target=(phase==1 or phase==2 or fade) and r or 0
    -- Keep a single layout at all levels. Only chroma, motion and typography's
    -- print offset change; exponential envelopes avoid threshold popping.
    local wanted=target>=C.AwakenAt and (0.16+0.84*target) or 0
    if fade then wanted=math.max(wanted,0.40*math.exp(-age*1.8)) end
    hudEnergy=hudEnergy+(wanted-hudEnergy)*(1-math.exp(-dt*9))
    shownR=shownR+(r-shownR)*(1-math.exp(-dt*(fade and 26 or 14)))
    if phase==0 or phase==4 then shownR=0 end
    impact=math.max(0,impact-dt*2.6)
    local beat=musicStage==2 and BZ.Audio and BZ.Audio.RageBeat() or 0
    if fade then beat=beat*r end
    drawVignette(p,beat)
    if r>=0.75 and lastR>=0.75 and not fade then hudEnergy=math.max(hudEnergy,0.86) end
    local force=hudEnergy*(1.1+3.4*r)+impact*2.2+beat*6.5
    if fade then force=force+2.0*math.exp(-age*3) end
    -- Slow, asymmetric sway plus finer jitter; no random per-frame jumps.
    local x=24*s+s*force*(0.72*math.sin(now*9.5)+0.32*math.sin(now*23.1)+0.14*math.sin(now*41.7))
    local y=ScrH()*0.32+s*force*(0.62*math.cos(now*11.7)+0.23*math.sin(now*29.3))
    local wave=0.5+0.5*math.sin(now*(2.3+2.7*r))
    local vivid=fade and mix(crash,yellow,wave*0.45) or mix(hotPink,cyan,wave)
    local col=mix(phase==4 and baseCyan or basePink,vivid,hudEnergy)
    local leftInk=mix(baseCyan,cyan,hudEnergy)
    local rightInk=mix(basePink,hotPink,hudEnergy)
    local header=mix(basePanel,purple,hudEnergy)
    local offset=0.7+1.8*hudEnergy+impact*0.7+beat*3.2
    col=mix(col,warmWhite,beat*0.48)
    local function rect(a,b,c,d,co) surface.SetDrawColor(co); surface.DrawRect(x+a*s,y+b*s,c*s,d*s) end
    local function label(str,f,a,b,co,align) draw.SimpleText(str,ID..f,x+a*s,y+b*s,co,align or TEXT_ALIGN_LEFT,TEXT_ALIGN_TOP) end
    local function panel(a,b,w,h,slant,co)
        draw.NoTexture(); surface.SetDrawColor(co)
        surface.DrawPoly({{x=x+(a+slant)*s,y=y+b*s},{x=x+(a+w)*s,y=y+b*s},
            {x=x+(a+w-slant)*s,y=y+(b+h)*s},{x=x+a*s,y=y+(b+h)*s}})
    end
    local detail=phase==2 and string.format('ПИК  %.1f с  /  КРОВЬ УХОДИТ',left)
        or phase==3 and string.format('СПАД  %.1f с  /  БОЛЬ ВОЗВРАЩАЕТСЯ',left)
        or phase==4 and (left>0 and string.format('КД  %.1f с  /  ЛЕЧЕНИЕ',left) or 'НЕОБХОДИМО ВОСПОЛНИТЬ КРОВЬ')
        or ('['..string.upper(input.GetKeyName(key:GetInt()) or '?')..'] — РАНА  /  '..(p:GetNWFloat('BZ.Rage.SacrificeAt',0)>now and string.format('КД %.1f с',p:GetNWFloat('BZ.Rage.SacrificeAt',0)-now) or 'ГОТОВО'))
    -- A single retro print layout from READY through CRASH and COOLDOWN.
    panel(5,5,346,120,14,shadow); panel(0,0,346,120,14,hotDark)
    panel(14,2,180,3,2,leftInk); panel(238,117,90,3,2,rightInk)
    panel(11,8,326,37,10,header)
    label('BLOOD RAGE','Neon',22-offset,7-offset,leftInk)
    label('BLOOD RAGE','Neon',22+offset,7+offset,rightInk)
    label('BLOOD RAGE','Neon',22,7,warmWhite)
    label(string.format('%d%%',math.floor(r*100+0.5)),'NeonValue',323,8,col,TEXT_ALIGN_RIGHT)
    local state=fade and 'CRASH  //  РАСПЛАТА' or phase==2 and 'OVERDRIVE  //  NO PAIN'
        or phase==4 and 'RECOVERY  //  COOLDOWN' or r>=0.75 and 'OVERDRIVE  //  IGNITION' or r>=C.StableAt and 'BREAK LIMIT  //  20+'
        or phase==1 and 'ADRENALINE  //  RISING' or 'STANDBY  //  READY'
    label(state,'NeonSmall',21,47,col)
    -- Actual blood readout has its own small compression impulse on each beat.
    local bloodCol=blood<=C.CriticalBlood and crash or mix(dim,hotPink,beat*0.65)
    label(string.format('%.0f мл',blood),'Small',322-beat*5,49+beat*1.8,bloodCol,TEXT_ALIGN_RIGHT)
    local bw=66*(1-beat*0.23); local bx=322-bw
    panel(bx,62+beat*0.8,bw,3,1,shadow)
    local bf=math.Clamp(blood/5000,0,1)
    if bf>0 then panel(bx,62+beat*0.8,bw*bf,3,math.min(1,bw*bf*0.5),bloodCol) end
    local width=302; local filled=width*shownR
    panel(19,68,width+8,13,7,shadow)
    if fade then
        trail=math.max(r,trail-math.Clamp(RealFrameTime(),0,0.1)*0.65)
        if trail>0 then panel(22,70,width*trail+5,9,4,purple) end
    else trail=r end
    if filled>0 then panel(22,70+beat*1.1,filled+5,9-beat*3.4,4,col) end
    -- Stability threshold notch and readable fill edge; no excessive screen flashing.
    rect(22+width*C.StableAt,67,1.5,15,warmWhite)
    if filled>3 then rect(22+filled-1,70,2,9,warmWhite) end
    label(detail,'Small',21,88,dim)
    if blood<=C.CriticalBlood then label('КРИТИЧЕСКАЯ КРОВОПОТЕРЯ','Small',21,104,crash)
    elseif fade then label('THE COST OF POWER','NeonSmall',21,104,hotPink)
    elseif phase==2 then label('NO TURNING BACK','NeonSmall',21,104,cyan) end
    if phase==2 then markAttacker(p,s,now) end
end
-- Suppress only the native physiology post-processing callback, not
-- global renderer hooks, map effects or other players' screens.
local function suppressing()
    local p=active(); return p and R.Level(p)>=C.AwakenAt
end
local function bindEffects()
    for _,target in ipairs(effectTargets) do
        local event,name=target[1],target[2]
        local old=(hook.GetTable()[event] or {})[name]; local a=effectAdapters[event]
        if type(old)=='function' and not (a and R.SameHook(old,a.wrapper)) then
            local wrapper
            wrapper=function(...)
                if effectAdapters[event] and effectAdapters[event].wrapper==wrapper and suppressing() then
                    if name=='ItHurts' then
                        -- Native shader also owns these global looping sounds. Mute
                        -- them without destroying channels or interfering with weapon audio.
                        if IsValid(PainStation) then PainStation:SetVolume(0) end
                        if IsValid(NoiseStation) then NoiseStation:SetVolume(0) end
                        if IsValid(NoiseStation2) then NoiseStation2:SetVolume(0) end
                        if IsValid(BrainTraumaStation) then BrainTraumaStation:SetVolume(0) end
                        shockLerp=0; consciousnessLerp=1
                    end
                    return
                end
                return old(...)
            end
            effectAdapters[event]={name=name,original=old,wrapper=wrapper}; hook.Add(event,name,wrapper)
        end
    end
    local old=hg and hg.CalculateConsciousnessMul
    if type(old)=='function' and old~=consciousnessWrapper then
        local wrapper
        wrapper=function(...) local p=active(); if consciousnessWrapper==wrapper and p and R.Support(p)>0 then return 1 end; return old(...) end
        consciousnessNative,consciousnessWrapper=old,wrapper; hg.CalculateConsciousnessMul=wrapper
    end
end
local function unbindEffects()
    for event,a in pairs(effectAdapters) do
        if R.SameHook((hook.GetTable()[event] or {})[a.name],a.wrapper) then hook.Add(event,a.name,a.original) end
        effectAdapters[event]=nil
    end
    if hg and consciousnessWrapper and hg.CalculateConsciousnessMul==consciousnessWrapper then hg.CalculateConsciousnessMul=consciousnessNative end
    consciousnessNative,consciousnessWrapper=nil,nil
end
local function updateAdapters()
    local p=active(); if not p then return end
    R.InstallMovement(); bindEffects()
    local r=R.Level(p)
    for _,class in ipairs({'weapon_hands_sh','weapon_hg_coolhands'}) do
        local w=p:GetWeapon(class); local old=hands[class]
        if old~=w then if old then R.UnwrapHands(old) end; hands[class]=nil end
        if r>0 and IsValid(w) then R.WrapHands(w); hands[class]=w
        elseif hands[class] then R.UnwrapHands(hands[class]); hands[class]=nil end
    end
end
local function blocked()
    if gui.IsGameUIVisible() or gui.IsConsoleVisible() then return true end
    local z=hg and hg.chat
    if IsValid(z) and z.GetActive and z:GetActive() then return true end
    if chat and chat.IsChatOpen and chat.IsChatOpen() then return true end
    local f=vgui.GetKeyboardFocus()
    return IsValid(f) and not (IsValid(z) and f==z.entry) and f.GetCaretPos and f.GetText and f.SetText
        and (not f.IsEditable or f:IsEditable()) and (not f.IsVisible or f:IsVisible())
end
local inputKey=0
local function physical(k) return k>0 and input.IsKeyDown(k) or false end
local function syncKey()
    local k=key:GetInt(); if k~=inputKey then inputKey=k; down=physical(k) end; return k
end
local function request()
    if not active() or blocked() then return end
    net.Start('bz_rage_sacrifice'); net.SendToServer()
end
local function poll()
    updateMusic()
    local pressed=physical(syncKey()); if pressed and not down then down=true; request() elseif not pressed then down=false end
end
local function clear()
    stopMusic()
    granted=false; down=false; hunter=nil; seenHunter=false; nextSight=0; previousPhase=0; trail=0; lastR=0; phaseAt=0; hudEnergy=0; shownR=0; impact=0; viewStrength=0; viewFrame=-1; vignette=nil; timer.Remove(ID..'.Input'); timer.Remove(ID..'.Adapters')
    unbindEffects()
    for _,h in ipairs({'Think','HUDPaint','RenderScreenspaceEffects','HG_CalcView','EntityEmitSound','PlayerButtonDown','PlayerButtonUp'}) do hook.Remove(h,ID) end
    for _,w in pairs(hands) do R.UnwrapHands(w) end; hands={}; R.RemoveMovement()
end
net.Receive('bz_rage_hunter',function()
    local target=net.ReadEntity(); hunter=granted and IsValid(target) and target or nil; seenHunter=false; nextSight=0
end)
net.Receive('bz_rage_owner',function()
    local on=net.ReadBool(); clear(); if not on then return end
    granted=true; inputKey=key:GetInt(); down=physical(inputKey); updateAdapters()
    hook.Add('HUDPaint',ID,drawHUD)
    hook.Add('HG_CalcView',ID,addFOV)
    hook.Add('PlayerButtonDown',ID,function(p,k)
        if p~=LocalPlayer() or k~=syncKey() or k<=0 or down then return end
        if IsFirstTimePredicted and not IsFirstTimePredicted() then return end
        down=true; request()
    end)
    hook.Add('PlayerButtonUp',ID,function(p,k) if p==LocalPlayer() and k==inputKey then down=false end end)
    timer.Create(ID..'.Input',0.02,0,poll)
    timer.Create(ID..'.Adapters',0.25,0,updateAdapters)
end)
