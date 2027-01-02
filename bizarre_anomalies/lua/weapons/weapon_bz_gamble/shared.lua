-- Only this instance uses the trial input and the concealed MR-96 drum.
-- Do not change the native revolver, its stored base, or any personal SWEP.
SWEP.Base='weapon_revolver2'
SWEP.PrintName='Manurhin MR-96'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminSpawnable=false
SWEP.NoDrop=true
SWEP.bigNoDrop=true
SWEP.DoNotDuplicate=true
SWEP.AutoSwitchTo=false
SWEP.AutoSwitchFrom=false
SWEP.DrawAmmo=false
SWEP.DrawCrosshair=false
SWEP.CanSuicide=false
SWEP.AllowedInspect=false
SWEP.shouldntDrawHolstered=true
-- Native MR-96 inertia. Both HG CoreStep and Camera multiply the idle
-- recoil (zero) by 1/weight. A weightless prop poisons the IK AND the view.
SWEP.weight=1.5
SWEP.CooldownDeploy=.08
SWEP.CooldownHolster=.05
SWEP.BZInstructions='weapon.gamble'
if CLIENT and BZ and BZ.L then SWEP.Instructions=BZ.L(SWEP.BZInstructions) end
SWEP.HowToUseInstructions=''

function SWEP:InitializePost()
    self.Drum=nil
    self.Primary=table.Copy(self.Primary)
    self.Primary.DefaultClip=1
    self:SetClip1(1)
end
-- hg_insertbullet and hg_rolldrum both test .Drum. The only real array
-- belongs to the session. Neither Q, inspection nor prediction can expose it.
function SWEP:GetDrum() return {} end
local function deny() return false end
-- HG's unload_ammo credits reserve ammo *before* calling Unload.
-- Its server and client handlers both require CanUse, as does ammo switching.
-- Trial actions enter through the room, never through the ordinary weapon.
SWEP.CanUse=deny
SWEP.ShiftDrum=deny
SWEP.SendDrum=deny
SWEP.SetDrum=deny
SWEP.CanPrimaryAttack=deny
SWEP.CanSecondaryAttack=deny
SWEP.PrimaryAttack=deny
SWEP.SecondaryAttack=deny
SWEP.Shoot=deny
SWEP.PrimaryShoot=deny
SWEP.PrimaryShootEmpty=deny
SWEP.FireBullet=deny
SWEP.Reload=deny
SWEP.CanReload=deny
SWEP.InsertAmmo=deny
SWEP.Unload=deny
SWEP.OnCantReload=deny
SWEP.ShouldDropOnDie=deny
SWEP.DrawHUD=deny
SWEP.DrawHUDAdd=deny
function SWEP:Deploy()
    self.holster,self.deploy=nil,nil
    self:SetHolster(0)
    self:SetDeploy(0)
    return true
end
function SWEP:Holster() return true end

-- Offline and held poses share HG's MR-96 model offsets. The rest
-- frame used to finish a pass is the same one used to begin the pickup.
local function tableFrame(center,side,x,y,turn)
    local p=center+Vector(side*x,side*y,BZ.Dimension.RR.tableZ+1.25)
    local a=Angle(0,side*90+turn,90)
    return p,a
end

