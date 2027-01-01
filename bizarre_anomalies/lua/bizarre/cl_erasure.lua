local E,C=BZ.Erasure,BZ.ErasureConfig
local ID='BZ.Erasure.Client'
local active,finishAt,finishRole,instantCut
local mat,fieldMat,ghostMat,cutMat,grade
local preview
local CUT_FPS=48000/1001
local CUT=20/CUT_FPS
local function startAmbient(s)
    if not sound or not sound.PlayFile then return end
    sound.PlayFile('sound/bizarre_anomalies/erasure/ambient.wav','noplay',function(ch)
        if not IsValid(ch) then return end
        if active~=s or CurTime()>=s.ends then ch:Stop(); return end
        s.ambient=ch
        ch:SetVolume(0.65)
        if ch.SetTime then ch:SetTime(math.max(0,CurTime()-s.received)) end
        ch:Play()
    end)
end
local function drawCut(age,w,h)
    if age<0 or age>=CUT then return end
    cutMat=cutMat or Material('bizarre_anomalies/erasure_cut.png','smooth')
    if cutMat:IsError() then return end
    local i=math.min(19,math.floor(age*CUT_FPS))
    local x,y=(i%4)*512+2,math.floor(i/4)*288+2
    surface.SetMaterial(cutMat); surface.SetDrawColor(255,255,255,255)
    surface.DrawTexturedRectUV(0,0,w,h,(x+0.5)/2048,(y+0.5)/2048,(x+507.5)/2048,(y+283.5)/2048)
end
local fonts={}
local function removeGhosts(s)
    if not s then return end
    for _,v in ipairs(s.targets or {}) do if IsValid(v.ghost) then v.ghost:Remove() end end
end
local function unbind()
    for _,h in ipairs({'RenderScreenspaceEffects','HUDPaint','PostDrawTranslucentRenderables','Think','ModifyTinnitusFactor',
        'PlayerBindPress','OnSpawnMenuOpen','OnContextMenuOpen','PostCleanupMap'}) do hook.Remove(h,ID) end
end
local function stop(withEffect)
    local s=active
    if not s then return end
    if IsValid(s.ambient) then s.ambient:Stop() end
    removeGhosts(s); active=nil
    if E.KCStop then E.KCStop() end
    hook.Remove('ModifyTinnitusFactor',ID)
    hook.Remove('HUDPaintBackground',ID)
    hook.Remove('PlayerBindPress',ID); hook.Remove('OnSpawnMenuOpen',ID); hook.Remove('OnContextMenuOpen',ID)
    hook.Remove('PostDrawTranslucentRenderables',ID)
    if withEffect then
        instantCut=false
        finishAt=CurTime(); finishRole=s.role
        surface.PlaySound('bizarre_anomalies/erasure/end.wav')
    else finishAt=nil; unbind() end
end
local function effectStrength()
    if active then
        local age=math.max(0,CurTime()-active.received)
        return math.min(1,age*10),active.role,0
    elseif finishAt then
        local t=math.max(0,CurTime()-finishAt)
        return math.max(0,1-t/CUT),finishRole,t
    end
    return 0,0,0
end
local function screen()
    local f,role=effectStrength()
    if f<=0 or role~=1 or instantCut then return end
    if active and E.KCIsVoid and E.KCIsVoid() then E.KCGrade(); return end
    local breath=active and (0.5+0.5*math.sin((CurTime()-active.received)*4.2)) or 0
    grade=grade or {['$pp_colour_addg']=0,['$pp_colour_addb']=0,
        ['$pp_colour_mulg']=0,['$pp_colour_mulb']=0}
    grade['$pp_colour_addr']=(0.045+breath*0.015)*f
    grade['$pp_colour_brightness']=-0.026*f
    grade['$pp_colour_contrast']=1+0.23*f
    grade['$pp_colour_colour']=1-0.64*f
    grade['$pp_colour_mulr']=0.10*f
    DrawColorModify(grade)
    if active and E.KCCapture then E.KCCapture() end
    -- Preserve the full scene geometry. No pinch, blur or camera distortion.
