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
-- Shoot marks chamber 1 spent and rotates BEFORE PrimaryShoot calls
-- FireBullet. Preserve the identity of that round across the rotation.
function SWEP:ShiftDrum(val)
    local S=BZ.Schultz
    local s=SERVER and S.owners[self:GetOwner()]
    local mask=s and s.gun==self and s.mask or self:GetNWInt('BZ.S.Charges',0)
    self.BZShotSpecial=self.Drum[1]==-1 and S.Charged(mask,1)
    weapons.GetStored('weapon_revolver2').ShiftDrum(self,val)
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
    if SERVER then
        local p=self:GetOwner()
        if not S.Personal(p,self) then return end
        if charged then return S.FireSpecial(S.owners[p]) end
    elseif charged then return end
    return weapons.GetStored('homigrad_base').FireBullet(self)
end
