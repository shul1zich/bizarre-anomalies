local S=BZ.Schultz
local C=S.C
local active,window,lastStart
local id='BZ.Schultz.Response'
util.PrecacheSound(C.triggerSound)

local function stop()
    window=nil
    hook.Remove('CreateMove',id)
    hook.Remove('HG.InputMouseApply',id)
end
local function follow(cmd,tbl)
    if not window then return end
    local p=LocalPlayer()
    local a=window.target
    local now=CurTime()
    if now>=window.ends or not IsValid(p) or not p:Alive() or BZ.Body(p)~=p
        or p.organism and (p.organism.otrub or p.organism.incapacitated)
        or not IsValid(a) or not a:Alive() or S.Hidden(a) then return stop() end
    local body=BZ.Body(a)
    if not IsValid(body) or body:IsDormant() then return stop() end
    local i=body:LookupBone('ValveBiped.Bip01_Spine2') or body:LookupBone('ValveBiped.Bip01_Spine1')
    local mat=i and body:GetBoneMatrix(i)
    local pos=mat and mat:GetTranslation() or body:WorldSpaceCenter()
    local src=p:EyePos()
    local w=p:GetActiveWeapon()
    local filter={p,w}
    if IsValid(w) then
        if IsValid(w.worldModel) then filter[#filter+1]=w.worldModel end
        if IsValid(w.fakeGun) then filter[#filter+1]=w.fakeGun end
    end
    local tr=util.TraceLine({start=src,endpos=pos,mask=MASK_SHOT,filter=filter})
    if tr.StartSolid or tr.AllSolid or tr.Hit and tr.Entity~=body then return stop() end
    -- The turn packet snaps immediately; also write through the native
    -- camera path so Z-City's cool-camera state cannot undo the turn.
    local aim=(pos-src):Angle()
    aim.p=math.Clamp(aim.p,-89,89)
    aim.y=math.NormalizeAngle(aim.y)
    if tbl then
        tbl.angle=aim
        tbl.override_angle=true
    end
    cmd:SetViewAngles(aim)
end
net.Receive('bz_schultz_assist',function()
    if not net.ReadBool() then return stop() end
    local target,start=net.ReadEntity(),net.ReadFloat()
    if not active or window or not IsValid(target) or lastStart and start<=lastStart then return end
    lastStart=start
    -- The server owns the window. Delayed packets must not extend assist.
    if start+C.assistTime<=CurTime() then return end
    window={target=target,ends=start+C.assistTime}
    hook.Add('CreateMove',id,follow)
    hook.Add('HG.InputMouseApply',id,function(tbl)
        if window and tbl.cmd then follow(tbl.cmd,tbl) end
    end)
end)

function S.NewWheel(id,channel,cleanup,recover)
    local active,edge
    local function alt()
        return active and IsValid(LocalPlayer()) and LocalPlayer():Alive() and input.IsKeyDown(KEY_LALT)
            and not gui.IsGameUIVisible() and not vgui.CursorVisible()
    end
    local function selectSlot(p,bind,pressed,code)
        if p~=LocalPlayer() or not alt() then return end
        if code~=MOUSE_WHEEL_UP and code~=MOUSE_WHEEL_DOWN and bind~='invnext' and bind~='invprev' then return end
        if pressed~=false then
            -- Respect physical wheel direction even with reversed inventory binds.
            local up=code==MOUSE_WHEEL_UP or (code~=MOUSE_WHEEL_DOWN and bind=='invprev')
            if recover then
                if edge and CurTime()-edge<.035 then return true end
                edge=CurTime()
            end
            net.Start(channel)
            net.WriteBool(up)
            net.SendToServer()
        end
        return true
    end
    local function consume(cmd)
        local delta=cmd:GetMouseWheel()
        if delta~=0 and alt() then
            -- A fake-body bind handler may have already consumed PlayerBindPress.
            if recover and recover() then
                selectSlot(LocalPlayer(),delta>0 and 'invprev' or 'invnext',true)
            end
            cmd:SetMouseWheel(0)
        end
    end
    -- Z-City's selector can consume the bind before another hook sees it,
    -- and optics reads raw wheel edges even when the bind returned true.
    -- Guard only its named handlers for the lifetime of the local grant.
    local guards={}
    local function guard(event,name,bypass)
        local old=(hook.GetTable()[event] or {})[name]
        if not old then return end
        local function wrapped(...)
            if bypass(...) then
                if event=='PlayerBindPress' then return true end
                return
            end
            return old(...)
        end
        guards[#guards+1]=function()
            if (hook.GetTable()[event] or {})[name]==wrapped then hook.Add(event,name,old) end
        end
        hook.Add(event,name,wrapped)
    end
    return function(enabled)
        if enabled==active then return end
        active=enabled
        if not enabled then
            if cleanup then cleanup() end
            hook.Remove('PlayerBindPress',id)
            hook.Remove('CreateMove',id..'.Wheel')
            for _,restore in ipairs(guards) do restore() end
            guards={}
            return
        end
        hook.Add('PlayerBindPress',id,selectSlot)
        hook.Add('CreateMove',id..'.Wheel',consume)
        guard('PlayerBindPress','WeaponSelector_PlayerBindPress',selectSlot)
        guard('HG.InputMouseApply','ChangeZoom',function(tbl)
            if alt() and (input.WasMousePressed(MOUSE_WHEEL_UP) or input.WasMousePressed(MOUSE_WHEEL_DOWN)) then
                consume(tbl.cmd)
                return true
            end
        end)
    end
end
local wheel=S.NewWheel(id,'bz_schultz_cycle',function() stop(); lastStart=nil end)
function S.Response(enabled)
    active=enabled
    wheel(enabled)
end

-- Pick one report per listener, including clients without mounted WFA.
local function report(preferred,fallback)
    if file.Exists('sound/'..preferred,'GAME') then return preferred end
    if file.Exists('sound/'..fallback,'GAME') then return fallback end
    return 'weapons/ar2/fire1.wav'
end
local near=report(C.sixNear,'weapons/shoot/shot1.wav')
local far=report(C.sixFar,'m4a1/m4a1_dist.wav')
net.Receive('bz_schultz_six',function()
    local w,pos=net.ReadEntity(),net.ReadVector()
    local p=LocalPlayer()
    if not IsValid(p) then return end
    local own=IsValid(w) and w:GetOwner()==p
    local close=own or p:EyePos():DistToSqr(pos)<1000^2
    sound.Play(close and near or far,pos,close and 95 or 110,100,.9)
    if not own or w:GetClass()~=C.class then return end
    w:SetDrum({-1,-1,-1,-1,-1,-1})
    w:SetClip1(0)
    w.Primary.Next=CurTime()+w.Primary.Wait
    w.shooanim=w.ShootAnimMul
    w:BZSixSpread()
end)
