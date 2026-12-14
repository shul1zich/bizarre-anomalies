local S=BZ.Schultz
local C=S.C
local function bonePoint(e,part)
    local i=e:LookupBone('ValveBiped.Bip01_'..part)
    local m=i and e:GetBoneMatrix(i)
    if m then return m:GetTranslation(),i end
    if i and e.GetBonePosition then
        local pos=e:GetBonePosition(i)
        if pos and pos:DistToSqr(e:GetPos())>1 then return pos,i end
    end
end
local function trace(s,body,pos)
    local src=s.p:EyePos()
    local dir=(pos-src):GetNormalized()
    local tr=util.TraceLine({start=src,endpos=pos+dir*2,mask=MASK_SHOT,filter={s.p,s.gun}})
    if tr.StartSolid or tr.AllSolid or tr.Entity~=body then return end
    return {body=body,tr=tr,pos=pos,src=src,dir=dir}
end
-- QUICK DRAW still needs a clear head hit. Disarm prefers the hand, but
-- has a separate, non-injuring fallback for an exposed target (below).
function S.Anatomy(s,a,part)
    local body=BZ.Body(a)
    local pos,bone=bonePoint(body,part)
    if not pos then return nil,'missing '..part end
    local shot=trace(s,body,pos)
    if not shot then return nil,'line of sight blocked' end
    local tr=shot.tr
    local hit
    if body:IsRagdoll() and tr.PhysicsBone then hit=body:TranslatePhysBoneToBone(tr.PhysicsBone)
    elseif tr.HitBox and tr.HitBox>=0 then hit=body:GetHitBoxBone(tr.HitBox,0) end
    local group=part=='Head1' and HITGROUP_HEAD or HITGROUP_RIGHTARM
    if hit~=bone and (tr.HitGroup~=group or tr.HitPos:DistToSqr(pos)>7^2) then
        return nil,'requested region covered',shot
    end
    return shot
end
function S.Turn(s,shot)
    local a=shot.dir:Angle()
    s.p:SetEyeAngles(a)
    net.Start('bz_schultz_turn'); net.WriteAngle(a); net.Send(s.p)
end
local function flash(s,shot)
    local w,p=s.gun,s.p
    -- GetTrace(true,...,true) returns just pos and angle in Z-City.
    local ok,src=pcall(w.GetTrace,w,true,nil,nil,true)
    if not ok or not isvector(src) or src:DistToSqr(shot.src)>96^2 then
        src=bonePoint(p,'R_Hand') or p:WorldSpaceCenter()
    end
    local fx=EffectData()
    fx:SetOrigin(src); fx:SetAngles((shot.tr.HitPos-src):Angle()); fx:SetScale(1); fx:SetEntity(w)
    util.Effect('MuzzleFlash',fx,true,true)
    sound.Play(w.Primary.Sound[1],src,90,100,1)
    w.shooanim=w.ShootAnimMul
    s.p:MuzzleFlash(); s.p:SetAnimation(PLAYER_ATTACK1)
    s.p:ViewPunch(Angle(-2,.35,0))
end
local function drop(s,a,held,t)
    if not IsValid(held) or held:GetOwner()~=a then return end
    if held.ReadyToThrow and held.Throw and held.ENT then
        local fuse=held.SpoonTime or t
        held.ReadyToThrow=false
        held:Throw(0,fuse,nil,Vector(),Angle())
        held:Remove()
    else
        hg.drop(a,held,nil,40)
        s.kick={p=a,w=held,at=t+.10,dir=a:GetRight()*165+Vector(0,0,48)}
    end
end
function S.ShotTick(s,t)
    local k=s.kick
    if not k or t<k.at then return end
    s.kick=nil
    if not IsValid(k.w) then return end
    if S.Live(k.p) and k.w:GetOwner()==k.p and not k.w.NoDrop then k.p:DropWeapon(k.w) end
    if not IsValid(k.w:GetOwner()) and not IsValid(k.w:GetParent()) then
        local phys=k.w:GetPhysicsObject()
        if IsValid(phys) then phys:AddVelocity(k.dir) end
    end