end
local function drawHUD()
    local f,role=effectStrength()
    if f<=0 or role~=1 then return end
    local w,h=ScrW(),ScrH()
    if instantCut then drawCut(CurTime()-finishAt,w,h); return end
    mat=mat or Material('bizarre_anomalies/erasure_vignette.png','smooth')
    surface.SetMaterial(mat); surface.SetDrawColor(85,7,23,math.floor(f*155))
    surface.DrawTexturedRect(0,0,w,h)
    local age=active and CurTime()-active.received or CurTime()-finishAt
    -- Restrained red fractured-space border; the central area is transparent.
    if not active or not E.KCIsVoid or not E.KCIsVoid() then
        fieldMat=fieldMat or Material('bizarre_anomalies/erasure_field.png','smooth')
        if not fieldMat:IsError() then
            surface.SetMaterial(fieldMat); surface.SetDrawColor(255,255,255,math.floor(f*(142+35*math.sin(age*5.7))))
            surface.DrawTexturedRect(0,0,w,h)
        end
    end
    if not active then drawCut(age,w,h); return end
    if E.DrawWeaponHUD then E.DrawWeaponHUD(nil,true) end
end
local function ghost(v)
    if IsValid(v.ghost) then return v.ghost end
    if v.failed or not v.model or v.model=='' then return end
    local g=ClientsideModel(v.model,RENDERGROUP_TRANSLUCENT)
    if not IsValid(g) then v.failed=true; return end
    v.ghost=g; g:SetNoDraw(true); g:SetPos(v.pos); g:SetAngles(v.ang); g:SetSkin(v.skin)
    for i,b in ipairs(v.groups) do g:SetBodygroup(i-1,b) end
    g:ResetSequence(v.seq); g:SetCycle(v.cycle); g:SetPlaybackRate(0)
    return g
end
local function drawGhosts(depth,sky,sky3d)
    if depth or sky or sky3d or not active or active.role~=1 then return end
    ghostMat=ghostMat or Material('models/debug/debugwhite')
    local f=math.min(1,(CurTime()-active.received)*9)
    for _,v in ipairs(active.targets) do
        local g=(not E.KCGhostVisible or E.KCGhostVisible(v)) and ghost(v)
        if IsValid(g) then
            g:SetCycle(v.cycle); g:SetupBones()
            render.MaterialOverride(ghostMat); render.SetBlend(0.39*f)
            render.SetColorModulation(0.96,0.12,0.23)
            g:DrawModel()
            render.SetColorModulation(1,1,1); render.SetBlend(1); render.MaterialOverride(nil)
        end
    end
    -- Preserve the silhouettes in both the live floor and the contour input.
    if E.KCDetails then E.KCDetails() end
end
local function bind()
    if not instantCut then hook.Add('RenderScreenspaceEffects',ID,screen) end
    hook.Add('HUDPaint',ID,drawHUD)
    if active and E.KCCapture then
        hook.Add('HUDPaintBackground',ID,function()
            if not active then return end
            if not E.KCIsVoid() then E.KCCapture() end
            E.KCDrawHUD()
        end)
    end
    hook.Add('Think',ID,function()
        local p=LocalPlayer()
        if active and (not IsValid(p) or not p:Alive()) then stop(false)
        elseif active and CurTime()>active.fallback then stop(true)
        elseif not active and finishAt and CurTime()-finishAt>=CUT then finishAt=nil; unbind() end
    end)
    hook.Add('PostCleanupMap',ID,function() stop(false); finishAt=nil; unbind() end)
    if active and active.role==1 then
        hook.Add('PostDrawTranslucentRenderables',ID,drawGhosts)
        -- Z-City itself drives soundfade from this event every frame. No
        -- permanent DSP override or global server audio changes.
        hook.Add('ModifyTinnitusFactor',ID,function(value) return math.max(0,38-(value or 0)) end)
        hook.Add('PlayerBindPress',ID,function(p,b)
            b=string.lower(b)
            if string.find(b,'slot',1,true) or string.find(b,'invnext',1,true) or string.find(b,'invprev',1,true)
                or string.find(b,'lastinv',1,true) or string.find(b,'+menu',1,true) or b=='fake' or b=='drop' then return true end
        end)
        hook.Add('OnSpawnMenuOpen',ID,function() return false end)
        hook.Add('OnContextMenuOpen',ID,function() return false end)
        if IsValid(g_SpawnMenu) then g_SpawnMenu:Close() end
        if IsValid(g_ContextMenu) then g_ContextMenu:Close() end
    end
