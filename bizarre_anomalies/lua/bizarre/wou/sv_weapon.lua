-- This adapter is for the inspected Z-City SWEP contract only. Never change
-- a registered class, Primary table or a player's reserve to simulate failure.
local W,C=BZ.WOU,BZ.WOUConfig

local function native(x)
    local w=x.w
    if not W.Gun(w) or w:GetOwner()~=x.p or w.NoDrop or x.p.suiciding or w.deploy
        or x.p:GetNW2Bool('FloorReloading',false) or (x.p:GetNWFloat('willsuicide',0)>0) then return end
    local base=weapons.GetStored('homigrad_base')
    if not base or w.PrimaryShoot~=base.PrimaryShoot or w.FireBullet~=base.FireBullet then return end
    local rec=x.v.pending
    local original=rec and rec.weapon==w and rec.wrapper==w.Shoot and rec.old or w.Shoot
    local guard=W.guards[x.p]
    if guard and guard.weapon==w and guard.wrapper==original then original=guard.old end
    return original==base.Shoot and w.PrimaryAttack==base.PrimaryAttack and base
end

local function loaded(x)
    local w=x.w
    return native(x) and not w.reload and w.drawBullet==true and w:Clip1()>0 and w.Primary and w.Primary.Wait
        and not x.v.jam
end

local function ready(w,now)
    return w:CanUse() and w:CanPrimaryAttack() and (w.Primary.Next or 0)<=now
        and (w.Primary.NextFire or 0)<=now and w:GetNextPrimaryFire()<=now
end

local function detach(r)
    if IsValid(r.weapon) and r.weapon.Shoot==r.wrapper then r.weapon.Shoot=r.raw end
end

-- Interpose only for an actual +attack command on this player's current
-- HG instance. The caller owns the original method and can always proceed.
function W.Unguard(p)
    local guard=W.guards[p]
    if guard then detach(guard); W.guards[p]=nil end
end

function W.Guard(p)
    local w=p:GetActiveWeapon()
    if not W.Gun(w) or not W.Live(p) then return end
    local v=W.victims[p] or {}
    if (v.pending and v.pending.weapon) or not loaded({w=w,p=p,v=v}) then return end
    local r={weapon=w,old=w.Shoot,raw=w:GetTable().Shoot,expires=CurTime()+0.25}
    r.wrapper=function(self,override,...)
        if W.guards[p]==r then
            W.Unguard(p)
            if not override and self==w and self:GetOwner()==p and p:GetActiveWeapon()==w
                and not W.artificial[p] and p:KeyDown(IN_ATTACK) and not p:KeyDown(IN_USE)
                and CurTime()<=r.expires and ready(w,CurTime()) then
                local ok,blocked=pcall(W.BeforeShot,p,w,CurTime())
                if ok and blocked then return false end
                if not ok then ErrorNoHalt('[BZR WOU] shot guard '..tostring(blocked)..'\n') end
            end
        end
        return r.old(self,override,...)
    end
    W.guards[p]=r
    w.Shoot=r.wrapper
end

local function attach(r)
    local w=r.weapon
    r.raw=w:GetTable().Shoot
    r.old=w.Shoot
    r.wrapper=function(self,override,...)
        local p=self:GetOwner()
        if not override and r.v.pending==r and p==r.a.q and W.Live(p)
            and p:KeyDown(IN_ATTACK) and not p:KeyDown(IN_USE) and ready(self,CurTime()) then
            local ok,blocked=pcall(function()
                if not r.force then W.BeforeShot(p,self,CurTime(),true) end
                return W.Trigger(p,'shot')
            end)
            if not ok then
                W.Cancel(r.a,'adapter error')
                ErrorNoHalt('[BZR WOU] '..tostring(blocked)..'\n')
            elseif blocked then return false end
        end
        return r.old(self,override,...)
    end
    w.Shoot=r.wrapper
    return w.Shoot==r.wrapper
end

local function click(x,duration,slot)
    -- Deny only this instance's input. No bullet has been emitted, the round
    -- stays in the same simulated chamber. Reconcile any client prediction.
    local w=x.w
    local jam={weapon=w,ends=x.now+duration,owner=x.a.owner}
    x.v.jam=jam
    if slot=='failure' then
        jam.raw=w:GetTable().Shoot
        jam.old=w.Shoot
        jam.wrapper=function(self,override,...)
            if not override and x.v.jam==jam and CurTime()<jam.ends and self:GetOwner()==x.p then return false end
            return jam.old(self,override,...)
        end
        w.Shoot=jam.wrapper
    end
    W.WeaponSync(x.p,w,x.v.jam.ends,false)
    if not W.Cue(x.p,slot) then w:PrimaryShootEmpty() end
    return true
end

local function refusal(id,tier,min,duration,slot,cooldown)
    W.Register{id=id,category='weapon',tier=tier,min=min,cooldown=cooldown,short=true,trigger='shot',
        check=function(x)
            if not loaded(x) then return false,'unsupported or empty' end
            return true,x.w,x.p:KeyDown(IN_ATTACK) and 3 or 1
        end,
        arm=attach,cancel=detach,
        invalid=function(r) return r.weapon.Shoot~=r.wrapper end,
        run=function(x) return click(x,duration,slot) end}
end
refusal('misfire',1,15,0.32,'misfire',4)
refusal('weapon_jam',2,30,C.Jam,'failure',8)
refusal('weapon_failure',3,55,C.Failure,'failure',15)

