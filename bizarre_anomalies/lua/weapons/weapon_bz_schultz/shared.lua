SWEP.Base='weapon_revolver2'
SWEP.PrintName='SCHULTZ • Six Lives'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminSpawnable=false
SWEP.NoDrop=true
SWEP.AutoSwitchTo=false
SWEP.Instructions='G — выбрать приём. ЛКМ и R — штатные действия Z-City.'
function SWEP:ShouldDropOnDie() return false end
-- Native Shoot owns prediction, sound, spent chamber, recoil and Clip1.
-- This override replaces only the projectile on a successful disarm.
function SWEP:FireBullet()
    local S=BZ and BZ.Schultz
    if SERVER and S and S.Disarm and S.Disarm(self) then return end
    if CLIENT and self:GetNWBool('BZ.S.Disarm',false) then return end
    return weapons.GetStored('homigrad_base').FireBullet(self)
end

function SWEP:CanUse()
    if self:GetNWFloat('BZ.S.Last',0)>CurTime() then return not self.reload end
    return weapons.GetStored('homigrad_base').CanUse(self)
end
function SWEP:Reload(time)
    if self:GetNWFloat('BZ.S.Last',0)>CurTime() or self:GetNWBool('BZ.S.Volley',false) then return end
    return weapons.GetStored('homigrad_base').Reload(self,time)
end
function SWEP:PrimaryAttack(broadcast)
    if self:GetNWBool('BZ.S.Volley',false) then return end
    return weapons.GetStored('homigrad_base').PrimaryAttack(self,broadcast)
end
