SWEP.Base='weapon_revolver357'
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
    self.Drum={1,1,1,1,1,1}
    self:SetClip1(6)
    if SERVER then
        self:SetNWInt('Clip1',6)
        self:SendDrum()
        S.Reloaded(S.owners[p])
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
function SWEP:FireBullet()
    local S=BZ.Schultz
    if SERVER then
        local p=self:GetOwner()
        if not S.Personal(p,self) then return end
        local s=S.owners[p]
        S.Activity(s,CurTime())
        if s.special>0 then return S.FireSpecial(s) end
    elseif self:GetNWBool('BZ.S.Special',false) then return end
    return weapons.GetStored('homigrad_base').FireBullet(self)
end
