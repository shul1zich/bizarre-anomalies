local S=BZ.Schultz
local C=S.C
S.active.six=function(s)
    local w=s.gun
    if S.Rounds(w)~=6 or w:Clip1()~=6 then return S.Reject(s,'full drum') end
    if w.reload or w.ReloadNext then return S.Reject(s,'drawing or reloading') end
    if not hg.PhysBullet or not hg.PhysBullet.CreateBullet then return S.Reject(s,'no PhysBullet') end
    s.six=true
    return true
end

-- Validate before the native revolver rotates or emits its single shot.
function S.ChargedPose(s)
    local w,p=s.gun,s.p
    if not S.Control(p,CurTime()) or p.organism.rarmamputated
        or not hg.PhysBullet or not hg.PhysBullet.CreateBullet then return end
    if s.six and (w:Clip1()~=6 or S.Rounds(w)~=6) then return end
    local body=BZ.Body(p)
    local ok,_,src,ang=pcall(w.GetTrace,w,true)
    if not ok or not isvector(src) or not isangle(ang) then return end
    local from=S.Eyes(p)
    if body~=p then
        from=S.BonePoint(body,'R_Hand')
        if not from or src:DistToSqr(from)>48^2 then return end
    end
    local filter={p,w,body}
    local wall=util.TraceLine({start=from,endpos=src,filter=filter,mask=MASK_SHOT})
    if wall.Hit or wall.StartSolid then return end
    return {src=src,dir=ang:Forward(),filter=filter}
end

-- One bounded solid interval per contact. FractionLeftSolid finds the first
-- BSP exit, not the far side of the last wall along the search segment.
local function exitPoint(b,tr)
    local dir=b.bzDir
    local entry=tr.HitPos
    -- Step past the engine's contact epsilon even at shallow angles.
    local inside=entry+dir*(.0625/math.max(.05,-tr.HitNormal:Dot(dir)))
    local far=inside+dir*C.sixDepth
    local mask=b.TraceMask or MASK_SHOT
    if tr.HitWorld then
        local forward=util.TraceLine({start=inside,endpos=far,mask=mask,filter=b.TraceFilter})
        local f=forward.FractionLeftSolid
        if forward.AllSolid or not forward.StartSolid or not f or f<=0 or f>=1 then return end
        return inside+dir*(C.sixDepth*f+.0625)
    end
    -- For movable props Source doesn't guarantee FractionLeftSolid.
    -- Restrict the reverse query to this entity and reject an occupied exit.
    local e=tr.Entity
    local back=util.TraceLine({start=far,endpos=entry-dir,ignoreworld=true,mask=mask,
        filter=function(ent) return ent==e end})
    if back.StartSolid or not back.Hit or back.Entity~=e then return end
    local pos=back.HitPos+dir*.0625
    local check=util.TraceLine({start=entry,endpos=pos,mask=mask,filter={e,b.Shooter,b.Inflictor}})
    if not check.Hit and not check.StartSolid then return pos end
end
local function stop(b,reason)
    b.bzReason=reason
    b:Die()
end
local function cross(b,tr,remaining)
    local s=b.bzOwner
    if not s or s.removed or CurTime()>=s.bullets[b] then return stop(b,'time') end
    local e=tr.Entity
    if IsValid(e) and (e.organism or e:IsPlayer() or e:IsNPC() or e:IsRagdoll()) then
        return stop(b,'organism')
    end
    if tr.HitSky or tr.StartSolid or tr.AllSolid or not tr.HitWorld and not IsValid(e) then
        return stop(b,'surface')
    end
    if b.bzHits>=3 then return stop(b,'fourth wall') end
    local pos=exitPoint(b,tr)
    if not pos or (pos-tr.HitPos):Dot(b.bzDir)<=0 then return stop(b,'no exit') end
    b.bzHits=b.bzHits+1
    s.crossings=(s.crossings or 0)+1
    b.Pos=pos
    if C.cues.sixExit~='' then sound.Play(C.cues.sixExit,pos,65,100,.5) end
    -- Think uses the second return only for this frame. Its third return
    -- controls the damage multiplier on the next contact, including this tick.
    return b.bzDir,math.max(.01,remaining*(1-tr.Fraction)),b.StartLen
end
function S.FireSix(s,pose)
    local w,p=s.gun,s.p
    s.six=false
    s.cd.six=CurTime()+S.Forms[s.form].cooldown.six
    w:SendDrum()
    S.Sync(s)
    if C.cues.sixFire~='' then sound.Play(C.cues.sixFire,pose.src,78,100,.55) end
    local settings=hg.ammotypeshuy[C.ammo].BulletSettings
    local speed=settings.Speed*52.5
    -- CreateBullet adds the shooter's velocity once, before its first Think.
    local b={Src=pose.src,Dir=pose.dir,Vel=pose.dir*speed-p:GetVelocity(),StartLen=speed,
        AmmoType=C.ammo,Attacker=p,Inflictor=w,TraceFilter=pose.filter,Num=1,Speed=settings.Speed,
        Force=settings.Force/1.5,NoGravity=true,AirResistMul=0,
        Damage=settings.Damage*(w.Supressor and .9 or 1)*(w.DamageMultiplier or 1),
        Distance=speed*C.lifetime,LifeTime=C.lifetime,DieOnHit=true,NoNetworkUpdate=true,
        Hit=cross,bzDir=pose.dir,BZSchultz=true,bzOwner=s,bzHits=0}
    S.Launch(s,b)
end
