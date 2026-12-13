local S=BZ.Schultz
local C=S.C
function S.Point(e,part)
    local i=e:LookupBone('ValveBiped.Bip01_'..part)
    local m=i and e:GetBoneMatrix(i)
    return m and m:GetTranslation() or e:WorldSpaceCenter()
end
function S.Flash(e,pos,dir)
    local w=weapons.GetStored('weapon_revolver2')
    local fx=EffectData()
    fx:SetOrigin(pos); fx:SetAngles(dir:Angle()); fx:SetScale(1); fx:SetEntity(e)
    util.Effect('MuzzleFlash',fx,true,true)
    sound.Play(w.Primary.Sound[1],pos,90,100,1)
    if e:IsPlayer() then
        e:MuzzleFlash()
        e:ViewPunch(Angle(-2,.35,0))
        e:SetAnimation(PLAYER_ATTACK1)
    end
end
-- Scripted shots only. Ordinary trigger pulls go through the inherited Z-City SWEP.
function S.Projectile(e,p,pos,dir,spread)
    local primary=weapons.GetStored('weapon_revolver2').Primary
    local typ=hg.ammotypeshuy[primary.Ammo]
    local ammo=typ and typ.BulletSettings or primary
    local b={Src=pos,Dir=dir,Spread=Vector(spread,spread,0),Num=1,Tracer=1,DieOnHit=true,BZSchultz=true,
        Attacker=p,Shooter=e,Inflictor=e,IgnoreEntity=e,AmmoType=primary.Ammo,
        Damage=ammo.Damage or primary.Damage,Force=ammo.Force and ammo.Force/1.5 or primary.Force}
    -- Physical flight uses the old rag as shooter. Its replacement never inherits a shot.
    if hg.PhysBullet and hg.PhysBullet.CreateBullet then
        hg.PhysBullet.CreateBullet(b)
    else
        e:FireBullets(b,true)
    end
end
function S.Schedule(s,rag,a,t)
    if not IsValid(rag) or not S.Live(a) or a==s.p or s.chain or S.corpses[rag] then return end
    local b=rag:LookupBone('ValveBiped.Bip01_R_Hand')
    local bone=b and rag:TranslateBoneToPhysBone(b)
    local hand=bone and bone>=0 and rag:GetPhysicsObjectNum(bone)
    if IsValid(hand) then
        local dir=(BZ.Body(a):WorldSpaceCenter()-hand:GetPos()):GetNormalized()
        hand:Wake()
        hand:AddVelocity(dir*64+Vector(0,0,85))
        hand:AddAngleVelocity(Vector(0,40,0))
    end
    net.Start('bz_schultz_ghost')
    net.WriteEntity(rag)
    net.WriteVector(BZ.Body(a):WorldSpaceCenter())
    net.WriteFloat(t+.24)
    net.Broadcast()
    rag.BZSchultzTrigger=s.p
    S.corpses[rag]={s=s,p=s.p,hand=hand,target=a,at=t+.24}
    s.rounds=math.max(0,s.rounds-1)
end
function S.TriggerTick(t)
    for rag,j in pairs(S.corpses) do
        if not IsValid(rag) or not IsValid(j.p) or not S.Live(j.target) then S.corpses[rag]=nil
        elseif t>=j.at then
            S.corpses[rag]=nil
            local pos=IsValid(j.hand) and j.hand:GetPos() or S.Point(rag,'R_Hand')
            local dir=(BZ.Body(j.target):WorldSpaceCenter()-pos):GetNormalized()
            S.Sound(rag,'trigger')
            S.Flash(rag,pos,dir)
            if IsValid(j.hand) then j.hand:AddVelocity(-dir*85) end
            j.s.triggers=j.s.triggers+1
            S.firing=rag
            local ok,err=pcall(S.Projectile,rag,j.p,pos,dir,.048)
            S.firing=nil
            if not ok then ErrorNoHalt(tostring(err)) end
        end
    end
end
function S.Compass(s,t)
    if (s.nextCompass or 0)>t then return end
    s.nextCompass=t+.4
    local mask,near=0,false
    for a in pairs(s.marks) do
        if S.Live(a) then
            local delta=BZ.Body(a):WorldSpaceCenter()-s.p:GetPos()
            mask=bit.bor(mask,bit.lshift(1,math.floor(delta:Angle().y/45+.5)%8))
            near=near or delta:LengthSqr()<320^2
        end
    end
    local cue=near and not s.near and (s.spurs or 0)<t
    if cue then s.spurs=t+8 end
    s.near=near
    if s.sectors~=mask or cue then
        s.sectors=mask
        S.Sync(s,cue and 'spurs' or nil)
    end
end