end
net.Receive('bz_erasure_fx',function()
    local id,role=net.ReadUInt(32),net.ReadUInt(2)
    if role==0 then if active and active.id==id then stop(true) end; return end
    if role==3 then
        if E.ClearPreview then E.ClearPreview() end
        if active then stop(false) end
        finishAt=CurTime(); finishRole=1; instantCut=true
        surface.PlaySound('bizarre_anomalies/erasure/start.wav')
        bind(); return
    end
    if role~=1 then return end
    if E.ClearPreview then E.ClearPreview() end
    if active then stop(false) end
    finishAt=nil; instantCut=false
    local now=CurTime()
    active={id=id,role=role,received=now,fallback=now+C.Duration+1.5,targets={}}
    if role==1 then
        active.ends=net.ReadFloat(); active.fallback=math.max(now+0.1,active.ends+1.5)
        for i=1,net.ReadUInt(8) do
            local v={p=net.ReadEntity(),pos=net.ReadVector(),ang=net.ReadAngle(),model=net.ReadString(),
                skin=net.ReadUInt(8),seq=net.ReadUInt(16),cycle=net.ReadFloat(),groups={}}
            for j=1,net.ReadUInt(8) do v.groups[j]=net.ReadUInt(8) end
            active.targets[i]=v
        end
    end
    if role==1 then
        surface.PlaySound('bizarre_anomalies/erasure/start.wav')
        startAmbient(active)
        if E.KCStart then E.KCStart(active) end
    end
    bind()
end)
-- Local-only preview; no server position stream. Render only while held.
local PID=ID..'.Preview'
local ringMat,glowMat,pinMat
function E.ClearPreview(w)
    if not preview or (w and preview.weapon~=w) then return end
    preview=nil; hook.Remove('PostDrawTranslucentRenderables',PID)
end
local function drawPreview(depth,sky,sky3d)
    if depth or sky or sky3d or not preview then return end
    local p=LocalPlayer(); local v=preview
    if not IsValid(p) or not p:Alive() or not IsValid(v.weapon) or p:GetActiveWeapon()~=v.weapon
        or not p:KeyDown(IN_ATTACK2) or active or E.IsActive(p) or p:GetNWFloat('BZ.Erasure.SkipReady',0)>CurTime() or not E.CanTravel(p) then E.ClearPreview(); return end
    if not v.target then return end
    ringMat=ringMat or Material('bizarre_anomalies/erasure_marker.png','smooth')
    glowMat=glowMat or Material('sprites/light_glow02_add')
    -- Never interpolate through a wall after a flick. Pulse the ring in place.
    local pos=v.target+Vector(0,0,1.8)
    local core=v.target+Vector(0,0,2)
    local pulse=0.85+0.15*math.sin(RealTime()*5)
    render.SetMaterial(ringMat)
    render.DrawQuadEasy(pos,Vector(0,0,1),44,44,Color(255,73,111,math.floor(240*pulse)),0)
    render.SetMaterial(glowMat)
    render.DrawSprite(core+Vector(0,0,4),18,18,Color(255,88,125,math.floor(155*pulse)))
    -- At a nearby wall the ground can be below the viewport. Keep a slim
    -- depth-tested marker at the very same XY without moving the reticle.
    local range=v.target:DistToSqr(p:GetPos())
    if range>16 and range<112^2 and v.aim.z> -0.35 then
        local height=math.Clamp(p:EyePos().z-core.z-math.sqrt(range)*0.28,5,62)
        pinMat=pinMat or Material('sprites/laserbeam')
        render.SetMaterial(pinMat)
        render.DrawBeam(core,core+Vector(0,0,height),1.25,0,1,Color(255,73,111,135*pulse))
    end