W.Register{id='reload_failure',category='weapon',tier=2,min=30,cooldown=21,
    check=function(x)
        local base=native(x)
        local w=x.w
        -- Only a plain, still ongoing HG reload prior to InsertAmmo.
        if not base or w.Reload~=base.Reload or w.ReloadEnd~=base.ReloadEnd or w.CustomAmmoInsertEvent
            or not isnumber(w.reload) or not w.LastReload or w.reload<=x.now+0.2
            or w.LastReload>x.now or x.p:GetAmmoCount(w:GetPrimaryAmmoType())<=0 then return false,'not reloading' end
        return true,w,5
    end,
    run=function(x,w)
        w.reload=nil
        w.countevent=nil
        w.FakeSoundPlayed=nil
        w.FakeEventPlayed=nil
        w.dwr_reverbDisable=nil
        w.ReloadNext=x.now+0.45
        W.WeaponSync(x.p,w,0,true)
        return true
    end}

local function droppable(x,medical)
    local w=x.w
    if not IsValid(w) or not hg.drop or not (medical or W.Gun(w) or w.ismelee2) or w.NoDrop or w:GetOwner()~=x.p
        or w:GetClass():sub(1,10)=='weapon_bz_' or w.reload or w.sling or w.deploy or x.p.suiciding
        or x.p:GetNWFloat('willsuicide',0)>0 or not x.p:HasWeapon('weapon_hands_sh')
        or x.p:GetNetVar('handcuffed',false) or IsValid(w.fakeGun) then return false,'protected item' end
    if not x.p.inventory or not x.p.inventory.Weapons or x.p.inventory.Weapons[w:GetClass()]~=w then
        return false,'inventory mismatch'
    end
    return true,w
end
local function drop(x,w)
    hg.drop(x.p,w,nil,24)
    return true
end
W.Register{id='weapon_drop',category='weapon',tier=3,min=55,cooldown=30,check=droppable,run=drop}

-- HG CanPrimaryAttack requires a valid owner. Use the documented drop-only
-- fallback rather than forging an owner, impact, ammunition change or bullet.
W.Register{id='unfortunate_discharge',category='weapon',tier=3,min=60,cooldown=30,
    check=function(x)
        if not loaded(x) then return false,'not loaded' end
        return droppable(x)
    end,run=drop}

W.Register{id='betrayal_of_weapon',category='weapon',tier=2,min=35,cooldown=18,
    check=function(x)
        local ok,w=droppable(x)
        if not ok then return false,w end
        if not w.ismelee2 or not w.SetInAttack or not w.GetInAttack then return false,'need HG melee' end
        if not x.force and (x.reaction~='melee' or not w:GetInAttack()) then return false,'no active swing' end
        if not W.FlightRoom(x,0) then return false,'flight limit' end
        return true,w
    end,
    run=function(x,w)
        hg.drop(x.p,w,nil,55)
        w:SetInAttack(false)
        W.WatchDrop(x,w)
        return true
    end}

W.Register{id='accidental_discharge',category='weapon',tier=3,min=75,cooldown=32,weight=0.4,
    check=function(x)
        if not loaded(x) or not ready(x.w,x.now) or not x.w.GetTrace or x.w.UsePhysBullets
            or GetGlobalBool('PhysBullets_ReplaceDefault',false) or x.p:KeyDown(IN_USE)
            or x.p:KeyDown(IN_ATTACK) or x.speed<65 or not x.ground then return false,'not handling a compatible SWEP' end
        local ammo=hg.ammotypeshuy and hg.ammotypeshuy[x.w.Primary.Ammo]
        if not ammo or not ammo.BulletSettings or ammo.BulletSettings.IsBlank then return false,'no standard round' end
        return true,x.w
    end,
    run=function(x,w)
        -- One ordinary HG action, with a small random angular disturbance.
        -- Never derive its direction from a player or override charge/ammo gates.
        local old,raw=w.GetTrace,w:GetTable().GetTrace
        local jitter=Angle(math.Rand(-4,4),math.Rand(-5,5),0)
        local wrapper=function(self,...)
            local tr,pos,ang=old(self,...)
            if ang then ang=ang+jitter end
            return tr,pos,ang
        end
        local n=w:Clip1()
        W.artificial[x.p]=true
        w.GetTrace=wrapper
        local ok,err=pcall(w.PrimaryAttack,w,true)
        if IsValid(w) and w.GetTrace==wrapper then w.GetTrace=raw end
        W.artificial[x.p]=nil
        if not ok then error(err) end
        return IsValid(w) and w:Clip1()==n-1
    end}

W.Droppable=droppable
W.Loaded=loaded
W.Ready=ready

local function clearJam(v)
    local j=v.jam
    if j.wrapper then detach(j) end
    W.WeaponSync(v.q,j.weapon,0,false)
    v.jam=nil
end

function W.ClearEffects(v,owner)
    if v.slow and (not owner or v.slow.owner==owner) then
        v.slow=nil
        W.Effect(v.q,'slow',0,1)
    end
    if v.jam and (not owner or v.jam.owner==owner) then clearJam(v) end
    if v.steer and (not owner or v.steer.owner==owner) then
        local s=v.steer
        if IsValid(s.car) and s.car.steeringNeedNoise==s.ends then s.car.steeringNeedNoise=s.old end
        v.steer=nil
    end
end

function W.UpdateEffects(v,now)
    local q=v.q
    if v.down then W.ClearEffects(v); return end
    if v.slow and v.slow.ends<=now then v.slow=nil end
    if v.jam and (v.jam.ends<=now or not IsValid(v.jam.weapon) or v.jam.weapon:GetOwner()~=q) then
        clearJam(v)
    end
    if v.steer then
        local s=v.steer
        if now>=s.ends or not IsValid(s.car) or s.car:GetDriver()~=q then
            if IsValid(s.car) and s.car.steeringNeedNoise==s.ends then s.car.steeringNeedNoise=s.old end
            v.steer=nil
        end
    end
end
