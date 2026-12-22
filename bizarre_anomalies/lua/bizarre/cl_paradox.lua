local P=BZ.Paradox
include('bizarre/paradox/cl_pursuit.lua')
include('bizarre/paradox/cl_hud.lua')
include('bizarre/paradox/cl_effects.lua')
include('bizarre/paradox/cl_orders.lua')
local id='BZ.Parallel'
local state
local wheel=BZ.Schultz.NewWheel(id..'.Wheel','bz_pp_cycle',nil,function()
    local p=LocalPlayer()
    return BZ.Body(p)~=p
end)
local violet,rose,bright=Color(166,112,213),Color(239,120,165),Color(255,199,237)
-- Merge contacts from both slots. A refresh, transfer between slots or
-- rapid reacquisition reverses the existing fade rather than flashing.
local function contacts(s,t)
    for _,v in pairs(s.contacts) do v.wanted=false end
    for _,slot in pairs(s.slots) do
        local idx=slot.scout
        if idx then
            local v=s.contacts[idx]
            if not v or v.user~=slot.user then
                v={user=slot.user,gain=0,last=t,color=Color(0,0,0),list={}}
                s.contacts[idx]=v
            end
            v.wanted=true
        end
    end
end
local function scoutHalos(s,t)
    for idx,v in pairs(s.contacts) do
        local dt=math.max(0,t-v.last)
        v.last=t
        local q=Entity(idx)
        v.gain=math.Approach(v.gain,v.wanted and 1 or 0,dt/(v.wanted and .2 or .28))
        if not v.wanted and v.gain==0 then s.contacts[idx]=nil
        elseif IsValid(q) and q:IsPlayer() and q:UserID()==v.user and q:Alive()
            and not s.marks[idx] and not BZ.Schultz.Hidden(q) then
            local body=BZ.Body(q)
            if IsValid(body) and not body:IsDormant() and v.gain>0 then
                -- Source's additive halo pass uses RGB intensity.
                local f=v.gain*v.gain*(3-2*v.gain)
                local c=v.color
                c.r,c.g,c.b=math.floor(174*f),math.floor(151*f),math.floor(242*f)
                v.list[1]=body
                halo.Add(v.list,c,1.5,1.5,1,true,true)
            end
        end
    end
end
local function halos()
    local s,p=state,LocalPlayer()
    if not s or not IsValid(p) or not p:Alive() then return end
    for i,x in pairs(s.slots) do
        local e=Entity(x.id)
        x.e=IsValid(e) and e:GetClass()==P.class and e:GetNWEntity('BZ.PP.Master')==p
            and e:GetNWInt('BZ.PP.Slot')==i and e:GetNWInt('BZ.PP.Serial')==x.serial and e or nil
    end
    for idx,mark in pairs(s.marks) do
        local q=Entity(idx)
        if CurTime()>=mark.untilTime then s.marks[idx]=nil
        elseif IsValid(q) and q:IsPlayer() and q:UserID()==mark.user then
            if q:Alive() then halo.Add({BZ.Body(q)},bright,1.6,1.6,2,true,true) else s.marks[idx]=nil end
        end
    end
    scoutHalos(s,CurTime())
    local body=BZ.Body(p)
    local src=p:EyePos()
    if body~=p then
        local b=body:LookupBone('ValveBiped.Bip01_Head1')
        local m=b and body:GetBoneMatrix(b)
        src=m and m:GetTranslation() or body:WorldSpaceCenter()
    end
    s.aimFrom=src
    s.aim=P.Select(s.slots,src,p:EyeAngles():Forward(),true)
    for i,x in pairs(s.slots) do
        if x.e then
            local selected=i==s.aim
            local body=x.e:GetNWEntity('BZ.PP.Dive')
            halo.Add({IsValid(body) and body or x.e},selected and bright or x.inv and rose or violet,1.3,1.3,selected and 3 or 1,true,true)
        end
    end
end
local function lang() return BZ.Words('pp') end
-- These patches are never emitted on the server. Compare authoritative
-- state edges so prediction, the first snapshot and HUD refreshes are silent.
local audio={}
local gradients
local function stopLocal(s)
    for k,patch in pairs(audio) do patch:Stop(); audio[k]=nil end
    if s then s.veil=nil end
end
local function localCue(file,volume)
    if audio[file] then audio[file]:Stop() end
    local patch=CreateSound(LocalPlayer(),file)
    audio[file]=patch
    if patch then patch:PlayEx(volume,100) end
end
local function edges(age)
    if not gradients then
        gradients={}
        for i,k in ipairs({'l','r','u','d'}) do gradients[i]=Material('vgui/gradient-'..k) end
    end
    local k=math.Clamp((age-.035)/.31,0,1)
    local f=(1-k*k*(3-2*k))*math.min(1,age/.035)
    local w,h=ScrW(),ScrH()
    local dx,dy=w*(.12+f*.08),h*(.13+f*.1)
    surface.SetDrawColor(248,246,255,82*f)
    for i,mat in ipairs(gradients) do
        surface.SetMaterial(mat)
        surface.DrawTexturedRectUV(i==2 and w-dx or 0,i==4 and h-dy or 0,i<=2 and dx or w,i<=2 and h or dy,0,0,1,1)
    end
