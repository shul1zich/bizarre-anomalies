AddCSLuaFile('shared.lua')
AddCSLuaFile('cl_init.lua')
include('shared.lua')
function ENT:Initialize()
    self:SetModel('models/props_lab/citizenradio.mdl')
    self:SetMaterial('models/shiny')
    self:SetColor(Color(155,30,45))
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    local phys=self:GetPhysicsObject()
    if IsValid(phys) then phys:Wake() end
end
function ENT:SpawnFunction(p,tr,class)
    if not IsValid(p) or not p:IsAdmin() or not tr.Hit then return end
    local e=ents.Create(class)
    if not IsValid(e) then return end
    e:SetPos(tr.HitPos+tr.HitNormal*16)
    e:Spawn(); e:Activate()
    return e
end
function ENT:Use(p)
    if self.BZUsed or not IsValid(p) or not p:IsPlayer() or not p:Alive() then return end
    if p:GetPos():DistToSqr(self:GetPos())>110*110 then return end
    if not BZ or not BZ.ApplyVoice or not BZ.ApplyVoice(p) then return end
    self.BZUsed=true
    self:EmitSound('items/smallmedkit1.wav',65,80)
    self:Remove()
end
