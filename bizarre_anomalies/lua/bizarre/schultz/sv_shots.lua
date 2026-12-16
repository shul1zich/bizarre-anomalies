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
S.BonePoint=bonePoint
function S.Eyes(p)
    local body=BZ.Body(p)
    if body==p then return p:EyePos() end
    return bonePoint(body,'Head1') or body:WorldSpaceCenter()
end
local function trace(s,body,pos,origin)
    local src=origin or S.Eyes(s.p)
    local dir=(pos-src):GetNormalized()
    local filter={s.p,s.gun,BZ.Body(s.p)}
    if IsValid(s.gun.fakeGun) then filter[#filter+1]=s.gun.fakeGun end
    if IsValid(s.gun.worldModel) then filter[#filter+1]=s.gun.worldModel end
    local tr=util.TraceLine({start=src,endpos=pos+dir*2,mask=MASK_SHOT,filter=filter})
    if tr.StartSolid or tr.AllSolid or tr.Entity~=body then return end
    return {body=body,tr=tr,pos=pos,src=src,dir=dir}
end
function S.Torso(s,a)
    local body=BZ.Body(a)
    local pos=bonePoint(body,'Spine2') or bonePoint(body,'Spine1') or body:WorldSpaceCenter()
    return trace(s,body,pos)
end
-- A melee/explosive draw still needs a clear head hit. Disarm prefers the hand, but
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
function S.Turn(s,shot,trigger)
    local a=shot.dir:Angle()
    s.p:SetEyeAngles(a)
    net.Start('bz_schultz_turn'); net.WriteAngle(a); net.WriteBool(trigger==true); net.Send(s.p)
end
function S.ShotFlash(s,shot,holstered)
    local w,p=s.gun,s.p
    -- GetTrace(true,...,true) returns just pos and angle in Z-City.
    local ok,src
    if not holstered then ok,src=pcall(w.GetTrace,w,true,nil,nil,true) end
    if holstered or BZ.Body(p)~=p then src=shot.src
    elseif not ok or not isvector(src) or src:DistToSqr(shot.src)>96^2 then
        src=bonePoint(p,'R_Hand') or p:WorldSpaceCenter()
    end
    local fx=EffectData()
    fx:SetOrigin(src); fx:SetAngles((shot.tr.HitPos-src):Angle()); fx:SetScale(1); fx:SetEntity(holstered and p or w)
    util.Effect('MuzzleFlash',fx,true,true)
    sound.Play(w.Primary.Sound[1],src,90,100,1)
    w.shooanim=w.ShootAnimMul
    s.p:MuzzleFlash(); s.p:SetAnimation(PLAYER_ATTACK1)
    s.p:ViewPunch(Angle(-2,.35,0))
end
-- hg.drop defers DropWeapon. Detach the fake representation first and
-- clear the saved selection so Fake Up cannot return the same item.
local function detach(a,w)
    local body=BZ.Body(a)
    if body==a then return end
    if a.ActiveWeapon==w then a.ActiveWeapon=a:GetWeapon(C.hands) end
    local fake=w.fakeGun
    if IsValid(fake) and w.RemoveFake then w:RemoveFake() end
    if body.fakeGun==fake then body.fakeGun=nil end
    if IsValid(body.weldHuy) then body.weldHuy:Remove(); body.weldHuy=nil end
    return bonePoint(body,'R_Hand') or body:WorldSpaceCenter()
end
local function drop(s,a,held,t)
    if not IsValid(held) or held:GetOwner()~=a then return end
    local hand=detach(a,held)
    if s.reflection and hand and a.organism.larmamputated~=true and a.organism.rarmamputated then
        hand=bonePoint(BZ.Body(a),'L_Hand') or hand
    end
    if held.ReadyToThrow and held.Throw and held.ENT then
        local fuse=held.SpoonTime or t
        held.ReadyToThrow=false
        held:Throw(0,fuse,nil,Vector(),Angle())
        held:Remove()
    else
        local k={p=a,w=held,hand=hand,at=t+.10,dir=a:GetRight()*165+Vector(0,0,48)}
        s.kick=k
        hg.drop(a,held,nil,40)
    end
end
-- A pickup in the deferred release window must not be dropped a second time.
hook.Add('PlayerDroppedWeapon','BZ.Schultz.Release',function(p,w)
    S.UnwatchMedicine(p,w)
    for _,s in pairs(S.owners) do
        if s.kick and s.kick.w==w and s.kick.p==p then s.kick.released=true end
    end
end)
function S.ShotTick(s,t)
    local k=s.kick
    if not k or t<k.at then return end
    s.kick=nil
    if not IsValid(k.w) then return end
    if not k.released and S.Live(k.p) and k.w:GetOwner()==k.p and not k.w.NoDrop then
        detach(k.p,k.w)
        k.p:DropWeapon(k.w)
    end
    if not IsValid(k.w:GetOwner()) and not IsValid(k.w:GetParent()) then
        if k.hand and k.w:GetPos():DistToSqr(k.hand)>48^2 then k.w:SetPos(k.hand) end
        local phys=k.w:GetPhysicsObject()
        if IsValid(phys) then phys:AddVelocity(k.dir) end
    end
end
function S.Precise(s,a,shot,t,held,reaction)
    local p,w=s.p,s.gun
    if s.six then return S.Reject(s,'six charged') end
    if not S.Control(p,t) or p.organism.rarmamputated then return S.Reject(s,'control unavailable') end
    if S.Rounds(w)==0 then return S.Reject(s,'empty drum') end
    local holstered=reaction=='quick'
    if holstered then
        -- Visible draw: fire the old localized shot without selecting the
        -- revolver even for a frame. The real drum remains authoritative.
        local hands=p:GetActiveWeapon()
        if not S.Personal(p,w) or w.reload or not IsValid(hands) or hands:GetClass()~=C.hands then
            return S.Reject(s,'drawing or reloading')
        end
        s.quick=false; s.observed=nil; s.reloadRequest=nil
        S.Sync(s)
    elseif not S.Draw(s,t) then return S.Reject(s,'drawing or reloading') end
    if BZ.Body(p)~=p then
        local hand=bonePoint(BZ.Body(p),'R_Hand')
        if not hand then return S.Reject(s,'control unavailable') end
        local ok,src=pcall(w.GetTrace,w,true,nil,nil,true)
        if not ok or not isvector(src) or src:DistToSqr(hand)>48^2 then src=hand end
        local wall=util.TraceLine({start=hand,endpos=src,filter={p,w,BZ.Body(p)},mask=MASK_SHOT})
        if wall.Hit or wall.StartSolid then return S.Reject(s,'line of sight blocked') end
        local actual=trace(s,shot.body,shot.pos,src)
        if not actual then return S.Reject(s,'line of sight blocked') end
        local tr=actual.tr
        local region=tr.PhysicsBone and shot.body:IsRagdoll() and shot.body:TranslatePhysBoneToBone(tr.PhysicsBone)
        actual.disarmOnly=shot.disarmOnly or (tr.HitGroup~=HITGROUP_RIGHTARM and
            (not region or region~=shot.body:LookupBone('ValveBiped.Bip01_R_Hand') and region~=shot.body:LookupBone('ValveBiped.Bip01_R_Forearm')))
        shot=actual
    end
    local W=BZ.WOU
    local v=W.victims[p]
    if v and v.jam and v.jam.weapon==w and v.jam.ends>t then return S.Reject(s,'jam') end
    if W.owners[a] and W.BeforeShot(p,w,t,true,shot.dir,a) then return S.Reject(s,'WOU refusal') end
    if not S.Personal(p,w) or not S.Control(p,t) or not S.Spend(w) then return false end
    w.BZShotSpecial=nil -- ShiftDrum consumed this scripted round.
    w.Primary.Next=t+w.Primary.Wait
    w:SetNextPrimaryFire(w.Primary.Next)
    S.ShotFlash(s,shot,holstered)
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
    local w=S.Held(q)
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
    local src,aim=S.Eyes(p),p:GetAimVector()
    local angles=p:EyeAngles()
    local right,up=angles:Right(),angles:Up()
    local fov=p:GetFOV()
    local height=math.tan(math.rad(math.Clamp(fov>0 and fov or 90,1,150)*.5))*.75
    local width=height*(s.aspect or 16/9)
    local candidates={}
    local sight=BZ.Body(p)==p and p:GetEyeTrace() or util.TraceLine({start=src,endpos=src+aim*S.C.range,
        mask=MASK_SHOT,filter={p,BZ.Body(p),s.gun}})
    local direct=BZ.PlayerOfBody(sight.Entity)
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
-- Both forms share target selection and the native, deferred item release.
S.DisarmTarget=nearest
S.ReleaseItem=drop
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
