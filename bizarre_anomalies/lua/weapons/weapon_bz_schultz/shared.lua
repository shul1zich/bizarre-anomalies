SWEP.Base='weapon_revolver357'
SWEP.CooldownDeploy=0.4
SWEP.RecoilMul=0.4
SWEP.addSprayMul=0.5
SWEP.PrintName='SCHULTZ • .357 Magnum'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminSpawnable=false
SWEP.NoDrop=true
SWEP.BZVirtualReserve=true
SWEP.AutoSwitchTo=false
SWEP.CantFireFromCollision=true
SWEP.Instructions='СКМ — выбор, E — приём, R — перезарядка'
function SWEP:ShouldDropOnDie() return false end

-- Keep the native timing, animations, ejection and ReloadEnd. Only the
-- reserve check and transfer at the end of the animation are personal.
function SWEP:CanReload()
    local p=self:GetOwner()
    if not IsValid(p) then return false end
    local ok=weapons.GetStored('homigrad_base').CanReload(self)
    if ok or p:GetAmmoCount(self:GetPrimaryAmmoType())>0 then return ok end
    local body=hg.GetCurrentCharacter(p)
    local o=p.organism
    return not (IsValid(body) and body:IsRagdoll() and IsValid(body.ConsLH))
        and not (o and (o.larmamputated or o.rarmamputated))
        and self:LastShootTime()+.1<=CurTime() and not self.ReloadNext
        and self:CanUse() and self:Clip1()<self:GetMaxClip1()
end
function SWEP:InsertAmmo()
    local p=self:GetOwner()
    if not IsValid(p) or not p:Alive() then return end
    local S=BZ.Schultz
    if SERVER and not S.Personal(p,self) then return end
    if SERVER then S.Reconcile(S.owners[p]) end
    self.Drum={1,1,1,1,1,1}
    self:SetClip1(6)
    if SERVER then
        self:SetNWInt('Clip1',6)
        self:SendDrum()
        S.Sync(S.owners[p])
    end
end

-- sh_options checks CanUse immediately before crediting the player. Keep
-- that exchange disabled on this SWEP even for an out-of-band menu request.
function SWEP:CanUse()
    if SERVER and net.Receivers and net.Receivers.unload_ammo then
        local caller=debug.getinfo(2,'f')
        if caller and caller.func==net.Receivers.unload_ammo then return false end
    end
    return weapons.GetStored('homigrad_base').CanUse(self)
end
-- Delegate the full native firing sequence, including prediction, dry
-- fire, sound and recoil. Only a paid primary shot may consume SIX IN ONE.
function SWEP:Shoot(override)
    local S=BZ.Schultz
    local p=self:GetOwner()
    local s=SERVER and S.owners[p]
    if s and s.gun==self then
        if s.six and not p:KeyDown(IN_ATTACK) then return false end
        if s.six or (S.Charged(s.mask,1) and BZ.Body(p)~=p) then
            self.BZChargedPose=S.ChargedPose(s)
            if not self.BZChargedPose then return false end
        end
    end
    local fired=weapons.GetStored('weapon_revolver2').Shoot(self,override)
    self.BZChargedPose=nil
    return fired
end

-- Shoot marks chamber 1 spent and rotates BEFORE PrimaryShoot calls
-- FireBullet. Preserve the identity of that round across the rotation.
function SWEP:ShiftDrum(val)
    local S=BZ.Schultz
    local s=SERVER and S.owners[self:GetOwner()]
    local mask=s and s.gun==self and s.mask or self:GetNWInt('BZ.S.Charges',0)
    self.BZShotSpecial=self.Drum[1]==-1 and S.Charged(mask,1)
    local six=self.Drum[1]==-1 and (s and s.six and self.BZChargedPose or CLIENT and self:GetNWBool('BZ.S.Six',false) and S.Count(self.Drum)==5)
    weapons.GetStored('weapon_revolver2').ShiftDrum(self,val)
    if six then
        self.BZShotSix=six
        return
    end
    local step=math.max(1,math.Round(val%6))
    if s and s.gun==self then
        S.Sync(s,false,step)
    elseif CLIENT and mask~=0 then
        local rotated=S.Align(mask,self.Drum,step)
        self:SetNWInt('BZ.S.Charges',rotated)
    end
end
function SWEP:FireBullet()
    local S=BZ.Schultz
    local charged=self.BZShotSpecial
    self.BZShotSpecial=nil
    local six=self.BZShotSix
    self.BZShotSix=nil
    if six then
        -- PrimaryShoot always takes the last round after FireBullet returns.
        for i=1,6 do self.Drum[i]=-1 end
        self:SetClip1(1)
        if SERVER then
            local s=S.owners[self:GetOwner()]
            if s and s.gun==self and s.six then S.FireSix(s,six) end
        else
            self:SetDrum(self.Drum)
        end
        return
    end
    if SERVER then
        local p=self:GetOwner()
        if not S.Personal(p,self) then return end
        if charged then return S.FireSpecial(S.owners[p],self.BZChargedPose) end
    elseif charged then return end
    return weapons.GetStored('homigrad_base').FireBullet(self)
end
