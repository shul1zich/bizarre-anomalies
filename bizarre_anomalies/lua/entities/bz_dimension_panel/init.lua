AddCSLuaFile('shared.lua')
AddCSLuaFile('cl_init.lua')
include('shared.lua')

local function initialize(e)
    if not e.half then e.PDError='missing extents';return end
    e:SetModel('models/hunter/blocks/cube025x025x025.mdl')
    e:SetPanelHalf(e.half)
    e:DrawShadow(false)
    e:BuildPanel(e.half)
end

function ENT:Initialize()
    -- Spawn dispatches Initialize through the engine. Keep errors on the
    -- entity so the creating command can name the face and clean up the set.
    local ok,err=xpcall(initialize,debug.traceback,self)
    if not ok then self.PDError=err end
end
