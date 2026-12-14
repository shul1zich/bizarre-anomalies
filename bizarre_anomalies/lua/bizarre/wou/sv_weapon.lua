-- This adapter is for the inspected Z-City SWEP contract only. Never change
-- a registered class or Primary table.
local W,C=BZ.WOU,BZ.WOUConfig

local spill,clearJam
local function native(x)
    local w=x.w
    if not W.Gun(w) or w:GetOwner()~=x.p or x.p.suiciding or w.deploy
        or x.p:GetNW2Bool('FloorReloading',false) or (x.p:GetNWFloat('willsuicide',0)>0) then return end
    local base=weapons.GetStored('homigrad_base')
    if not base or not isfunction(w.Shoot) or not isfunction(w.PrimaryAttack) or not isfunction(w.FireBullet)
        or not w.Primary or not w.Clip1 or not w.SetClip1 then return end
    return base
end

local function loaded(x)
    local w=x.w
    return native(x) and not w.reload and w:Clip1()>0 and w.Primary and w.Primary.Wait
        and not (x.v.jam and x.v.jam.weapon==w and x.v.jam.ends>x.now)
end

local function chamber(w)
    if type(w.Drum)=='table' then return w.Drum[1]==1 end
    return not not w.drawBullet
end
local function ready(w,now)
    return chamber(w) and (not w.CanUse or w:CanUse()) and (not w.CanPrimaryAttack or w:CanPrimaryAttack())
        and (not w.GetNextPrimaryFire or w:GetNextPrimaryFire()<=now) and (w.Primary.Next or 0)<=now and (w.Primary.NextFire or 0)<=now
end

-- Use the normal server Shoot path so HG handles firing modes. Also verify
-- ownership, loaded chamber, real ammo and cadence; no forced client input.
function W.ArtificialReady(w,now)
    return IsValid(w) and w.Primary and w.Clip1 and not w.reload and not w.deploy and w:Clip1()>0
        and chamber(w) and (not w.CanUse or w:CanUse())
        and (not w.GetNextPrimaryFire or w:GetNextPrimaryFire()<=now) and (w.Primary.Next or 0)<=now and (w.Primary.NextFire or 0)<=now
end
function W.LaunchCount(p)
    local v=W.victims[p]
    return v and (v.physSetup or 0)+(v.enginePost or 0) or 0
end
function W.ArtificialShot(p,w,now)
    local v=W.victims[p]
    if not W.ArtificialReady(w,now) or w:GetOwner()~=p or p:GetActiveWeapon()~=w
        or (v and v.jam and v.jam.weapon==w and v.jam.ends>now) then return false end
    local clip=w:Clip1()
    local launches=W.LaunchCount(p)
    -- FireBullet returns early without a muzzle, but PrimaryShoot still
    -- spends ammo. Refuse before touching the SWEP in that state.
    if w.GetMuzzleAtt and w.GetWeaponEntity then
        local model=w:GetWeaponEntity()
        if not IsValid(model) or not w:GetMuzzleAtt(model,true) then return nil end
    end
    W.Unguard(p)
    local previous=W.artificial[p]; W.artificial[p]=true
    local ok,ret=pcall(w.Shoot,w,false)
    W.artificial[p]=previous
    if not ok then ErrorNoHalt('[BZR WOU] artificial shot '..tostring(ret)..'\n'); return nil end
    if not IsValid(w) then return nil end
    local fired=W.LaunchCount(p)>launches
    if not fired and w:Clip1()==clip then return false end
    if not fired or w:Clip1()~=clip-1 then
        W.WeaponSync(p,w,0,false)
        return nil -- ambiguous result: never retry or manufacture a presentation
    end
    -- Shoot() was called directly. Bystanders need one native replication.
    net.Start('hgwep shoot'); net.WriteEntity(w); net.WriteBool(true); net.WriteBool(true)
    net.SendOmit(p)
    W.WeaponSync(p,w,0,false,true)
    return true
end

