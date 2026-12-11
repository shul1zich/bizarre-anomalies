SWEP.Base='weapon_base'
SWEP.PrintName='PUPPET MASTER'
SWEP.Author='Bizarre Anomalies'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=true
SWEP.AdminOnly=true
SWEP.AdminSpawnable=true
SWEP.Slot=5
SWEP.SlotPos=2
SWEP.Weight=0
SWEP.AutoSwitchTo=false
SWEP.AutoSwitchFrom=false
SWEP.DrawAmmo=false
SWEP.DrawCrosshair=false
SWEP.DrawWeaponInfoBox=false
SWEP.ViewModel='models/weapons/c_pistol.mdl'
SWEP.WorldModel='models/weapons/w_357.mdl'
SWEP.ShowViewModel=false
SWEP.ShowWorldModel=false
SWEP.UseHands=false
SWEP.NoDrop=true
SWEP.Primary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Secondary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo='none'}
SWEP.Instructions='Одноразовая тетрадь. ЛКМ — открыть тетрадь сознаний. После проникновения: SPACE — начать схватку, F6 — тихо выйти или разорвать связь.'
function SWEP:Initialize() self:SetHoldType('normal') end
function SWEP:Deploy() self:SetHoldType('normal'); return true end
function SWEP:PrimaryAttack() self:SetNextPrimaryFire(CurTime()+0.5); if SERVER and BZ and BZ.Puppet then BZ.Puppet.Open(self) end end
function SWEP:SecondaryAttack() self:SetNextSecondaryFire(CurTime()+0.5); if SERVER and BZ and BZ.Puppet then BZ.Puppet.Open(self) end end
function SWEP:Reload() end
function SWEP:Equip(p) if SERVER and BZ and BZ.Puppet then BZ.Puppet.Equip(self,p) end end
function SWEP:OwnerChanged() if SERVER and BZ and BZ.Puppet then BZ.Puppet.OwnerChanged(self) end end
function SWEP:OnDrop() if SERVER and BZ and BZ.Puppet then self.BZPuppetAuthorized=nil end end
function SWEP:ShouldDropOnDie() return false end
function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModelTranslucent() end
function SWEP:PreDrawViewModel() return true end
function SWEP:PreDrawPlayerHands() return true end
function SWEP:DrawHUD() if CLIENT and BZ and BZ.Puppet and BZ.Puppet.DrawWeaponHUD then BZ.Puppet.DrawWeaponHUD(self) end end
