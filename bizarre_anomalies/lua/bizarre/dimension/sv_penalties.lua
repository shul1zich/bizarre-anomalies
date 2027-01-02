-- Only the player's rejoined body ever reaches this module. No snapshots
-- of ammo or replacement weapons, and no per-frame inventory reconciliation.
local D=BZ.Dimension
local P={}
D.Penalties=P
local active={}
local id='BZ.Pocket.Penalty'
local valid=IsValid
util.AddNetworkString('bz_pd_penalty')

local function publish(p,kind,untilTime)
    net.Start('bz_pd_penalty')
    net.WriteUInt(kind,3)
    net.WriteFloat(untilTime or 0)
    net.Send(p)
end
local function combat(w)
    if not valid(w) then return false end
    local k=w:GetClass()
    if k==D.hands or k=='weapon_hg_coolhands' or k=='weapon_fists' then return false end
    if BZ.Schultz.Kind(w) then return true end
    return k=='weapon_bz_schultz_ii' or k=='weapon_bz_schultz' or k=='weapon_stunstick'
        or BZ.Hitman and BZ.Hitman.Forbidden(w) or false
end
local function hands(p,w)
    local empty=p:GetWeapon(D.hands)
    if valid(w) and w.RemoveFake then D.Protect(w.RemoveFake,w) end
    if p.ActiveWeapon==w then p.ActiveWeapon=valid(empty) and empty or nil end
    if valid(empty) then p:SelectWeapon(D.hands) end
end
local function locked(p)
    local a=active[p]
    return a and a[1] and a[1].stop>CurTime() and not p.BZPocketLink
end
local function command(p,cmd)
    local a=active[p]
    if not a or p.BZPocketLink or not p:Alive() then return end
    if a[2] and a[2].stop>CurTime() and not p:InVehicle() then
        D.ReverseMovement(cmd,cmd:GetForwardMove(),cmd:GetSideMove())
    end
    -- A forced equip or HG get-up can bypass PlayerSwitchWeapon. Don't
    -- take attack buttons away from an unarmed, climbing or healing player.
    if not a[1] or a[1].stop<=CurTime() then return end
    local w=p:GetActiveWeapon()
    if not valid(w) then w=p.ActiveWeapon end
    if a.seen~=w then
        a.seen=w
        a.blocked=combat(w)
        if a.blocked and w:GetOwner()==p then hands(p,w) end
    end
    if a.blocked and valid(w) and w:GetOwner()==p then
        cmd:SetButtons(bit.band(cmd:GetButtons(),bit.bnot(IN_ATTACK+IN_ATTACK2+IN_RELOAD)))
    end
end
local function pickup(p,w) if locked(p) and combat(w) then return false end end
local function switch(p,_,w) if locked(p) and combat(w) then return true end end
local function shot(w)
    if not valid(w) then return end
    local p=w:IsPlayer() and w or w:GetOwner()
    if valid(p) and locked(p) and combat(w==p and p:GetActiveWeapon() or w) then return false end
end
local events={'StartCommand',
    'PlayerDeath','PlayerSilentDeath','PlayerSpawn','PlayerDisconnected'}
local locks=0
local function releaseLock(a)
    if not a[1] then return end
    locks=locks-1
    a[1],a.seen,a.blocked=nil,nil,nil
    if locks==0 then
        hook.Remove('PlayerCanPickupWeapon',id)
        hook.Remove('PlayerSwitchWeapon',id)
        hook.Remove('EntityFireBullets',id)
    end
end
local function clear(p)
    local a=active[p]
    if not a then return end
    for i=1,2 do if a[i] then timer.Remove(a[i].name) end end
    releaseLock(a)
    active[p]=nil
    if not next(active) then
        for _,event in ipairs(events) do hook.Remove(event,id) end
    end
end
local function death(p)
    if OverrideSpawn then return end
    if active[p] and valid(p) then publish(p,0) end
    clear(p)
end
function P.Reset()
    for p in pairs(active) do
        if valid(p) then publish(p,0) end
        clear(p)
    end
