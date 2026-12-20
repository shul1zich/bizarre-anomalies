-- Two networked props, no NPC logic. All gameplay is scheduled by the owner.
local R=BZ.Revenant
local clone={Type='anim',Base='base_anim',Spawnable=false,AutomaticFrameAdvance=true}
if SERVER then
    function clone:Initialize()
        self:SetMoveType(MOVETYPE_NONE)
        self:SetSolid(SOLID_BBOX)
        self:SetCollisionBounds(Vector(-15,-15,0),Vector(15,15,71))
        self:SetHealth(R.C.cloneHP)
    end
    function clone:OnTakeDamage(d)
        R.HurtClone(self,d)
    end
else
    function clone:GetPlayerColor() return self:GetNWVector('BZ.Tint') end
    function clone:Draw() self:DrawModel() end
end
scripted_ents.Register(clone,'bz_rev_double')
local eye={Type='anim',Base='base_anim',Spawnable=false,RenderGroup=RENDERGROUP_TRANSLUCENT}
if SERVER then
    function eye:Initialize()
        self:SetModel('models/props_junk/garbage_metalcan001a.mdl')
        self:DrawShadow(false)
        self:SetMoveType(MOVETYPE_NONE)
        self:SetSolid(SOLID_NONE)
        self:SetHealth(R.C.abyss.hp)
    end
    function eye:OnTakeDamage(d) R.HitEye(self,d) end
    function eye:OnRemove() R.LostEye(self) end
else
    include('bizarre/revenant/cl_eyes.lua')(eye)
end
scripted_ents.Register(eye,'bz_rev_eye')
