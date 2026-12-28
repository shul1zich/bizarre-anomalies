local S=BZ.Schultz
local C=S.C
function S.Personal(p,w)
    local s=S.owners[p]
    return s and IsValid(w) and s.gun==w and w:GetOwner()==p
end
function S.Rounds(w)
    return IsValid(w) and w.Drum and S.Count(w.Drum) or 0
end
function S.CommitDrum(w)
    local n=S.Rounds(w)
    w:SetClip1(n)
    w:SetNWInt('Clip1',n)
    w.drawBullet=n>0
    w:SendDrum()
end
-- The live server cylinder is authoritative. HG GetInfo/SetInfo stores
-- only Clip1. A detached or replaced SWEP must retain individual spent,
-- empty and live chambers, not get the base InitializePost full cylinder.
function S.Cylinder(s)
    if IsValid(s.gun) and s.gun.Drum then return s.gun.Drum end
    return s.savedDrum or {}
end
local function changed(d,last,size)
    if not last then return true end
    for i=1,size do if d[i]~=last[i] then return true end end
    return false
end
-- Called at the same instant as the HUD packet. ShiftDrum precedes
-- PrimaryShoot / TakePrimaryAmmo, so do not debit the clip here.
function S.Snapshot(s,size)
    local d=S.Cylinder(s)
    if changed(d,s.savedDrum,size) then
        local copy={}
        for i=1,size do copy[i]=d[i] or 0 end
        s.savedDrum=copy
        s.drum=table.concat(copy,',')
        s.drumWire=table.concat(copy,' ')..' '
    end
    return s.savedDrum
end
function S.AuditDrum(s)
    local w=s.gun
    if not IsValid(w) or not s.capacity or s.death or s.removed then return end
    local d=w.Drum
    if not d then d=table.Copy(s.savedDrum or {}); w.Drum=d end
    local n=0
    for i=1,s.capacity do
        if d[i]==1 then n=n+1 elseif d[i]~=-1 and d[i]~=0 then d[i]=0 end
    end
    -- WFA uses five chambers even if HG supplies six defaults.
    if s.capacity==5 then d[6]=nil end
    local dirty=changed(d,s.savedDrum,s.capacity)
    local mismatch=w:Clip1()~=n or w:GetNWInt('Clip1',-1)~=n
    if not w.reload and (w.drawBullet==true)~=(n>0) then w.drawBullet=n>0 end
    -- GetDrum reads the HG wire string again after the prediction window.
    -- A stale order can have exactly the right Clip1. Check at most 4 Hz.
    if not dirty and not mismatch then
        if not w.GetNWString or CurTime()<(s.checkWire or 0) then return end
        s.checkWire=CurTime()+.25
        if w:GetNWString('drum','')==s.drumWire then return end
        mismatch=true
    end
    S.CommitDrum(w)
    if mismatch then s.clipFixes=(s.clipFixes or 0)+1 end
    if s.capacity==5 then
        BZ.Revenant.Align(s)
        BZ.Revenant.Sync(s)
    else S.Sync(s) end
end
function S.AmmoStatus(s)
    local w=s.gun
    if not IsValid(w) then return 'gun=absent' end
    return ('live=%d clip=%d nw=%d draw=%s repairs=%d'):format(S.Rounds(w),w:Clip1(),
        w:GetNWInt('Clip1',-1),tostring(w.drawBullet),s.clipFixes or 0)
end

-- Scripted shots bypass PrimaryShoot and therefore pay here, exactly once.
function S.Spend(w)
    local owner=S.owners[w:GetOwner()]
    if owner and owner.six then return false end
    if owner then S.AuditDrum(owner) end
    if S.Rounds(w)==0 or w:Clip1()<=0 then return false end
    for i=1,6 do
        if w.Drum[1]==1 then
            w.Drum[1]=-1
            w:ShiftDrum(1)
            S.CommitDrum(w)
            w:SetLastShootTime(CurTime())
            return true
        end
        w:ShiftDrum(1)
    end
    return false
