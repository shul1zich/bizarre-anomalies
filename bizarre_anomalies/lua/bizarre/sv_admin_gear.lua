-- Only the four registered weapon cards use this path. Keep the existing
-- BZR player flags as the replicated view, never as the authority to strip.
local A=BZ.Admin
local G={}
local id='BZ.Admin.Gear'
local pending={}
local function stored(e,class)
    local inv=IsValid(e) and e.inventory
    return inv and inv.Weapons and inv.Weapons[class]
end
local function live(w,class)
    return IsValid(w) and w:GetClass()==class and not (w.IsMarkedForDeletion and w:IsMarkedForDeletion())
end
local function find(p,class)
    local w=p:GetWeapon(class)
    if live(w,class) and w:GetOwner()==p then return w end
    -- A live Fake and the short get-up transition can park a real entity
    -- in the body inventory. Never count a corpse, virtual item or stale
    -- table entry for a weapon now lying on the ground or owned by a thief.
    local rag=p.FakeRagdoll
    if not IsValid(rag) then rag=p:GetNWEntity('FakeRagdoll') end
    if not IsValid(rag) then rag=p.FakeRagdollOld end
    if not IsValid(rag) then return end
    local function onBody(item)
        if not live(item,class) then return end
        local owner=item:GetOwner()
        if owner==p or owner==rag or not IsValid(owner) and item:GetParent()==rag then return item end
    end
    return onBody(w) or onBody(stored(rag,class)) or onBody(stored(p,class)),rag
end
local function set(p,class,on)
    if BZ.AnomalyActive(p,class)~=on then BZ.SetAnomalyActive(p,class,on) end
end
-- WeaponEquip is called before Source assigns the owner. Drop, destruction
-- and FakeUp may also take place in the same frame. Read the committed state.
local function defer(p)
    if not IsValid(p) or not p:IsPlayer() or pending[p] then return end
    pending[p]=true
    timer.Simple(0,function()
        if not pending[p] then return end
        pending[p]=nil
        if BZ.Admin==A and IsValid(p) then G.Refresh(p) end
    end)
end
local function removed(_,p) defer(p) end
local function sync(p,class)
    local w=p:Alive() and find(p,class)
    if w and w.BZRTrackedOwner~=p then
        w.BZRTrackedOwner=p
        w:CallOnRemove(id,removed,p)
    end
    set(p,class,not not w)
    return w
end
function G.Refresh(p)
    for class in pairs(A.weapon) do sync(p,class) end
end
local function forget(e,class,w)
    if stored(e,class)~=w then return end
    e.inventory.Weapons[class]=nil
    e:SetNetVar('Inventory',e.inventory)
end
local function strip(p,class,w,rag)
    -- Removing this exact instance runs the native SWEP's OnRemove cleanup
    -- (mirror link, time erasure, calamity). Never reset another owner's power.
    forget(p,class,w)
    forget(rag,class,w)
    w:Remove()
    set(p,class,false)
    defer(p)
end
function G.Toggle(p,class,admin)
    local w,rag=find(p,class)
    if w then
        strip(p,class,w,rag)
        return true,'admin.removed'
    end
    if not weapons.GetStored(class) then return false,'admin.loading' end
    local give=A.weapon[class].give
    if isfunction(give) then give(p,admin) else p:Give(class) end
    local held=sync(p,class)
    defer(p)
    return not not held,'admin.given'
end
function G.Remove(p,class)
    local w,rag=find(p,class)
    if w then strip(p,class,w,rag) end
end
function G.Reset()
    -- Some modules reset active effects but leave an unused SWEP intact.
    for _,p in ipairs(player.GetAll()) do
        for class in pairs(A.weapon) do
            local w,rag
            if p:Alive() then w,rag=find(p,class) end
            if w then strip(p,class,w,rag) else set(p,class,false) end
        end
    end
end

hook.Add('WeaponEquip',id,function(w,p)
    if A.weapon[w:GetClass()] then defer(w.BZRTrackedOwner); defer(p) end
end)
hook.Add('PlayerDroppedWeapon',id,function(p,w)
    if IsValid(w) and A.weapon[w:GetClass()] then defer(p) end
end)
for _,event in ipairs({'Fake','Fake Up','Player Getup','PlayerSpawn','Player Spawn','ItemsTransfered','ItemsRemoved'}) do
    hook.Add(event,id,defer)
end
local function death(p)
    pending[p]=nil
    if IsValid(p) and not OverrideSpawn then
        for class in pairs(A.weapon) do set(p,class,false) end
    end
end
hook.Add('PlayerDeath',id,death)
hook.Add('PlayerSilentDeath',id,death)
hook.Add('PlayerDisconnected',id,function(p) pending[p]=nil end)
return G
