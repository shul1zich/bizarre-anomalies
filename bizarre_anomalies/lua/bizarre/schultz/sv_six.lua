local S=BZ.Schultz
local C=S.C
-- Both reference classes inherit homigrad_base:FireBullet. Do not select
-- a solver by the mere presence of the optional PhysBullet plugin.
local function template()
    local ammo=hg.ammotypeshuy and hg.ammotypeshuy[C.sixAmmo]
    if not ammo or not ammo.BulletSettings or (ammo.BulletSettings.NumBullet or 1)~=1 then return end
    for _,id in ipairs({'weapon_ptrs','weapon_ptrd'}) do
        local ref=weapons.GetStored(id)
        if ref and ref.Primary and ref.Primary.Ammo==C.sixAmmo then return ref end
    end
end
S.active.six=function(s)
    local w=s.gun
    if S.Rounds(w)~=6 or w:Clip1()~=6 then return S.Reject(s,'full drum') end
    if w.reload or w.ReloadNext then return S.Reject(s,'drawing or reloading') end
    if not template() or not w.FireLuaBullets then return S.Reject(s,'B32 unavailable') end
    s.six=true
    return true
end

function S.ChargedPose(s)
    local w,p=s.gun,s.p
    if not S.Control(p,CurTime()) or p.organism.rarmamputated then return end
    local profile
    if s.six then
        profile=template()
        if not profile or not w.FireLuaBullets or w:Clip1()~=6 or S.Rounds(w)~=6 then return end
        local gun=w:GetWeaponEntity()
        if not IsValid(gun) or not w:GetMuzzleAtt(gun,true) then return end
    elseif not hg.PhysBullet or not hg.PhysBullet.CreateBullet then return end
    local body=BZ.Body(p)
    local ok,_,src,ang=pcall(w.GetTrace,w,true)
    if not ok or not isvector(src) or not isangle(ang) then return end
    local from=S.Eyes(p)
    if body~=p then
        from=S.BonePoint(body,'R_Hand')
        if not from or src:DistToSqr(from)>48^2 then return end
    end
    local filter={p,w,body}
    if s.six then
        for _,ent in pairs({w.worldModel,w.fakeGun,w.GetWeaponEntity and w:GetWeaponEntity()}) do
            if IsValid(ent) then filter[#filter+1]=ent end
        end
    end
    local wall=util.TraceLine({start=from,endpos=src,filter=filter,mask=MASK_SHOT})
    if wall.Hit or wall.StartSolid then return end
    return {src=src,dir=ang:Forward(),profile=profile}
end

function S.SixDoor(p,tr,dir)
    local e=tr.Entity
    if not IsValid(e) or not hgIsDoor(e) or e:GetNoDraw() or not e:IsSolid()
        or BZ.Doors.Manages(e) or BZ.Mandom.IsProtected(e) then return end
    -- The replacement must be a physical model. Never convert brushwork,
    -- linked/scripted doors, locked doors or a map's protected fixtures.
    local class=e:GetClass()
    if class~='prop_door_rotating' and class~='prop_door' then return end
    local locked=e:GetInternalVariable('m_bLocked')
    if e:GetName()~='' or IsValid(e:GetParent()) or IsValid(e:GetOwner())
        or e.LockedDoor or locked==true or locked==1 or e:GetInternalVariable('m_takedamage')==0
        or not util.IsValidProp(e:GetModel())
        or hook.Run('hg_CanDestroyDoor',e,p,tr.HitPos,1,1)==false then return end
    hgBlastThatDoor(e,dir*125)
end

-- WFA PrimaryShootPost, without assuming the pre-stun entity is still
-- current. A prone owner already has a body and must not be stunned again.
local function backlash(p)
    if not S.Live(p) then return end
    local body=hg.GetCurrentCharacter(p)
    local forward=p:EyeAngles():Forward()
    if not body:IsRagdoll() then
        hg.AddForceRag(p,2,forward*-10000,.5)
        hg.AddForceRag(p,0,forward*-10000,.5)
        hg.LightStunPlayer(p,1)
        body=hg.GetCurrentCharacter(p)
    end
    if not IsValid(body) or not body:IsRagdoll() then return end
    local root=body:GetPhysicsObjectNum(0)
    if IsValid(root) then root:SetVelocity(body:GetVelocity()+forward*-2000) end
end

-- Scope only the game profile to one synchronous FireBullet call. Z-City
-- creates the original callback and schedules any continuation itself.
-- Preserve the revolver's model, attachment, transform, Wait and clip type.
local fields={'NumBullet','Tracer','Supressor','DamageMultiplier','PenetrationMultiplier',
    'UsePhysBullets','DontUsePhysBullets','PostFireBullet'}
local function native(w,profile)
    local base=weapons.GetStored('homigrad_base')
    local primary=w.Primary
    local saved={}
    local vars=w:GetTable()
    for _,key in ipairs(fields) do saved[key]=rawget(vars,key) end
    local shot=table.Copy(primary)
    for _,key in ipairs({'Ammo','Damage','Force','Spread'}) do shot[key]=profile.Primary[key] end
    w.Primary=shot
    for _,key in ipairs(fields) do w[key]=profile[key] end
    -- The .357 override calls SlipWeapon. Neither reference class does.
    w.PostFireBullet=base.PostFireBullet
    local ok,err=pcall(base.FireBullet,w)
    if IsValid(w) then
        w.Primary=primary
        for _,key in ipairs(fields) do w[key]=saved[key] end
    end
    return ok,err
end

function S.FireSix(s,pose)
    local w,p=s.gun,s.p
    local x=S.BeginSix(s,pose.profile)
    local ok,err=native(w,pose.profile)
    if IsValid(w) and x.info and w.bullet==x.info then w.bullet=x.previous end
    if not ok then
        if IsValid(p) then p:LagCompensation(false) end
        ErrorNoHalt('[SCHULTZ] native B32 '..tostring(err)..'\n')
    end
    if s.removed or not IsValid(w) then return end
    if not x.confirmed then
        S.EndSix(w,'no native dispatch')
        -- weapon_revolver2 already rotated the first live round to slot 6.
        -- Never recreate rounds removed independently by another anomaly.
        if w:Clip1()==6 and S.Rounds(w)==5 and w.Drum[6]==-1 then
            w.Drum[6]=1
            w:SendDrum()
        end
        S.Sync(s)
        return S.Reject(s,'no native B32 dispatch')
    end
    for i=1,6 do w.Drum[i]=-1 end
    w:SetClip1(0)
    w:SetNWInt('Clip1',0)
    w.shooanim=w.ShootAnimMul
    s.six=false
    s.cd.six=CurTime()+S.Forms[s.form].cooldown.six
    w:SendDrum()
    S.Sync(s)
    net.Start('bz_schultz_six')
    net.WriteEntity(w)
    net.WriteVector(pose.src)
    net.Broadcast()
    if not IsValid(w) or not S.Live(p) then return end
    local fx=EffectData()
    fx:SetOrigin(pose.src); fx:SetAngles(pose.dir:Angle()); fx:SetScale(1); fx:SetEntity(w)
    util.Effect('MuzzleFlash',fx,true,true)
    p:MuzzleFlash(); p:SetAnimation(PLAYER_ATTACK1)
    w:BZSixSpread()
    backlash(p)
end
