local P=BZ.Paradox
include('bizarre/paradox/cl_hud.lua')
include('bizarre/paradox/cl_effects.lua')
local id='BZ.Parallel'
local state
local wheel=BZ.Schultz.NewWheel(id..'.Wheel','bz_pp_cycle',nil,function()
    local p=LocalPlayer()
    return BZ.Body(p)~=p
end)
local violet,rose,bright=Color(166,112,213),Color(239,120,165),Color(255,199,237)
local function halos()
    local s,p=state,LocalPlayer()
    if not s or not IsValid(p) or not p:Alive() then return end
    for i,x in pairs(s.slots) do
        local e=Entity(x.id)
        x.e=IsValid(e) and e:GetClass()==P.class and e:GetNWEntity('BZ.PP.Master')==p
            and e:GetNWInt('BZ.PP.Slot')==i and e or nil
    end
    local body=BZ.Body(p)
    local src=p:EyePos()
    if body~=p then
        local b=body:LookupBone('ValveBiped.Bip01_Head1')
        local m=b and body:GetBoneMatrix(b)
        src=m and m:GetTranslation() or body:WorldSpaceCenter()
    end
    s.aim=P.Select(s.slots,src,p:EyeAngles():Forward())
    for i,x in pairs(s.slots) do
        if x.e then
            local selected=i==s.aim
            halo.Add({x.e},selected and bright or i==3 and rose or violet,1.3,1.3,selected and 3 or 1,true,true)
        end
    end
end
local language=GetConVar('gmod_language')
local function drawOwner()
    local p=LocalPlayer()
    if state and IsValid(p) and p:Alive() then
        local lang=language and language:GetString()
        P.DrawHUD(state,P.locale[lang] or P.locale.ru,CurTime())
    end
end
local function remove()
    state=nil
    wheel(false)
    hook.Remove('PreDrawHalos',id)
    hook.Remove('HUDPaint',id)
end
function P.Reset()
    remove()
    P.ClearFX()
end
net.Receive('bz_pp_state',function()
    if not net.ReadBool() then remove(); P.ClearFX(LocalPlayer()); return end
    local t=CurTime()
    local s=state or {slots={},broken={}}
    local choice=net.ReadUInt(2)
    if s.choice~=choice then s.changed=t; s.untilMsg=0 end
    s.choice=choice; s.focus=net.ReadUInt(2)
    s.enabled=net.ReadBool(); s.spent=net.ReadBool(); s.suppressed=net.ReadBool()
    s.invasion=net.ReadFloat(); s.swap=net.ReadFloat()
    s.charges={net.ReadFloat(),net.ReadFloat()}
    local msg=net.ReadString()
    if msg~='' then s.msg=msg; s.untilMsg=t+1.1 end
    for i=1,3 do
        local before=s.slots[i]
        if net.ReadBool() then
            local idx=net.ReadUInt(16)
            local a=before and before.id==idx and before or {start=t,id=idx}
            a.ends=net.ReadFloat(); a.hp=net.ReadUInt(12)
            a.target=net.ReadBool(); a.warn=net.ReadFloat(); a.frozen=net.ReadBool()
            a.left=a.frozen and (a.left or a.ends-t) or nil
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
    state=s
    wheel(not s.suppressed)
    if s.suppressed then P.ClearFX(LocalPlayer()) end
end)
net.Receive('bz_pp_fx',function()
    local event=net.ReadUInt(4)
    local slot=net.ReadUInt(2)
    local owner=net.ReadEntity()
    local e=net.ReadEntity()
    local body=net.ReadEntity()
    local pos=net.ReadVector()
    local from=net.ReadVector()
    if state and owner==LocalPlayer() then
        if event==P.events.swap or event==P.events.save then state.shift=slot; state.swapped=CurTime() end
        if event==P.events.explode then state.broken[slot]=CurTime() end
    end
    P.Effect(event,owner,e,body,pos,from)
end)
for _,h in ipairs({'ShutDown','PreCleanupMap','OnReloaded'}) do hook.Add(h,id,P.Reset) end