end
function E.PreviewThink(w)
    local p=LocalPlayer()
    if not IsValid(w) or not IsValid(p) or not p:Alive() or w:GetOwner()~=p or p:GetActiveWeapon()~=w
        or not p:KeyDown(IN_ATTACK2) or active or E.IsActive(p) or p:GetNWFloat('BZ.Erasure.SkipReady',0)>CurTime() or not E.CanTravel(p) then E.ClearPreview(w); return end
    local now=CurTime()
    if not preview or preview.weapon~=w then
        E.ClearPreview(); preview={weapon=w,started=now}; return
    end
    local v=preview
    if now-v.started<C.HoldDelay or v.tick==now then return end
    v.tick=now
    local pos,aim,dist=p:GetPos(),p:EyeAngles():Forward(),E.SkipBudget(p,true)
    local duck=p:Crouching()
    if not v.target or pos:DistToSqr(v.origin)>0.01 or aim:DistToSqr(v.aim)>1e-8
        or math.abs(dist-v.dist)>0.1 or duck~=v.duck or now>=v.refresh then
        local first=not v.target
        v.origin,v.aim,v.dist,v.duck,v.refresh=pos,aim,dist,duck,now+0.10
        v.target=E.AimedRoute(p)
        if first then hook.Add('PostDrawTranslucentRenderables',PID,drawPreview) end
    end
end
-- Two independent cooldowns flanking a six-second clock. Cache the static
-- vector geometry at screen size, including the clock graduations.
local dial
local function layout(sw,sh)
    local scale=math.Clamp(math.min(sw/1500,sh/940),0.72,1.55)
    local x,y=math.floor(sw/2),math.floor(sh-86*scale)
    local function point(dx,dy) return {x=x+dx*scale,y=y+dy*scale} end
    local function polar(a,r) return point(math.sin(a)*r,-math.cos(a)*r) end
    local function circle(r)
        local pts={}
        for i=0,63 do pts[i+1]=polar(i*math.pi/32,r) end
        return pts
    end
    local function rect(l,t,r,b)
        return {point(l,t),point(r,t),point(r,b),point(l,b)}
    end
    local function face(name,size,weight)
        local px=math.floor(scale*size+0.5)
        local id='BZ.Erase.'..name..px
        if not fonts[id] then
            surface.CreateFont(id,{font='Roboto',size=px,weight=weight,extended=true,antialias=true})
            fonts[id]=true
        end
        return id
    end
    local d={sw=sw,sh=sh,scale=scale,cx=x,cy=y,point=point,polar=polar,
        rim=circle(42),body=circle(40),core=circle(31),ticks={},
        title=face('Title',18,850),key=face('Key',14,800),clock=face('Clock',28,900)}
    for i=0,59 do
        local a=i*math.pi/30
        local w=i%10==0 and 0.041 or 0.029
        d.ticks[i+1]={polar(a-w,39),polar(a+w,39),polar(a+w, i%10==0 and 31 or 34),polar(a-w,i%10==0 and 31 or 34)}
    end
    for side=-1,1,2 do
        local l,r=side<0 and -227 or 0,side<0 and 0 or 227
        local wing={base=rect(l,-28,r,28),track=rect(l,-28,r,-26),fill=rect(l,-28,r,-26)}
        -- Mirrored triangular tips, with the same clockwise winding.
        local tip=side*227
        wing.tip={point(tip,-28*side),point(side*251,0),point(tip,28*side)}
        wing.key=point(193*side,-10); wing.name=point(112*side,-10)
        wing.value=point(137*side,11)
        wing.gem={point(229*side,-5),point(229*side+4,0),point(229*side,5),point(229*side-4,0)}
        d[side]=wing
    end
    d.sand={point(-12,-14),point(12,-14),point(0,0)}
    d.glass={point(0,0),point(12,14),point(-12,14)}
    d.top=rect(-15,-18,15,-16); d.bottom=rect(-15,16,15,18)
    return d
end
local ink,wine,rose,ivory,gold,ash,dim
local function poly(points,c)
    surface.SetDrawColor(c)
    surface.DrawPoly(points)
