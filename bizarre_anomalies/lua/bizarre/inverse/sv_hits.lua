local I=BZ.Inverse
local C=I.config
local ignored=bit.bor(DMG_FALL,DMG_CRUSH,DMG_DROWN,DMG_DROWNRECOVER,DMG_POISON,
    DMG_NERVEGAS,DMG_RADIATION,DMG_DISSOLVE,DMG_ACID)
local blast=bit.bor(DMG_BLAST,DMG_BLAST_SURFACE)
local bullets=bit.bor(DMG_BULLET,DMG_BUCKSHOT,DMG_AIRBOAT)
local melee=bit.bor(DMG_CLUB,DMG_SLASH)
local function class(e) return IsValid(e) and e:GetClass() or '-' end

-- Optional Z-City physical bullet replacement passes just Shooter as
-- both attacker and inflictor, with no ammo id. Read the exact projectile
-- currently dispatching the trace, not a guess based on the nearest shot
-- or the gun selected later. No global bullet replacement or iteration.
local function flying(e,a)
    local api=hg.PhysBullet
    if not api or not api.Class_Bullet or not debug or not debug.getlocal then return end
    for depth=3,22 do
        local info=debug.getinfo(depth,'f')
        if not info then break end
        if info.func==api.Class_Bullet.Think then
            local _,b=debug.getlocal(depth,1)
            if type(b)=='table' and b.HG_IsBullet and b.Shooter==a and b.AttackedEnts
                and (b.AttackedEnts[e] or e:IsRagdoll() and b.AttackedEnts[BZ.PlayerOfBody(e)]) then return b end
            break
        end
    end
end
-- Z-City's flashbang sends a burn and a blast with no inflictor. Keep
-- the initial thermal hit with the grenade, never ongoing fire damage.
local function flashHeat()
    if not debug or not debug.getinfo then return end
    for depth=3,20 do
        local info=debug.getinfo(depth,'S')
        if not info then break end
        if (info.source or ''):find('/ent_hg_grenade_flashbang/init.lua',1,true) then return true end
    end
end
function I.Source(e,d)
    if d:GetDamage()<=0 or d:IsDamageType(ignored) then return end
    local a,w=d:GetAttacker(),d:GetInflictor()
    local name=class(w)
    if name=='trigger_hurt' or name=='point_hurt' or name=='worldspawn' and not IsValid(a) then return end
    if d:IsDamageType(blast) then return 8,name end
    local bullet=d:IsDamageType(bullets)
    local strike=d:IsDamageType(melee)
    if not bullet and not strike then
        if d:IsDamageType(DMG_BURN) and (I.Explosive(name) or flashHeat()) then return 8,'grenade' end
        return
    end
    if name=='ent_throwable' and type(w.wep)=='string' then
        -- HG removes the original SWEP at release. The thrower's newly
        -- selected hands say nothing about the flying bottle or hatchet.
        local tier=C.weapons[w.wep]
        if tier==2 or tier==3 then return tier,w.wep end
        return (w.damage or d:GetDamage())>=22 and 3 or 2,w.wep
    end
    if C.projectiles[name] then return C.projectiles[name],name end
    local ammo=d:GetAmmoType()
    if a==w and (not ammo or ammo<0) then
        local b=flying(e,a)
        if b then
            ammo=b.AmmoType or b.AmmoID
            if IsValid(b.Inflictor) then w=b.Inflictor end
        end
    end
    local load=I.AmmoName(ammo)
    if load=='metal debris' or I.Explosive(class(w)) then return 8,class(w),load end
    if IsValid(w) and IsValid(w.weapon) then w=w.weapon end
    if not IsValid(w) or w:IsPlayer() or w:IsNPC() then
        if strike and IsValid(a) and (a.InLegKick or 0)>CurTime() then return 1,'legkick' end
        if IsValid(a) and a.GetActiveWeapon then w=a:GetActiveWeapon() end
    end
    if d:IsDamageType(DMG_BUCKSHOT) then return 7,class(w),load end
    if strike and not bullet and class(w)=='weapon_hg_bow' then return 2,class(w),load end
    local n,c,round=I.Weapon(w,load)
    if strike and not bullet then
        -- Club rounds include beanbags. Ordinary props, glass shards and
        -- map cuts are not melee attacks just because they use DMG_SLASH.
        if n>=1 and n<=3 or n==7 or c=='weapon_taser' then return n,c,round end
        if IsValid(w) and w:IsWeapon() and n==0 and C.weapons[c]~=0 then
            return d:GetDamage()>=22 and 3 or 2,c,round
        end
        return
    end
    if n>=4 then return n,c,round end
    local amount=d:GetDamage()
    return amount>=50 and 6 or amount>=28 and 5 or 4,c,round
end

local function impact(s,category,pos,dist)
    local now=CurTime()
    if dist~=7 and now<(s.nextFX or 0) then return end
    if dist==7 and now<(s.nextBurstFX or 0) then return end
    if dist==7 then s.nextBurstFX=now+.4 end
    s.nextFX=now+C.impactInterval
    -- Nearby observers receive severity only, never the chosen segment.
    net.Start('bz_inverse_impact',true)
    net.WriteVector(pos); net.WriteUInt(dist,3)
    net.SendPVS(pos)
    if not s.p:IsBot() then
        net.Start('bz_inverse_feedback',dist~=7)
        net.WriteUInt(category,4); net.WriteUInt(dist,3)
        net.Send(s.p)
    end
end

