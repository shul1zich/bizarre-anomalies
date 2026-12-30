include('shared.lua')
-- Server SetNoDraw would suppress replication and client movement prediction.
-- Bounds may arrive either with the initial baseline or after Initialize.
function ENT:ApplyBounds(h)
    if not self.readyForBounds or h.x<=0 or h==self.builtHalf then return end
    self:BuildPanel(h)
    if not self.PDError then self.builtHalf=h end
end
function ENT:Initialize()
    self:DrawShadow(false)
    self.readyForBounds=true
    self:ApplyBounds(self:GetPanelHalf())
end
function ENT:Draw() end
