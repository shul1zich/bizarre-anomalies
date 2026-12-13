local S=BZ.Schultz
local C=S.C
function S.Rounds(w)
    if not IsValid(w) or not w.Drum then return 0 end
    local n=0
    for i=1,6 do if w.Drum[i]==1 then n=n+1 end end
    return math.max(0,math.min(w:Clip1(),n))
end
local function sync(w,n)
    w:SetClip1(n)
    w:SetNWInt('Clip1',n)
    w.drawBullet=n>0
    w:SendDrum()
end
function S.Spend(w)
    local n=S.Rounds(w)
    if n==0 then return false end
    for i=1,6 do
        if w.Drum[1]==1 then
            w.Drum[1]=-1
            w:ShiftDrum(1)
            sync(w,n-1)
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
    sync(w,n)
    w:SetNWBool('BZ.S.Disarm',s.disarm==true)
    if hg.RenewInv then hg.RenewInv(p) end
    return true
end
function S.CleanGun(s,rag)
    if IsValid(rag) and rag.inventory and rag.inventory.Weapons then
        rag.inventory.Weapons[C.class]=nil
        rag:SetNetVar('Inventory',rag.inventory)
    end
    if IsValid(s.gun) then s.gun:Remove() end
    s.gun=nil
end
local function forbidden(w)
    return IsValid(w) and w:GetClass()~=C.class and S.Combat(w)
end
function S.Inventory(s)
    local p=s.p
    if not IsValid(s.gun) or s.gun:GetOwner()~=p then
        local n=S.Rounds(s.gun)
        S.CleanGun(s)
        if not S.Issue(s,n) then return end
        if s.final then s.gun:SetNWFloat('BZ.S.Last',s.final) end
    end
    local held=p:GetActiveWeapon()
    if s.final or s.volley then
        if held~=s.gun then p:SelectWeapon(C.class) end
    elseif forbidden(held) then p:SelectWeapon(C.hands) end
end
hook.Add('PlayerCanPickupWeapon','BZ.Schultz',function(p,w)
    local s=S.owners[p]
    if w:GetClass()==C.class then
        if not s or not s.giving then return false end
    elseif s and forbidden(w) then return false end
end)
hook.Add('PlayerSwitchWeapon','BZ.Schultz',function(p,_,w)
    local s=S.owners[p]
    if s and not s.pending and not s.giving and IsValid(w) and
        (forbidden(w) or (s.volley or s.final) and w~=s.gun) then return true end
end)
hook.Add('WeaponEquip','BZ.Schultz',function(w,p)
    local s=S.owners[p]
    if w:GetClass()==C.class and (not s or not s.giving and w~=s.gun) then
        w:Remove()
    elseif s and forbidden(w) and not w.NoDrop then
        hg.drop(p,w,nil,0)
    end
end)
hook.Add('StartCommand','BZ.Schultz',function(p,cmd)
    local s=S.owners[p]
    if not s or s.giving then return end
    if s.pending then
        cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2); cmd:RemoveKey(IN_RELOAD)
        return
    end
    if s.volley then S.Commands(s,cmd) end
    if s.final or s.volley then
        if IsValid(s.gun) then cmd:SelectWeapon(s.gun) end
        cmd:RemoveKey(IN_RELOAD)
    elseif forbidden(p:GetActiveWeapon()) then
        cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2)
        local hands=p:GetWeapon(C.hands)
        if IsValid(hands) then cmd:SelectWeapon(hands) end
    end
end)