end
local function label(str,face,at,c)
    draw.SimpleText(str,face,at.x,at.y,c,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
end
local function seconds(t) return string.format(BZ.L('erasure.seconds'),math.ceil(t*10-1e-6)/10) end
local function wing(d,side,name,status,f,colour)
    local w=d[side]
    poly(w.base,ink); poly(w.tip,ink); poly(w.gem,colour)
    poly(w.track,wine)
    local edge=d.cx+side*(38+189*math.Clamp(f,0,1))*d.scale
    local i=side<0 and 1 or 2
    w.fill[i].x=edge; w.fill[5-i].x=edge
    poly(w.fill,colour)
    label(side<0 and BZ.L('erasure.lmb') or BZ.L('erasure.rmb'),d.key,w.key,colour)
    BZ.DrawLabel(110*d.scale,name,d.title,w.name.x,w.name.y,ivory,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    BZ.DrawLabel(173*d.scale,status,d.key,w.value.x,w.value.y,colour,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
end
function E.DrawWeaponHUD(w,fromGlobal)
    if active and not fromGlobal then return end
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then return end
    local sw,sh=ScrW(),ScrH()
    if not dial or dial.sw~=sw or dial.sh~=sh then
        dial=layout(sw,sh)
        ink=Color(17,9,24,237); wine=Color(80,29,55); rose=Color(255,87,121)
        ivory=Color(255,244,232); gold=Color(255,206,142); ash=Color(213,183,199); dim=Color(70,49,70)
    end
    local d,now=dial,CurTime()
    local left=math.max(0,p:GetNWFloat('BZ.Erasure.Ready',0)-now)
    local right=math.max(0,p:GetNWFloat('BZ.Erasure.SkipReady',0)-now)
    local t=active and math.Clamp(active.ends-now,0,C.Duration)
    local aiming=preview and not active
    local fraction=t and t/C.Duration or 1-left/C.Cooldown
    local locked=t and t>C.Duration-C.Early
    draw.NoTexture()
    wing(d,-1,BZ.L('erasure.erase'),t and (locked and BZ.L('erasure.erasing') or BZ.L('erasure.finish')) or
        left>0 and seconds(left) or aiming and BZ.L('erasure.busy') or BZ.L('erasure.ready'),fraction,
        t and rose or (left>0 or aiming) and ash or gold)
    wing(d,1,BZ.L('erasure.skip',C.SkipSeconds),right>0 and seconds(right) or t and BZ.L('erasure.busy') or
        aiming and (preview.target and BZ.L('erasure.release') or BZ.L('erasure.aim')) or BZ.L('erasure.available',C.SkipCooldown),1-right/C.SkipCooldown,
        (right>0 or t) and ash or aiming and rose or gold)
    poly(d.rim,t and rose or gold); poly(d.body,ink); poly(d.core,wine)
    for i,mark in ipairs(d.ticks) do
        poly(mark,i-1<fraction*60 and (i%10==1 and ivory or rose) or dim)
    end
    if t then
        label(string.format('%.1f',math.ceil(t*10-1e-6)/10),d.clock,d.point(0,0),t<=1 and gold or ivory)
    else
        poly(d.top,gold); poly(d.bottom,gold); poly(d.sand,ivory); poly(d.glass,rose)
    end
end

-- Observer-side prediction: explicit presence messages are not timers or target
-- FX. Native material NULL is still the authoritative visibility fallback.
local hidden={}
local VID=ID..'.Visibility'
local oldRender,renderBridge,oldBones,boneBridge,oldEye,eyeBridge
local function clearHidden(p)
    local s=hidden[p]; if not s then return end
    hidden[p]=nil
    if IsValid(p) then
        p:SetCustomCollisionCheck(s.custom); p:CollisionRulesChanged()
        if p.DrawShadow then p:DrawShadow(true) end
    end
end
-- VANISH shares the three visual integration points, never the erasure
-- collision, footstep or bullet filters. Either effect can finish first.
local masks={}
local function concealed(p)
    for _,test in pairs(masks) do if test(p) then return true end end
end
local function restoreRender()
    if hg and hg.renderOverride==renderBridge then hg.renderOverride=oldRender end
    if DrawPlayerRagdoll==boneBridge then DrawPlayerRagdoll=oldBones end
    if hg and hg.eyeTrace==eyeBridge then hg.eyeTrace=oldEye end
    oldRender,renderBridge,oldBones,boneBridge,oldEye,eyeBridge=nil,nil,nil,nil,nil,nil
end
local function unbindHidden()
    BZ.Conceal(VID)
    for _,h in ipairs({'PrePlayerDraw','ShouldCollide','EntityFireBullets','PlayerFootstep','Think','PostCleanupMap'}) do hook.Remove(h,VID) end
end
local function isHidden(p)
    return IsValid(p) and (hidden[p]~=nil or E.IsActive(p))
end
local function ownerOf(e) return BZ.PlayerOfBody(e) end
function BZ.Conceal(key,test)
    local first=not next(masks)
    masks[key]=test
    if not next(masks) then restoreRender(); return end
    if not first then return end
    -- Some Z-City clients draw armor and weapons from a bone callback before
    -- the regular RenderOverride. Guard that native path as well, but retain
    -- local bone calculations required by first-person camera.
    if hg and isfunction(hg.renderOverride) then
        local old=hg.renderOverride; oldRender=old
        renderBridge=function(p,ent,...)
            if concealed(p) then return end
            return old(p,ent,...)
        end
        hg.renderOverride=renderBridge
    end
    if isfunction(DrawPlayerRagdoll) then
        local old=DrawPlayerRagdoll; oldBones=old
        boneBridge=function(ent,p,...)
            if p~=LocalPlayer() and concealed(p) then return end
            return old(ent,p,...)
        end
        DrawPlayerRagdoll=boneBridge
    end
    -- Native Identifier and contextual HUD use hg.eyeTrace, not HUDDrawTargetID.
    if hg and isfunction(hg.eyeTrace) then
        oldEye=hg.eyeTrace
        local old=oldEye
        eyeBridge=function(...)
            local tr,extra,head=old(...)
            if tr then
                local p=ownerOf(tr.Entity)
                if masks[VID] and isHidden(p) then return nil end
                -- Some Z-City SWEPs use .Entity without a nil check.
                -- Present an ordinary miss only for the local HUD pass.
                if BZ.Hitman and BZ.Hitman.hudPass and concealed(p) then
                    tr={Hit=false,Entity=NULL,Fraction=1,HitPos=tr.HitPos,StartPos=tr.StartPos,HitNormal=tr.HitNormal}
                end
            end
            return tr,extra,head
        end
        hg.eyeTrace=eyeBridge
    end
end
local function bindHidden()
    BZ.Conceal(VID,isHidden)
    hook.Add('PrePlayerDraw',VID,function(p) if isHidden(p) then return true end end,HOOK_HIGH or -1)
    hook.Add('PlayerFootstep',VID,function(p) if isHidden(p) then return true end end,HOOK_HIGH or -1)
    hook.Add('ShouldCollide',VID,function(a,b)
        local p,q=ownerOf(a),ownerOf(b)
        if IsValid(p) and IsValid(q) and (isHidden(p) or isHidden(q)) then return false end
    end)
    hook.Add('EntityFireBullets',VID,function(ent,data)
        local owner=ownerOf(data.Attacker) or ownerOf(ent)
        if not IsValid(owner) and IsValid(ent) and ent.GetOwner then owner=ownerOf(ent:GetOwner()) end
        if isHidden(owner) and (ent==owner or ent:IsWeapon()) then return false end
        local old=data.Filter or data.Attacker or owner or ent
        data.Filter=function(e)
            if isHidden(ownerOf(e)) then return false end
            if isfunction(old) then return old(e) end
            if istable(old) then for _,v in pairs(old) do if v==e then return false end end; return true end
            return e~=old
        end
    end,HOOK_HIGH or -1)
    hook.Add('Think',VID,function()
        local now=CurTime()
        for p,s in pairs(hidden) do
            -- Reliable explicit end, plus fail-safe if entity was removed.
            if not IsValid(p) or now>s.expires then clearHidden(p)
            elseif p.DrawShadow then p:DrawShadow(false) end
        end
        if not next(hidden) then unbindHidden() end
    end)
    hook.Add('PostCleanupMap',VID,function()
        for p in pairs(hidden) do clearHidden(p) end; unbindHidden()
    end)
end
net.Receive('bz_erasure_presence',function()
    local p,on=net.ReadEntity(),net.ReadBool()
    if not IsValid(p) then return end
    if not on then clearHidden(p); if not next(hidden) then unbindHidden() end; return end
    if not next(hidden) then bindHidden() end
    if not hidden[p] then
        hidden[p]={custom=p:GetCustomCollisionCheck(),expires=CurTime()+C.Duration+2}
        p:SetCustomCollisionCheck(true); p:CollisionRulesChanged()
        if p.DrawShadow then p:DrawShadow(false) end
    end
end)