end
local function drawOwner()
    local p=LocalPlayer()
    if state and IsValid(p) and p:Alive() then
        if state.veil then
            local age=CurTime()-state.veil
            if age<0 or age>=.345 then state.veil=nil else edges(age) end
        end
        P.DrawHUD(state,lang(),CurTime())
    end
end
local function remove()
    stopLocal(state)
    state=nil
    P.StopOrders()
    wheel(false)
    hook.Remove('PreDrawHalos',id)
    hook.Remove('HUDPaint',id)
end
function P.Reset()
    remove()
    P.StopWarning()
    P.ClearFX()
end
net.Receive('bz_pp_state',function()
    if not net.ReadBool() then remove(); P.ClearFX(LocalPlayer()); return end
    local t=CurTime()
    local s=state or {slots={},broken={},marks={},contacts={}}
    local previous,swap=s.choice,s.swap
    local choice=net.ReadUInt(2)
    if s.choice~=choice then s.changed=t; s.untilMsg=0 end
    s.choice=choice; s.focus=net.ReadUInt(2)
    s.save=net.ReadFloat(); s.suppressed=net.ReadBool()
    s.invasion=net.ReadFloat(); s.swap=net.ReadFloat()
    if s.suppressed then stopLocal(s)
    elseif previous then
        if choice~=previous then localCue('schultz/mori/select.wav',.45) end
        if s.swap>swap+.01 and s.swap>t then
            localCue('bizarre_anomalies/paradox/swap.wav',.64)
            s.veil=t
        end
    end
    local msg=net.ReadString()
    if msg~='' then s.msg=msg; s.untilMsg=t+1.1 end
    for i=1,2 do
        local before=s.slots[i]
        if net.ReadBool() then
            local idx=net.ReadUInt(16)
            local serial=net.ReadUInt(16)
            local a=before and before.id==idx and before.serial==serial and before or {start=t,id=idx,serial=serial}
            local order,mode,gear,scout,blocked,diving=a.order,a.mode,a.grenade,a.scout,a.blocked,a.diving
            a.inv=net.ReadBool(); a.hp=net.ReadUInt(12)
            a.blocked=net.ReadBool()
            a.order=net.ReadUInt(3); a.echo=net.ReadBool(); a.warn=net.ReadFloat(); a.frozen=net.ReadBool()
            a.grenade=net.ReadUInt(2); a.diving=net.ReadBool(); a.mode=net.ReadUInt(2)
            a.scout=nil; a.user=nil
            if a.mode==P.curious then
                local index=net.ReadUInt(16)
                if index>0 then a.scout=index; a.user=net.ReadUInt(32) end
            end
            if order~=a.order or mode~=a.mode or gear~=a.grenade or scout~=a.scout
                or blocked~=a.blocked or diving~=a.diving then a.pulse=t end
            s.slots[i]=a; s.broken[i]=nil
        else
            if before then s.broken[i]=t end
            s.slots[i]=nil
        end
    end
    if not state then
        hook.Add('PreDrawHalos',id,halos)
        hook.Add('HUDPaint',id,drawOwner)
    end
    if s.suppressed then
        P.StopOrders(); s.orders=nil; s.marks={}; s.contacts={}
    else
        contacts(s,t)
        if not s.orders then P.StartOrders(s); s.orders=true end
    end
    state=s
    wheel(not s.suppressed)
    if s.suppressed then P.ClearFX(LocalPlayer()) end
end)
net.Receive('bz_pp_reveal',function()
    local idx=net.ReadUInt(16)
    local user=net.ReadUInt(32)
    local untilTime=net.ReadFloat()
    if state and not state.suppressed then state.marks[idx]={user=user,untilTime=untilTime} end
end)
net.Receive('bz_pp_fx',function()
    local event=net.ReadUInt(4)
    local slot=net.ReadUInt(2)
    local owner=net.ReadEntity()
    local e=net.ReadUInt(16)
    local serial=net.ReadUInt(16)
    local body=net.ReadUInt(16)
    local pos=net.ReadVector()
    if state and owner==LocalPlayer() then
        if event==P.events.explode then state.broken[slot]=CurTime() end
    end
    local model
    if event==P.events.dismiss or event==P.events.breakup or event==P.events.explode then
        model={path=net.ReadString(),skin=net.ReadUInt(10),yaw=net.ReadFloat(),seq=net.ReadUInt(16),cycle=net.ReadFloat()}
    end
    P.Effect(event,owner,e,body,pos,model,serial)
end)
for _,h in ipairs({'ShutDown','PreCleanupMap','OnReloaded'}) do hook.Add(h,id,P.Reset) end
