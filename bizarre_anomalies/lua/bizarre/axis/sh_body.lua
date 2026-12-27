local A=BZ.Axis
local id='BZ.Axis'
function A.Look(forward,n)
    -- AngleEx supplies the reference up including the correct handedness
    -- when upside down. Source limits world pitch in a CUserCmd.
    local a=forward:AngleEx(n)
    a:Normalize()
    return a
end
local function heading(s,f,n)
    -- Looking along gravity has no well-defined yaw. Retain the last
    -- tangent instead of snapping to an arbitrary axis at the pole.
    if math.abs(f:Dot(n))>.99999 and s.facing then f=s.facing end
    s.facing=A.Flat(f,n)
    return s.facing
end
local function pose(s,vel,n)
    local p=s.p
    s.poseAt=CurTime()
    n=n or A.Up(s,s.poseAt)
    local f=p:EyeAngles():Forward()
    local flat=heading(s,f,n)
    -- Some animation passes supply world-XY velocity. Recover vertical
    -- movement when running up a wall.
    if math.abs(n.z)<.999 and math.abs(vel.z)<.01 then
        local actual=p:GetVelocity()
        if math.abs(actual.z)>.01 then vel=actual end
    end
    local v=A.Plane(vel,n)
    local speed=v:Length()
    s.moving=speed>(s.moving and 3 or 6)
    s.running=s.moving and speed>p:GetWalkSpeed()*(s.running and 1.01 or 1.08)
    local blend=s.moving and 1/math.max(speed,1) or 0
    p:SetRenderAngles(flat:AngleEx(n))
    p:SetPoseParameter('move_x',flat:Dot(v)*blend)
    p:SetPoseParameter('move_y',-flat:Cross(n):Dot(v)*blend)
    p:SetPoseParameter('aim_pitch',math.deg(math.asin(math.Clamp(f:Dot(n),-1,1))))
    p:SetPoseParameter('aim_yaw',0)
    return speed
end
local function orient(p,s,n)
    -- HG's RunningAnim and NormAnimki can both return before our hooks
    -- during a sprint. Preserve that sequence and rate, but still orient
    -- the movement poses if neither hook ran for this simulation time.
    if s.poseAt~=CurTime() then pose(s,p:GetVelocity(),n)
    else p:SetRenderAngles(heading(s,p:EyeAngles():Forward(),n):AngleEx(n)) end
end
local function grounded(p,s)
    local r=s.turn
    return p:OnGround() or (r~=nil and not r.catch and not r.free)
end
hook.Add('CalcMainActivity',id,function(p,vel)
    local s=A.Oriented(p)
    if not s then return end
    pose(s,vel)
    local on=grounded(p,s)
    if CLIENT then
        if s.wasGround==false and on then hook.Run('HandlePlayerLanding',p,vel,false) end
        s.wasGround=on
    end
    if not on then return ACT_MP_JUMP,-1 end
    if p:Crouching() then return s.moving and ACT_MP_CROUCHWALK or ACT_MP_CROUCH_IDLE,-1 end
    if not s.moving then return ACT_MP_STAND_IDLE,-1 end
    return s.running and ACT_MP_RUN or ACT_MP_WALK,-1
end)
hook.Add('UpdateAnimation',id,function(p,vel,seqSpeed)
    local s=A.Oriented(p)
    if not s then return end
    local speed=pose(s,vel)
    local rate=1
    if s.moving and grounded(p,s) then
        if seqSpeed and seqSpeed>1 then s.seqSpeed=seqSpeed end
        rate=math.Clamp(speed/math.max(1,s.seqSpeed or p:GetWalkSpeed()),.25,1.8)
    else s.seqSpeed=nil end
    p:SetPlaybackRate(rate)
    return true
end)
-- Source resets render angles after animation. Reassert orientation only,
-- leaving HG's TPIK and native weapon layers intact.
hook.Add('PlayerPostThink',id,function(p)
    local s=A.Oriented(p)
    if s then orient(p,s,A.Up(s,CurTime())) end
end)
hook.Add('StartCommand',id,function(p,cmd)
    local s=A.Active(p)
    if not s then return end
    local view=cmd:GetViewAngles()
    local aligned=A.Look(view:Forward(),A.Up(s,CurTime()))
    view.r=aligned.r
    cmd:SetViewAngles(view)
end)
if CLIENT then
    -- HG reads the eye attachment before the local player's draw pass.
    -- Source resets SetRenderAngles immediately after UpdateAnimation.
    hook.Add('PreRender',id,function()
        local p=LocalPlayer()
        local s=A.Oriented(p)
        if not s then return end
        orient(p,s,A.Up(s,CurTime()))
    end)
    hook.Add('PrePlayerDraw',id,function(p)
        local s=A.Oriented(p)
        if not s then return end
        local n=A.Up(s,CurTime())
        if p~=LocalPlayer() then
            if s.turn and not s.turn.hold and not s.paused and CurTime()>=s.turn.start+s.turn.duration then
                s.up=n; s.turn=nil
            end
            A.Hull(s,n,p:Crouching())
        end
        orient(p,s,n)
    end)
end
