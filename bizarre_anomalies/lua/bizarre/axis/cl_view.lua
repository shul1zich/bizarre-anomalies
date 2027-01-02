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
A.OnWalker('HG.InputMouseApply',id,function(input)
    local s=localState()
    if not s or input.override_angle then return end
    input.angle=aim(s,input.angle,input.x,input.y)
    input.override_angle=true
end)
-- Z-City writes roll for leaning after some input hooks. Also follow the
-- turn during commands with no mouse movement.
A.OnWalker('CreateMove',id,function(cmd)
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
    -- HG hides the head after TPIK. Never rescale its skinned neighbours.
    -- Look past the chest relative to local up. Both camera hooks can
    -- receive the same view, so enforce a minimum instead of adding twice.
    local gaze=view.angles:Forward()
    local down=A.Smooth((-gaze:Dot(n)-.38)/.58)
    if down>0 and not p:KeyDown(IN_ATTACK2) then
        local forward=A.Flat(s.facing or p:EyeAngles():Forward(),n)
        endpoint=endpoint+forward*math.max(0,6*down-(endpoint-base):Dot(forward))
    end
    local tr=util.TraceHull({start=center,endpos=endpoint,mins=Vector(-3,-3,-3),
        maxs=Vector(3,3,3),filter=p,mask=MASK_SOLID})
    view.origin=tr.StartSolid and base or tr.HitPos
    if s.turn and not s.turn.free and not s.turn.hold and view.fov and view.fov>=70 and not p:KeyDown(IN_ATTACK2) then
        view.fov=view.fov+math.sin(math.pi*A.Phase(s.turn,CurTime()))*s.turn.angle/180
    end
    local a=view.angles
    local roll=A.Look(a:Forward(),n).r
    local residual=math.AngleDifference(a.r,roll)
    a.r=roll+residual*(1-A.Smooth((math.abs(residual)-12)/16))
end
A.OnWalker('PostHGCalcView',id,camera)
A.OnWalker('PostPostHGCalcView',id,camera)
