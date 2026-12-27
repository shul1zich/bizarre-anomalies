local A=BZ.Axis
local id='BZ.Axis'
-- Parallel transport the LAST world aim (including native recoil), rather
-- than maintaining a second, unsynchronised copy of the player's eye angles.
local function aim(s,view,x,y)
    local n=A.Up(s,CurTime())
    local from=s.camera or n
    local f=view:Forward()
    if from:Dot(n)<.9999999 then
        local k=from:Cross(n)
        if k:LengthSqr()<.000001 then k=s.turn and s.turn.axis or s.lastAxis or A.Flat(f,from) end
        f=A.Rotate(f,k:GetNormalized(),math.rad(A.Angle(from,n)))
    end
    s.camera=n
    local pitch=math.deg(math.asin(math.Clamp(f:Dot(n),-1,1)))
    pitch=math.rad(math.Clamp(pitch-y/50,-89,89))
    local flat=A.Rotate(A.Flat(f,n),n,-math.rad(x/50))
    return A.Look(flat*math.cos(pitch)+n*math.sin(pitch),n)
end
function A.ClearView(s)
    local p=s.p
    if s.camera and IsValid(p) and p:Alive() and not IsValid(p.FakeRagdoll) then
        local a=aim(s,p:EyeAngles(),0,0)
        a.r=0; p:SetEyeAngles(a)
    end
    s.camera=nil; s.lastAxis=nil; s.viewOrigin=nil
end
local function localState()
    local p=LocalPlayer()
    local s=A.Active(p)
    if s and p:Alive() and not IsValid(p.FakeRagdollOld) and not IsValid(p.OldRagdoll)
        and GetViewEntity()==p then return s end
end
hook.Add('HG.InputMouseApply',id,function(input)
    local s=localState()
    if not s or input.override_angle then return end
    input.angle=aim(s,input.angle,input.x,input.y)
    input.override_angle=true
end)
-- Z-City writes roll for leaning after some input hooks. Also follow the
-- turn during commands with no mouse movement.
hook.Add('CreateMove',id,function(cmd)
    local s=localState()
    if s then cmd:SetViewAngles(aim(s,cmd:GetViewAngles(),0,0)) end
end)
local function camera(p,view)
    if p~=LocalPlayer() then return end
    local s=localState()
    if not s or not view.origin or not view.angles then return end
    local n=A.Up(s,CurTime())
    -- The HG view starts at the head bone and clips from world -Z.
    -- Rebuild a safe segment from INSIDE our rotated hull instead.
    local _,offset=A.Box(s,n,s.duck)
    local center=p:GetPos()+offset
    local base=p:GetPos()+n*(s.duck and s.lowEye.z or s.eye.z)
    -- Preserve the weapon's actual ironsight offset, recoil, FOV and bob.
    local offsetView=view.origin-base
    local weight=1-A.Smooth((offsetView:Length()-14)/20)
    local endpoint=base+A.Limit(offsetView,16)*weight
    local tr=util.TraceHull({start=center,endpos=endpoint,mins=Vector(-3,-3,-3),
        maxs=Vector(3,3,3),filter=p,mask=MASK_SOLID})
    view.origin=tr.StartSolid and base or tr.HitPos
    s.viewOrigin=view.origin
    if s.turn and not s.turn.free and not s.turn.hold and view.fov and view.fov>=70 and not p:KeyDown(IN_ATTACK2) then
        view.fov=view.fov+math.sin(math.pi*A.Phase(s.turn,CurTime()))*s.turn.angle/180
    end
    local a=view.angles
    local roll=A.Look(a:Forward(),n).r
    local residual=math.AngleDifference(a.r,roll)
    a.r=roll+residual*(1-A.Smooth((math.abs(residual)-12)/16))
end
hook.Add('PostHGCalcView',id,camera)
hook.Add('PostPostHGCalcView',id,camera)

-- hg.renderOverride calls these two hooks around ent:DrawModel(), after
-- TPIK has solved the hands. Do not scale the skeleton hierarchy (that
-- would shrink both arms and the weapon), nor touch remote/third-person
-- passes. Reuse a single temporary matrix for the draw only.
local hide={'Head1','Neck1','Spine','Spine1','Spine2','Spine4','L_Clavicle','R_Clavicle'}
local tiny=Vector(.001,.001,.001)
local masked,temp
local function restore()
    local s=masked
    if not s then return end
    masked=nil
    local p=s.p
    if not IsValid(p) or p:GetModel()~=s.model then return end
    for i,m in pairs(s.saved) do
        if p:GetBoneName(i)~='__INVALIDBONE__' then p:SetBoneMatrix(i,m) end
        s.saved[i]=nil
    end
end
hook.Add('CoolPostDrawAppearance',id,function(ent,p)
    if ent~=p or p~=LocalPlayer() then return end
    local s=localState()
    if not s or not s.viewOrigin or EyePos():DistToSqr(s.viewOrigin)>12^2 then return end
    restore()
    if s.model~=p:GetModel() then
        s.model=p:GetModel(); s.hide={}; s.saved={}
        for _,name in ipairs(hide) do
            local idx=p:LookupBone('ValveBiped.Bip01_'..name)
            if idx and idx>=0 and p:GetBoneName(idx)~='__INVALIDBONE__' then
                s.hide[#s.hide+1]=idx
            end
        end
    end
    temp=temp or Matrix()
    masked=s
    for _,i in ipairs(s.hide) do
        local m=p:GetBoneMatrix(i)
        if m then
            s.saved[i]=m
            temp:Set(m); temp:Scale(tiny)
            p:SetBoneMatrix(i,temp)
        end
    end
end)
hook.Add('PostDrawAppearance',id,function(ent)
    if masked and ent==masked.p then restore() end
end)
hook.Add('PostRender',id,restore)
hook.Add('OnReloaded',id..'.bones',restore)
