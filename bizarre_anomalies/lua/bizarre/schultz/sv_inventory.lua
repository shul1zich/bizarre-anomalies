local S=BZ.Schultz
local C=S.C
function S.Personal(p,w)
    local s=S.owners[p]
    return s and IsValid(w) and s.gun==w and w:GetOwner()==p
end
function S.Rounds(w)
    return IsValid(w) and w.Drum and S.Count(w.Drum) or 0
end
local function commit(w)
    local n=S.Rounds(w)
    w:SetClip1(n)
    w:SetNWInt('Clip1',n)
    w.drawBullet=n>0
    w:SendDrum()
end
-- Scripted shots bypass PrimaryShoot and therefore pay here, exactly once.
function S.Spend(w)
    local owner=S.owners[w:GetOwner()]
    if owner and owner.six then return false end
    if S.Rounds(w)==0 or w:Clip1()<=0 then return false end
    for i=1,6 do
        if w.Drum[1]==1 then
            w.Drum[1]=-1
            w:ShiftDrum(1)
            commit(w)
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
    w.Drum=drum or {0,0,0,0,0,0}
    commit(w)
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
    if not S.Free(p,t) then
        if IsValid(s.gun) and s.gun.Drum and table.concat(s.gun.Drum,',')~=s.drum then S.Sync(s) end
        return
    end
    if not S.Personal(p,s.gun) then
        local drum=IsValid(s.gun) and s.gun.Drum and table.Copy(s.gun.Drum)
        S.CleanGun(s)
        if not S.Issue(s,drum) then return end
        S.Sync(s)
    end
    local w=s.gun
    local held=p:GetActiveWeapon()
    if forbidden(held) or held==w and s.quick then p:SelectWeapon(C.hands) end
    if table.concat(w.Drum,',')~=s.drum then S.Sync(s) end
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
