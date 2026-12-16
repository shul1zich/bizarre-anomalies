-- Two networked props, no NPC logic. All gameplay is scheduled by the owner.
local R=BZ.Revenant
local clone={Type='anim',Base='base_anim',Spawnable=false,AutomaticFrameAdvance=true}
local coin={Type='anim',Base='base_anim',Spawnable=false}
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
    function coin:Initialize()
        self:SetModel('models/props_junk/garbage_metalcan001a.mdl')
        self:PhysicsInitSphere(R.C.coinRadius,'metal')
        local box=Vector(R.C.coinRadius,R.C.coinRadius,R.C.coinRadius)
        self:SetCollisionBounds(-box,box)
        self:SetMoveType(MOVETYPE_VPHYSICS)
        self:SetSolid(SOLID_VPHYSICS)
        self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
        self:DrawShadow(false)
        self:SetHealth(1)
    end
    function coin:OnTakeDamage(d)
        if d:IsBulletDamage() then R.StrikeCoin(self,d:GetAttacker(),d:GetAmmoType(),d:GetDamage(),d:GetInflictor()) end
    end
else
    function clone:GetPlayerColor() return self:GetNWVector('BZ.Tint') end
    function clone:Draw() self:DrawModel() end
    local rim,face,accent=Color(250,220,149),Color(113,81,39),Color(247,237,196)
    local shine=Material('sprites/light_glow02_add')
    local function disc(radius)
        local d={}
        for i=0,23 do
            local a=i*math.pi/12
            d[i+1]={x=math.cos(a)*radius,y=math.sin(a)*radius}
        end
        return d
    end
    local outer,inner=disc(31),disc(25)
    function coin:Draw()
        local pos=self:GetPos()
        local ang=self:GetAngles()
        for i=1,2 do
            if i==2 then ang:RotateAroundAxis(ang:Right(),180) end
            cam.Start3D2D(pos+ang:Up()*.14,ang,.14)
            draw.NoTexture()
            surface.SetDrawColor(rim); surface.DrawPoly(outer)
            surface.SetDrawColor(face); surface.DrawPoly(inner)
            surface.SetDrawColor(accent)
            surface.DrawRect(-7,-15,4,30); surface.DrawRect(3,-15,4,30)
            surface.DrawRect(-11,-15,22,3); surface.DrawRect(-11,12,22,3)
            cam.End3D2D()
        end
        local rising=self:GetVelocity().z>0
        if self.rising and not rising and not self.glint then self.glint=CurTime() end
        self.rising=rising
        local dt=self.glint and CurTime()-self.glint
        local flash=dt and math.sin(math.pi*math.Clamp(dt/.26,0,1)) or 0
        local gleam=math.abs(ang:Up():Dot((EyePos()-pos):GetNormalized()))^5
        render.SetMaterial(shine)
        render.DrawSprite(pos,13+flash*21,10+gleam*7,Color(255,191,82,92+flash*130))
        render.DrawSprite(pos,18+flash*34,1.6+flash*2,Color(255,246,209,75+gleam*70+flash*108))
    end
end
scripted_ents.Register(clone,'bz_rev_double')
scripted_ents.Register(coin,'bz_rev_coin')
