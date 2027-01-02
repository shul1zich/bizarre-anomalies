local H,S=BZ.Hitman,BZ.Schultz
local flash={weapon_hg_flashbang_tpik=true,weapon_hg_flaszarya_tpik=true}
local safe={gmod_tool=true,gmod_camera=true,weapon_physgun=true,weapon_physcannon=true,
    weapon_hands_sh=true,weapon_hg_coolhands=true,weapon_fists=true}
local guns={weapon_pistol=true,weapon_357=true,weapon_shotgun=true,weapon_ar2=true,
    weapon_smg1=true,weapon_crossbow=true,weapon_rpg=true,weapon_frag=true,weapon_slam=true}
local function flashbang(w)
    return flash[w:GetClass()] or w.ENT=='ent_hg_grenade_flashbang' or w.ENT=='ent_hg_grenade_zarya'
end
function H.Medical(w)
    return w.ScrappersSlot=='Medicine' or w.Category=='ZCity Medicine' or w.Base=='weapon_bandage_sh'
        or w.Base=='weapon_hg_medicine_base' or w.Heal~=nil
end
function H.Forbidden(w)
    if not IsValid(w) then return false end
    local c=w:GetClass()
    if c==H.class or safe[c] or flashbang(w) or H.Medical(w)
        or w.Food or w.Eat or w.ScrappersSlot=='Food' then return false end
    if guns[c] or w.Base=='weapon_hg_grenade_tpik' or w.Category=='Weapons - Explosive'
        or BZ.Inverse.Explosive(c) or type(w.ENT)=='string' and BZ.Inverse.Explosive(w.ENT) then return true end
    local n=BZ.Inverse.config.weapons[c]
    if n then return n>=4 end
    if H.Melee(w) then return false end
    local primary=w.Primary
    return S.Kind(w)=='gun' or S.Kind(w)=='explosive' or w.Base=='homigrad_base'
        or w.Base=='arc9_base' or w.Base=='arccw_base' or w.Base=='tfa_gun_base'
        or primary and (tonumber(primary.Damage) or 0)>0 and (tonumber(primary.ClipSize) or -1)>0
end
local function armor(e)
    return IsValid(e) and (e.Base=='ent_zcity_armor_base' or e.HitBoxSet and e.Unwear
        or e:GetClass():find('^ent_armor_'))