end
function S.Issue(s,drum)
    local p=s.p
    s.giving=true
    if not p:HasWeapon(C.hands) then p:Give(C.hands,true) end
    local w=p:GetWeapon(C.class)
    if not IsValid(w) then w=p:Give(C.class,true) end
    s.giving=nil
    if not IsValid(w) or not w.SendDrum then return false end
    -- Z-City schedules a second automatic equip from its WeaponEquip
    -- hook. Respect the same opt-out as its native inventory pickups.
    w.DontEquipInstantly=true
    s.gun=w
    s.capacity=6
    w.Drum=drum or {0,0,0,0,0,0}
    S.CommitDrum(w)
    S.Reconcile(s)
    hg.RenewInv(p)
    return true
end
function S.CleanGun(s)
    local p=s.p
    if IsValid(s.gun) then s.gun:Remove() end
    s.gun=nil
    if IsValid(p) and p.inventory and p.inventory.Weapons then
        p.inventory.Weapons[C.class]=nil
        p:SetNetVar('Inventory',p.inventory)
    end
end
local function forbidden(w)
    return IsValid(w) and w:GetClass()~=C.class and S.Kind(w)~=nil
end
function S.Restrict(s)
    local p=s.p
    p:SelectWeapon(C.hands)
    for _,w in ipairs(p:GetWeapons()) do
        -- Leave non-transferable items in their original systems, but lock selection.
        if forbidden(w) and not w.NoDrop and not w.ReadyToThrow then
            p:DropWeapon(w)
        end
    end
end
-- This is exclusively the instant path for a confirmed reaction.
-- Ordinary switching is left to the native Deploy on both realms.
function S.Draw(s,t)
    local p,w=s.p,s.gun
    if not S.Personal(p,w) or w.reload then return false end
    local instant=p:GetActiveWeapon()~=w or w.deploy or w:GetDeploy()~=0
    if p:GetActiveWeapon()~=w then
        s.drawing=true
        p:SelectWeapon(C.class)
        s.drawing=nil
        if p:GetActiveWeapon()~=w then return false end
    end
    if instant then S.FinishDraw(w) end
    s.quick=false
    s.observed=nil
    s.reloadRequest=nil
    S.Sync(s,not not instant)
    return true
end
function S.Inventory(s,t)
    local p=s.p
    S.AuditDrum(s)
    if not S.Free(p,t) then return end
    if not S.Personal(p,s.gun) then
        local drum=table.Copy(S.Cylinder(s))
        S.CleanGun(s)
        if not S.Issue(s,drum) then return end
        S.Sync(s)
    end
    local w=s.gun
    local held=p:GetActiveWeapon()
    if forbidden(held) or held==w and s.quick then p:SelectWeapon(C.hands) end
end
hook.Add('PlayerCanPickupWeapon','BZ.Schultz',function(p,w)
    local s=S.owners[p]
    if w:GetClass()==C.class then
        if not s or not s.giving then return false end
    elseif s and forbidden(w) then return false end
end)
hook.Add('PlayerSwitchWeapon','BZ.Schultz',function(p,_,w)
    S.ObserveMedicine(p,w)
    local s=S.owners[p]
    if s and not s.giving and IsValid(w) and (forbidden(w) or w==s.gun and s.quick and not s.drawing) then return true end
end)
hook.Add('WeaponEquip','BZ.Schultz',function(w,p)
    S.ObserveMedicine(p,w)
    local s=S.owners[p]
    if w:GetClass()==C.class and (not s or not s.giving and w~=s.gun) then w:Remove()
    elseif s and forbidden(w) and not w.NoDrop then hg.drop(p,w,nil,0) end
end)
-- The native console command reads Drum directly and converts a chamber into
-- inventory ammo. Delegate unchanged for everyone except the bound instance.
local commands,previous,mine
function S.GuardChambers(on)
    if not on then
        if next(S.owners) or BZ.Revenant and next(BZ.Revenant.owners) then return end
        if commands and commands.hg_insertbullet==mine then commands.hg_insertbullet=previous end
        commands,previous,mine=nil,nil,nil
        return
    end
    if mine then return end
    local list=concommand.GetTable()
    if type(list.hg_insertbullet)~='function' then return end
    local old=list.hg_insertbullet
    commands,previous=list,old
    mine=function(p,...)
        if IsValid(p) then
            local w=p:GetActiveWeapon()
            if S.Personal(p,w) or BZ.Revenant and BZ.Revenant.Personal(p,w) then return end
        end
        return old(p,...)
    end
    commands.hg_insertbullet=mine
end
