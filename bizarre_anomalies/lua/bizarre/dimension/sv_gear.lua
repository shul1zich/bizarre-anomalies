-- HG's corpse inventory stores the actual weapon entities. Park only items
-- that can change hands. Bound SWEPs keep their owner and their Lua state.
local D=BZ.Dimension
local valid=IsValid
local function bound(w)
    local k=w:GetClass()
    return w.NoDrop or w.bigNoDrop or k==D.hands or k:find('^weapon_bz_')
        or k:find('^weapon_supe_') or k=='weapon_soldier_shield'
        or k=='weapon_vihorkov_hands' or k=='weapon_oosd_book'
end
local equipment={'zc_equipment','zc_equipment_slot','zc_equipment_by_hitbox'}
local function wear(from,to,gear)
    -- Same noChange path as TransferEquipment. The receiving entity owns
    -- the live arrays, including removals performed by ZB's loot menu.
    for _,i in ipairs(gear.zc_equipment) do
        local e=Entity(i)
        if valid(e) and e.Unwear and e.Wear then
            if valid(from) then e:Unwear(from,true,true) end
            e:Wear(to,true,true)
        end
    end
    for _,k in ipairs(equipment) do
        to:SetNetVar(k,gear[k])
        if valid(from) then from:SetNetVar(k,{}) end
    end
end
local function gearOf(e)
    local t={}
    for _,k in ipairs(equipment) do t[k]=e:GetNetVar(k,{}) end
    return t
end
local function copyMaterials(from,to)
    for _,name in pairs(from.armors or {}) do
        if type(name)=='string' then
            to:SetNWString('ArmorMaterials'..name,from:GetNWString('ArmorMaterials'..name,''))
            to:SetNWInt('ArmorSkins'..name,from:GetNWInt('ArmorSkins'..name,0))
        end
    end
end
function D.ParkGear(m)
    local p,r=m.p,m.rag
    local inv=p.inventory or {}
    local bag={Weapons={},Ammo=p:GetAmmo(),Attachments=inv.Attachments or {}}
    local g={bag=bag,armor=p.armors or {},durability=p.armors_health or {},equipment=gearOf(p),
        keep={},items={},bands=p.bandaged_limbs}
    m.gear=g
    for k,v in pairs(inv.Weapons or {}) do
        if not valid(v) and (type(v)=='table' or v==true) then bag.Weapons[k]=v end
    end
    -- Never reuse inventory.Weapons: PlayerDroppedWeapon edits it in place.
    for _,w in ipairs(p:GetWeapons()) do
        local k=w:GetClass()
        if w.RemoveFake then w:RemoveFake() end
        if bound(w) then
            -- CalculateWeight iterates all weapons, including a locked
            -- anomaly SWEP. Keep both duelists at bat + hands weight.
            g.keep[w]={weight=w.weight}
            if k~=D.hands then w.weight=0 end
        else
            g.items[w]={class=k,spawned=w.IsSpawned,instant=w.DontEquipInstantly}
            bag.Weapons[k]=w
            p:DropWeapon(w)
            if not valid(w) or w:GetOwner()==p then error('could not detach '..k) end
            w:SetNoDraw(true)
            w:DrawShadow(false)
            w:AddSolidFlags(FSOLID_NOT_SOLID)
            w:SetPos(r:GetPos())
            w:SetParent(r)
        end
    end
    r.inventory=bag
    r:SetNetVar('Inventory',bag)
    r.armors,r.armors_health=g.armor,g.durability
    r:SetNetVar('Armor',r.armors)
    copyMaterials(p,r)
    r.bandaged_limbs=g.bands
    r:SetNetVar('bandaged_limbs',g.bands or {})
    g.worn=true
    wear(p,r,g.equipment)
    p.inventory={Weapons={},Ammo={},Attachments={}}
    p:SetNetVar('Inventory',p.inventory)
    p:RemoveAllAmmo()
    p.armors,p.armors_health={},{}
    p:SyncArmor()
    p.bandaged_limbs=nil
    p:SetNetVar('bandaged_limbs',{})
end
local function issue(m,class)
    m.issuing=class
    local w=m.p:Give(class,true)
    m.issuing=nil
    if not valid(w) or w:GetOwner()~=m.p or w:GetClass()~=class then error('could not issue '..class) end
    D.Mark(m.session,w)
    return w
