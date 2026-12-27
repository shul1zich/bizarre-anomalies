-- Local display only. Do not parent or give any kind of real weapon.
local white=Vector(1,1,1)
local function release(e)
    if IsValid(e.ppGun) then e.ppGun:Remove() end
    e.ppGun=nil
end
local function rotate(m,from,to)
    local axis=from:Cross(to)
    if axis:LengthSqr()<.001 then return end
    local a=m:GetAngles()
    a:RotateAroundAxis(axis:GetNormalized(),math.deg(math.acos(math.Clamp(from:GetNormalized():Dot(to:GetNormalized()),-1,1))))
    m:SetAngles(a)
end
-- Two-link arm. Preserve both limb lengths; use the animated elbow as
-- the pole and carry the fingers along with the wrist.
local function reach(e,arm,goal,weight)
    if not arm then return end
    local a,b,c=e:GetBoneMatrix(arm.a),e:GetBoneMatrix(arm.b),e:GetBoneMatrix(arm.c)
    if not a or not b or not c then return end
    local root,mid,endpt=a:GetTranslation(),b:GetTranslation(),c:GetTranslation()
    local l1,l2=root:Distance(mid),mid:Distance(endpt)
    if l1<1 or l2<1 then return end
    local axis=LerpVector(weight,endpt,goal)-root
    local d=math.Clamp(axis:Length(),math.abs(l1-l2)+.01,l1+l2-.01)
    axis:Normalize()
    local pole=mid-root
    pole=pole-axis*pole:Dot(axis)
    if pole:LengthSqr()<.01 then return end
    local along=(l1*l1-l2*l2+d*d)/(2*d)
    local elbow=root+axis*along+pole:GetNormalized()*math.sqrt(math.max(0,l1*l1-along*along))
    local wrist=root+axis*d
    rotate(a,mid-root,elbow-root)
    rotate(b,endpt-mid,wrist-elbow)
    b:SetTranslation(elbow)
    e:SetBoneMatrix(arm.a,a); e:SetBoneMatrix(arm.b,b)
    for _,i in ipairs(arm.hand) do
        local m=e:GetBoneMatrix(i)
        if m then m:SetTranslation(m:GetTranslation()+wrist-endpt); e:SetBoneMatrix(i,m) end
    end
