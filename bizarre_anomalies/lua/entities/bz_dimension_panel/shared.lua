ENT.Type='anim'
ENT.Base='base_anim'
ENT.PrintName='POCKET DIMENSION'
ENT.Spawnable=false
ENT.RenderGroup=RENDERGROUP_OPAQUE
ENT.DoNotDuplicate=true
ENT.PhysgunDisabled=true
ENT.DisableDuplicator=true

function ENT:SetupDataTables()
    self:NetworkVar('Vector',0,'PanelHalf')
    if CLIENT then
        self:NetworkVarNotify('PanelHalf',function(e,_,_,h) e:ApplyBounds(h) end)
    end
end

-- Axis-aligned Source bounds for walk traces and a matching immovable
-- physics box for props and Z-City ragdolls. Never use the donor model hull.
function ENT:BuildPanel(h)
    -- The client's prediction uses the box only. Never create a second
    -- VPhysics body on a replicated server entity.
    if SERVER then self:PhysicsInitBox(-h,h) end
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionBounds(-h,h)
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    if CLIENT then return end
    local ph=self:GetPhysicsObject()
    if not IsValid(ph) then self.PDError='PhysicsInitBox failed';return end
    ph:EnableMotion(false)
    ph:EnableCollisions(true)
    ph:Sleep()
    self.PDError=nil
end
