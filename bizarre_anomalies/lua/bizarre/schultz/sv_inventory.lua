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
function S.Issue(s,n)
    local p=s.p
    s.giving=true
    if not p:HasWeapon(C.hands) then p:Give(C.hands,true) end
    local w=p:GetWeapon(C.class)
    if not IsValid(w) then w=p:Give(C.class,true) end
    s.giving=nil
    if not IsValid(w) or not w.SendDrum then return false end
    s.gun=w
    w.Drum={}
    for i=1,6 do w.Drum[i]=i<=n and 1 or 0 end
    commit(w)
    w:SetNWBool('BZ.S.Special',s.special>0)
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
function S.Draw(s,t)
    local w=s.gun
    if not S.Personal(s.p,w) then return false end
    S.Activity(s,t)
    if s.p:GetActiveWeapon()~=w then
        s.drawn=true
        s.p:SelectWeapon(C.class)
        if s.p:GetActiveWeapon()~=w then s.p:SetActiveWeapon(w) end
    end
    s.drawn=true
    w.deploy=nil
    return s.p:GetActiveWeapon()==w
end
function S.Inventory(s,t)
    local p=s.p
    if not S.Free(p,t) then
        if IsValid(s.gun) and s.gun.Drum and table.concat(s.gun.Drum,',')~=s.drum then S.Sync(s) end
        return
    end
    if not S.Personal(p,s.gun) then
        local left=S.Rounds(s.gun)
        S.CleanGun(s)
        if not S.Issue(s,left) then return end
        s.drawn=nil
    end
    local w=s.gun
    local held=p:GetActiveWeapon()
    if held~=w then s.drawn=nil end
    if forbidden(held) or held==w and not s.drawn then p:SelectWeapon(C.hands) end
    if held==w and s.drawn then
        if w.reload or p:KeyDown(IN_ATTACK) or p:KeyDown(IN_ATTACK2) or p:KeyDown(IN_RELOAD) then
            S.Activity(s,t)
        elseif t>=s.idleAt and not next(s.aim) and not next(s.close) then
            s.drawn=nil; s.threat=nil; p:SelectWeapon(C.hands)
        end
    end
    local n=S.Rounds(w)
    if n<s.special then S.SetSpecial(s,n) end
    if table.concat(w.Drum,',')~=s.drum then S.Sync(s) end
end
hook.Add('PlayerCanPickupWeapon','BZ.Schultz',function(p,w)
    local s=S.owners[p]
    if w:GetClass()==C.class then
        if not s or not s.giving then return false end
    elseif s and forbidden(w) then return false end
end)
hook.Add('PlayerSwitchWeapon','BZ.Schultz',function(p,_,w)
    local s=S.owners[p]
    if s and not s.giving and IsValid(w) and (forbidden(w) or w==s.gun and not s.drawn) then return true end
end)
hook.Add('WeaponEquip','BZ.Schultz',function(w,p)
    local s=S.owners[p]
    if w:GetClass()==C.class and (not s or not s.giving and w~=s.gun) then w:Remove()
    elseif s and forbidden(w) and not w.NoDrop then hg.drop(p,w,nil,0) end
end)
-- The native console command reads Drum directly and converts a chamber into
-- inventory ammo. Delegate unchanged for everyone except the bound instance.
local commands,previous,mine
function S.GuardChambers(on)
    if not on then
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
        if IsValid(p) and S.Personal(p,p:GetActiveWeapon()) then return end
        return old(p,...)
    end
    commands.hg_insertbullet=mine
end
