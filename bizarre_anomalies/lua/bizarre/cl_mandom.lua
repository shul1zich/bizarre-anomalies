-- Only a granted owner has the input/HUD hooks; only affected clients have FX hooks.
local C=BZ.MandomConfig; local ID='BZ.Mandom'; local granted=false; local down=false; local fx
local camera
local enhanced=CreateClientConVar('bz_mandom_fx_enhanced','1',true,false,BZ.L('settings.bz_mandom_fx_enhanced'),0,1)
local pendingWeapons={}
local cameraHooks={}
local function stopCamera()
    camera=nil
    for event,a in pairs(cameraHooks) do
        local list=hook.GetTable()[event] or {}
        if list[a.name]==a.wrapper then
            if a.original then hook.Add(event,a.name,a.original) else hook.Remove(event,a.name) end
        end
    end
    cameraHooks={}
    hook.Remove('Think',ID..'.Camera')
end
local function cameraView(fov,znear,zfar)
    if not camera then return end
    local age=RealTime()-camera.start
    local n=#camera.path
    local index=math.Clamp(age/camera.duration,0,1)*(n-1)+1
    local i=math.floor(index); local a,b=camera.path[i],camera.path[math.min(n,i+1)]
    -- Render-only lens ramp. Never change the player's FOV or the path.
    if fx and fx.enhanced and fov then
        local t=math.Clamp(age/camera.duration,0,1)
        fov=fov+9*math.sin(math.pi*t)^2
    end
    return {origin=LerpVector(index-i,a.pos,b.pos),angles=LerpAngle(index-i,a.ang,b.ang),
        fov=fov,znear=znear or 1,zfar=zfar,drawviewer=false}
end
local function installCameraHook(event,name,fn)
    local original=(hook.GetTable()[event] or {})[name]
    local wrapper=function(...) if camera then return fn(...) end; if original then return original(...) end end
    cameraHooks[event]={name=name,original=original,wrapper=wrapper}; hook.Add(event,name,wrapper)
end
net.Receive('bz_mandom_camera',function()
    local duration=net.ReadFloat(); local n=net.ReadUInt(8); local path={}
    for i=1,n do path[i]={pos=net.ReadVector(),ang=net.ReadAngle()} end
    if n<2 or duration<=0 then return end
    if BZ.Puppet and BZ.Puppet.StopLocal then BZ.Puppet.StopLocal() end
    stopCamera(); camera={start=RealTime(),duration=duration,path=path}
    -- Z-CITY's RenderScene calls a LOCAL CalcView, bypassing ordinary CalcView hooks.
    -- Temporarily replace the two known callbacks, restoring exact originals afterwards.
    installCameraHook('CalcView','homigrad-view',function(_,_,_,fov,znear,zfar) return cameraView(fov,znear,zfar) end)
    installCameraHook('RenderScene','jopa',function(_,_,fov)
        if BZ.RenderingAbilityView then return true end
        local v=cameraView(fov)
        if not v then return end
        v.x=0; v.y=0; v.w=ScrW(); v.h=ScrH(); v.drawviewmodel=false; v.drawhud=true; v.dopostprocess=true; v.drawmonitors=true
        local p=LocalPlayer(); local old=IsValid(p) and p.norender
        if IsValid(p) then p.norender=true end
        BZ.RenderingAbilityView=true
        local ok,err=pcall(render.RenderView,v)
        BZ.RenderingAbilityView=nil
        if IsValid(p) then p.norender=old end
        if not ok then ErrorNoHalt('[BZR MANDOM Camera] '..tostring(err)..'\n'); stopCamera(); return end
        return true
    end)
    hook.Add('Think',ID..'.Camera',function() if camera and RealTime()>=camera.start+camera.duration+0.4 then stopCamera() end end)
end)
net.Receive('bz_mandom_sound',function()
    -- Local one-shot, independent of world position/ear distance and other players.
    local grant=net.ReadBool(); surface.PlaySound(grant and 'bizarre_anomalies/mandom/yokoso.wav' or 'bizarre_anomalies/mandom/ringo.wav')
end)
if util.PrecacheSound then util.PrecacheSound('bizarre_anomalies/mandom/ringo.wav'); util.PrecacheSound('bizarre_anomalies/mandom/yokoso.wav') end
local key=CreateClientConVar('bz_mandom_key',tostring(KEY_J),true,false,BZ.L('settings.bz_mandom_key'),0,159)
-- HUD uses a single existing PostRenderVGUI callback, including on the death screen.
-- Scale/fonts are cached and regenerated only when the effective screen scale changes.
local hudScale, hudFontSize
local hudFonts={
    Title={size=29,weight=1000,italic=true},
    Status={size=19,weight=800}, Detail={size=15,weight=600},
    Key={size=17,weight=900}, Clock={size=31,weight=900}, Unit={size=11,weight=800}
}
local function getHudScale()
    local s=math.Clamp(math.min(ScrH()/1080,ScrW()/1280),0.48,1.45)
    local bucket=math.floor(s*100+0.5)
    if hudFontSize~=bucket then
        hudFontSize=bucket; hudScale=bucket/100
        for name,f in pairs(hudFonts) do
            surface.CreateFont('BZ.Mandom.'..name,{font='Roboto',size=math.max(8,math.floor(f.size*hudScale+0.5)),
                weight=f.weight,italic=f.italic or false,extended=true,antialias=true})
        end
    end
    return hudScale
