-- Local display only. Do not give, parent or duplicate a real SWEP.
local white=Vector(1,1,1)
local function release(e)
    if IsValid(e.ppGun) then e.ppGun:Remove() end
    e.ppGun=nil
end
local function held(e)
    local path=e:GetNWString('BZ.PP.Model','')
    if e.ppPath~=path then
        release(e)
        e.ppPath=path
        if path~='' and util.IsValidModel(path) then
            e.ppGun=ClientsideModel(path,RENDERGROUP_OPAQUE)
            local gun=e.ppGun
            if IsValid(gun) then
                gun:SetNoDraw(true)
                gun:SetModelScale(e:GetNWFloat('BZ.PP.Scale',1),0)
                gun:SetBodyGroups(e:GetNWString('BZ.PP.Groups',''))
                local seq=gun:LookupSequence('idle')
                if seq>=0 then gun:ResetSequence(seq); gun:SetCycle(0) end
                e.ppHand=e:LookupBone('ValveBiped.Bip01_R_Hand')
            end
        end
    end
    local gun=e.ppGun
    if not IsValid(gun) or not e.ppHand then return end
    local m=e:GetBoneMatrix(e.ppHand)
    if not m then return end
    local pos,ang=LocalToWorld(e:GetNWVector('BZ.PP.Offset'),e:GetNWAngle('BZ.PP.Angle'),m:GetTranslation(),m:GetAngles())
    gun:SetPos(pos); gun:SetAngles(ang); gun:SetupBones(); gun:DrawModel()
end
return function(actor)
    function actor:GetPlayerColor() return self:GetNWVector('PlayerColor',white) end
    function actor:Draw()
        self:DrawModel()
        self.shouldTransmit=true
        if self.GetNetVar then
            if RenderAccessories then RenderAccessories(self,self:GetNetVar('Accessories')) end
            if RenderAccessoriesCool then RenderAccessoriesCool(self,self) end
            if RenderArmors then RenderArmors(self,self:GetNetVar('Armor'),self) end
        end
        held(self)
    end
    function actor:OnRemove()
        release(self)
        for _,list in pairs({self.modelAccess,self.modelArmor}) do
            for _,m in pairs(list) do if IsValid(m) then m:Remove() end end
        end
    end
end