end
local function timed(p,k,seconds)
    if k==1 and locks==0 then
        hook.Add('PlayerCanPickupWeapon',id,pickup,HOOK_HIGH or -1)
        hook.Add('PlayerSwitchWeapon',id,switch,HOOK_HIGH or -1)
        hook.Add('EntityFireBullets',id,shot,HOOK_HIGH or -1)
    end
    if not next(active) then
        hook.Add('StartCommand',id,command,HOOK_HIGH or -1)
        for _,event in ipairs({'PlayerDeath','PlayerSilentDeath','PlayerSpawn'}) do hook.Add(event,id,death) end
        hook.Add('PlayerDisconnected',id,clear)
    end
    local a=active[p] or {}
    active[p]=a
    local effect={name=id..'.'..p:UserID()..'.'..k,stop=CurTime()+seconds}
    if k==1 and not a[1] then locks=locks+1 end
    a[k]=effect
    timer.Create(effect.name,seconds,1,function()
        if active[p]~=a or a[k]~=effect then return end
        if k==1 then releaseLock(a) else a[k]=nil end
        if not a[1] and not a[2] then clear(p) end
    end)
    if k==1 then
        local w=p:GetActiveWeapon()
        if not valid(w) then w=p.ActiveWeapon end
        if combat(w) then hands(p,w) end
    end
    return effect.stop
end

local function system(k)
    return k==D.hands or k=='weapon_hg_coolhands' or k=='weapon_fists' or k:find('^weapon_bz_')
        or BZ.Admin and BZ.Admin.weapon[k] or k:find('^weapon_supe_')
        or k=='weapon_soldier_shield' or k=='weapon_vihorkov_hands' or k=='weapon_oosd_book'
end
local function bankrupt(p)
    -- Read only what really came back, including acquisitions on the
    -- unconscious body. No cached weapon handle which a looter might own.
    for _,w in ipairs(p:GetWeapons()) do
        if valid(w) and w:GetOwner()==p and not system(w:GetClass()) then
            if w.RemoveFake then D.Protect(w.RemoveFake,w) end
            if p.ActiveWeapon==w then p.ActiveWeapon=nil end
            w:Remove()
        end
    end
    local gear=p:GetNetVar('zc_equipment',{})
    -- Unwear edits the native slot and hitbox arrays. Iterate backwards.
    for i=#gear,1,-1 do
        local e=Entity(gear[i])
        if valid(e) and e.WearOwner==p and e.Unwear then
            D.Protect(e.Unwear,e,p)
            if valid(e) then e:Remove() end
        end
    end
    local body=p.FakeRagdoll
    for _,key in ipairs({'zc_equipment','zc_equipment_slot','zc_equipment_by_hitbox'}) do
        p:SetNetVar(key,{})
        if valid(body) then body:SetNetVar(key,{}) end
    end
    p.armors,p.armors_health={},{}
    if valid(body) then body.armors,body.armors_health=p.armors,p.armors_health end
    p:SyncArmor()
    p:SetArmor(0)
    p:RemoveAllAmmo()
    p:SetNetVar('flashlight',false)
    p.inventory={Weapons={},Ammo={},Attachments={}}
    hg.RenewInv(p)
    if p.SendNetVar then p:SendNetVar('Inventory') end
    if p:HasWeapon(D.hands) then p:SelectWeapon(D.hands) end
end
function P.Apply(p,k)
    if k==1 or k==2 then
        publish(p,k,timed(p,k,k==1 and 30 or 60))
    elseif k==3 then
        local o=p.organism
        o.blood=math.max(0,o.blood-1500)
        o.sendPlyTime=0
        p.fullsend=true
        if hg.send_bareinfo then hg.send_bareinfo(o) end
        if hg.send_organism then hg.send_organism(o,p) end
        publish(p,k)
    elseif k==4 then
        bankrupt(p)
        publish(p,k)
    elseif k==5 then
        D.waking[p]=nil
        clear(p)
        BZ.RemovePlayerAnomalies(p)
        publish(p,k)
        if p:Alive() then p:Kill() end
    end
end