end
function D.Arm(m)
    local p=m.p
    -- LegAttack uses this SWEP as the kick inflictor even while holding a bat.
    if not p:HasWeapon(D.hands) then m.hands=issue(m,D.hands) end
    if p:HasWeapon(D.bat) then error('original bat did not leave inventory') end
    m.bat=issue(m,D.bat)
    m.bat.NoDrop,m.bat.bigNoDrop=true,true
    p:SelectWeapon(D.bat)
end
function D.Disarm(m)
    local p=m.p
    m.issuing=nil
    -- Drop before removing so a looted/returned bat of the same class
    -- cannot be stripped by a deferred class-wide StripWeapon.
    local function remove(w)
        if not valid(w) then return end
        if valid(w.fakeGun) then D.Mark(m.session,w.fakeGun) end
        if w.RemoveFake then D.Protect(w.RemoveFake,w) end
        if valid(p) and w:GetOwner()==p then p:DropWeapon(w) end
        if valid(w) then w:Remove() end
    end
    -- WeaponEquip may have fired before Give threw or returned NULL.
    -- Reclaim by identity as well as by the two successfully issued handles.
    for _,w in ipairs(p:GetWeapons()) do
        if w.BZPocket==m.session.id then D.Protect(remove,w) end
    end
    D.Protect(remove,m.bat)
    D.Protect(remove,m.hands)
    if m.extra then for w in pairs(m.extra) do D.Protect(remove,w) end end
end
local function take(p,w,x)
    if w:GetOwner()==p then return end
    if valid(w:GetOwner()) then return end
    w:SetParent(NULL)
    w:SetPos(p:GetPos())
    w:SetNoDraw(false)
    w:DrawShadow(true)
    w:RemoveSolidFlags(FSOLID_NOT_SOLID)
    w.IsSpawned=false
    if p:HasWeapon(x.class) then w.IsSpawned=true;return end
    w.DontEquipInstantly=true
    local prev=p.force_pickup
    p.force_pickup=true
    D.Protect(p.PickupWeapon,p,w)
    p.force_pickup=prev
    w.DontEquipInstantly=x.instant
    if w:GetOwner()~=p then w.IsSpawned=true else w.IsSpawned=x.spawned end
end
function D.ReturnGear(m)
    local g,p,r=m.gear,m.p,m.rag
    if not g or not valid(p) then return end
    for w,x in pairs(g.keep) do
        if valid(w) then w.weight=x.weight end
    end
    local held=valid(r) and r.inventory or g.bag
    held=held or g.bag
    if g.worn then D.Protect(wear,r,p,valid(r) and gearOf(r) or g.equipment) end
    if valid(r) then copyMaterials(r,p) end
    p.armors=valid(r) and r.armors or g.armor
    p.armors_health=valid(r) and r.armors_health or g.durability
    if valid(r) then p.bandaged_limbs=r.bandaged_limbs else p.bandaged_limbs=g.bands end
    p:SetNetVar('bandaged_limbs',p.bandaged_limbs or {})
    p:SyncArmor()
    p.inventory={Weapons={},Attachments=held.Attachments or {},Ammo={}}
    p:RemoveAllAmmo()
    for w,x in pairs(g.items) do
        -- HG removes the key before pickup, even if the thief drops it.
        if valid(w) and held.Weapons and held.Weapons[x.class]==w then D.Protect(take,p,w,x) end
    end
    -- PickupWeapon may give default ammo. The rag's remaining stacks win.
    p:RemoveAllAmmo()
    for k,n in pairs(held.Ammo or {}) do p:SetAmmo(n,k) end
    for k,v in pairs(held.Weapons or {}) do
        if v==true then p.inventory.Weapons[k]=v end
    end
    hg.RenewInv(p)
    if valid(r) then
        r.inventory=nil
        r:SetNetVar('Inventory',{})
    end
    if valid(m.weapon) and m.weapon:GetOwner()==p then p:SelectWeapon(m.weapon:GetClass())
    elseif p:HasWeapon(D.hands) then p:SelectWeapon(D.hands) end
end
