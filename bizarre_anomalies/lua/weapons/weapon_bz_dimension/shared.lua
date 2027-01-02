SWEP.Base='weapon_base'
SWEP.PrintName='DEADLY GAMBIT'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminOnly=false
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
    if CLIENT and IsFirstTimePredicted() and self:GetOwner()==LocalPlayer() then
        BZ.Dimension.Cards.Challenge(self)
    elseif SERVER and game.SinglePlayer() then
        BZ.Dimension.Activate(self:GetOwner())
    end
end
function SWEP:SecondaryAttack()
    -- Single-player doesn't predict SWEP attacks. Allow checking the picker
    -- alone without changing how a real two-player challenge is accepted.
    if SERVER then
        if game.SinglePlayer() then self:CallOnClient('SecondaryAttack') end
    elseif IsFirstTimePredicted() and self:GetOwner()==LocalPlayer() then
        BZ.Dimension.Cards.Choose(self)
    end
end
if CLIENT then
    -- DrawHUD is local to the equipped SWEP. Deploy alone is not reliable
    -- for a weapon selected by the server, or across an HG fake/get-up.
    function SWEP:DrawHUD() BZ.Dimension.Cards.Track(self) end
    function SWEP:Holster() BZ.Dimension.Cards.Untrack(self);return true end
    function SWEP:OnRemove() BZ.Dimension.Cards.Untrack(self) end
end
function SWEP:Reload() end
function SWEP:ShouldDropOnDie() return false end
function SWEP:OnDrop() if SERVER then self:Remove() end end
function SWEP:PreDrawViewModel() return true end
function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModel2() end
