local S=BZ.Schultz
local C=S.C
local function ammo()
    local entry=hg.ammotypeshuy and hg.ammotypeshuy[C.sixAmmo]
    return entry and entry.BulletSettings
end
S.active.six=function(s)
    local w=s.gun
    if S.Rounds(w)~=6 or w:Clip1()~=6 then return S.Reject(s,'full drum') end
    if w.reload or w.ReloadNext then return S.Reject(s,'drawing or reloading') end
    if not hg.PhysBullet or not hg.PhysBullet.CreateBullet then return S.Reject(s,'no PhysBullet') end
    if not ammo() then return S.Reject(s,'B32 unavailable') end
    s.six=true
    return true
end

-- Validate before the native revolver rotates or emits its single shot.
function S.ChargedPose(s)
    local w,p=s.gun,s.p
    if not S.Control(p,CurTime()) or p.organism.rarmamputated
        or not hg.PhysBullet or not hg.PhysBullet.CreateBullet then return end
    if s.six and (not ammo() or w:Clip1()~=6 or S.Rounds(w)~=6) then return end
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
    return {src=src,dir=ang:Forward(),filter=filter}
end

-- Let Class_Bullet:Hit decide penetration, ricochet and termination.
-- Both contact callbacks see the actual first surface, not a second ray.
local function contact(b,dir,_,ric,angle,speed,tr)
    local s=b.bzOwner
    if not s or s.removed then return end
    if not ric then s.crossings=(s.crossings or 0)+1 end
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
        or hook.Run('hg_CanDestroyDoor',e,b.Shooter,tr.HitPos,1,1)==false then return end
    hgBlastThatDoor(e,b.Vel:GetNormalized()*125)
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

function S.FireSix(s,pose)
    local w,p=s.gun,s.p
    local settings=ammo()
    s.six=false
    s.cd.six=CurTime()+S.Forms[s.form].cooldown.six
    w:SendDrum()
    S.Sync(s)
    local b={Src=pose.src,Dir=pose.dir,AmmoType=C.sixAmmo,Attacker=p,Inflictor=w,
        TraceFilter=pose.filter,Num=1,Speed=settings.Speed,Force=settings.Force/1.5,
        Damage=settings.Damage,Distance=settings.Distance or 56756,Penetration=settings.Penetration,
        Diameter=settings.Diameter,Mass=settings.Mass,PhysPenetrationMul=settings.PhysPenetrationMul,
        PostPenetration=contact,PostRicochet=contact,BZSchultz=true,bzOwner=s}
    S.Launch(s,b)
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