end
function S.Precise(s,a,shot,t,held)
    local p,w=s.p,s.gun
    if S.Rounds(w)==0 then return S.Reject(s,'empty drum') end
    if not S.Draw(s,t) then return S.Reject(s,'drawing or reloading') end
    local W=BZ.WOU
    local v=W.victims[p]
    if v and v.jam and v.jam.weapon==w and v.jam.ends>t then return S.Reject(s,'jam') end
    if W.owners[a] and W.BeforeShot(p,w,t,true,shot.dir,a) then return S.Reject(s,'WOU refusal') end
    if not S.Personal(p,w) or not S.Free(p,t) or not S.Spend(w) then return false end
    w.BZShotSpecial=nil -- ShiftDrum consumed this scripted round.
    w.Primary.Next=t+w.Primary.Wait
    w:SetNextPrimaryFire(w.Primary.Next)
    flash(s,shot)
    if shot.disarmOnly then
        drop(s,a,held,t)
        return true
    end
    -- Same localized DispatchTraceAttack path as Z-City PhysBullet. The trace
    -- already ends on an organism. No second projectile or generic body hit.
    local ammo=hg.ammotypeshuy[C.ammo].BulletSettings
    local d=DamageInfo()
    d:SetDamage(ammo.Damage); d:SetDamageType(DMG_BULLET)
    d:SetAmmoType(w:GetPrimaryAmmoType()); d:SetDamagePosition(shot.tr.HitPos)
    d:SetDamageForce(shot.dir*(game.GetAmmoForce(w:GetPrimaryAmmoType())*ammo.Force/1.5))
    d:SetAttacker(p); d:SetInflictor(w)
    if held then drop(s,a,held,t) end
    shot.body:DispatchTraceAttack(d,shot.tr,shot.dir)
    return true
end
local function armed(q)
    if not S.Live(q) or S.Hidden(q) then return end
    local w=q:GetActiveWeapon()
    if S.Kind(w) and not w.NoDrop and w:GetOwner()==q then return w end
end
local function visibleShot(s,a)
    local hand,_,exposed=S.Anatomy(s,a,'R_Hand')
    if hand then return hand end
    local body=BZ.Body(a)
    local forearm,_,other=S.Anatomy(s,a,'R_Forearm')
    if forearm then return forearm end
    local visible=exposed or other or trace(s,body,body:WorldSpaceCenter())
    if not visible then
        for _,name in ipairs({'Spine2','Head1','Pelvis','L_UpperArm','R_UpperArm'}) do
            local pt=bonePoint(body,name)
            if pt then visible=trace(s,body,pt) end
            if visible then break end
        end
    end
    if not visible then return end
    -- A real visible silhouette is sufficient to knock the item away.
    -- Never turn a blocked wrist into a chest or head injury.
    visible.disarmOnly=visible.tr.HitGroup~=HITGROUP_RIGHTARM
    return visible
end
local function nearest(s,forced)
    local p=s.p
    local src,aim=p:EyePos(),p:GetAimVector()
    local angles=p:EyeAngles()
    local right,up=angles:Right(),angles:Up()
    local fov=p:GetFOV()
    local height=math.tan(math.rad(math.Clamp(fov>0 and fov or 90,1,150)*.5))*.75
    local width=height*(s.aspect or 16/9)
    local candidates={}
    local direct=BZ.PlayerOfBody(p:GetEyeTrace().Entity)
    for _,a in ipairs(forced and {forced} or player.GetAll()) do
        local w=a~=p and armed(a)
        if w then
            local delta=BZ.Body(a):WorldSpaceCenter()-src
            local depth=aim:Dot(delta)
            if a==direct or (depth>0 and math.abs(delta:Dot(right))<=depth*width
                and math.abs(delta:Dot(up))<=depth*height) then
                candidates[#candidates+1]={a=a,w=w,score=a==direct and 2 or aim:Dot(delta:GetNormalized()),dist=delta:LengthSqr()}
            end
        end
    end
    table.sort(candidates,function(x,y)
        if x.score==y.score then return x.dist<y.dist end
        return x.score>y.score
    end)
    for _,c in ipairs(candidates) do
        local shot=visibleShot(s,c.a)
        if shot then return c.a,c.w,shot end
    end
end
S.active.disarm=function(s,t,forced)
    local a,w,shot=nearest(s,forced)
    if not a then return S.Reject(s,'no eligible weapon') end
    if not S.Precise(s,a,shot,t,w) then return false end
    local fx=EffectData()
    fx:SetOrigin(shot.tr.HitPos); fx:SetNormal(-shot.dir); fx:SetMagnitude(1); fx:SetScale(.6); fx:SetRadius(2)
    util.Effect('Sparks',fx,true,true)
    sound.Play(C.metal,shot.tr.HitPos,68,110)
    return true
end