end
local palette={
    bg=Color(13,10,20,225), inner=Color(33,22,47,215), edge=Color(94,57,132,205),
    purple=Color(184,132,246), gold=Color(255,218,148), muted=Color(155,141,174),
    title=Color(247,235,255), dim=Color(203,188,222), track=Color(71,48,93,220),
    danger=Color(225,126,150), black=Color(24,16,34), shadow=Color(3,2,7,125)
}
-- Pocket chronograph. All fixed geometry is rebuilt only on resize/rebind.
local watch
local function makeWatch(s,x,y,binding)
    local d={s=s,x=x,y=y,key=binding,face={},ticks={},hand={{},{},{},{}}}
    local function pt(a,b) return {x=x+a*s,y=y+b*s} end
    local function add(c,...)
        d.face[#d.face+1]={color=c,points={...}}
    end
    local function box(c,l,t,r,b)
        add(c,pt(l,t),pt(r,t),pt(r,b),pt(l,b))
    end
    local function polar(a,r)
        return pt(56+math.sin(a)*r,74-math.cos(a)*r)
    end
    local function disk(r,c)
        local p={}
        for i=0,63 do p[i+1]=polar(i*math.pi/32,r) end
        d.face[#d.face+1]={color=c,points=p}
    end
    local function diamond(cx,cy,w,h,c)
        add(c,pt(cx,cy-h),pt(cx+w,cy),pt(cx,cy+h),pt(cx-w,cy))
    end
    -- Enamel back and inset gold ornament
    local brass=Color(174,118,69)
    local enamel=Color(33,18,48,244)
    local dark=Color(14,8,27,246)
    box(palette.shadow,57,20,372,136)
    box(enamel,56,14,370,132)
    box(dark,56,17,367,129)
    box(brass,82,14,347,15); box(brass,82,131,347,132)
    box(brass,369,35,370,111)
    diamond(358,15,6,3,palette.gold); diamond(358,131,6,3,palette.gold)
    box(palette.edge,122,60,352,61)
    for i=0,6 do diamond(282+i*11,38,3,5,i) end
    -- Knurled crown, case and inset minute track.
    box(brass,50,12,62,24); box(palette.gold,47,8,65,17)
    for i=0,4 do box(brass,49+i*3,9,50+i*3,16) end
    disk(56,palette.black); disk(54,brass); disk(52,palette.gold)
    disk(51,dark); disk(48,enamel); disk(38,brass); disk(37,dark)
    disk(31,palette.track); disk(30,enamel)
    for i=0,59 do
        local a=i*math.pi/30
        local major=i%5==0
        local w=major and 0.036 or 0.014
        local r=major and 39 or 44
        d.ticks[i+1]={polar(a-w,49),polar(a+w,49),polar(a+w,r),polar(a-w,r)}
    end
    local name=binding>0 and string.upper(input.GetKeyName(binding) or '?') or BZ.L('mandom.bind')
    local width=math.Clamp(#name*10+12,26,84)
    box('accent',122,103,122+width,124)
    d.name=name; d.width=width
    return d
end
local function paint(points,c)
    surface.SetDrawColor(c)
    surface.DrawPoly(points)
end
local function hud()
    local p=LocalPlayer(); if not granted or not IsValid(p) then return end
    local s=getHudScale(); local w,h=372*s,148*s
    local x=ScrW()-w-24*s; local y=math.min(ScrH()*0.70,ScrH()-h-28*s)
    local now=CurTime()
    local left=math.max(0,p:GetNWFloat('BZ.Mandom.Cooldown',0)-now)
    local dead=not p:Alive(); local death=p:GetNWFloat('BZ.Mandom.Death',0)
    local window=dead and death>0 and math.max(0,C.Seconds-(now-death)) or C.Seconds
    local status,detail,seconds,accent,progress
    if camera then
        progress=1-math.Clamp((RealTime()-camera.start)/camera.duration,0,1)
        seconds=progress*C.Seconds
        status,detail,accent=BZ.L('mandom.rewinding'),BZ.L('mandom.past'),palette.purple
    elseif window<=0 then
        status,detail,accent,progress=BZ.L('mandom.closed'),BZ.L('mandom.expired'),palette.danger,0
    elseif left>0 then
        seconds=left; progress=math.Clamp(1-left/C.Cooldown,0,1)
        status,detail,accent=BZ.L('mandom.cd'),string.format(BZ.L('mandom.readyIn'),left),palette.purple
    elseif p:GetNWBool('BZ.Mandom.Ready',false) then
        progress=window/C.Seconds; seconds=window
        status=dead and BZ.L('mandom.revive') or BZ.L('mandom.ready')
        detail=dead and string.format(BZ.L('mandom.remaining'),window) or BZ.L('mandom.range')
        accent=dead and palette.danger or palette.gold
    else
        status,detail,accent,progress=BZ.L('mandom.record'),BZ.L('mandom.buffering'),palette.muted,0
    end
    local binding=key:GetInt()
    if not watch or watch.key~=binding or watch.x~=x or watch.y~=y or watch.s~=s then
        watch=makeWatch(s,x,y,binding)
    end
    local d=watch
    draw.NoTexture()
    for _,v in ipairs(d.face) do
        local c=v.color
        if c=='accent' then c=accent
        elseif type(c)=='number' then c=c<progress*7 and accent or palette.track end
        paint(v.points,c)
    end
    for i,tick in ipairs(d.ticks) do paint(tick,i-1<progress*60 and accent or palette.track) end
    -- The pointer sweeps backwards around the digits without crossing them.
    local a=progress*math.pi*2
    local function hand(i,angle,r)
        local q=d.hand[i]
        q.x=x+(56+math.sin(angle)*r)*s; q.y=y+(74-math.cos(angle)*r)*s
    end
    hand(1,a,52); hand(2,a+.105,37); hand(3,a,31); hand(4,a-.105,37)
    paint(d.hand,palette.title)
    local function label(str,font,rx,ry,c,center)
        BZ.DrawLabel((center and 80 or 356-rx)*s,str,'BZ.Mandom.'..font,x+rx*s,y+ry*s,c,center and TEXT_ALIGN_CENTER or TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
    end
    label(seconds and string.format('%02d',math.ceil(seconds)) or '--','Clock',56,69,accent,true)
    label(BZ.L('mandom.seconds'),'Unit',56,89,palette.dim,true)
    label('MANDOM','Title',120,37,palette.title)
    label(status,'Status',122,73,accent)
    label(detail,'Detail',122,92,palette.dim)
    label(d.name,'Key',122+d.width/2,113,palette.black,true)
    label(dead and window>0 and BZ.L('mandom.return') or BZ.L('mandom.rewind'),'Detail',131+d.width,113,palette.title)
end
-- Input must not depend on a predicted command, an active SWEP or the
-- replicated READY flag. The server owns all eligibility checks.
local inputID=ID..'.Input'
local inputKey, lastInput, lastSent=0,'none',0
local lastPressFrame
local function mouseKey(k) return MOUSE_FIRST and k>=MOUSE_FIRST and k<=MOUSE_LAST end
local function physical(k)
    if k<=0 then return false end
    if mouseKey(k) then return input.IsMouseDown(k) end
    return input.IsKeyDown(k)
end
local function pressedThisFrame(k)
    if mouseKey(k) then return input.WasMousePressed(k) end
    return input.WasKeyPressed and input.WasKeyPressed(k)
end
local function inputBlocked()
    if gui.IsGameUIVisible() or gui.IsConsoleVisible() then return 'console/pause' end
    local zchat=hg and hg.chat
    if IsValid(zchat) and zchat.GetActive and zchat:GetActive() then return 'Z-City chat' end
    if chat and chat.IsChatOpen and chat.IsChatOpen() then return 'chat' end
    local focus=vgui.GetKeyboardFocus()
    -- A death-screen, inventory frame, or stale ZChat focus is not a text edit.
    if IsValid(focus) and not (IsValid(zchat) and focus==zchat.entry) then
        if focus.GetCaretPos and focus.GetText and focus.SetText
            and (not focus.IsEditable or focus:IsEditable())
            and (not focus.IsVisible or focus:IsVisible()) then return 'text entry' end
    end
end
local function requestPress()
    if not granted or not IsValid(LocalPlayer()) then return end
    local blocked=inputBlocked()
    if blocked then lastInput=blocked; return end
    -- No client Ready/Cooldown/camera gate: an old NW value must not eat J.
    net.Start('bz_mandom_request'); net.SendToServer()
    lastInput='sent'; lastSent=RealTime()
end
local function syncKey()
    local k=key:GetInt()
    if k~=inputKey then inputKey=k; down=false; lastPressFrame=nil end
    return k
end
local function press(edge)
    if down and not edge then return end
    down=true
    local frame=FrameNumber()
    if lastPressFrame==frame then return end
    lastPressFrame=frame
    requestPress()
end
local function inputPoll()
    local k=syncKey()
    if k<=0 then return end
    -- A new edge also recovers a missed KeyUp (focus change or a short
    -- release between frames). Consume blocked presses until key release.
    local held=physical(k)
    local edge=pressedThisFrame(k)
    if held or edge then press(edge) end
    if not held then down=false end
end
local function inputEdge(p,k)
    if IsFirstTimePredicted and not IsFirstTimePredicted() then return end
    if p==LocalPlayer() and k>0 and k==syncKey() then press(false) end
end
local function inputUp(p,k)
    if IsFirstTimePredicted and not IsFirstTimePredicted() then return end
    if p==LocalPlayer() and k==inputKey then down=false end
end
local function stopInput()
    timer.Remove(inputID); hook.Remove('Think',inputID) -- old version / reload
    hook.Remove('PlayerButtonDown',inputID); hook.Remove('PlayerButtonUp',inputID)
    hook.Remove('PostRenderVGUI',ID..'.HUD')
end
net.Receive('bz_mandom_owner',function()
    granted=net.ReadBool(); stopInput(); inputKey=key:GetInt(); down=physical(inputKey)
    if granted then
        -- Think sees frame edges even when Z-City consumes the predicted event.
        lastPressFrame=down and FrameNumber() or nil
        hook.Add('Think',inputID,inputPoll)
        hook.Add('PlayerButtonDown',inputID,inputEdge); hook.Add('PlayerButtonUp',inputID,inputUp)
        hook.Add('PostRenderVGUI',ID..'.HUD',hud)
    end
end)
concommand.Add('bz_mandom_input_status',function()
    print(string.format('[MANDOM input] granted=%s key=%s held=%s physical=%s last=%s sent_ago=%s',
        tostring(granted),tostring(key:GetInt()),tostring(down),tostring(physical(key:GetInt())),lastInput,
        lastInput=='sent' and string.format('%.2fs',RealTime()-lastSent) or '-'))
end)
-- Echoes use elapsed time, not the current frame rate or entity index.
local colors={Color(255,66,139),Color(177,83,255),Color(71,151,255),Color(77,255,215)}
local ghostmat,glint,vignette
local fxID=ID..'.FX'
local function stopFX()
    if fx then
        for _,a in ipairs(fx.entities) do if IsValid(a.ghost) then a.ghost:Remove() end end
    end
    fx=nil
    for _,h in ipairs({'RenderScreenspaceEffects','HUDPaintBackground','PreDrawHalos','PostDrawTranslucentRenderables','Think','PostCleanupMap'}) do hook.Remove(h,fxID) end
end
local function effectThink()
    local now=RealTime()
    if not fx or now>=fx.finish then stopFX(); return end
    if now<fx.next then return end
    fx.next=now+(fx.enhanced and 0.045 or 0.075)
    for _,a in ipairs(fx.entities) do
        local e=a.e
        if not a.actor and IsValid(e) and not e:IsDormant() and not e:GetNoDraw() then
            local center=e:WorldSpaceCenter()
            local prev=a.trail[a.head]
            if prev and (now-prev.time>0.38 or center:DistToSqr(prev.center)>512*512) then
                a.count=0; prev=nil
            end
            if not prev or center:DistToSqr(prev.center)>4 then
                a.head=a.head%8+1
                local v=a.trail[a.head] or {}
                a.trail[a.head]=v; a.count=math.min(8,a.count+1)
                v.center=center; v.time=now
            end
        else
            a.head=0; a.count=0
        end
    end
end
local function strength(now)
    local t=math.Clamp(math.min((now-fx.start)/0.12,(fx.ends-now)/0.19),0,1)
    return t*t*(3-2*t)
end
local function screenEffect()
    if not fx then return end
    local now=RealTime()
    local alpha=strength(now)
    if alpha<=0 then return end
    local f=(now-fx.start)/fx.duration
    local pulse=math.sin(f*math.pi)
    local g=fx.grade
    g['$pp_colour_addr']=(0.10-0.045*f)*alpha
    g['$pp_colour_addb']=(0.034+0.07*f)*alpha
    g['$pp_colour_brightness']=-0.045*alpha
    g['$pp_colour_contrast']=1+(0.22+0.1*pulse)*alpha
    g['$pp_colour_colour']=1-0.34*alpha
    g['$pp_colour_mulr']=0.18*alpha
    g['$pp_colour_mulb']=0.14*alpha
    DrawColorModify(g)
    if camera and fx.enhanced and DrawMotionBlur then
        DrawMotionBlur(0.83,0.075*alpha*pulse,0.008)
    end
end
-- Two openwork dials. A full anticlockwise sweep follows the original seven
-- seconds. Keep the centre clear and reuse one quad for hands and ticks.
local function dial(cx,cy,r,progress,alpha)
    local pts=fx.mark
    local function radial(angle,inner,outer,width)
        local sn,cs=math.sin(angle),math.cos(angle)
        local x,y=cx+sn*inner,cy-cs*inner
        local u,v=cx+sn*outer,cy-cs*outer
        local a,b=cs*width,sn*width
        pts[1].x,pts[1].y=x-a,y-b
        pts[2].x,pts[2].y=u-a,v-b
        pts[3].x,pts[3].y=u+a,v+b
        pts[4].x,pts[4].y=x+a,y+b
        surface.DrawPoly(pts)
    end
    for i=0,59 do
        local major=i%5==0
        surface.SetDrawColor(major and 255 or 200,major and 217 or 161,major and 157 or 255,alpha*(major and 172 or 85))
        radial(i*math.pi/30,r*(major and 0.83 or 0.94),r,major and r*0.015 or r*0.006)
    end
    surface.SetDrawColor(240,175,255,140*alpha)
    radial(-progress*math.pi/3,-r*0.13,r*0.59,r*0.023)
    surface.SetDrawColor(255,215,150,197*alpha)
    radial(-progress*math.pi*2,-r*0.19,r*0.90,r*0.012)
    radial(0,-r*0.038,r*0.038,r*0.038)
end
local function clockEdges()
    if not fx then return end
    local now=RealTime()
    local alpha=strength(now)
    if alpha<=0 then return end
    local f=(now-fx.start)/fx.duration
    -- A short edge accent on each of the seven recovered seconds.
    vignette=vignette or Material('bizarre_anomalies/erasure_vignette.png','smooth')
    local beat=(1-(f*C.Seconds)%1)^3
    surface.SetMaterial(vignette)
    surface.SetDrawColor(169+56*beat,46,218,math.floor(alpha*(122+36*beat)))
    local w,h=ScrW(),ScrH()
    surface.DrawTexturedRect(0,0,w,h)
    -- Fragments of a larger dial just at the edges of the camera.
    -- Opposed movement suggests a backwards turn without rolling the view.
    draw.NoTexture()
    if camera then
        local size=math.min(w*0.073,h*0.13)*(0.94+0.06*beat)
        dial(w*0.105,h*0.36,size,f,alpha)
        dial(w*0.905,h*0.59,size*0.67,f*2,alpha*0.75)
    end
    local pts=fx.mark
    local phase=f*C.Seconds
    local step=math.pi/48
    for side=-1,1,2 do
        for i=-10,10 do
            local a=(i+(phase%1))*step
            local sn,cs=math.sin(a),math.cos(a)
            local bright=(i-math.floor(phase))%5==0
            local opacity=alpha*math.max(0,1-math.abs(a)*1.6)
            local radius=w*0.49
            local x=w/2+side*radius*cs
            local y=h/2-side*sn*h*0.89
            local len=h*(bright and 0.025 or 0.009)
            local dx,dy=-side*cs*len,side*sn*len
            local tx,ty=-side*sn, -side*cs
            pts[1].x,pts[1].y=x+tx,y+ty
            pts[2].x,pts[2].y=x-tx,y-ty
            pts[3].x,pts[3].y=x-tx+dx,y-ty+dy
            pts[4].x,pts[4].y=x+tx+dx,y+ty+dy
            surface.SetDrawColor(255,bright and 217 or 140,bright and 149 or 255,math.floor(opacity*(bright and 168 or 96)))
            surface.DrawPoly(pts)
        end
    end
end
local function halos()
    if not fx or not fx.enhanced then return end
    local alpha=strength(RealTime())
    if alpha<=0 then return end
    local group=fx.group
    for j=#group,1,-1 do group[j]=nil end
    for _,a in ipairs(fx.entities) do
        if a.keys and not a.own and IsValid(a.e) and not a.e:IsDormant() and not a.e:GetNoDraw() and a.e:GetMaterial()~='NULL' then
            group[#group+1]=a.e
            if #group>=8 then break end
        end
    end
    if #group>0 then
        local tint=fx.tint
        tint.r=math.floor(199*alpha); tint.g=math.floor(77*alpha); tint.b=math.floor(248*alpha)
        halo.Add(group,tint,2,2,1,true,false)
    end
end
local function getGhost(a)
    if IsValid(a.ghost) then return a.ghost end
    if a.failed or fx.models>=fx.limit then return end
    local model=a.e:GetModel()
    if not model or model=='' then return end
    local g=ClientsideModel(model,RENDERGROUP_TRANSLUCENT)
    if not IsValid(g) then a.failed=true; return end
    a.ghost=g; fx.models=fx.models+1
    g:SetNoDraw(true); g:SetPlaybackRate(0); g:SetSkin(a.e:GetSkin())
    for i=0,math.min(63,a.e:GetNumBodyGroups()-1) do g:SetBodygroup(i,a.e:GetBodygroup(i)) end
    a.params={}
    for i,param in ipairs(C.EchoParams) do a.params[i]=(g:LookupPoseParameter(param[1]) or -1)>=0 end
    return g
end
-- Store world-space samples from newest to oldest in game time. Their 't'
-- increases in playback order. Breaks cannot connect across gaps/teleports.
local function readTrack(duration)
    local keys={}; local dist=0
    local prev
    for i=1,net.ReadUInt(7) do
        local v={t=net.ReadUInt(13)*duration/(C.Seconds*1000)}
        if net.ReadBool() then
            v.pos=net.ReadVector(); v.ang=net.ReadAngle()
            v.seq=net.ReadUInt(16); v.cycle=net.ReadUInt(8)/255
            for j,param in ipairs(C.EchoParams) do v[j]=(net.ReadUInt(8)-128)*param[2]/127 end
            if prev and prev.pos and v.t>prev.t and v.t-prev.t<duration*0.36/C.Seconds
                and prev.pos:DistToSqr(v.pos)<256*256 then
                dist=dist+math.sqrt(prev.pos:DistToSqr(v.pos))
                v.first=prev.first
            else v.first=i end
            v.dist=dist
        end
        keys[i]=v; prev=v
    end
    return keys
end
local function smooth(t)
    t=math.Clamp(t,0,1)
    return t*t*(3-2*t)
end
local function drawSample(a,b,v,k,pos,opacity,hue)
    local g=getGhost(a)
    if not g then return end
    local sample=k<0.5 and b or v
    local cycle=sample.cycle
    if b.seq==v.seq then
        local delta=v.cycle-b.cycle
        if delta>0.5 then delta=delta-1 elseif delta< -0.5 then delta=delta+1 end
        cycle=(b.cycle+delta*k)%1
    end
    g:SetPos(pos); g:SetAngles(LerpAngle(k,b.ang,v.ang))
    if a.seq~=sample.seq then
        g:ResetSequence(sample.seq); g:SetPlaybackRate(0); a.seq=sample.seq
    end
    g:SetCycle(cycle)
    for i,param in ipairs(C.EchoParams) do
        if a.params[i] then g:SetPoseParameter(param[1],b[i]+(v[i]-b[i])*k) end
    end
    -- The same model draws several poses per render pass.
    g:InvalidateBoneCache(); g:SetupBones()
    local h=1+3*hue; local i=math.min(3,math.floor(h))
    local c,d=colors[i],colors[i+1]; local f=h-i
    render.SetColorModulation((c.r+(d.r-c.r)*f)/255,(c.g+(d.g-c.g)*f)/255,(c.b+(d.b-c.b)*f)/255)
    render.SetBlend(opacity); g:DrawModel()
end
local function echoes(a,time,alpha,eye)
    local keys=a.keys
    if not keys or #keys<2 or not IsValid(a.e) then return end
    if not a.own and (a.e:IsDormant() or a.e:GetNoDraw() or a.e:GetMaterial()=='NULL') then return end
    local i=a.cursor or 1
    while i<#keys and keys[i+1].t<=time do i=i+1 end
    a.cursor=i
    local current=keys[i]
    if not current.pos then return end
    local first=current.first
    local nextKey=keys[i+1]
    local distance=current.dist
    if nextKey and nextKey.first==first then
        distance=distance+(nextKey.dist-distance)*math.Clamp((time-current.t)/(nextKey.t-current.t),0,1)
        i=i+1
    end
    local n=fx.enhanced and 8 or 6
    local start=keys[first].dist
    if distance-start<1 then return end
    -- Sample each delayed instant separately. Clamp the arc length between
    -- neighbours to avoid a pile-up at a stop or holes during a sprint.
    local j,hi,wanted=i,i,distance
    for slot=1,n do
        local t=time-0.32*slot/n
        if t<=keys[first].t then break end
        while j>first+1 and keys[j-1].t>t do j=j-1 end
        local left,right=keys[j-1],keys[j]
        local d=left.dist+(right.dist-left.dist)*math.Clamp((t-left.t)/(right.t-left.t),0,1)
        local spacing=math.Clamp(wanted-d,3,32)
        wanted=wanted-spacing
        if wanted<=start then break end
        while hi>first+1 and keys[hi-1].dist>=wanted do hi=hi-1 end
        local b,v=keys[hi-1],keys[hi]
        if v.dist>b.dist then
            local k=(wanted-b.dist)/(v.dist-b.dist)
            local age=time-(b.t+(v.t-b.t)*k)
            local pos=LerpVector(k,b.pos,v.pos)
            local opacity=alpha*(0.46-0.38*(slot-1)/(n-1))
                *smooth((wanted-start)/spacing)*smooth((t-keys[first].t)/0.04)*smooth((0.46-age)/0.23)
            if a.own then
                -- Only the near-camera fade depends on view position.
                local dx,dy=pos.x-eye.x,pos.y-eye.y
                local dz=math.max(0,math.abs(pos.z+36-eye.z)-36)
                opacity=opacity*smooth((math.sqrt(dx*dx+dy*dy+dz*dz)-10)/20)
            end
            if opacity>0.006 then
                drawSample(a,b,v,k,pos,opacity,1-(slot-1)/(n-1))
            end
        end
    end
end
local function paintTrails(now,alpha)
    glint=glint or Material('sprites/light_glow02_add')
    render.SetMaterial(glint)
    local count=0
    -- Ragdolls have no reliable historical skeleton here. Use drifting
    -- glints for them and props instead of spawning an unposed player model.
    for _,a in ipairs(fx.entities) do
        if count>=48 then break end
        if a.count>1 and IsValid(a.e) and not a.e:IsDormant() and not a.e:GetNoDraw() then
            local latest=a.trail[a.head]
            for j=1,a.count-1,2 do
                local v=a.trail[(a.head-1-j)%8+1]
                local age=now-v.time
                if age>=0.38 or count>=48 then break end
                if v.center:DistToSqr(latest.center)>16 then
                    local col=colors[4-math.floor(j/2)]
                    local k=1-age/0.38
                    local size=11*k
                    local tint=fx.spark
                    tint.r,tint.g,tint.b,tint.a=col.r,col.g,col.b,math.floor(190*k*alpha)
                    render.DrawSprite(v.center+Vector(0,0,age*18),size,size*1.6,tint)
                    count=count+1
                end
            end
        end
    end
    ghostmat=ghostmat or Material('models/debug/debugwhite')
    render.MaterialOverride(ghostmat); render.SuppressEngineLighting(true)
    local eye=EyePos()
    for _,a in ipairs(fx.entities) do
        if a.keys then echoes(a,now-fx.start,alpha,eye) end
    end
end
local function drawTrails(depth,sky,sky3d)
    if depth or sky or sky3d or not fx then return end
    local now=RealTime(); local alpha=strength(now)
    if alpha<=0 then return end
    local ok,err=pcall(paintTrails,now,alpha)
    render.MaterialOverride(nil); render.SuppressEngineLighting(false); render.SetBlend(1); render.SetColorModulation(1,1,1)
    if not ok then stopFX(); ErrorNoHalt('[BZR MANDOM FX] '..tostring(err)..'\n') end
end
net.Receive('bz_mandom_fx',function()
    stopFX(); net.ReadVector()
    local duration,n=net.ReadFloat(),net.ReadUInt(8)
    local now=RealTime(); local rich=enhanced:GetBool()
    local list={}; local me=LocalPlayer(); local eye=EyePos()
    for i=1,n do
        local e=net.ReadEntity()
        if IsValid(e) and not e:IsPlayer() then
            list[#list+1]={e=e,actor=false,distance=e:GetPos():DistToSqr(eye),head=0,count=0,trail={}}
        end
    end
    for i=1,net.ReadUInt(3) do
        local e=net.ReadEntity()
        local keys=readTrack(duration)
        if IsValid(e) and e:IsPlayer() and (rich or i<=2) then
            list[#list+1]={e=e,actor=true,keys=keys,own=e==me,distance=e==me and -1 or i,head=0,count=0,trail={}}
        end
    end
    if duration<=0 then return end
    table.sort(list,function(a,b)
        if a.actor~=b.actor then return a.actor end
        return a.distance<b.distance
    end)
    for i=#list,(rich and 48 or 24)+1,-1 do list[i]=nil end
    fx={start=now,ends=now+duration,duration=duration,finish=now+duration+0.18,next=0,
        mark={{},{},{},{}},entities=list,enhanced=rich,models=0,limit=rich and 4 or 2,group={},spark=Color(255,255,255),tint=Color(255,255,255),
        grade={['$pp_colour_addg']=0,['$pp_colour_mulg']=0}}
    hook.Add('Think',fxID,effectThink); hook.Add('RenderScreenspaceEffects',fxID,screenEffect)
    if rich then
        hook.Add('PreDrawHalos',fxID,halos)
        hook.Add('HUDPaintBackground',fxID,clockEdges)
    end
    hook.Add('PostDrawTranslucentRenderables',fxID,drawTrails)
    hook.Add('PostCleanupMap',fxID,function() stopCamera(); stopFX() end)
end)
net.Receive('bz_mandom_fx_end',function() stopCamera(); stopFX() end)
-- Reset the same predicted weapon state that the native hgwep shoot receiver uses.
-- In multiplayer the local owner is NOT replayed by hgwep shoot, so a stale
-- client chamber/reload timer can leave visible shots silent while the server fires.
local function applyWeapon(s)
    local w=Entity(s.index)
    if not IsValid(w) or not w:IsWeapon() or w:GetClass()~=s.class or type(w.Primary)~='table' then return false end
    if IsValid(s.owner) and w:GetOwner()~=s.owner then return false end
    local had=w.reload; w.reload=nil
    w:SetClip1(s.clip); w:SetClip2(s.clip2)
    if w.SetNWInt then w:SetNWInt('Clip1',s.clip) end
    if s.chamber==0 then w.drawBullet=nil else w.drawBullet=s.chamber==2 end
    w.Primary.Next=s.next; w.Primary.NextFire=s.nextFire; w.Primary.Automatic=s.auto
    w:SetNextPrimaryFire(s.next1); w:SetNextSecondaryFire(s.next2)
    w.deploy=s.deploy>CurTime() and s.deploy or nil; w.holster=s.holster>CurTime() and s.holster or nil
    if w.SetDeploy then w:SetDeploy(w.deploy or 0) end
    if w.SetHolster then w:SetHolster(w.holster or 0) end
    if w.SetLastShootTime then w:SetLastShootTime(s.lastShoot) end
    w.LastReload=s.last; w.StaminaReloadTime=s.duration; w.StaminaReloadMul=s.mul
    w.ReloadNext=s.reloadNext>CurTime() and s.reloadNext or nil
    w.FakeEventPlayed=nil; w.FakeSoundPlayed=nil; w.countevent=nil
    w.SprayI=0; w.shot=0; w.shot2=0; w.shooanim=0; w.lastShoot=0
    w.dwr_reverbDisable=nil; w.checkingammo=nil
    if s.on and s.duration>0 and s.last+s.duration>CurTime() and IsValid(w:GetOwner()) then
        -- Native Reload initializes fake model and reload animation, not ammunition on client.
        if w.Reload then local ok,err=pcall(w.Reload,w,s.last); if not ok then ErrorNoHalt('[BZR MANDOM weapon] '..tostring(err)..'\n') end end
        w.reload=s.last+s.duration; w.dwr_reverbDisable=true
    elseif had and w.PlayAnim and IsValid(w:GetOwner()) then pcall(w.PlayAnim,w,'idle',1,not w.NoIdleLoop) end
    return true
end
local function syncPending()
    for i,s in pairs(pendingWeapons) do
        if RealTime()>s.untilTime or applyWeapon(s) then pendingWeapons[i]=nil end
    end
    if not next(pendingWeapons) then hook.Remove('Think',ID..'.WeaponSync') end
end
net.Receive('bz_mandom_weapon',function()
    local s={index=net.ReadUInt(16),class=net.ReadString(),owner=net.ReadEntity(),clip=net.ReadInt(16),clip2=net.ReadInt(16),chamber=net.ReadUInt(2),
        next=net.ReadFloat(),nextFire=net.ReadFloat(),auto=net.ReadBool(),next1=net.ReadFloat(),next2=net.ReadFloat(),
        deploy=net.ReadFloat(),holster=net.ReadFloat(),on=net.ReadBool(),last=net.ReadFloat(),duration=net.ReadFloat(),mul=net.ReadFloat(),
        reloadNext=net.ReadFloat(),lastShoot=net.ReadFloat(),untilTime=RealTime()+1}
    pendingWeapons[s.index]=nil
    if not applyWeapon(s) then pendingWeapons[s.index]=s; hook.Add('Think',ID..'.WeaponSync',syncPending) end
end)
