local H=BZ.Hitman
local id=H.id
local known={}
local me,observing,masking,watched
local lastSight,lastAspect,lastSent
local function record(p)
    if not IsValid(p) or not p:IsPlayer() then return end
    local r=known[p:EntIndex()]
    if r and r.uid==p:UserID() and r.mode>1 then return r end
end
local function hidden(p)
    local r=record(p)
    return r and r.mode==2 and p~=LocalPlayer()
end
local function restore(e,x)
    if not IsValid(e) then return end
    if x.changed and e:GetNoDraw() then e:SetNoDraw(false) end
    if not x.shadow and not BZ.Erasure.IsActive(e) then e:DrawShadow(true) end
end
local function clear(r)
    for e,x in pairs(r.mask or {}) do restore(e,x) end
    r.mask=nil
end
local function hideParts(p,r)
    if p==LocalPlayer() or r.mode~=2 then return end
    local now={}
    r.mask=r.mask or {}
    local function mask(e,root)
        if not IsValid(e) or now[e] then return end
        now[e]=true
        local x=r.mask[e]
        if not x then
            local disabled=EF_NOSHADOW and e.IsEffectActive and e:IsEffectActive(EF_NOSHADOW)
            x={shadow=disabled or e.GetInternalVariable and e:GetInternalVariable('m_bDisableShadows') or false}
            r.mask[e]=x
        end
        e:DrawShadow(false)
        -- Do not hide the networked player itself. Bone updates, traces and
        -- hit prediction must keep working. HG render gates cover the body.
        if not root and not e:GetNoDraw() then e:SetNoDraw(true); x.changed=true end
    end
    local body=BZ.Body(p)
    mask(p,true)
    if body~=p then mask(body) end
    local w=p:GetActiveWeapon()
    mask(w)
    if IsValid(w) then mask(w.fakeGun); mask(w.worldModel) end
    mask(body.fakeGun)
    mask(body.bandagesModel)
    for _,parent in ipairs(body==p and {p} or {p,body}) do
        for _,e in ipairs(parent:GetChildren()) do
            if not e:IsPlayer() and e:GetParent()==parent then mask(e) end
        end
    end
    for e,x in pairs(r.mask) do
        if not now[e] then restore(e,x); r.mask[e]=nil end
    end
end
local maskHooks={
    PrePlayerDraw=function(p) if hidden(p) then return true end end,
    PreDrawHUD=function() H.hudPass=true end,
    PostDrawHUD=function() H.hudPass=nil end,
    HUDDrawTargetID=function()
        local p=LocalPlayer()
        if IsValid(p) and hidden(BZ.PlayerOfBody(p:GetEyeTrace().Entity)) then return false end
    end,
    NotifyShouldTransmit=function(p,on)
        if on and hidden(p) then hideParts(p,record(p)) end
    end,
    PlayerSwitchWeapon=function(p,_,w)
        if hidden(p) and IsValid(w) then hideParts(p,record(p)) end
    end
}
local function maskHooksEnabled(on)
    if masking==on then return end
    masking=on
    if on then BZ.Conceal(id,hidden) else BZ.Conceal(id); H.hudPass=nil end
    for name,fn in pairs(maskHooks) do
        if on then hook.Add(name,id..'.Mask',fn,HOOK_HIGH or -1) else hook.Remove(name,id..'.Mask') end
    end
end
local function soundFilter(data)
    local p=BZ.PlayerOfBody(data.Entity)
    local r=record(p)
    if not r or r.mode==5 then return end
    return H.MuteSound(data,r.mode==2,r.mode==3 or r.mode==2 and H.Slow(p),false)
end
H.MuteObserverSound=soundFilter
local function crouch(p,vel)
    local r=record(p)
    if not r or r.mode==5 or not p:Crouching() or not p:OnGround() or IsValid(p.FakeRagdoll) then return end
    if p:GetNWString('hg_CustomAnim','')~='' or p:InVehicle() then return end
    local speed=vel:Length2D()
    if speed>p:GetCrouchedWalkSpeed()+10 then return ACT_MP_CROUCHWALK,-1 end
end
local function stride(p,vel,ground)
    if crouch(p,vel) then
        local base=ground and ground>10 and ground or math.max(p:GetCrouchedWalkSpeed(),60)
        p:SetPlaybackRate(math.Clamp(vel:Length2D()/base,.8,2.4))
        return true
    end