-- Feed the normal HG hand IK instead of replacing its bone callbacks.
function SWEP:PosAngChanges(p,pos,ang,...)
    local base=weapons.GetStored('homigrad_base')
    local at,facing=base.PosAngChanges(self,p,pos,ang,...)
    -- HG can skip its pose while the eye trace is being built.
    at,facing=at or pos,facing or ang
    local R=BZ.Dimension.RR
    local state=self:GetNWInt('pdPose',0)
    local t=math.max(0,CurTime()-self:GetNWFloat('pdTime',0))
    local pose=0
    if state==R.take then pose=1-R.Ease(t/.74)
    elseif state==R.pass then pose=R.Ease(t/R.setDown) end
    local selfAim=state==R.self and R.Ease(t/.69) or 0
    if state==R.dry and self:GetNWBool('pdSelf') then selfAim=1-R.Ease((t-.11)/.38) end
    if state==R.live and self:GetNWBool('pdSelf') then selfAim=1 end
    local eyes=p:EyeAngles()
    if pose>0 then
        local side=self:GetNWInt('pdSide',math.cos(math.rad(eyes.y))>0 and -1 or 1)
        local center=self:GetNWVector('pdCenter',p:GetPos()+Vector(-side*R.distance,0,0))
        -- HG adds FakePos/FakeAng *after* the hand transform. Solve
        -- for the MR-96 frame before that offset, not the mesh pivot.
        local reach,grip=tableFrame(center,side,27,3,38)
        grip:RotateAroundAxis(grip:Forward(),180)
        local offset=LocalToWorld(self.WorldPos,angle_zero,vector_origin,grip)
        at=LerpVector(pose,at,reach-offset)
        facing=LerpAngle(pose,facing,grip)
        self.lerped_positioning,self.lerped_angle=1,1
        self.setlhik=false
    elseif selfAim>0 then
        local aim=Angle(0,eyes.y,0)
        local hand=p:EyePos()+aim:Right()*12+aim:Forward()*6-vector_up*4
        local back=(p:EyePos()-hand):Angle()
        back.r=170
        at=LerpVector(selfAim,at,hand)
        facing=LerpAngle(selfAim,facing,back)
        self.setlhik=false
    elseif state==R.aim or state==R.dry then
        local lift=state==R.aim and R.Ease(t/.2) or 1-R.Ease(t/.43)
        local aim=eyes
        -- DOUBLE SHOT always targets the opposite seat. Align only the
        -- temporary weapon and HG hands, leaving the player's view alone.
        if self:GetNWBool('pdBurst') then
            local yaw=self:GetNWInt('pdSide',-1)<0 and 0 or 180
            aim=LerpAngle(lift,eyes,Angle(5,yaw,0))
            local origin=p:EyePos()
            local rel,rot=WorldToLocal(at,facing,origin,eyes)
            at,facing=LocalToWorld(rel,rot,origin,aim)
        end
        at=at+vector_up*(2.5*lift)+aim:Forward()*(2*lift)
    elseif state==R.spin then
        local u=math.sin(math.pi*math.Clamp(t/R.duration[R.spin],0,1))
        at=at+eyes:Right()*(3*u)-vector_up*(4*u)
        facing=facing+Angle(-19*u,14*u,56*u)
        self.setlhik=false
    end
    if state==R.live then
        local recoil=math.sin(math.pi*R.Ease(t/.31))
        at=at-eyes:Forward()*(3*recoil)+vector_up*(1.3*recoil)
        facing=facing+Angle(-18*recoil,0,6*recoil)
    end
    return at,facing
end

if not CLIENT then return end
function SWEP:ModelCreated(model)
    -- The base exposes speedloader and cartridge meshes even at idle.
    model:SetupBones()
    for i=96,math.min(108,model:GetBoneCount()-1) do model:ManipulateBoneScale(i,vector_origin) end
end
function SWEP:DrawPost()
    local model=self.worldModel
    if not IsValid(model) or model:GetBoneCount()<=95 then return end
    local R=BZ.Dimension.RR
    local state=self:GetNWInt('pdPose',0)
    local t=CurTime()-self:GetNWFloat('pdTime',0)
    local roll=0
    if state==R.spin then
        roll=1080*(1-(1-math.Clamp((t-.08)/.85,0,1))^3)
    elseif state==R.dry or state==R.live then
        roll=60*R.Ease(t/.14)
    end
    model:ManipulateBoneAngles(94,Angle(-roll,0,0))
    local pull=(state==R.self or state==R.aim) and R.Ease(t/R.duration[state]) or 0
    model:ManipulateBoneAngles(95,Angle(0,0,13*pull))
end
-- Render the existing HG worldModel throughout the slide. Source's
-- generic w_357 collision proxy would visibly change shape on pickup.
function SWEP:DrawWorldModel()
    if IsValid(self:GetOwner()) or not BZ.Dimension.view then return end
    local R=BZ.Dimension.RR
    local start=self:GetNWFloat('pdTime',0)
    local state=self:GetNWInt('pdPose',0)
    local sign=self:GetNWInt('pdSide',-1)
    local x,y,turn=0,0,state==R.table and sign==1 and 180 or 0
    if start>0 then
        local t=CurTime()-start
        if state==R.table then
            local k=R.Ease(t/R.duration[R.table])
            -- Starts with the same orientation during both private bids.
            -- If the second seat wins the opening, rotate during the slide.
            x,y,turn=27*k,3*k,38*k+(sign==1 and 180*(1-k) or 0)
        elseif state==R.pass then
            local k=math.Clamp((t-R.setDown)/(R.duration[R.pass]-R.setDown),0,1)
            k=1-(1-k)^2
            x,y,turn=27-54*k,3-6*k+math.sin(k*math.pi)*2,38+k*180
        end
    end
    local center=self:GetNWVector('pdCenter',self:GetPos()-vector_up*(R.tableZ+1.25))
    local model=self.worldModel
    if not IsValid(model) then model=self:CreateWorldModel() end
    if not IsValid(model) then return end
    local rest,rotation=tableFrame(center,sign,x,y,turn)
    local pos,ang=LocalToWorld(self.FakePos,self.FakeAng,rest,rotation)
    model:SetRenderOrigin(pos)
    model:SetRenderAngles(ang)
    model:SetPos(pos)
    model:SetAngles(ang)
    self:DrawPost()
    model:SetupBones()
    model:DrawModel()
end