end
local function bones(e,side)
    local base='ValveBiped.Bip01_'..side..'_'
    local a,b,c=e:LookupBone(base..'UpperArm'),e:LookupBone(base..'Forearm'),e:LookupBone(base..'Hand')
    if not a or not b or not c then return end
    local hand={c}
    for i=0,e:GetBoneCount()-1 do
        if string.find(e:GetBoneName(i) or '',base..'Finger',1,true) then hand[#hand+1]=i end
    end
    return {a=a,b=b,c=c,hand=hand}
end
-- Only the articulated roots arrive over Z-City's per-entity channel.
-- Use the current model's local offsets for fingers, twist bones and face.
local function down(e,pose,weight)
    local models,roots={},{}
    local n=math.min(e:GetBoneCount(),160)
    for i=0,n-1 do
        local m=e:GetBoneMatrix(i)
        if m then
            local parent=e:GetBoneParent(i)
            roots[i]=pose[i] and i or roots[parent]
            models[i]={mat=m,pos=m:GetTranslation(),ang=m:GetAngles()}
        end
    end
    local origin=e:GetPos()
    for i=0,n-1 do
        local root=roots[i]
        if root and models[root] then
            local v,r,goal=models[i],models[root],pose[root]
            local pos,ang=origin+goal[1],goal[2]
            if i~=root then
                local off,rot=WorldToLocal(v.pos,v.ang,r.pos,r.ang)
                pos,ang=LocalToWorld(off,rot,pos,ang)
            end
            v.mat:SetTranslation(LerpVector(weight,v.pos,pos))
            v.mat:SetAngles(LerpAngle(weight,v.ang,ang))
            e:SetBoneMatrix(i,v.mat)
        end
    end
end
-- For rigs without the Z-City kick sequence, lift the thigh, extend at
-- contact, then fold the shin back. Rotate descendants about each joint
-- so shoes and toes remain attached even with custom leg lengths.
local function leg(e,left)
    if not e.ppLeg then
        local hip=e:LookupBone('ValveBiped.Bip01_R_Thigh')
        local knee=e:LookupBone('ValveBiped.Bip01_R_Calf')
        local chain={hip=hip,knee=knee}
        e.ppLeg=chain
        if not hip or not knee then return end
        for i=0,e:GetBoneCount()-1 do
            local j,lower=i,false
            while j and j>=0 do
                if j==knee then lower=true end
                if j==hip then chain[i]=lower and 2 or 1; break end
                j=e:GetBoneParent(j)
            end
        end
    end
    local chain=e.ppLeg
    if not chain.hip or not chain.knee then return end
    local hip,knee=e:GetBoneMatrix(chain.hip),e:GetBoneMatrix(chain.knee)
    if not hip or not knee then return end
    local u=math.Clamp((.70-left)/.70,0,1)
    local rise=math.sin(math.pi*u)
    local a,b=Angle(),Angle()
    a:RotateAroundAxis(e:GetRight(),rise*84)
    b:RotateAroundAxis(e:GetRight(),-rise*(6+71*math.sin(math.pi*2*u)^2))
    local root=hip:GetTranslation()
    local joint=root+LocalToWorld(knee:GetTranslation()-root,angle_zero,vector_origin,a)
    for i,part in pairs(chain) do
        if isnumber(i) then
            local m=e:GetBoneMatrix(i)
            if m then
                local pos,ang=LocalToWorld(m:GetTranslation()-root,m:GetAngles(),root,a)
                if part==2 then pos,ang=LocalToWorld(pos-joint,ang,joint,b) end
                m:SetTranslation(pos); m:SetAngles(ang)
                e:SetBoneMatrix(i,m)
            end
        end
    end
end
local function arms(e)
    local left=e:GetNWFloat('BZ.PP.DownEnd',0)-CurTime()
    local pose=left>0 and e.GetNetVar and e:GetNetVar('BZ.PP.Down')
    if pose then
        local u=math.min(1,left/.64)
        e.ppAim=0
        down(e,pose,u*u*(3-2*u))
        return
    end
    if e:GetNWFloat('BZ.PP.Fuse',0)>CurTime() then return end
    local kickLeft=e:GetNWFloat('BZ.PP.Kick',0)-CurTime()
    if kickLeft>0 then leg(e,kickLeft) end
    if not e.ppRight then return end
    local t=CurTime()
    local kick=math.max(0,1-(t-(e.ppShot or -2))/.15)^2
    local cycle=e.ppReload and math.Clamp((t-e.ppReload)/e.ppDuration,0,1) or 0
    local load=math.sin(cycle*math.pi)^2
    local f=e:GetNWBool('BZ.PP.Aiming') and 1 or 0
    e.ppAim=math.Approach(e.ppAim or 0,f,math.min(.3,(t-(e.ppLast or t))*7))
    e.ppLast=t
    local blend=math.max(e.ppAim,load)
    if blend<.001 then return end
    local head=e:GetBoneMatrix(e.ppHead)
    if not head then return end
    local aim=Angle(-e:GetNWFloat('BZ.PP.Pitch',0)+load*31-kick*5,e:GetAngles().y,-load*30)
    e.ppDirection=aim
    local rh=head:GetTranslation()+aim:Forward()*(12-kick*2-load*4)+aim:Right()*4-aim:Up()*4
    reach(e,e.ppRight,rh,blend)
    if e:GetNWBool('BZ.PP.Rifle') or load>.01 then
        local grip=e:GetNWVector('BZ.PP.Grip')
        local pos=LocalToWorld(grip,angle_zero,rh,aim)
        reach(e,e.ppLeft,LerpVector(load,pos,rh-aim:Up()*(4+math.sin(cycle*math.pi*4)*2)),blend)
    end
end
local function socket(gun,key,fallback)
    local id=tonumber(key) or gun:LookupAttachment(key)
    if id<=0 then id=gun:LookupAttachment(fallback) end
    if id>0 then
        local point=gun:GetAttachment(id)
        if point then point.id=id end
        return point
    end
end
local function held(e,body)
    local path=(BZ.Paradox.weaponEcho or e:GetNWBool('BZ.PP.Cargo')) and e:GetNWString('BZ.PP.Model','') or ''
    -- ClientsideModel can be culled independently of its owner. Rebuild
    -- once when a previously valid model disappears, not every draw pass.
    if e.ppPath~=path or e.ppGun~=nil and not IsValid(e.ppGun) then
        if e.ppPath~=path and e:GetNWBool('BZ.PP.Cargo') then
            e.ppFlash=nil; e.ppReload=nil; e.ppShot=nil; e.ppAim=0; e.ppDirection=nil
        end
        release(e); e.ppPath=path
        if path~='' and util.IsValidModel(path) then
            local gun=ClientsideModel(path,RENDERGROUP_OPAQUE)
            if not IsValid(gun) then return end
            e.ppGun=gun
            gun:SetNoDraw(true)
            gun:SetModelScale(e:GetNWFloat('BZ.PP.Scale',1),0)
            gun:SetBodyGroups(e:GetNWString('BZ.PP.Groups',''))
            local seq=gun:LookupSequence('idle')
            if seq>=0 then gun:ResetSequence(seq); gun:SetCycle(0) end
            e.ppHand=e:LookupBone('ValveBiped.Bip01_R_Hand')
            e.ppHead=e:LookupBone('ValveBiped.Bip01_Head1')
            if e.ppHead and not e.ppRight then
                e.ppRight=bones(e,'R'); e.ppLeft=bones(e,'L')
                e.ppHook=e.ppHook or e:AddCallback('BuildBonePositions',arms)
            end
        end
    end
    local gun=e.ppGun
    if not IsValid(gun) or not e.ppHand then return end
    local m=(body or e):GetBoneMatrix(e.ppHand)
    if not m then return end
    local angle=m:GetAngles()
    if not body and e.ppDirection and e.ppAim>0 then
        local a=e.ppDirection
        angle=LerpAngle(e.ppAim,angle,Angle(a.p,a.y,180+a.r))
    end
    local pos,ang=LocalToWorld(e:GetNWVector('BZ.PP.Offset'),e:GetNWAngle('BZ.PP.Angle'),m:GetTranslation(),angle)
    gun:SetPos(pos); gun:SetAngles(ang); gun:SetupBones(); gun:DrawModel()
    if e.ppFlash then
        e.ppFlash=nil
        if CurTime()-e.ppShot>.13 then return end
        local muzzle=socket(gun,e:GetNWString('BZ.PP.Muzzle','muzzle'),'muzzle_flash')
        local port=socket(gun,e:GetNWString('BZ.PP.Eject','ejectbrass'),'shell')
        local fx=EffectData()
        fx:SetOrigin(muzzle and muzzle.Pos or pos+ang:Forward()*14)
        fx:SetAngles(muzzle and muzzle.Ang or ang)
        fx:SetScale(.8)
        if muzzle and muzzle.id then fx:SetEntity(gun); fx:SetAttachment(muzzle.id) end
        util.Effect('MuzzleFlash',fx)
        local brass=EffectData()
        brass:SetOrigin(port and port.Pos or pos+ang:Forward()*3)
        brass:SetAngles(port and port.Ang or ang); brass:SetFlags(25)
        util.Effect(e:GetNWBool('BZ.PP.Rifle') and 'RifleShellEject' or 'ShellEject',brass)
    end
end
net.Receive('bz_pp_fire',function()
    local e=net.ReadEntity()
    local reload=net.ReadBool()
    local duration=net.ReadFloat()
    local serial=net.ReadUInt(16)
    local report=not reload and net.ReadString()
    if not BZ.Paradox.weaponEcho or not IsValid(e) or e:GetClass()~=BZ.Paradox.class or e:GetNWInt('BZ.PP.Serial')~=serial
        or e:GetNWBool('BZ.PP.Cargo') then return end
    if reload then
        e.ppReload=CurTime(); e.ppDuration=duration
        sound.Play('weapons/pistol/pistol_reload1.wav',e:WorldSpaceCenter(),69,96,.68)
    else
        e.ppShot=CurTime(); e.ppFlash=true
        sound.Play(report,e:WorldSpaceCenter(),84,math.random(96,102),.78)
    end
end)
function BZ.Paradox.Assembling(e,t)
    local ready=e:GetNWFloat('BZ.PP.Assembled',0)
    if ready<=0 then return true end
    return t<ready
end
return function(actor)
    function actor:GetPlayerColor() return self:GetNWVector('PlayerColor',white) end
    function actor:Draw()
        local rag=self:GetNWEntity('BZ.PP.Dive')
        if IsValid(rag) then
            BZ.Paradox.Face(rag)
            held(self,rag)
            return
        end
        if BZ.Paradox.Assembling(self,CurTime()) then return end
        BZ.Paradox.Face(self)
        if not self.ppHook and math.max(self:GetNWFloat('BZ.PP.DownEnd',0),self:GetNWFloat('BZ.PP.Kick',0))>CurTime() then
            self.ppHook=self:AddCallback('BuildBonePositions',arms)
            self:InvalidateBoneCache()
        end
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
        if self.ppHook then self:RemoveCallback('BuildBonePositions',self.ppHook) end
        for _,list in pairs({self.modelAccess,self.modelArmor}) do
            for _,m in pairs(list) do if IsValid(m) then m:Remove() end end
        end
    end
end
