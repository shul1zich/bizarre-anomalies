SWEP.Base='weapon_base'
SWEP.PrintName='HITMAN · VANISH / DISGUISE'
SWEP.BZHitmanControl=true
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminOnly=true
SWEP.Slot=5
SWEP.SlotPos=9
SWEP.Weight=0
SWEP.NoDrop=true
SWEP.bigNoDrop=true
SWEP.DontEquipInstantly=true
SWEP.AutoSwitchTo=false
SWEP.AutoSwitchFrom=false
SWEP.DrawAmmo=false
SWEP.DrawCrosshair=false
SWEP.UseHands=false
SWEP.ViewModel='models/weapons/c_arms_citizen.mdl'
SWEP.WorldModel=''
SWEP.HoldType='normal'
SWEP.Primary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Secondary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.BZInstructions='weapon.hitman'
if CLIENT and BZ and BZ.L then SWEP.Instructions=BZ.L(SWEP.BZInstructions) end
function SWEP:Initialize() self:SetHoldType('normal') end
function SWEP:PrimaryAttack()
    if SERVER and not BZ.Hitman.Toggle(self:GetOwner(),self) then return end
    self:SetNextPrimaryFire(CurTime()+.25)
end
function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime()+.35)
    if SERVER then BZ.Hitman.Disguise(self:GetOwner(),self) end
end
function SWEP:Reload() end
function SWEP:OnDrop() if SERVER then self:Remove() end end
function SWEP:ShouldDropOnDie() return false end
function SWEP:PreDrawViewModel() return true end
function SWEP:PreDrawPlayerHands() return true end
function SWEP:DrawWorldModel() end
SWEP.DrawWorldModel2=SWEP.DrawWorldModel
SWEP.DrawWorldModelTranslucent=SWEP.DrawWorldModel
