local C=BZ.EvadeConfig; local ID='BZ.Evade.Client'; local E=BZ.Evade
local key=CreateClientConVar('bz_evade_key_v2',tostring(KEY_LALT),true,false,BZ.L('settings.bz_evade_key_v2'),0,159)
local granted,down,inputKey=false,false,0
local ink=Color(19,10,32,225); local purple=Color(175,105,243); local gold=Color(255,219,125); local white=Color(255,245,229)
local fontScale
local function fonts()
    local s=math.Clamp(math.min(ScrW()/1280,ScrH()/1080),0.55,1.5)
    local n=math.floor(s*100); if fontScale~=n then
        fontScale=n
        surface.CreateFont(ID..'.Title',{font='Trebuchet MS',size=math.floor(26*s),weight=1000,italic=true})
        surface.CreateFont(ID..'.Small',{font='Roboto',size=math.floor(14*s),weight=750,extended=true})
    end
    return s
end
local function own()
    local p=LocalPlayer(); return granted and IsValid(p) and p:Alive() and p or nil
end
local function blocked()
    if gui.IsGameUIVisible() or gui.IsConsoleVisible() then return true end
    local z=hg and hg.chat
    if IsValid(z) and z.GetActive and z:GetActive() then return true end
    if chat and chat.IsChatOpen and chat.IsChatOpen() then return true end
    local f=vgui.GetKeyboardFocus()
    return IsValid(f) and f.GetCaretPos and f.GetText and f.SetText and (not f.IsEditable or f:IsEditable()) and (not f.IsVisible or f:IsVisible())
end
local function physical(k) return k>0 and input.IsKeyDown(k) or false end
local function syncKey()
    local k=key:GetInt(); if k~=inputKey then inputKey=k; down=physical(k) end; return k
end
local function request()
    if not own() or blocked() then return end
    net.Start('bz_evade_request'); net.SendToServer()
end
local function poll()
    local press=physical(syncKey()); if press and not down then down=true; request() elseif not press then down=false end
end
local bannerUntil=0
local ownPulseAt,ownPulseColor=0,gold
local cameraSide=1
local function sway(p,now)
    local t=(now-ownPulseAt)/0.19
    if ownPulseAt<=0 or t<0 or t>=1 or GetViewEntity()~=p then return 0 end
    local third=GetConVar('hg_thirdperson')
    if third and third:GetBool() then return 0 end
    local k=math.sin(t*math.pi)*(1-t)*1.72
    if IsAimingNoScope and IsAimingNoScope(p) then k=k*0.27 end
    return cameraSide*k
end
local function evadeCamera(p,angles,fov)
    if not granted or p~=LocalPlayer() or not p:Alive() or not angles then return end
    local f=sway(p,CurTime())
    if f==0 then return end
    -- Roll around the reticle. No yaw, pitch or input correction.
    angles.r=angles.r+1.85*f
    if type(fov)=='table' and type(fov[1])=='number' then fov[1]=fov[1]+1.65*math.abs(f) end
end
-- Narrow slipstream on the trailing edge, driven by the same pulse as the HUD.
local streak={{},{},{},{}}
local function slipstream(f,s,r,g,b)
    local w,h=ScrW(),ScrH()
    local dir=f>0 and 1 or -1
    local x=dir>0 and 0 or w
    draw.NoTexture()
    for i=1,5 do
        local y=h*(0.17+i*0.10)
        local dx=dir*w*(0.032+0.066*math.abs(f))*(1-math.abs(i-3)*0.15)
        local dy=(3-i)*s*9
        local width=(7-i)*s
        streak[1].x,streak[1].y=x,y-width
        streak[2].x,streak[2].y=x+dx,y+dy
        streak[3].x,streak[3].y=x+dx*0.68,y+dy*0.68+width*0.52
        streak[4].x,streak[4].y=x,y+width
        if dir<0 then streak[2],streak[4]=streak[4],streak[2] end
        surface.SetDrawColor(r,g,b,95*math.abs(f))
        surface.DrawPoly(streak)
        if dir<0 then streak[2],streak[4]=streak[4],streak[2] end
    end
