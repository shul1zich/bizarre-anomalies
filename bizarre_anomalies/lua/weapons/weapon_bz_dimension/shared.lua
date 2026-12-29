SWEP.Base='weapon_base'
SWEP.PrintName='POCKET DIMENSION'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminOnly=true
SWEP.Slot=5
SWEP.SlotPos=8
SWEP.Weight=0
SWEP.NoDrop=true
SWEP.bigNoDrop=true
SWEP.AutoSwitchTo=false
SWEP.AutoSwitchFrom=false
SWEP.DrawAmmo=false
SWEP.DrawCrosshair=true
SWEP.ViewModel='models/weapons/c_arms_citizen.mdl'
SWEP.WorldModel='models/weapons/c_arms.mdl'
SWEP.UseHands=false
SWEP.ShowViewModel=false
SWEP.ShowWorldModel=false
SWEP.Primary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Secondary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.BZInstructions='weapon.dimension'
if CLIENT and BZ and BZ.L then SWEP.Instructions=BZ.L(SWEP.BZInstructions) end
function SWEP:Initialize() self:SetHoldType('normal') end
function SWEP:PrimaryAttack()
    if CLIENT then return end
    local p=self:GetOwner()
    if IsValid(p) and p:GetActiveWeapon()==self then BZ.Dimension.Activate(p) end
end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end
function SWEP:ShouldDropOnDie() return false end
function SWEP:OnDrop() if SERVER then self:Remove() end end
function SWEP:PreDrawViewModel() return true end
function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModel2() end
