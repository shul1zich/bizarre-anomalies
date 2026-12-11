SWEP.Base='weapon_base'
SWEP.PrintName='Blood Rage'
SWEP.Author='Bizarre Anomalies'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminOnly=true
SWEP.Slot=5
SWEP.SlotPos=3
SWEP.Weight=0
SWEP.AutoSwitchTo=false
SWEP.AutoSwitchFrom=false
SWEP.NoDrop=true
SWEP.DrawAmmo=false
SWEP.DrawCrosshair=false
SWEP.DrawWeaponInfoBox=false
SWEP.ViewModel='models/weapons/c_pistol.mdl'
SWEP.WorldModel='models/weapons/w_357.mdl'
SWEP.ShowViewModel=false
SWEP.ShowWorldModel=false
SWEP.UseHands=false
SWEP.Primary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Secondary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Instructions='BLOOD RAGE: пассивная ярость. Используй клавишу O (bz_rage_key). Этот SWEP оставлен только для совместимости.'
function SWEP:Initialize() self:SetHoldType('normal') end
function SWEP:Deploy() self:SetHoldType('normal'); return true end
function SWEP:Holster() return true end
function SWEP:PrimaryAttack() self:SetNextPrimaryFire(CurTime()+0.25) end
function SWEP:SecondaryAttack() self:SetNextSecondaryFire(CurTime()+0.25) end
function SWEP:Reload() end
function SWEP:ShouldDropOnDie() return false end
function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModelTranslucent() end
function SWEP:PreDrawViewModel() return true end
function SWEP:PreDrawPlayerHands() return true end
