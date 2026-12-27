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
    s.camera=nil; s.lastAxis=nil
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
    local base=p:EyePos()
    -- Preserve the weapon's actual ironsight offset, recoil, FOV and bob.
    local endpoint=base+A.Limit(view.origin-base,16)
    local tr=util.TraceHull({start=base-n*4,endpos=endpoint,mins=Vector(-2,-2,-2),
        maxs=Vector(2,2,2),filter=p,mask=MASK_SOLID})
    view.origin=tr.StartSolid and base or tr.HitPos
    if s.turn and view.fov and view.fov>=70 and not p:KeyDown(IN_ATTACK2) then
        view.fov=view.fov+math.sin(math.pi*A.Phase(s.turn,CurTime()))*s.turn.angle/180
    end
    local a=view.angles
    local roll=A.Look(a:Forward(),n).r
    local residual=math.AngleDifference(a.r,roll)
    a.r=roll+(math.abs(residual)<25 and residual or 0)
end
hook.Add('PostHGCalcView',id,camera)
hook.Add('PostPostHGCalcView',id,camera)