-- Some Z-City actions schedule the fall separately AFTER TakeDamageInfo.
-- Filter just these native call sites, never a later unrelated stun,
-- blackout, bad landing or a manual attempt to enter ragdoll.
function I.Reaction(name,p)
    local s=I.owners[p]
    if not s or not IsValid(p) or not p:Alive() or I.Muted(p) then return end
    I.Update(s,CurTime())
    local n=s.segment
    if n~=1 and n~=8 and n~=4 then return end
    local caller=debug and debug.getinfo and debug.getinfo(3,'S')
    local src=caller and caller.source or ''
    if n==1 then
        return src:find('/legkick/sv_legkick.lua',1,true) or src:find('/weapon_hands_sh.lua',1,true)
            or src:find('/weapon_hg_coolhands/',1,true)
    elseif n==4 then
        return src:find('/weapon_taser.lua',1,true)
    end
    return src:find('/ent_hg_grenade',1,true) or src:find('/sv_explosives.lua',1,true)
        or src:find('/weapon_traitor_ied.lua',1,true) or src:find('/sh_ammostuff.lua',1,true)
        or src:match('/[%w_]+_projectile%.lua$') and I.Explosive(src:match('/([%w_]+)%.lua$'))
end

-- Scripted BZR strikes which don't use DamageInfo (NOT SO FAST II,
-- the double's non-damaging leg sweep) still respect exact immunity.
function I.BlockAction(p,n,pos)
    local s=I.owners[p]
    if not s or I.Muted(p) then return false end
    I.Update(s,CurTime())
    if s.segment~=n then return false end
    impact(s,n,pos,0)
    return true
end
local function collapse(s,org,dir,oldBody)
    local p=s.p
    if not IsValid(p) then return end
    local body
    if p:Alive() then
        if p.organism~=org or I.owners[p]~=s then return end
        BZ.ZCity.Amputate(p,C.limbs)
        body=BZ.Body(p)
    else
        body=p.RagdollDeath
        if not IsValid(body) or body==oldBody then return end
        for _,limb in ipairs(C.limbs) do BZ.ZCity.DetachLimb(body,limb,false) end
    end
    if not IsValid(body) then return end
    local velocity=dir*C.burstVelocity+vector_up*C.burstLift
    if body:IsRagdoll() then
        for j=0,body:GetPhysicsObjectCount()-1 do
            local phys=body:GetPhysicsObjectNum(j)
            if IsValid(phys) and phys:IsMotionEnabled() then phys:AddVelocity(velocity) end
        end
    elseif p:Alive() then p:SetVelocity(velocity) end
end
-- These two native implementations schedule secondary effects even if
-- EntityTakeDamage returns true. Touch only the blocked projectile or
-- the named victim timer, preserving an already running taser effect.
local function secondary(p,e,w,weapon)
    if class(w)=='ent_throwable' and not w.shouldntlodge then
        local previous=w.shouldntlodge
        w.shouldntlodge=true
        timer.Simple(0,function()
            if IsValid(w) and w.shouldntlodge==true then w.shouldntlodge=previous end
        end)
    elseif weapon=='weapon_taser' then
        local org=p.organism
        local previous=org.tasered
        local key='Tasering'..e:EntIndex()
        if timer.Exists(key) then return end
        timer.Simple(0,function()
            if not IsValid(e) or not IsValid(p) or p.organism~=org or not timer.Exists(key) then return end
            timer.Remove(key)
            org.tasered=previous
            e:StopSound('tazer.wav')
        end)
    end
end
function I.Intercept(original,e,d)
    local p=BZ.PlayerOfBody(e)
    local s=I.owners[p]
    if not s or not p:Alive() or not p.organism or p.organism.godmode or p:HasGodMode()
        or I.Muted(p) then return original(e,d) end
    -- HG forwards a hidden player to the real ragdoll synchronously. The
    -- inner event is the only real impact, even if Source copies DamageInfo.
    if e==p and IsValid(p.FakeRagdoll) then return original(e,d) end
    local category,weapon,round=I.Source(e,d)
    if not category then return original(e,d) end
    local now=CurTime()
    I.Update(s,now)
    local dist=math.abs(s.segment-category)
    local mul=I.Multiplier(s.segment,category)
    local base=d:GetDamage()
    local pos=d:GetDamagePosition()
    if pos:LengthSqr()==0 or pos:DistToSqr(e:WorldSpaceCenter())>128^2 then pos=e:WorldSpaceCenter() end
    if I.debug then
        print(('[INVERSE] uid=%d class=%s ammo=%s category=%d active=%d raw=%.2f x%.2f result=%.2f'):format(
            p:UserID(),weapon,round or '-',category,s.segment,base,mul,base*mul))
    end
    impact(s,category,pos,dist)
    if dist==0 then
        -- Consume HG's one-shot melee overrides just as sv_input would.
        PenetrationGlobal=nil; MaxPenLenGlobal=nil
        if category>=2 and category<=4 then secondary(p,e,d:GetInflictor(),weapon) end
        d:SetDamage(0); d:SetDamageForce(vector_origin)
        return true
    end
    d:ScaleDamage(mul)
    if dist~=7 or s.collapsing or s.burstTick==engine.TickCount() then return original(e,d) end
    local dir=d:GetDamageForce()
    if dir:LengthSqr()<.01 then dir=e:WorldSpaceCenter()-pos end
    if dir:LengthSqr()<.01 then dir=p:GetForward() end
    s.burstTick=engine.TickCount()
    local org,oldBody=p.organism,p.RagdollDeath
    -- First let the original hit use its real position, armor and bones.
    -- Creating a fake body earlier would recursively submit the same hit.
    local result=original(e,d)
    s.collapsing=true
    local ok,err=pcall(collapse,s,org,dir:GetNormalized(),oldBody)
    s.collapsing=nil
    if not ok then ErrorNoHalt('[INVERSE] collapse '..tostring(err)..'\n') end
    return result
end