end
function H.Shed(s)
    local p=s.p
    s.shedding=true
    local list={}
    for slot,key in pairs(p.armors or {}) do
        if hg.armor and hg.armor[slot] and hg.armor[slot][key] then list[#list+1]=key end
    end
    for _,key in ipairs(list) do
        -- Force is native HG, including ReciveData, material and durability.
        -- The manual drop command has a shared per-player cooldown.
        if hg.DropArmorForce then hg.DropArmorForce(p,key)
        elseif hg.DropArmor then hg.DropArmor(p,key) end
    end
    local equipment=p:GetNetVar('zc_equipment',{})
    for i=#equipment,1,-1 do
        local e=Entity(equipment[i])
        if armor(e) and e.WearOwner==p and e.Unwear then e:Unwear(p) end
    end
    s.shedding,s.checkArmor=nil,nil
end
local function watch(s)
    local p=s.p
    -- Server SetNetVar has no OnNetVarSet callback in Z-City. Watch only
    -- this owner. Wait until ENT:Wear has finished before calling Unwear.
    local set=p.SetNetVar
    s.rawSet=rawget(p:GetTable(),'SetNetVar')
    s.netBridge=function(self,k,v,...)
        if not s.shedding and (k=='zc_equipment' or k=='Armor') then s.checkArmor=true end
        -- HG handles F itself and returns false from PlayerSwitchFlashlight.
        -- Its own network write is still observable in either hook order.
        if k=='flashlight' and s.vanish and (not not self:GetNetVar(k,false))~=(not not v) then H.EndVanish(s) end
        return set(self,k,v,...)
    end
    p.SetNetVar=s.netBridge
end
local function hands(p)
    local w=p:GetWeapon('weapon_hands_sh')
    if not IsValid(w) then w=p:GetWeapon(H.class) end
    if IsValid(w) then p:SelectWeapon(w:GetClass()) end
end
local function grenades(s)
    local p,n=s.p,0
    for _,w in ipairs(p:GetWeapons()) do
        if flashbang(w) then
            n=n+math.max(0,w.count or 1)
            if not s.watched[w] then
                s.watched[w]=true
                w:CallOnRemove(H.id..s.uid,function(ent)
                    s.watched[ent]=nil
                    s.stockDirty=true
                end)
            end
        end
    end
    s.stock=n
    s.stockDirty=nil
end
function H.Refill(s,t,forced)
    grenades(s)
    if s.stock>=2 or not forced and s.due>t then return false end
    local p=s.p
    if IsValid(p.FakeRagdoll) or OverrideSpawn or not weapons.GetStored(H.flash) then return false end
    local w=p:GetWeapon(H.flash)
    if IsValid(w) then
        if w.ReadyToThrow or w.InThrowing or w.SpoonTime or w.TrappingRN or (w.count or 1)<1 then return false end
        w.count=(w.count or 1)+1
    else
        s.supplying=true
        w=p:Give(H.flash)
        s.supplying=nil
        if IsValid(w) and w:GetClass()~=H.flash then
            s.badSupply=true
            ErrorNoHalt('[HITMAN] '..H.flash..' replaced by '..w:GetClass()..'. Supply suspended.\n')
            return false
        end
        if not IsValid(w) or w:GetOwner()~=p then return false end
    end
    grenades(s)
    -- Only a supply receipt remains on the player, never a live timer or
    -- owner entry. Dropping and reapplying cannot mint another free use.
    p.BZHitmanRefill=t+H.supply
    s.due=p.BZHitmanRefill
    if hg.RenewInv then hg.RenewInv(p) end
    return true
end
function H.Issue(s)
    local p=s.p
    if IsValid(s.w) and s.w:GetOwner()==p and s.w:GetClass()==H.class then return true end
    if IsValid(p.FakeRagdoll) or OverrideSpawn then return false end
    local w=p:GetWeapon(H.class)
    if not IsValid(w) then
        s.giving=true
        w=p:Give(H.class,true)
        s.giving=nil
    end
    if not IsValid(w) or w:GetOwner()~=p or w:GetClass()~=H.class or not w.BZHitmanControl then return false end
    s.w=w
    return true
end
function H.Loadout(s,t)
    if not s.netBridge then watch(s) end
    H.Shed(s)
    s.due=math.max(s.p.BZHitmanRefill or 0,t)
    if not H.Refill(s,t) and s.stock>=2 then s.due=t+H.supply end
    local w=S.Held(s.p)
    if H.Forbidden(w) then hands(s.p) else H.DrawWeapon(s,w) end
end
function H.Inventory(s,t)
    local p=s.p
    if s.checkArmor then H.Shed(s) end
    if s.reject then
        for w in pairs(s.reject) do
            if IsValid(w) and w:GetOwner()==p and H.Forbidden(w) then
                if s.p:GetActiveWeapon()==w then hands(p) end
                -- Existing permanent / personal SWEPs remain locked in
                -- inventory. Return forced pickups to the world intact.
                if not w.NoDrop and not w.bigNoDrop then p:DropWeapon(w) end
            end
        end
        s.reject=nil
    end
    -- Reconcile once after a get-up or a loadout restore. Never keep
    -- giving a weapon that another inventory/class system has just removed.
    if s.checkGun and not IsValid(p.FakeRagdoll) and not OverrideSpawn then
        s.checkGun=nil
        H.Issue(s)
    end
    if s.stockDirty or (s.throwUntil or 0)>t then grenades(s) end
    if not s.badSupply and s.due<=t and s.stock<2 and (s.retryFlash or 0)<=t then
        s.retryFlash=t+1
        H.Refill(s,t)
    end
end
function H.TakeBack(s)
    for w in pairs(s.watched) do if IsValid(w) then w:RemoveCallOnRemove(H.id..s.uid) end end
    local p=s.p
    if IsValid(p) then
        if s.netBridge and p.SetNetVar==s.netBridge then p.SetNetVar=s.rawSet end
        local w=p:GetWeapon(H.class)
        if IsValid(w) and w.BZHitmanControl then p:StripWeapon(H.class) end
        if p.inventory and p.inventory.Weapons and p.inventory.Weapons[H.class] then
            p.inventory.Weapons[H.class]=nil
            p:SetNetVar('Inventory',p.inventory)
        end
    end
    if IsValid(s.w) and s.w:GetClass()==H.class and s.w.BZHitmanControl then s.w:Remove() end
    H.Unwrap(s)
end
local hooks=H.hooks
hooks.CanEquipArmor=function(p) if H.Active(p) then return false end end
hooks.PlayerUse=function(p,e) if H.Active(p) and armor(e) then return false end end
-- A fresh Give has neither flag. HG explicitly sets *both* to false
-- for loot taken from an inventory. Never consume a normal use/pickup.
local function knifeGrant(w)
    -- Also protect against unregistered knife packs. A hold type can
    -- prevent an unwanted switch, but never qualifies for a neck wound.
    return H.Knife(w) or (w.HoldType=='knife' or w.GetHoldType and w:GetHoldType()=='knife') and H.Melee(w)
end
local function automatic(p,w)
    return w.init==nil and w.IsSpawned==nil and not p.force_pickup and not OverrideSpawn
        and not (IN_USE and p:KeyDown(IN_USE)) and knifeGrant(w)
end
local function remember(s,w)
    s.issued=s.issued or {}
    s.issued[w:GetClass()]=true
end
hooks.PlayerCanPickupWeapon=function(p,w)
    if w:GetClass()==H.class then
        local s=H.owners[p]
        if not s or not (s.giving or w==s.w) then return false end
    else
        local s=H.Active(p)
        if not s then return end
        if H.Forbidden(w) then return false end
        if s.issued and s.issued[w:GetClass()] and automatic(p,w) then
            if H.debug then print('[HITMAN] blocked repeat grant',s.uid,w:GetClass()) end
            return false
        end
        -- PickupFunc can stack a second grenade into the existing SWEP
        -- without firing WeaponEquip on the recipient.
        if flashbang(w) then s.stockDirty=true end
    end
end
hooks.WeaponEquip=function(w,p)
    local s=H.owners[p]
    if s then
        -- HG pickupHuy selects and deploys a new weapon two frames
        -- later, even if AutoSwitchTo is false. Use its one-shot opt-out.
        local granted=automatic(p,w)
        if granted then remember(s,w) end
        if s.giving or s.supplying or granted then
            w.DontEquipInstantly=true
        end
        if H.debug then
            print('[HITMAN] equip',s.uid,w:GetClass(),w.PrintName,w.Base,w.weaponInvCategory,
                s.giving and 'control' or s.supplying and 'supply' or granted and 'automatic' or 'pickup')
            if granted then print(debug.traceback('[HITMAN] knife grant',2)) end
        end
    end
    if w:GetClass()==H.class then
        if not s or not (s.giving or s.w==w) then w:Remove() end
    elseif H.Active(p) then
        if H.Forbidden(w) then
            s.reject=s.reject or {}
            s.reject[w]=true
        elseif flashbang(w) then s.stockDirty=true end
    end
end
hooks.PlayerDroppedWeapon=function(p,w)
    local s=H.owners[p]
    if not s or not IsValid(w) then return end
    if flashbang(w) then
        s.stockDirty=true
        w:RemoveCallOnRemove(H.id..s.uid)
        s.watched[w]=nil
    end
    if knifeGrant(w) then remember(s,w) end
    if w==s.drawWeapon then H.Unwrap(s) end
    if w==s.w then s.w=nil end
end
hooks.PlayerSwitchWeapon=function(p,_,w)
    local s=H.Active(p)
    if not s then return end
    if H.debug and IsValid(w) then print('[HITMAN] switch',s.uid,w:GetClass(),w.Base,H.Forbidden(w)) end
    if H.Forbidden(w) then return true end
    H.DrawWeapon(s,w)
    s.held=nil
end
hooks.EntityFireBullets=function(ent)
    local p=ent:IsWeapon() and ent:GetOwner() or ent
    if H.Active(p) and H.Forbidden(ent:IsWeapon() and ent or S.Held(p)) then return false end
end
hooks.StartCommand=function(p,cmd)
    local s=H.Active(p)
    if not s then return end
    local w=S.Held(p)
    if not IsValid(w) then return end
    if s.held~=w then
        H.DrawWeapon(s,w)
        s.held=w
        s.block=H.Forbidden(w)
        s.flash=flashbang(w)
        s.med=H.Medical(w)
        s.hands=w:GetClass()=='weapon_hands_sh' or w:GetClass()=='weapon_hg_coolhands'
        s.attack=s.hands or s.flash or s.med or H.Melee(w) or w:GetClass()=='weapon_fists'
        if s.block then hands(p) end
    end
    if s.block then
        cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2); cmd:RemoveKey(IN_RELOAD)
        return
    end
    local primary,secondary=cmd:KeyDown(IN_ATTACK),cmd:KeyDown(IN_ATTACK2)
    if s.flash and (primary or secondary or w.ReadyToThrow) then s.throwUntil=CurTime()+1.5 end
    if not s.vanish or w==s.w or not s.attack then return end
    -- HG melee reports the accepted animation after its cooldown, block
    -- and stamina gates. A held key is not a new strike.
    if s.attackBridge and s.drawWeapon==w then return end
    -- Native medicine uses LMB for self and RMB for a patient. Do not
    -- consume the command or replace any Heal / PostHeal callback.
    local altAttack=secondary and not s.med and (not s.hands or p.PlayerClassName=='sc_infiltrator')
    if primary or altAttack or s.med and w.healsubject==p or s.flash and w.InThrowing then
        H.EndVanish(s)
    end
end
