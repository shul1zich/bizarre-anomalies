SWEP.Base='weapon_base'
SWEP.PrintName='WONDER OF U'
SWEP.Author='Bizarre Anomalies'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminOnly=true
SWEP.AdminSpawnable=false
SWEP.Slot=5
SWEP.SlotPos=4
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
SWEP.Instructions='ЛКМ — OMEN на 5 с. Дуга показывает примерное направление главной угрозы. ПКМ по игроку до 1000 ед. ставит скрытую метку до смены цели или сброса. Без цели ПКМ усиливает активное преследование на 10 с и блокирует ваши атаки. Пассивная защита сохраняется при смене оружия.'
function SWEP:Initialize() self:SetHoldType('normal') end
function SWEP:Deploy() self:SetHoldType('normal'); return true end
function SWEP:Holster()
    return not (BZ and BZ.WOU and BZ.WOU.FateLocked and BZ.WOU.FateLocked(self:GetOwner()))
end
function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime()+0.25)
    if SERVER then BZ.WOU.Activate(self,'omen') end
end
function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime()+0.25)
    if SERVER then BZ.WOU.Activate(self,'fate') end
end
function SWEP:Reload() end
function SWEP:ShouldDropOnDie() return false end
function SWEP:Equip(p) if SERVER then BZ.WOU.Equip(self,p) end end
function SWEP:OwnerChanged() if SERVER then BZ.WOU.OwnerChanged(self) end end
function SWEP:OnRemove() if SERVER then BZ.WOU.Release(self) end end
function SWEP:OnDrop() if SERVER then BZ.WOU.Release(self); self:Remove() end end
function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModel2() end
function SWEP:DrawWorldModelTranslucent() end
function SWEP:PreDrawViewModel() return true end
function SWEP:PreDrawPlayerHands() return true end
function SWEP:DrawHUD() if CLIENT then BZ.WOU.DrawHUD() end end