end
-- Z-City computes flash after attenuation on this client, including flashes
-- from non-HITMAN grenades. Never replace net.Receive("flashbang"). Only an
-- impaired view needs a short lease. A clear view sends nothing while idle.
local function sample()
    local p=LocalPlayer()
    if not IsValid(p) then return end
    if masking then
        for i,r in pairs(known) do
            if r.mode==2 then
                local q=Entity(i)
                if hidden(q) then hideParts(q,r) end
            end
        end
    end
    if not observing or not p:Alive() or p:GetObserverMode()~=OBS_MODE_NONE then return end
    local aspect=math.Round(math.Clamp(ScrW()/ScrH(),1,3.56)*100)
    local blocked=math.Clamp((amtflashed or 0)/.8,0,1)
    local o=p.organism
    local body=BZ.Body(p)
    if p.suiciding or body and (body.Blinking or 0)>.95 or o and o.otrub then blocked=1 end
    local sight=math.Round(31*(1-blocked))
    local t=CurTime()
    if sight==lastSight and aspect==lastAspect and (sight==31 or t-lastSent<.7) then return end
    lastSight,lastAspect,lastSent=sight,aspect,t
    net.Start('bz_hitman_vision'); net.WriteUInt(sight,5); net.WriteUInt(aspect,9); net.SendToServer()
end
local function track()
    local other,cloak,active=false,false,false
    local p=LocalPlayer()
    for i,r in pairs(known) do
        if r.mode>1 then
            active=true
            if not IsValid(p) or i~=p:EntIndex() then
                other=true
                if r.mode==2 then cloak=true end
            end
        end
    end
    if other~=observing then
        observing=other
        if other then timer.Create(id..'.Vision',.1,0,sample)
        else
            timer.Remove(id..'.Vision')
            lastSight,lastAspect,lastSent=nil,nil,nil
        end
    end
    maskHooksEnabled(cloak)
    if active~=watched then
        watched=active
        if active then
            hook.Add('EntityEmitSound',id,soundFilter)
            hook.Add('CalcMainActivity',id,crouch,HOOK_HIGH or -1)
            hook.Add('UpdateAnimation',id,stride,HOOK_HIGH or -1)
        else
            for _,name in ipairs({'EntityEmitSound','CalcMainActivity','UpdateAnimation'}) do hook.Remove(name,id) end
        end
    end
end
local function reveal()
    if not me or not me.mask then return end
    net.Start('bz_hitman_reveal')
    net.SendToServer()
end
local function radial()
    if not me or not me.mask or not hg then return end
    hg.radialOptions=hg.radialOptions or {}
    hg.radialOptions[#hg.radialOptions+1]={reveal,BZ.L('hit.unmask')}
end
local function stopOwner()
    if not me then return end
    H.Unwrap(me)
    H.Movement()
    hook.Remove('PlayerSwitchWeapon',id)
    hook.Remove('radialOptions',id)
    H.CloseWatcher(me)
    me=nil
end
local function cleanup()
    stopOwner()
    for i,r in pairs(known) do clear(r); known[i]=nil end
    track()
    for _,k in ipairs({'ShutDown','OnReloaded','PreCleanupMap'}) do hook.Remove(k,id) end
end
net.Receive('bz_hitman_presence',function()
    local i,uid,mode=net.ReadUInt(13),net.ReadUInt(16),net.ReadUInt(3)
    local old=known[i]
    if mode==0 and old and old.uid~=uid then return end
    if old then clear(old) end
    if me and i==me.index and me.uid~=uid then stopOwner() end
    if mode==0 then
        known[i]=nil
        if me and me.uid==uid then stopOwner() end
        if not next(known) then cleanup(); return end
    else
        if not next(known) then
            for _,k in ipairs({'ShutDown','OnReloaded','PreCleanupMap'}) do hook.Add(k,id,cleanup) end
        end
        known[i]={mode=mode,uid=uid}
        if mode==1 and me and me.uid==uid then stopOwner() end
    end
    track()
    if mode==2 then
        local p=Entity(i)
        if hidden(p) then hideParts(p,known[i]) end
    end
end)
net.Receive('bz_hitman_state',function()
    if net.ReadBool() then stopOwner(); return end
    local p=LocalPlayer()
    if not IsValid(p) or not record(p) then return end
    local first=not me
    if first then me={p=p,uid=p:UserID(),index=p:EntIndex()} end
    me.x=net.ReadUInt(8)/2
    me.count,me.dir,me.stock=net.ReadUInt(6),net.ReadUInt(3),net.ReadUInt(8)
    me.due=net.ReadFloat()
    local vanish,ends=net.ReadBool(),net.ReadFloat()
    me.vanish=vanish and ends or nil
    me.ready=not vanish and ends or 0
    local name=net.ReadBool() and net.ReadString() or nil
    if name and not me.mask then
        hook.Add('radialOptions',id,radial)
        me.broke=nil
    elseif me.mask and not name then
        hook.Remove('radialOptions',id)
        me.broke=CurTime()
    end
    me.mask=name
    if first then
        H.Movement(function(q) if me and q==me.p then return me end end)
        H.DrawWeapon(me,p:GetActiveWeapon())
        hook.Add('PlayerSwitchWeapon',id,function(q,_,w) if q==p then H.DrawWeapon(me,w) end end)
        H.OpenWatcher(me)
    end
    H.Feedback(me)
end)