end
local vignette
local trailPalette={{1,0.22,0.72},{0.40,0.85,1},{1,0.79,0.16},{0.70,0.34,1},{0.38,1,0.53}}
local function hud()
    local p=own(); if not p then return end
    local s=fonts(); local now=CurTime(); local phase=p:GetNWInt('BZ.Evade.Phase',0)
    local left=math.max(0,p:GetNWFloat('BZ.Evade.End',0)-now)
    local hits=p:GetNWInt('BZ.Evade.Hits',0)
    local mag=p:GetNWInt('BZ.Evade.Magazine',-1)
    local test=p:GetNWInt('BZ.Evade.Test',0)==1
    local ratio=test and phase==1 and 1 or phase==0 and 1 or phase==1 and left/C.Window or phase==2 and (mag>=0 and 1 or left/C.Gap) or 1-left/(hits>0 and C.SuccessCooldown or C.MissCooldown)
    ratio=math.Clamp(ratio,0,1)
    local lean=sway(p,now)
    local x,y=(24+lean*13)*s,ScrH()*0.62+math.abs(lean)*4*s; local w=235*s; local co=phase==3 and Color(140,120,167) or (phase==2 and gold or purple)
    surface.SetDrawColor(ink); draw.NoTexture(); surface.DrawPoly({{x=x+9*s,y=y},{x=x+w,y=y},{x=x+w-9*s,y=y+75*s},{x=x,y=y+75*s}})
    surface.SetDrawColor(co); surface.DrawRect(x+10*s,y,w-20*s,2*s)
    draw.SimpleText('STYLISH EVADE',ID..'.Title',x+12*s,y+8*s,white,TEXT_ALIGN_LEFT,TEXT_ALIGN_TOP)
    local label=test and phase==1 and BZ.L('evade.test') or phase==0 and ('['..string.upper(input.GetKeyName(inputKey) or 'ALT')..BZ.L('evade.armed')) or phase==1 and BZ.L('evade.window') or phase==2 and (mag>=0 and (BZ.L('evade.burst')..hits) or (BZ.L('evade.chain')..hits)) or BZ.L('evade.cd')
    BZ.DrawLabel((phase==0 or test and phase==1) and w-24*s or w-92*s,label,ID..'.Small',x+12*s,y+38*s,co,TEXT_ALIGN_LEFT,TEXT_ALIGN_TOP)
    if phase~=0 and not (test and phase==1) then draw.SimpleText((phase==2 and mag>=0 and tostring(mag)..BZ.L('evade.ammo') or string.format('%.1f',left)),ID..'.Small',x+w-12*s,y+38*s,white,TEXT_ALIGN_RIGHT,TEXT_ALIGN_TOP) end
    surface.SetDrawColor(54,36,72,255); surface.DrawRect(x+12*s,y+60*s,w-24*s,6*s)
    surface.SetDrawColor(co); surface.DrawRect(x+12*s,y+60*s,(w-24*s)*ratio,6*s)
    -- A soft all-edge vignette after each successful dodge. Keep the
    -- reticle and center completely clear, including during automatic fire.
    local age=now-ownPulseAt
    if ownPulseAt>0 and age>=0 and age<0.34 then
        local f=(1-age/0.34)^2
        vignette=vignette or Material('bizarre_anomalies/evade_vignette.png','smooth')
        local r,g,b=ownPulseColor.r or ownPulseColor[1] or 255,ownPulseColor.g or ownPulseColor[2] or 220,ownPulseColor.b or ownPulseColor[3] or 125
        if lean~=0 then slipstream(lean,s,r,g,b) end
        if not vignette:IsError() then
            surface.SetMaterial(vignette)
            surface.SetDrawColor(r,g,b,math.floor(115*f))
            surface.DrawTexturedRect(0,0,ScrW(),ScrH())
        end
    end
    if bannerUntil>now then
        local f=math.Clamp((bannerUntil-now)/0.25,0,1); local yy=ScrH()*0.28-12*s*(1-f)
        local xx=ScrW()*0.5+lean*s*9
        draw.SimpleText('STYLISH EVADE!',ID..'.Title',xx+2*s,yy+2*s,Color(20,8,36,230*f),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText('STYLISH EVADE!',ID..'.Title',xx,yy,Color(255,219,125,255*f),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText(BZ.L('evade.success'),ID..'.Small',xx,yy+22*s,Color(255,245,229,255*f),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end
end
local clearSounds
local function stopOwner()
    if granted then clearSounds(LocalPlayer()) end
    granted=false; down=false; bannerUntil=0; ownPulseAt=0
    timer.Remove(ID..'.Input')
    for _,name in ipairs({'PostCleanupMap','HUDPaint','PlayerButtonDown','PlayerButtonUp','StartCommand'}) do hook.Remove(name,ID) end
end
net.Receive('bz_evade_owner',function()
    local on=net.ReadBool(); stopOwner(); if not on then return end
    if util and util.PrecacheSound then util.PrecacheSound(C.SoundMono) end
    granted=true; inputKey=key:GetInt(); down=physical(inputKey)
    hook.Add('PostCleanupMap',ID,stopOwner)
    hook.Add('HUDPaint',ID,hud)
    hook.Add('PlayerButtonDown',ID,function(p,k)
        if p~=LocalPlayer() or k~=syncKey() or k<=0 or down or (IsFirstTimePredicted and not IsFirstTimePredicted()) then return end
        down=true; request()
    end)
    hook.Add('PlayerButtonUp',ID,function(p,k) if p==LocalPlayer() and k==inputKey then down=false end end)
    hook.Add('StartCommand',ID,function(p,cmd)
        if p~=own() then return end
        local phase=p:GetNWInt('BZ.Evade.Phase',0)
        if phase==1 and p:GetNWInt('BZ.Evade.Test',0)==1 then return end
        if (phase==1 or phase==2) and p:GetNWFloat('BZ.Evade.End',0)>CurTime() then cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2) end
    end)
    timer.Create(ID..'.Input',0.02,0,poll)
end)
-- Only the captured shooter receives this control state. Independent of the
-- owner HUD; explicit release + local expiry avoid stuck input on death.
local capture,capID=nil,ID..'.Capture'
local function endCapture()
    capture=nil
    for _,h in ipairs({'StartCommand','HG.InputMouseApply','HG_CalcView','PostHGCalcView','Think','HUDPaint','PostCleanupMap','PlayerBindPress','SpawnMenuOpen','ContextMenuOpen'}) do hook.Remove(h,capID) end
end
local function captureValid()
    local p=LocalPlayer()
    return capture and IsValid(p) and p:Alive() and IsValid(capture.target) and capture.target:Alive() and CurTime()<capture.untilAt
end
E.CaptureHUDVisible=captureValid
local function captureEye(p)
    local rag=BZ.Body(p)
    if rag~=p and IsValid(rag) and rag.GetAttachment and rag.LookupAttachment then
        local att=rag:GetAttachment(rag:LookupAttachment('eyes'))
        if att then return att.Pos end
    end
    return p:EyePos()
end
local function targetAngle(origin)
    local desired=(BZ.EvadeTrackedPoint(capture,capture.target,CurTime())-origin):Angle()
    local me=LocalPlayer()
    return BZ.EvadeSmoothAngle(capture,desired,me.EyeAngles and me:EyeAngles() or desired,CurTime())
end
net.Receive('bz_evade_capture',function()
    local on=net.ReadBool(); endCapture(); if not on then return end
    local target,untilAt=net.ReadEntity(),net.ReadFloat()
    if not IsValid(target) then return end
    capture={target=target,untilAt=untilAt}
    local function closeMenus()
        if IsValid(g_SpawnMenu) and g_SpawnMenu.Close then g_SpawnMenu:Close() end
        if IsValid(g_ContextMenu) and g_ContextMenu.Close then g_ContextMenu:Close() end
    end
    closeMenus()
    hook.Add('SpawnMenuOpen',capID,function() if captureValid() then return false end end,HOOK_HIGH or -1)
    hook.Add('ContextMenuOpen',capID,function() if captureValid() then return false end end,HOOK_HIGH or -1)
    hook.Add('PlayerBindPress',capID,function(p,bind)
        if p~=LocalPlayer() or not captureValid() then return end
        local b=string.lower(bind)
        if string.find(b,'+menu',1,true) or string.find(b,'invnext',1,true) or string.find(b,'invprev',1,true) or string.find(b,'lastinv',1,true) or string.match(b,'^slot%d') then return true end
    end,HOOK_HIGH or -1)
    hook.Add('StartCommand',capID,function(p,cmd)
        if p~=LocalPlayer() or not captureValid() then return end
        cmd:ClearButtons(); cmd:ClearMovement(); cmd:SetImpulse(0)
        if cmd.SetMouseX then cmd:SetMouseX(0); cmd:SetMouseY(0) end
        cmd:SetViewAngles(targetAngle(captureEye(p))); cmd:AddKey(IN_ATTACK2)
    end)
    hook.Add('HG.InputMouseApply',capID,function(tbl)
        if not captureValid() then return end
        tbl.x=0; tbl.y=0; tbl.angle=targetAngle(captureEye(LocalPlayer())); tbl.override_angle=true
    end)
    local function cameraAngles(origin,angles)
        local a=(BZ.EvadeTrackedPoint(capture,capture.target,CurTime())-origin):Angle()
        -- Camera smoothing is independent of the command angle and origin.
        capture.camera=LerpAngle(1-math.exp(-math.min(FrameTime(),0.05)*26),capture.camera or angles,a)
        angles.p=capture.camera.p; angles.y=capture.camera.y; angles.r=0
    end
    hook.Add('HG_CalcView',capID,function(p,origin,angles)
        if p~=LocalPlayer() or not captureValid() or BZ.Body(p)~=p then return end
        cameraAngles(origin,angles)
    end)
    -- cl_camera.lua returns hg.CalcViewFake before HG_CalcView for a
    -- living ragdoll. The actual ragdoll view exposes this post hook.
    hook.Add('PostHGCalcView',capID,function(p,view)
        if p~=LocalPlayer() or not captureValid() or BZ.Body(p)==p or not view or not view.origin or not view.angles then return end
        cameraAngles(view.origin,view.angles)
    end,HOOK_LOW or 1)
    hook.Add('Think',capID,function() if not captureValid() then endCapture(); return end
        if (IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible()) or (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()) then closeMenus() end
    end)
    hook.Add('PostCleanupMap',capID,endCapture)
    hook.Add('HUDPaint',capID,function()
        if not captureValid() then return end
        local sc=fonts(); local x,y=ScrW()*0.5,ScrH()*0.79
        draw.SimpleText('STYLISH EVADE',ID..'.Title',x+2*sc,y+2*sc,ink,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText('STYLISH EVADE',ID..'.Title',x,y,gold,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText(BZ.L('evade.fire'),ID..'.Small',x,y+26*sc,purple,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end)
end)
-- Temporary, per-actor visual state. No work before an actual dodge.
local effects={}; local saved={}; local ghostMat
local fxStats=setmetatable({},{__mode='k'}); local invalidPosePackets=0
local function noteFX(p,kind)
    local d=fxStats[p]
    if not d then d={}; fxStats[p]=d end
    d[kind]=(d[kind] or 0)+1; d.last=CurTime()
end
if concommand and concommand.Add then
    concommand.Add('bz_evade_fx_status',function()
        print('[BZR STYLE FX] local pose diagnostics; unresolved entities: '..invalidPosePackets)
        for p,d in pairs(fxStats) do
            if IsValid(p) then
                print(string.format('  %s packets=%d native=%d standard=%d trailFallback=%d drawBridge=%d rebuild=%d stale=%d active=%s last=%.2fs ago',
                    p:Nick(),d.packet or 0,d.native or 0,d.standard or 0,d.fallback or 0,d.drawBridge or 0,d.reapply or 0,d.stale or 0,
                    tostring(effects[p]~=nil),CurTime()-d.last))
            end
        end
    end)
end
local prefix='ValveBiped.Bip01_'
local boneNames={'Pelvis','Spine','Spine1','Spine2','Spine4','Neck1','Head1','L_UpperArm','L_Forearm','L_Hand','R_UpperArm','R_Forearm','R_Hand','L_Thigh','L_Calf','L_Foot','R_Thigh','R_Calf','R_Foot'}
local function copyMatrix(m) local out=Matrix(); out:Set(m); return out end
local function cache(p,s)
    local mdl=p:GetModel(); if s.model==mdl and s.bones then return s.bones end
    s.model=mdl; s.bones={}; s.children={}
    for _,name in ipairs(boneNames) do s.bones[name]=p:LookupBone(prefix..name) end
    local function children(b,list,depth)
        if depth>32 then return end
        for _,v in ipairs(p:GetChildBones(b) or {}) do list[#list+1]=v; children(v,list,depth+1) end
    end
    for _,b in pairs(s.bones) do if b and b>=0 then local list={b}; children(b,list,0); s.children[b]=list end end
    return s.bones
end
local function restore(p)
    local s=effects[p]; if s then s.liveMatrices=nil end
    local t=saved[p]; if not t then return end; saved[p]=nil
    if IsValid(p) then for i,m in pairs(t) do p:SetBoneMatrix(i,m) end end
end
-- Rotate the full descendant branch around the parent joint. Preserve the
-- skeleton's actual segment lengths and bone rolls; no hardcoded bone IDs.
local function aimSegment(p,s,from,to,want,weight,original)
    local i,j=s.bones[from],s.bones[to]; if not i or not j or not s.children[i] then return end
    local m,n=p:GetBoneMatrix(i),p:GetBoneMatrix(j); if not m or not n then return end
    local dir=n:GetTranslation()-m:GetTranslation(); if dir:LengthSqr()<0.01 or want:LengthSqr()<0.01 then return end
    dir:Normalize(); want:Normalize()
    local dot=math.Clamp(dir:Dot(want),-1,1); local axis=dir:Cross(want)
    if axis:LengthSqr()<0.00001 then
        if dot>0 then return end
        axis=dir:Cross(Vector(0,0,1)); if axis:LengthSqr()<0.00001 then axis=dir:Cross(Vector(0,1,0)) end
    end
    axis:Normalize()
    local rot=math.deg(math.acos(dot))*weight; if rot<0.05 then return end
    local inverse=m:GetInverse(); if not inverse then return end
    local moved=copyMatrix(m); local ang=m:GetAngles(); ang:RotateAroundAxis(axis,rot); moved:SetAngles(ang); moved:SetScale(m:GetScale())
    local delta=moved*inverse
    for _,b in ipairs(s.children[i]) do
        local old=p:GetBoneMatrix(b)
        if old then if not original[b] then original[b]=copyMatrix(old) end; p:SetBoneMatrix(b,delta*old) end
    end
end
local function smooth(t) t=math.Clamp(t,0,1); return t*t*(3-2*t) end
local function visualWeight(s,now)
    local age=now-s.at
    if s.moving then
        return Lerp(smooth(age/0.025),math.min(s.prevWeight or 0,0.58),0.58)*(1-smooth((age-0.032)/(C.RunLife-0.032)))
    end
    local hold=s.final and 0.22 or 0.075; local life=s.final and C.FinalLife or C.PoseLife
    return Lerp(smooth(age/0.032),s.prevWeight or 0,1)*(1-smooth((age-hold)/(life-hold)))
end
-- Interpolate the actual in-flight recipe, not just the previous endpoint.
-- This avoids snapping when automatic fire interrupts a transition.
local function mixRecipe(a,b,t)
    if not a then return b end
    local function mix3(x,y) return {Lerp(t,x[1],y[1]),Lerp(t,x[2],y[2]),Lerp(t,x[3],y[3])} end
    local r={lean=mix3(a.lean,b.lean),chest=mix3(a.chest,b.chest),travel=Lerp(t,a.travel,b.travel),head=mix3(a.head,b.head),turn=Lerp(t,a.turn,b.turn),drop=Lerp(t,a.drop,b.drop),shift=Lerp(t,a.shift,b.shift),support=t<0.5 and a.support or b.support,arms={}}
    if a.upper or b.upper then r.upper=mix3(a.upper or a.chest,b.upper or b.chest) end
    if a.neck or b.neck then r.neck=mix3(a.neck or a.head,b.neck or b.head) end
    for i=1,4 do r.arms[i]=mix3(a.arms[i],b.arms[i]) end
    return r
end
local function sourceRecipe(s,now)
    local base=BZ.EvadePoses[s.pose]
    local clip=BZ.EvadeMotion and BZ.EvadeMotion[s.pose]
    if not clip or s.moving then return base end
    -- Sample real MDL/ANI upper-body curves, compressed into 110 ms.
    -- No runtime animation mod needed; native arms and lower body remain.
    local keys=clip.keys
    local pos=math.Clamp((now-s.at)/0.11,0,1)*(#keys-1)
    local i=math.floor(pos)+1; local j=math.min(i+1,#keys)
    local sampled=mixRecipe(keys[i],keys[j],pos-math.floor(pos))
    if BZ.EvadeLegacyPoses() then return sampled end
    -- Keep native joint chains, but restore strong differences between
    -- backbend, duck, twist and side slip. Blend real motion with the
    -- distinct authored silhouette; no independent hand rotations.
    return mixRecipe(sampled,base,0.56)
end
local function recipeAt(s,now)
    return mixRecipe(s.prevRecipe,sourceRecipe(s,now),smooth((now-s.at)/C.Transition))
end
-- Let the last actual bullet finish its short reaction before the cosmetic
-- victory stance starts. No new timer and no change to server protection.
local function advanceFinal(s,now)
    if not s.pendingFinal or now<s.pendingFinal.at then return end
    local pending=s.pendingFinal; s.pendingFinal=nil
    s.prevRecipe=recipeAt(s,now); s.prevWeight=visualWeight(s,now)
    s.pose=pending.idx; s.from=pending.from; s.to=pending.to; s.at=now; s.final=true; s.chain=true
end
local function bonePos(p,i)
    local m=i and p:GetBoneMatrix(i); return m and m:GetTranslation() or nil
end
local function translateAll(p,offset,old)
    for i=0,math.min(p:GetBoneCount()-1,255) do
        local m=p:GetBoneMatrix(i)
        if m then
            if not old[i] then old[i]=copyMatrix(m) end
            local q=copyMatrix(m); q:SetTranslation(q:GetTranslation()+offset); p:SetBoneMatrix(i,q)
        end
    end
end
local function turnBranch(p,s,b,ang,old)
    local m=b and p:GetBoneMatrix(b); if not m or not s.children[b] or math.abs(ang)<0.05 then return end
    local inverse=m:GetInverse(); if not inverse then return end
    local q=copyMatrix(m); local a=m:GetAngles(); a:RotateAroundAxis(Vector(0,0,1),ang); q:SetAngles(a); q:SetScale(m:GetScale())
    local delta=q*inverse
    for _,i in ipairs(s.children[b]) do
        local prev=p:GetBoneMatrix(i)
        if prev then if not old[i] then old[i]=copyMatrix(prev) end; p:SetBoneMatrix(i,delta*prev) end
    end
end
-- Two-bone leg IK: solve the knee from segment lengths, then aim the two
-- branches to the planted ankle. No per-model fixed bone lengths or IDs.
local function solveLeg(p,s,side,target,forward,old)
    local thigh,calf,foot=side..'_Thigh',side..'_Calf',side..'_Foot'
    local b=s.bones; local h,k,f=bonePos(p,b[thigh]),bonePos(p,b[calf]),bonePos(p,b[foot])
    if not h or not k or not f or not target then return end
    local a,bb=(k-h):Length(),(f-k):Length(); if a<0.1 or bb<0.1 then return end
    local dir=target-h; local dist=dir:Length(); if dist<0.1 then return end
    dir:Normalize(); dist=math.Clamp(dist,math.abs(a-bb)+0.05,a+bb-0.05)
    local along=(a*a-bb*bb+dist*dist)/(2*dist)
    local bend=forward-dir*forward:Dot(dir)
    if bend:LengthSqr()<0.001 then bend=Vector(0,0,1)-dir*dir.z end
    if bend:LengthSqr()<0.001 then return end
    bend:Normalize()
    local knee=h+dir*along+bend*math.sqrt(math.max(0,a*a-along*along))
    aimSegment(p,s,thigh,calf,knee-h,1,old)
    local actual=bonePos(p,b[calf]); if not actual then return end
    aimSegment(p,s,calf,foot,h+dir*dist-actual,1,old)
    -- Restore native ankle orientation (including toe descendants), without
    -- undoing the solved position. This prevents a visibly curled foot.
    local i=b[foot]; local m=i and p:GetBoneMatrix(i); local native=i and old[i]
    if m and native and s.children[i] then
        local inv=m:GetInverse()
        if inv then
            local q=copyMatrix(m); q:SetAngles(native:GetAngles()); q:SetScale(m:GetScale()); local delta=q*inv
            for _,j in ipairs(s.children[i]) do
                local prev=p:GetBoneMatrix(j)
                if prev then if not old[j] then old[j]=copyMatrix(prev) end; p:SetBoneMatrix(j,delta*prev) end
            end
        end
    end
end
local function snapshot(p,s,now)
    local head=bonePos(p,s.bones.Head1); local hip=bonePos(p,s.bones.Pelvis)
    local hand=bonePos(p,s.bones.L_Hand); local other=bonePos(p,s.bones.R_Hand)
    local prev=s.trails and s.trails[1]
    local function moved(a,b) return a and b and a:DistToSqr(b)>1.2^2 end
    if prev and not (moved(head,prev.head) or moved(hip,prev.hip) or moved(hand,prev.hand) or moved(other,prev.other)) then return end
    local bones={}
    for i=0,math.min(p:GetBoneCount()-1,255) do
        local m=p:GetBoneMatrix(i); if m then bones[i]=copyMatrix(m) end
    end
    if not next(bones) then return end
    local list=s.trails or {}; s.trails=list
    s.colorSerial=(s.colorSerial or 0)+1
    table.insert(list,1,{bones=bones,origin=p:GetPos(),yaw=s.yaw,at=now,head=head,hip=hip,hand=hand,other=other,color=trailPalette[(s.colorSerial-1)%#trailPalette+1]})
    while #list>(s.chain and C.TrailCount or C.SingleTrails) do table.remove(list) end
end
local function pose(ent,p)
    local s=effects[p]; if not s or ent~=p or not p:Alive() then return end
    local now=CurTime(); advanceFinal(s,now)
    local moving=p.GetVelocity and p:GetVelocity():LengthSqr()>C.RunSpeed^2 or false
    s.moving=moving
    if moving then s.yaw=p:EyeAngles().y end
    local w=visualWeight(s,now)
    if w<=0.002 and (not moving or now-s.at>C.RunTrailLife) then return end
    local ownFirst=p==LocalPlayer() and GetViewEntity()==p and not (GetConVar('hg_thirdperson') and GetConVar('hg_thirdperson'):GetBool())
    if ownFirst then return end
    s.lastDraw=now
    restore(p)
    if s.model and s.model~=p:GetModel() then
        for _,g in pairs(s.ghosts or {}) do if IsValid(g) then g:Remove() end end
        s.ghosts={}; s.trails={}; s.feet=nil; s.footOrigin=nil; s.ghostFailed=false
    end
    local b=cache(p,s); if not b.Pelvis or not b.Spine or not b.Head1 then return end
    local recipe=recipeAt(s,now); if not recipe then return end
    local ang=Angle(0,s.yaw,0); local forward,left,up=ang:Forward(),-ang:Right(),ang:Up()
    local function v(t) return forward*t[1]+left*t[2]+up*t[3] end
    local old={}; saved[p]=old
    -- Preserve the native stance as the foot target. Reuse it across rapid
    -- shots when the actor stays still; reset when the player actually walks.
    local origin=p:GetPos()
    if moving then s.feet=nil; s.footOrigin=nil
    elseif not s.feet or not s.footOrigin or origin:DistToSqr(s.footOrigin)>4^2 or not p:IsOnGround() then
        s.feet={L=bonePos(p,b.L_Foot),R=bonePos(p,b.R_Foot)}; s.footOrigin=origin
    end
    if not s.trails or #s.trails==0 then snapshot(p,s,now); s.sampleAt=now+C.TrailStep end
    if p:IsOnGround() and not moving then
        translateAll(p,(left*recipe.shift*1.15+forward*recipe.travel-up*recipe.drop)*w,old)
    end
    -- Keep native arms and weapon grip. They follow the torso rigidly;
    -- never independently point shoulder/elbow/hand at arbitrary world axes.
    -- Sprinting keeps the pelvis and native leg cycle entirely untouched.
    if not moving then turnBranch(p,s,b.Pelvis,recipe.turn*w*0.30,old) end
    turnBranch(p,s,b.Spine,recipe.turn*w*0.45,old)
    aimSegment(p,s,'Spine','Spine1',v(recipe.lean),w*0.93,old)
    turnBranch(p,s,b.Spine1,recipe.turn*w*0.25,old)
    aimSegment(p,s,'Spine1','Spine2',v(recipe.chest),w*0.85,old)
    if not moving and recipe.upper then aimSegment(p,s,'Spine2','Spine4',v(recipe.upper),w*0.85,old) end
    if not moving and recipe.neck then aimSegment(p,s,'Spine4','Neck1',v(recipe.neck),w*0.65,old) end
    aimSegment(p,s,'Neck1','Head1',v(recipe.head),w*0.82,old)
    if p:IsOnGround() and not moving then
        -- Both feet aim at the actual floor stance; the support foot is solved
        -- first. At full weight the opposite ankle may be lifted slightly.
        local support=recipe.support; local free=support=='L' and 'R' or 'L'
        solveLeg(p,s,support,s.feet[support],forward,old)
        solveLeg(p,s,free,s.feet[free] and (s.feet[free]+up*(w*0.8)),forward,old)
    end
    if not moving and now-s.at<C.Slide and s.from:DistToSqr(s.to)>1 then
        local offset=LerpVector(smooth((now-s.at)/C.Slide),s.from,s.to)-origin
        if offset:LengthSqr()<16^2 then translateAll(p,offset,old) end
    end
    -- Sample only the actual rendered pose (world matrices), and only while
    -- moving through a transition. Never re-pose a ghost from the live actor.
    if now>=(s.sampleAt or 0) and now-s.at<(moving and C.RunTrailLife or s.final and C.FinalLife or C.PoseLife) then
        snapshot(p,s,now); s.sampleAt=now+C.TrailStep
    end
    -- Reapply the final pose if native DrawModel triggers a bone rebuild.
    -- Only touched bones, only between the matching pre/post draw hooks.
    if p.AddCallback and p.RemoveCallback then
        if s.boneCallback and p.GetCallbacks then
            local callbacks=p:GetCallbacks('BuildBonePositions')
            if not callbacks or not callbacks[s.boneCallback] then s.boneCallback=nil end
        end
        if not s.boneCallback then
            s.boneCallback=p:AddCallback('BuildBonePositions',function(ent)
                if effects[p]~=s or not s.liveMatrices or s.reapplying then return end
                s.reapplying=true
                for i,m in pairs(s.liveMatrices) do ent:SetBoneMatrix(i,copyMatrix(m)) end
                s.reapplying=false
                noteFX(p,'reapply')
            end)
        end
        s.liveMatrices={}
        for i in pairs(old) do local m=p:GetBoneMatrix(i); if m then s.liveMatrices[i]=copyMatrix(m) end end
    end
end
-- Z-City calls ent:DrawModel() inside hg.renderOverride. Some clients use
-- a renderer that skips the appearance hooks entirely. Wrap just this
-- actor's Lua method while an effect is live, not the global Entity meta.
local function bindActorDraw(p,s)
    if not p.DrawModel or s.drawWrapper then return end
    local original=p.DrawModel
    local fields=p.GetTable and p:GetTable()
    s.originalDrawField=fields and fields.DrawModel or (not fields and original or nil)
    s.originalDraw=original
    local wrapper
    wrapper=function(ent,...)
        if effects[p]~=s or s.inDraw or ent~=p or BZ.Body(p)~=p then return original(ent,...) end
        s.inDraw=true
        local ownPose=not saved[p]
        if ownPose then
            local ok,err=pcall(pose,p,p)
            if ok then noteFX(p,'drawBridge')
            else restore(p); noteFX(p,'drawError'); if ErrorNoHalt then ErrorNoHalt('[BZR EVADE] live pose: '..tostring(err)..'\\n') end end
        end
        local ok,ret=pcall(original,ent,...)
        if ownPose then restore(p) end
        s.inDraw=false
        if not ok then error(ret,0) end
        return ret
    end
    s.drawWrapper=wrapper; p.DrawModel=wrapper
end
local function unbindActorDraw(p,s)
    if not IsValid(p) then return end
    if s.boneCallback and p.RemoveCallback then p:RemoveCallback('BuildBonePositions',s.boneCallback) end
    if s.drawWrapper and p.DrawModel==s.drawWrapper then
        p.DrawModel=s.originalDrawField
    end
    s.boneCallback=nil; s.drawWrapper=nil; s.liveMatrices=nil
end
local function removeGhosts(s)
    for _,g in pairs(s.ghosts or {}) do if IsValid(g) then g:Remove() end end
    s.ghosts={}
end
local function ghostFor(p,s,i)
    s.ghosts=s.ghosts or {}; local g=s.ghosts[i]
    if IsValid(g) and g:GetModel()==p:GetModel() then return g end
    if IsValid(g) then g:Remove() end
    if s.ghostFailed then return end
    g=ClientsideModel(p:GetModel(),RENDERGROUP_TRANSLUCENT)
    if not IsValid(g) then s.ghostFailed=true; return end
    s.ghosts[i]=g; g:SetNoDraw(true); g:SetRenderMode(RENDERMODE_TRANSALPHA)
    g:SetSkin(p:GetSkin()); g:SetModelScale(p:GetModelScale(),0)
    for j=0,p:GetNumBodyGroups()-1 do g:SetBodygroup(j,p:GetBodygroup(j)) end
    g:AddCallback('BuildBonePositions',function(model)
        local snap=s.trails and s.trails[i]; if not snap then return end
        for j,m in pairs(snap.bones) do model:SetBoneMatrix(j,copyMatrix(m)) end
    end)
    return g
end
local function stopVisual(p)
    restore(p); local s=effects[p]; if s then unbindActorDraw(p,s); removeGhosts(s) end; effects[p]=nil
end
local function unhookVisual()
    for _,name in ipairs({'CoolPostDrawAppearance','PostDrawAppearance','PrePlayerDraw','PostPlayerDraw','PostDrawTranslucentRenderables','Think','PostCleanupMap','HG_CalcView','PostHGCalcView'}) do hook.Remove(name,ID..'.FX') end
end
local function sweep()
    local now=CurTime()
    for p,s in pairs(effects) do
        advanceFinal(s,now)
        if not IsValid(p) or not p:Alive() or now-s.at>=(s.final and C.FinalLife or C.PoseLife)+C.TrailLife then stopVisual(p) end
    end
    if not next(effects) then unhookVisual() end
end
local function clearVisual()
    local list={}; for p in pairs(effects) do list[#list+1]=p end; for _,p in ipairs(list) do stopVisual(p) end; unhookVisual()
end
local function drawWorld(depth,sky)
    if depth or sky then return end
    local now=CurTime(); local viewer=LocalPlayer(); if not IsValid(viewer) then return end
    ghostMat=ghostMat or Material('models/debug/debugwhite')
    for p,s in pairs(effects) do
        local ownFirst=IsValid(p) and p==LocalPlayer() and GetViewEntity()==p and not (GetConVar('hg_thirdperson') and GetConVar('hg_thirdperson'):GetBool())
        if IsValid(p) and not p:IsDormant() and not ownFirst and viewer:GetPos():DistToSqr(s.to)<2200^2 then
            -- A client with a different RenderOverride can bypass the
            -- Z-City appearance hooks. Still sample visible trails in the
            -- world pass, without drawing a second opaque player.
            if BZ.Body(p)==p and p.SetupBones and now-(s.lastDraw or -100)>0.065 then
                noteFX(p,'fallback'); p:SetupBones(); pose(p,p); restore(p)
            end
        end
        if IsValid(p) and s.model==p:GetModel() and not p:IsDormant() and not ownFirst and viewer:GetPos():DistToSqr(s.to)<2200^2 then
            -- Oldest first, no beams, no glow sprite, no IgnoreZ. Each slot
            -- has a distinct immutable snapshot of all rendered bones.
            for i=#(s.trails or {}),1,-1 do
                local snap=s.trails[i]; local age=now-snap.at
                if age>=0.02 and age<C.TrailLife then
                    local g=ghostFor(p,s,i)
                    if IsValid(g) then
                        g:SetPos(snap.origin); g:SetAngles(Angle(0,snap.yaw,0)); g:InvalidateBoneCache(); g:SetupBones()
                        -- Independent, saturated JoJo palette for each frozen
                        -- snapshot. Preserve depth and model lighting/volume.
                        local fade=1-smooth(age/C.TrailLife)
                        local co=snap.color or trailPalette[1]
                        local light=0.76+0.24*fade
                        render.MaterialOverride(ghostMat)
                        render.SetBlend(C.TrailAlpha*fade*(s.chain and 0.86 or 1))
                        render.SetColorModulation(co[1]*light,co[2]*light,co[3]*light)
                        g:DrawModel()
                        -- A restrained luminous overlay makes the color readable
                        -- even in dark Z-City rooms, while the lit pass supplies volume.
                        render.SuppressEngineLighting(true)
                        render.SetBlend(0.16*fade)
                        render.SetColorModulation(co[1],co[2],co[3])
                        g:DrawModel()
                        render.SetColorModulation(1,1,1); render.SetBlend(1); render.SuppressEngineLighting(false); render.MaterialOverride(nil)
                    end
                end
            end
        end
    end
end
local function bindVisual()
    hook.Add('HG_CalcView',ID..'.FX',function(p,origin,angles,fov)
        if BZ.Body(p)==p then evadeCamera(p,angles,fov) end
    end,HOOK_LOW or 1)
    hook.Add('PostHGCalcView',ID..'.FX',function(p,view)
        if BZ.Body(p)~=p and view then evadeCamera(p,view.angles) end
    end,HOOK_LOW or 1)
    hook.Add('CoolPostDrawAppearance',ID..'.FX',function(ent,p)
        if effects[p] and ent==p then noteFX(p,'native'); pose(ent,p) end
    end,HOOK_HIGH or -1)
    hook.Add('PostDrawAppearance',ID..'.FX',function(ent,p) if ent==p then restore(p) end end,HOOK_HIGH or -1)
    hook.Add('PrePlayerDraw',ID..'.FX',function(p)
        if effects[p] and not p.RenderOverride and BZ.Body(p)==p then noteFX(p,'standard'); pose(p,p) end
    end,HOOK_HIGH or -1)
    hook.Add('PostPlayerDraw',ID..'.FX',restore,HOOK_HIGH or -1)
    hook.Add('PostDrawTranslucentRenderables',ID..'.FX',drawWorld,HOOK_HIGH or -1)
    hook.Add('Think',ID..'.FX',sweep)
    hook.Add('PostCleanupMap',ID..'.FX',clearVisual)
end
net.Receive('bz_evade_pose',function()
    local p,idx=net.ReadEntity(),net.ReadUInt(C.PoseBits); local from,to=net.ReadVector(),net.ReadVector(); local at=net.ReadFloat(); local first=net.ReadBool()
    if not IsValid(p) then invalidPosePackets=invalidPosePackets+1; return end
    noteFX(p,'packet')
    if idx==0 then clearSounds(p); if p==LocalPlayer() then bannerUntil=0; ownPulseAt=0 end; stopVisual(p); if not next(effects) then unhookVisual() end; return end
    local final=idx>=C.FinalFlag; if final then idx=idx-C.FinalFlag end
    if not BZ.EvadePoses[idx] then return end
    if CurTime()-at>=1 then noteFX(p,'stale'); return end
    local was=effects[p]; if not was and not next(effects) then bindVisual() end
    restore(p)
    local s=was or {}; effects[p]=s
    bindActorDraw(p,s)
    local now=CurTime()
    if capture and capture.target==p and not final then BZ.EvadeAimStep(capture,p,idx,now) end
    if final and was then
        s.pendingFinal={idx=idx,from=from,to=to,at=now+0.085}
        return
    end
    s.pendingFinal=nil
    s.prevRecipe=was and recipeAt(was,now) or nil; s.prevWeight=was and visualWeight(was,now) or 0
    s.chain=not first and (s.chain or was~=nil or final)
    s.pose=idx; s.from=from; s.to=to; s.at=now; s.final=final
    s.moving=p.GetVelocity and p:GetVelocity():LengthSqr()>C.RunSpeed^2 or false
    if first or not was or s.moving then s.yaw=p:EyeAngles().y end
    if first and was then s.feet=nil; s.footOrigin=nil; s.trails={}; s.sampleAt=nil; removeGhosts(s) end
    s.ghostFailed=false
    if p==LocalPlayer() and granted and not final then
        bannerUntil=now+0.85
        ownPulseAt=now
        local side=BZ.EvadePoses[idx].side or 0
        -- Prefer the actual lateral step. Positive pose 'side' means left.
        local right=p.GetRight and p:GetRight()
        local lateral=right and (to-from):Dot(right) or 0
        cameraSide=math.abs(lateral)>0.25 and (lateral>0 and 1 or -1) or (side~=0 and -side or -cameraSide)
        local col=trailPalette[(idx-1)%#trailPalette+1]
        ownPulseColor=Color(col[1]*255,col[2]*255,col[3]*255)
    end
end)

-- Keep the uploaded stereo master intact for the dodger and attacker.
-- Source uses a separate PCM downmix for positional sound and failover.
local master,mono=C.SoundMaster,C.SoundMono
local liveSounds={}
local soundCount=0
local soundID=ID..'.Audio'
local received,fallbacks=0,0
local function releaseSound(s)
    liveSounds[s]=nil; soundCount=soundCount-1
    if IsValid(s.ch) then s.ch:Stop() end
    if not next(liveSounds) then
        hook.Remove('Think',soundID)
        hook.Remove('PostCleanupMap',soundID)
    end
end
clearSounds=function(owner)
    for s in pairs(liveSounds) do if not owner or owner==s.owner then releaseSound(s) end end
end
local function fallback(s,why)
    releaseSound(s)
    fallbacks=fallbacks+1
    if s.debug or fallbacks==1 then print('[BZR STYLE] PCM fallback:',why,mono) end
    surface.PlaySound(mono)
end
local function checkSounds()
    local now=RealTime()
    for s in pairs(liveSounds) do
        if not s.started then
            if now-s.requested>0.15 then fallback(s,'master load timeout') end
        else
            local age=now-s.started
            local playing=IsValid(s.ch) and s.ch:GetState()==GMOD_CHANNEL_PLAYING
            if playing then s.played=true end
            if age>=0.40 or (not playing and (s.played or age>=0.22)) then
                releaseSound(s)
            elseif not s.played and age>=0.055 then
                fallback(s,'master did not start')
            end
        end
    end
end
local function playLocal(owner,debugSound)
    if not sound or not sound.PlayFile then surface.PlaySound(mono); return end
    if soundCount>=6 then
        local oldest
        for v in pairs(liveSounds) do
            if not oldest or v.requested<oldest.requested then oldest=v end
        end
        releaseSound(oldest)
    end
    local s={owner=owner,requested=RealTime(),debug=debugSound}
    if not next(liveSounds) then
        hook.Add('Think',soundID,checkSounds)
        hook.Add('PostCleanupMap',soundID,function() clearSounds() end)
    end
    liveSounds[s]=true; soundCount=soundCount+1
    -- noplay prevents a late callback doubling a sound already played by Source.
    sound.PlayFile('sound/'..master,'noplay',function(ch,code,err)
        if not liveSounds[s] then if IsValid(ch) then ch:Stop() end; return end
        if not IsValid(ch) then fallback(s,err or code); return end
        s.ch=ch; s.started=RealTime()
        ch:SetVolume(1); ch:Play()
        if debugSound then print('[BZR STYLE] BASS',master,ch:GetLength(),ch:GetState()) end
    end)
end
net.Receive('bz_evade_sound',function()
    local owner,attacker=net.ReadEntity(),net.ReadEntity()
    local pos,count=net.ReadVector(),net.ReadUInt(8)
    local p=LocalPlayer()
    if not IsValid(p) or count==0 then return end
    received=received+count
    -- Multiple rounds reported in the same packet share one audible transient.
    -- Stacking identical samples on a single frame only clips the output.
    if p==owner or p==attacker then playLocal(owner)
    else sound.Play(mono,pos,70,100,0.65) end
end)
if concommand then concommand.Add('bz_evade_sound_test',function()
    print('[BZR STYLE] received rounds:',received,'fallbacks:',fallbacks)
    for _,path in ipairs({master,mono}) do print('[BZR STYLE]',path,file.Size('sound/'..path,'GAME'),'bytes') end
    playLocal(LocalPlayer(),true)
end) end
