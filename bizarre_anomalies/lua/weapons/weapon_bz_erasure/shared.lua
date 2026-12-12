SWEP.Base='weapon_base'
SWEP.PrintName='TIME ERASURE'
SWEP.Author='Bizarre Anomalies'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminOnly=true
SWEP.AdminSpawnable=false
SWEP.Slot=5
SWEP.SlotPos=3
SWEP.Weight=0
SWEP.AutoSwitchTo=false
SWEP.AutoSwitchFrom=false
SWEP.NoDrop=true
SWEP.DrawAmmo=false
SWEP.DrawCrosshair=true
SWEP.ViewModel='models/weapons/c_pistol.mdl'
SWEP.WorldModel='models/weapons/w_357.mdl'
SWEP.UseHands=false
SWEP.ShowViewModel=false
SWEP.ShowWorldModel=false
SWEP.Primary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Secondary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Instructions='ЛКМ — стереть время на 6 с (КД 30 с). ПКМ — пропустить 3 с (КД 25 с). Нажмите для движения по инерции. Удерживайте и смотрите вперёд для максимальной дальности или укажите точку на полу. Отпустите для перемещения.'
function SWEP:Initialize() self:SetHoldType('normal') end
function SWEP:Deploy() self:SetHoldType('normal'); return true end
function SWEP:Holster()
    if CLIENT and BZ and BZ.Erasure and BZ.Erasure.ClearPreview then BZ.Erasure.ClearPreview(self) end
    if SERVER and BZ and BZ.Erasure and BZ.Erasure.CancelSkip then BZ.Erasure.CancelSkip(self) end
    return not (BZ and BZ.Erasure and BZ.Erasure.IsActive(self:GetOwner()))
end
function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime()+0.2)
    if SERVER and BZ and BZ.Erasure then BZ.Erasure.Toggle(self) end
end
function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime()+0.2)
    if SERVER and BZ and BZ.Erasure then BZ.Erasure.BeginSkip(self) end
end
function SWEP:Think()
    if CLIENT and BZ and BZ.Erasure and BZ.Erasure.PreviewThink then BZ.Erasure.PreviewThink(self) end
    if SERVER and self.BZSkipPreview and BZ and BZ.Erasure then
        local p=self:GetOwner()
        if not IsValid(p) or not p:KeyDown(IN_ATTACK2) then BZ.Erasure.SkipThink(self) end
    end
end
function SWEP:Reload() end
function SWEP:ShouldDropOnDie() return false end
function SWEP:OnRemove() if CLIENT and BZ and BZ.Erasure and BZ.Erasure.ClearPreview then BZ.Erasure.ClearPreview(self) end; if SERVER and BZ and BZ.Erasure then BZ.Erasure.Release(self) end end
function SWEP:OwnerChanged() if CLIENT and BZ and BZ.Erasure and BZ.Erasure.ClearPreview then BZ.Erasure.ClearPreview(self) end; if SERVER and BZ and BZ.Erasure then BZ.Erasure.OwnerChanged(self) end end
function SWEP:OnDrop()
    if SERVER and BZ and BZ.Erasure then BZ.Erasure.Release(self); self:Remove() end
end
function SWEP:Equip(p) if SERVER and BZ and BZ.Erasure then BZ.Erasure.Equip(self,p) end end
function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModel2() end
function SWEP:DrawWorldModelTranslucent() end
function SWEP:PreDrawViewModel() return true end
function SWEP:PreDrawPlayerHands() return true end
function SWEP:DrawHUD() if CLIENT and BZ and BZ.Erasure and BZ.Erasure.DrawWeaponHUD then BZ.Erasure.DrawWeaponHUD(self) end end
