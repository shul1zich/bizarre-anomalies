SWEP.Base='weapon_base'
SWEP.PrintName='INVERSE'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminOnly=true
SWEP.Slot=5
SWEP.SlotPos=7
SWEP.Weight=0
SWEP.NoDrop=true
SWEP.bigNoDrop=true
SWEP.AutoSwitchTo=false
SWEP.AutoSwitchFrom=false
SWEP.DontEquipInstantly=true
SWEP.DrawAmmo=false
SWEP.DrawCrosshair=false
SWEP.UseHands=false
SWEP.ShowViewModel=false
SWEP.ShowWorldModel=false
SWEP.ViewModel='models/weapons/c_arms_citizen.mdl'
SWEP.WorldModel='models/weapons/c_arms.mdl'
SWEP.HoldType='magic'
SWEP.Primary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Secondary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.BZInstructions='weapon.inverse'
if CLIENT and BZ and BZ.L then SWEP.Instructions=BZ.L(SWEP.BZInstructions) end
function SWEP:Initialize() self:SetHoldType('magic') end
function SWEP:Deploy() self:SetHoldType('magic'); return true end
function SWEP:Holster()
    if SERVER and BZ.Inverse then BZ.Inverse.Stop(self:GetOwner()) end
    if CLIENT and BZ.Inverse then BZ.Inverse.ReleaseGrip(self) end
    return true
end
function SWEP:OnDrop() if SERVER then self:Remove() end end
function SWEP:OnRemove()
    if CLIENT and BZ.Inverse then BZ.Inverse.ReleaseGrip(self) end
end
function SWEP:ShouldDropOnDie() return false end
function SWEP:PrimaryAttack() self:SetNextPrimaryFire(CurTime()+.2) end
function SWEP:SecondaryAttack() self:SetNextSecondaryFire(CurTime()+.2) end
function SWEP:Reload() end
function SWEP:DrawWorldModel()
    if CLIENT and BZ.Inverse and BZ.Inverse.Hands then BZ.Inverse.Hands(self) end
end
function SWEP:DrawWorldModel2() self:DrawWorldModel() end
function SWEP:DrawWorldModelTranslucent() self:DrawWorldModel() end
function SWEP:PreDrawViewModel() return true end
function SWEP:PreDrawPlayerHands() return true end
