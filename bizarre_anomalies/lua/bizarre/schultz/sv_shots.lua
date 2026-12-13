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
-- Require the first real hit to be the requested anatomical region. A torso
-- hiding the right wrist, or a wall between the players, invalidates the shot.
function S.Anatomy(s,a,part)
    local p=s.p
    local body=BZ.Body(a)
    local pos,bone=bonePoint(body,part)
    if not pos then return nil,'missing '..part end
    local src=p:EyePos()
    local dir=(pos-src):GetNormalized()
    local tr=util.TraceLine({start=src,endpos=pos+dir*2,mask=MASK_SHOT,filter={p,s.gun}})
    if tr.StartSolid or tr.AllSolid or tr.Entity~=body then return nil,'line of sight blocked' end
    local hit
    if body:IsRagdoll() and tr.PhysicsBone then hit=body:TranslatePhysBoneToBone(tr.PhysicsBone)
    elseif tr.HitBox and tr.HitBox>=0 then hit=body:GetHitBoxBone(tr.HitBox,0) end
    local group=part=='Head1' and HITGROUP_HEAD or HITGROUP_RIGHTARM
    if hit~=bone and (tr.HitGroup~=group or tr.HitPos:DistToSqr(pos)>7^2) then
        return nil,'requested region covered'
    end
    return {body=body,tr=tr,pos=pos,src=src,dir=dir}
end
function S.Turn(s,shot)
    local a=shot.dir:Angle()
    s.p:SetEyeAngles(a)
    net.Start('bz_schultz_turn'); net.WriteAngle(a); net.Send(s.p)
end
local function flash(s,shot)
    local fx=EffectData()
    fx:SetOrigin(shot.src); fx:SetAngles(shot.dir:Angle()); fx:SetScale(1); fx:SetEntity(s.p)
    util.Effect('MuzzleFlash',fx,true,true)
    sound.Play(s.gun.Primary.Sound[1],shot.src,90,100,1)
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
    if not S.Draw(s,t) or w.reload then return S.Reject(s,'drawing or reloading') end
    if S.Rounds(w)==0 then return S.Reject(s,'empty drum') end
    local W=BZ.WOU
    local v=W.victims[p]
    if v and v.jam and v.jam.weapon==w and v.jam.ends>t then return S.Reject(s,'jam') end
    if W.owners[a] and W.BeforeShot(p,w,t,true,shot.dir,a) then return S.Reject(s,'WOU refusal') end
    if not S.Personal(p,w) or not S.Free(p,t) or not S.Spend(w) then return false end
    if s.special>0 then S.SetSpecial(s,s.special-1) else S.Sync(s) end
    w.Primary.Next=t+w.Primary.Wait
    w:SetNextPrimaryFire(w.Primary.Next)
    flash(s,shot)
    -- Same localized DispatchTraceAttack path as Z-City PhysBullet. The trace
    -- already ends on an organism. No second projectile or generic body hit.
    local ammo=hg.ammotypeshuy[C.ammo].BulletSettings
    local d=DamageInfo()
    d:SetDamage(ammo.Damage); d:SetDamageType(DMG_BULLET)
    d:SetAmmoType(w:GetPrimaryAmmoType()); d:SetDamagePosition(shot.tr.HitPos)
    d:SetDamageForce(shot.dir*(game.GetAmmoForce(w:GetPrimaryAmmoType())*ammo.Force/1.5))
    d:SetAttacker(p); d:SetInflictor(w)
    if held and held.ReadyToThrow then drop(s,a,held,t); held=nil end
    shot.body:DispatchTraceAttack(d,shot.tr,shot.dir)
    if held and S.Live(a) then drop(s,a,held,t) end
    return true
end
local function armed(q)
    if not S.Live(q) then return end
    local w=q:GetActiveWeapon()
    if S.Kind(w) and not w.NoDrop and w:GetOwner()==q then return w end
end
local function nearest(s)
    local p=s.p
    local src,aim=p:EyePos(),p:GetAimVector()
    local best,dot,distance=nil,math.cos(math.rad(C.disarmCone)),math.huge
    local direct=BZ.PlayerOfBody(p:GetEyeTrace().Entity)
    if direct~=p and armed(direct) then return direct end
    for _,a in ipairs(player.GetAll()) do
        if a~=p and armed(a) then
            local delta=BZ.Body(a):WorldSpaceCenter()-src
            local score=aim:Dot(delta:GetNormalized())
            if score>dot or score==dot and delta:LengthSqr()<distance then
                best,dot,distance=a,score,delta:LengthSqr()
            end
        end
    end
    return best
end
S.active.disarm=function(s,t,forced)
    local a=forced or nearest(s)
    local w=armed(a)
    if not w or a==s.p then return S.Reject(s,'no eligible weapon') end
    local shot,reason=S.Anatomy(s,a,'R_Hand')
    if not shot then return S.Reject(s,reason) end
    if not S.Precise(s,a,shot,t,w) then return false end
    local fx=EffectData()
    fx:SetOrigin(shot.tr.HitPos); fx:SetNormal(-shot.dir); fx:SetMagnitude(1); fx:SetScale(.6); fx:SetRadius(2)
    util.Effect('Sparks',fx,true,true)
    sound.Play(C.metal,shot.tr.HitPos,68,110)
    return true
end
