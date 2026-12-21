SWEP.Base='weapon_base'
SWEP.PrintName='Mirror Damage'
SWEP.Author='Bizarre Anomalies'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=true
SWEP.AdminOnly=true
SWEP.AdminSpawnable=true
SWEP.Slot=5
SWEP.SlotPos=1
SWEP.Weight=0
SWEP.AutoSwitchTo=false
SWEP.AutoSwitchFrom=false
SWEP.NoDrop=true
SWEP.DrawAmmo=false
SWEP.DrawCrosshair=true
SWEP.DrawWeaponInfoBox=false
SWEP.BounceWeaponIcon=false
-- Valid stock models for the engine; never draw either model while held.
SWEP.ViewModel='models/weapons/c_pistol.mdl'
SWEP.WorldModel='models/weapons/w_357.mdl'
SWEP.UseHands=false
SWEP.ShowViewModel=false
SWEP.ShowWorldModel=false
SWEP.Primary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Secondary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.BZInstructions='weapon.mirror'
if CLIENT and BZ and BZ.L then SWEP.Instructions=BZ.L(SWEP.BZInstructions) end
function SWEP:Initialize() self:SetHoldType('normal') end
function SWEP:Deploy() self:SetHoldType('normal'); return true end
function SWEP:Holster() return true end -- the mirror remains active when switching weapons
function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime()+0.25)
    if SERVER and BZ and BZ.Mirror then BZ.Mirror.Select(self) end
end
function SWEP:SecondaryAttack() self:SetNextSecondaryFire(CurTime()+0.25) end
function SWEP:Reload()
    -- Continuous R is handled server-side by StartCommand; a tap never recalls.
end
function SWEP:ShouldDropOnDie() return false end
function SWEP:OnRemove() if SERVER and BZ and BZ.Mirror then BZ.Mirror.ReleaseWeapon(self) end end
function SWEP:OwnerChanged() if SERVER and BZ and BZ.Mirror then BZ.Mirror.OwnerChanged(self) end end
function SWEP:OnDrop()
    if SERVER and BZ and BZ.Mirror then BZ.Mirror.ReleaseWeapon(self,'mirror.drop'); self.BZMirrorAuthorized=nil
        local w=self; timer.Simple(0,function() if IsValid(w) and not IsValid(w:GetOwner()) then w:Remove() end end) end
end
function SWEP:Equip(p) if SERVER and BZ and BZ.Mirror then BZ.Mirror.Equip(self,p) end end
function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModelTranslucent() end
function SWEP:DrawWorldModel2() end
function SWEP:PreDrawViewModel() return true end
function SWEP:ViewModelDrawn() end
function SWEP:PreDrawPlayerHands() return true end