local function detach(r)
    if IsValid(r.weapon) then
        if r.weapon.Shoot==r.wrapper then r.weapon.Shoot=r.raw end
        if r.primaryWrapper and r.weapon.PrimaryAttack==r.primaryWrapper then r.weapon.PrimaryAttack=r.primaryRaw end
    end
end

-- One reusable guard per equipped HG instance. Detach before delegating
-- to the original to avoid re-entering the guard through PrimaryAttack.
function W.Unguard(p)
    local guard=W.guards[p]
    if guard then detach(guard); W.guards[p]=nil end
end

function W.Guard(p)
    local w=p:GetActiveWeapon()
    if not W.Live(p) or not IsValid(w) then return end
    local normal=W.Gun(w)
    local fallback=not normal and (w.ishgweapon or w.Base=='homigrad_base' or (weapons.IsBasedOn and weapons.IsBasedOn(w:GetClass(),'homigrad_base')))
        and not w.ismelee2 and not w.ENT and not w.Heal and w.Primary and isfunction(w.PrimaryAttack)
        and w.Clip1 and w.SetClip1 and w:Clip1()>0 and not w.reload and not w.deploy
    if not normal and not fallback then return end
    local v=W.victims[p] or {}
    local old=W.guards[p]
    if old and old.weapon==w and w.PrimaryAttack==old.primaryWrapper and (not normal or w.Shoot==old.wrapper) then
        old.expires=CurTime()+0.25
        return
    end
    W.Unguard(p)
    if (v.pending and v.pending.weapon) or v.jam and v.jam.weapon==w
        or (normal and not loaded({w=w,p=p,v=v,now=CurTime()})) then return end
    local r={weapon=w,old=w.Shoot,raw=rawget(w:GetTable(),'Shoot'),expires=CurTime()+0.25}
    r.wrapper=function(self,override,...)
        if W.guards[p]==r then
            W.Unguard(p)
            if self==w and self:GetOwner()==p and p:GetActiveWeapon()==w
                and not W.artificial[p] and not p:KeyDown(IN_USE)
                and CurTime()<=r.expires and ready(w,CurTime()) then
                local ok,blocked=pcall(W.BeforeShot,p,w,CurTime())
                if ok and blocked then return false end
                if not ok then ErrorNoHalt('[BZR WOU] shot guard '..tostring(blocked)..'\n') end
            end
        end
        return r.old(self,override,...)
    end
    -- Cover custom PrimaryAttack implementations as well as direct Shoot calls.
    r.primaryOld=w.PrimaryAttack; r.primaryRaw=rawget(w:GetTable(),'PrimaryAttack')
    r.primaryWrapper=function(self,...)
        if W.guards[p]==r and not W.artificial[p] and self==w and w:GetOwner()==p
            and p:GetActiveWeapon()==w and not p:KeyDown(IN_USE) and ready(w,CurTime()) then
            W.Unguard(p)
            local ok,blocked=pcall(W.BeforeShot,p,w,CurTime())
            if ok and blocked then return false end
            if not ok then ErrorNoHalt('[BZR WOU] primary guard '..tostring(blocked)..'\n') end
        end
        -- HG normally excludes the shooter from its own replicated Shoot.
        -- Include it only if this command was already prediction gated.
        local press=W.presses[p]
        if normal and W.gates[p] and (not press or press.gated) and self:GetOwner()==p then
            local n,launches=self:Clip1(),W.LaunchCount(p)
            -- SCHULTZ already confirms B32 itself. A second PrimaryShoot
            -- presentation here would also play the ordinary .357 report.
            local six=self:GetClass()=='weapon_bz_schultz' and self:GetNWBool('BZ.S.Six',false)
            local result=r.primaryOld(self,false)
            if IsValid(self) and self:Clip1()<n then
                local own=not (game and game.SinglePlayer and game.SinglePlayer())
                W.WeaponSync(p,self,0,false,own and not six and W.LaunchCount(p)>launches)
            end
            return result
        end
        return r.primaryOld(self,...)
    end
    W.guards[p]=r
    if normal then w.Shoot=r.wrapper end; w.PrimaryAttack=r.primaryWrapper
end

