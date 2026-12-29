AddCSLuaFile('shared.lua')
AddCSLuaFile('cl_init.lua')
include('shared.lua')

function ENT:Initialize()
    local h=self.half
    if not h then self:Remove(); return end
    -- Server collision only. Six boxes leave the entire interior empty.
    self:SetModel('models/hunter/blocks/cube025x025x025.mdl')
    self:SetNoDraw(true)
    self:DrawShadow(false)
    self:PhysicsInitBox(-h,h)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionBounds(-h,h)
    self:EnableCustomCollisions(true)
    local ph=self:GetPhysicsObject()
    if not IsValid(ph) then self:Remove(); return end
    ph:EnableMotion(false)
    ph:Sleep()
end