local function attach(r)
    local w=r.weapon
    r.raw=rawget(w:GetTable(),'Shoot')
    r.old=w.Shoot
    r.wrapper=function(self,override,...)
        local p=self:GetOwner()
        if r.v.pending==r and p==r.a.q and W.Live(p)
            and not W.artificial[p] and not p:KeyDown(IN_USE) and ready(self,CurTime()) then
            local ok,blocked=pcall(function()
                if not r.force and W.BeforeShot(p,self,CurTime(),true) then return true end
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
    W.Unguard(x.p)
    if x.v.jam then clearJam(x.v) end
    local ends=x.now+duration
    if W.LastCalamity(x.a,x.now) then ends=math.min(ends,x.a.lastEnd) end
    local jam={weapon=w,ends=ends,owner=x.a.owner,manual=duration==C.Jam}
    x.v.jam=jam
    if isfunction(w.Shoot) then
        jam.raw=rawget(w:GetTable(),'Shoot')
        jam.old=w.Shoot
        jam.wrapper=function(self,override,...)
            if x.v.jam==jam and CurTime()<jam.ends and self:GetOwner()==x.p then return false end
            return jam.old(self,override,...)
        end
        w.Shoot=jam.wrapper
    end
    if isfunction(w.PrimaryAttack) then
        jam.primaryRaw=rawget(w:GetTable(),'PrimaryAttack'); jam.primaryOld=w.PrimaryAttack
        jam.primaryWrapper=function(self,...)
            if x.v.jam==jam and CurTime()<jam.ends and self:GetOwner()==x.p then return false end
            return jam.primaryOld(self,...)
        end
        w.PrimaryAttack=jam.primaryWrapper
    end
    W.WeaponSync(x.p,w,x.v.jam.ends,false)
    if w:Clip1()==0 then x.v.syncEmpty={w=w,at=x.now+0.2,owner=x.a.owner} end
    if not W.Cue(x.p,slot) then
        local ok=w.PrimaryShootEmpty and pcall(w.PrimaryShootEmpty,w)
        if not ok and w.EmitSound then w:EmitSound('weapons/pistol/pistol_empty.wav',65,100,0.8) end
    end
    return true
end

function W.FirstMisfire(p,w,a,now,duration)
    local v=W.Victim(p)
    local x={p=p,w=w,a=a,v=v,now=now}
    if not W.Gun(w) or w:GetOwner()~=p or not w.Clip1 or w:Clip1()<=0 then return false end
    if v.jam and v.jam.ends>now and v.jam.weapon==w then return true end
    if v.jam then clearJam(v) end
    a.reaction='command shot / misfire'
    return click(x,duration or 0.55,duration and duration>=1 and 'failure' or 'misfire')
end

local function removeRounds(w,n)
    local before=w:Clip1(); n=math.min(before,math.max(0,n))
    if n<=0 then return 0 end
    if type(w.Drum)=='table' then
        local remaining=n
        for i,value in ipairs(w.Drum) do
            if value==1 and remaining>0 then w.Drum[i]=0; remaining=remaining-1 end
        end
        if w.SendDrum then w:SendDrum() end
    end
    w:SetClip1(before-n)
    local taken=math.Clamp(before-w:Clip1(),0,n)
    if w:Clip1()==0 then w.drawBullet=false end
    if w.SetNWInt then w:SetNWInt('Clip1',w:Clip1()) end
    return taken
end
function W.EmptyFallback(p,w,a,now,marked)
    if not IsValid(w) or w:GetOwner()~=p or not w.Clip1 or not w.SetClip1 or w:Clip1()<=0 then return false end
    local n=removeRounds(w,w:Clip1())
    if spill and not w.BZVirtualReserve then pcall(spill,{p=p},w,n) end
    local v=W.Victim(p)
    if v.jam then clearJam(v) end
    click({p=p,w=w,a=a,v=v,now=now},marked and C.Jam or 0.55,'misfire')
    a.reaction='magazine disabled ('..n..')'
    return true
end
local function refusal(id,duration,slot,cooldown)
    W.Register{id=id,category='weapon',cooldown=cooldown,short=true,trigger='shot',
        check=function(x)
            if not loaded(x) then return false,'unsupported or empty' end
            return true,x.w,x.p:KeyDown(IN_ATTACK) and 3 or 1
        end,
        arm=attach,cancel=detach,
        invalid=function(r) return r.weapon.Shoot~=r.wrapper end,
        run=function(x) return click(x,duration,slot) end}
end
refusal('misfire',0.55,'misfire',0.7)
refusal('weapon_jam',C.Jam,'failure',8)

-- Z-City sh_ammostuff registers ent_ammo_<internal key>. ammo_base:Use
-- gives exactly entity.AmmoCount of entity.AmmoType. No fake or duplicate rounds.
spill=function(x,w,count)
    if count<=0 or not ents or not scripted_ents or not scripted_ents.GetStored then return false end
    local ammo=hg.ammotypeshuy and hg.ammotypeshuy[w.Primary.Ammo]
    local ammoID=w:GetPrimaryAmmoType()
    local name=game and game.GetAmmoName and ammoID>=0 and game.GetAmmoName(ammoID)
    local class=ammo and ammo.name and 'ent_ammo_'..ammo.name
    if (not class or not scripted_ents.GetStored(class)) and name then
        class='ent_ammo_'..string.lower(name:gsub(' ',''))
    end
    local stored=class and scripted_ents.GetStored(class)
    if not stored or not stored.t or stored.t.Base~='ammo_base' then return false end
    if stored.t.AmmoType and game and game.GetAmmoID and game.GetAmmoID(stored.t.AmmoType)~=ammoID then return false end
    local live=0
    for e in pairs(W.pickups) do
        if IsValid(e) then live=live+1 else W.pickups[e]=nil end
    end
    if live>=C.MaxPickups or not W.EdictRoom() then return false end
    local pos=x.p:GetPos()+Vector(0,0,12)+x.p:GetAimVector()*22
    local ext=Vector(8,8,8)
    local tr=util.TraceHull({start=x.p:WorldSpaceCenter(),endpos=pos,mins=-ext,maxs=ext,filter={x.p,w},mask=MASK_SOLID})
    if tr.StartSolid or tr.Hit then return false end
    local e=ents.Create(class)
    if not IsValid(e) then return false end
    e.AmmoCount=count
    e:SetPos(pos)
    local spawned=pcall(e.Spawn,e)
    if not spawned and IsValid(e) then e:Remove() end
    if not IsValid(e) then return false end
    W.pickups[e]=true
    e.AmmoCount=count
    local ph=e:GetPhysicsObject()
    if IsValid(ph) then ph:Wake(); ph:SetVelocity(x.p:GetAimVector()*75+Vector(0,0,40)) end
    return true
end
local function ammoFailure(id,cd,reserve)
    W.Register{id=id,category='weapon',short=true,cooldown=cd,trigger='shot',
        check=function(x)
            if not loaded(x) or not x.w.SetClip1 then return false,'unsupported or empty' end
            if reserve and (not x.p.SetAmmo or not x.p.GetAmmoCount or x.w:GetPrimaryAmmoType()<0) then return false,'unsupported reserve' end
            return true,x.w,2
        end,arm=attach,cancel=detach,invalid=function(r) return r.weapon.Shoot~=r.wrapper end,
        run=function(x)
            local w=x.w
            local loss=removeRounds(w,w:Clip1())
            local removed=0
            if reserve then
                local ammo=w:GetPrimaryAmmoType()
                local before=x.p:GetAmmoCount(ammo)
                x.p:SetAmmo(0,ammo)
                removed=math.Clamp(before-x.p:GetAmmoCount(ammo),0,before)
            end
            -- Empty the actual chambers, but only real inventory ammo can
            -- become loot when SCHULTZ refills from a virtual reserve.
            local ok,pickup=pcall(spill,x,w,removed+(w.BZVirtualReserve and 0 or loss))
            x.a.ammo=id..' / lost clip='..loss..' reserve='..removed..' pickup='..tostring(ok and pickup)
            x.a.reaction=x.a.ammo
            return click(x,0.45,'misfire')
        end}
end
ammoFailure('magazine_failure',25)
ammoFailure('empty_hope',60,true)

W.Register{id='reload_failure',category='weapon',cooldown=21,
    check=function(x)
        local base=native(x)
        local w=x.w
        -- Only a plain, still ongoing HG reload prior to InsertAmmo.
        if not base or w.Reload~=base.Reload or w.ReloadEnd~=base.ReloadEnd or w.CustomAmmoInsertEvent
            or not isnumber(w.reload) or not w.LastReload or w.reload<=x.now+0.2
            or w.LastReload>x.now or (not w.BZVirtualReserve and x.p:GetAmmoCount(w:GetPrimaryAmmoType())<=0) then return false,'not reloading' end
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
        or w:GetClass():sub(1,10)=='weapon_bz_' or (not medical and (w.reload or w.sling or w.deploy)) or x.p.suiciding
        or x.p:GetNWFloat('willsuicide',0)>0 or not x.p:HasWeapon('weapon_hands_sh')
        or x.p:GetNetVar('handcuffed',false) or (not medical and IsValid(w.fakeGun)) then return false,'protected item' end
    return true,w
end
local function drop(x,w)
    if w.ismelee2 and w.SetInAttack then w:SetInAttack(false) end
    hg.drop(x.p,w,nil,x.reaction=='melee' and 55 or 24)
    return true
end
W.Register{id='weapon_drop',category='weapon',cooldown=30,check=droppable,run=drop}

-- Observe the real dropped item until HG releases ownership.
W.Register{id='unfortunate_discharge',category='weapon',cooldown=12,
    check=function(x)
        if not loaded(x) then return false,'not loaded' end
        if not W.FlightRoom(x,0) then return false,'flight limit' end
        return droppable(x)
    end,run=function(x,w)
        hg.drop(x.p,w,nil,90); W.WatchDrop(x,w,'unfortunate_discharge'); return true
    end}

W.Register{id='loose_weapon',category='weapon',cooldown=6,
    check=function(x)
        if not W.FlightRoom(x,0) then return false,'flight limit' end
        if not ents or not ents.FindInSphere then return false,'no world search' end
        local best,dist
        W.World(x.v,x.now,false)
        local cache=x.v.cache
        for _,w in ipairs(cache and cache.loose or {}) do
            if W.Gun(w) and w:Clip1()>0 and chamber(w) and not w.reload and not IsValid(w:GetOwner())
                and not IsValid(w:GetParent()) and not w:IsPlayerHolding() and not W.Carried(x,w) and not BZ.Mandom.IsProtected(w)
                and not constraint.HasConstraints(w) and (W.reserved[w] or 0)<=x.now then
                local ph=w:GetPhysicsObject(); local d=w:WorldSpaceCenter():DistToSqr(x.p:WorldSpaceCenter())
                if IsValid(ph) and ph:IsMotionEnabled() and d>16^2 and d<=600^2 and (not dist or d<dist)
                    and W.PathBudget(x.now) then
                    local tr=util.TraceLine({start=w:WorldSpaceCenter(),endpos=x.p:WorldSpaceCenter(),mask=MASK_SOLID,filter=w})
                    if not tr.StartSolid and (not tr.Hit or tr.Entity==x.p) then best=w; dist=d end
                end
            end
        end
        return best~=nil,best or 'need a loaded loose HG gun'
    end,
    run=function(x,w)
        if not W.LegShot(w,x.p,x.a,false) then return false end
        W.reserved[w]=x.now+8
        x.a.path='loose_weapon / simulated shot completed'; x.a.source='loose HG'
        return true
    end}

W.Register{id='accidental_discharge',category='weapon',cooldown=30,weight=0.4,
    check=function(x)
        if not loaded(x) then return false,'weapon not loaded or busy' end
        if not W.ArtificialReady(x.w,x.now) then return false,'weapon cooldown or chamber' end
        if not x.w.GetTrace or (not x.force and (x.p:KeyDown(IN_USE) or x.p:KeyDown(IN_ATTACK))) then return false,'aim/input unavailable' end
        local ammo=hg.ammotypeshuy and hg.ammotypeshuy[x.w.Primary.Ammo]
        if not ammo or not ammo.BulletSettings or ammo.BulletSettings.IsBlank then return false,'no standard round' end
        return true,x.w
    end,
    run=function(x,w)
        return W.LegShot(w,x.p,x.a,true)
    end}

W.Droppable=droppable

clearJam=function(v)
    local j=v.jam
    if j.wrapper or j.primaryWrapper then detach(j) end
    W.WeaponSync(v.q,j.weapon,0,false)
    v.jam=nil
end

function W.ClearEffects(v,owner,down)
    if v.syncEmpty and (not owner or v.syncEmpty.owner==owner) then v.syncEmpty=nil end
    if not down or not v.symptom or v.symptom.kind~='blackout' then W.StopSymptom(v,owner) end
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

function W.ClearJamInput(p,cmd,now)
    local v=W.victims[p]; local j=v and v.jam
    if not j or not j.manual then return end
    if p:GetActiveWeapon()~=j.weapon or not cmd.KeyDown or not IN_RELOAD or not cmd:KeyDown(IN_RELOAD) then
        j.clearAt=nil; return
    end
    cmd:RemoveKey(IN_RELOAD)
    j.clearAt=j.clearAt or now+1
    if now>=j.clearAt then clearJam(v) end
end
function W.UpdateEffects(v,now)
    local q=v.q
    if v.down then
        W.ClearEffects(v,nil,true)
        W.StepSymptom(v,now)
        return
    end
    local sync=v.syncEmpty
    if sync and now>=sync.at then
        v.syncEmpty=nil
        local w=sync.w
        if IsValid(w) and w:GetOwner()==q and w:Clip1()==0 and not w.reload then
            if type(w.Drum)=='table' and w.SendDrum then w:SendDrum() end
            W.WeaponSync(q,w,v.jam and v.jam.weapon==w and v.jam.ends or 0,false)
        end
    end
    W.StepSymptom(v,now)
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

-- The same pre-simulation input interception used by EVADE. Server authority
-- is the user command; the short replicated jam suppresses client prediction.
function W.CommandShot(p,cmd,now)
    if not cmd.KeyDown or not cmd:KeyDown(IN_ATTACK) or not W.Live(p) or W.Forced(p,now)
        or W.artificial[p] or W.InputArtificial(p,now) or cmd:KeyDown(IN_USE) then return false end
    local w=p:GetActiveWeapon()
    if not IsValid(w) or w:GetOwner()~=p or w.ismelee2 or w.ENT or w.Heal or not w.Primary or not w.Clip1 or w:Clip1()<=0 then return false end
    local nativeGun=W.Gun(w)
    if not nativeGun and not (w.ishgweapon or w.Base=='homigrad_base' or (weapons.IsBasedOn and weapons.IsBasedOn(w:GetClass(),'homigrad_base'))) then return false end
    local v=W.Victim(p)
    if v.jam and v.jam.weapon==w and v.jam.ends>now then cmd:RemoveKey(IN_ATTACK); return true end
    if v.jam and v.jam.ends<=now then W.UpdateEffects(v,now) end
    if w.reload or w.deploy or (w.GetNextPrimaryFire and w:GetNextPrimaryFire()>now) or (w.Primary.Next or 0)>now or (w.Primary.NextFire or 0)>now then return false end
    if nativeGun and (not chamber(w) or (w.CanUse and not w:CanUse())) then return false end
    if v.request~=now then
        v.request=now; v.requests=(v.requests or 0)+1
    end
    local pending=v.pending
    if pending and pending.force and pending.e.trigger=='shot' then
        if W.Trigger(p,'shot') then cmd:RemoveKey(IN_ATTACK); return true end
    end
    local dir=cmd.GetViewAngles and cmd:GetViewAngles():Forward() or p:GetAimVector()
    if W.BeforeShot(p,w,now,false,dir) then
        for _,s in pairs(W.owners) do local a=s.pairs[p]; if a and a.preview==now and a.commandBlocked then a.inputBlocks=(a.inputBlocks or 0)+1 end end
        cmd:RemoveKey(IN_ATTACK); return true
    end
    return false
end
