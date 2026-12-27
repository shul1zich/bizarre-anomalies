local A=BZ.Axis
local id='BZ.Axis'
function A.Look(forward,n)
    -- AngleEx supplies the reference up including the correct handedness
    -- when upside down. Source limits world pitch in a CUserCmd.
    local a=forward:AngleEx(n)
    a:Normalize()
    return a
end
local function pose(p,n,velocity)
    local f=p:EyeAngles():Forward()
    local flat=A.Flat(f,n)
    local v=A.Plane(velocity,n)
    local speed=v:Length()
    local front=flat:Dot(v)
    -- Native hold types and upper-body layers still own aim, fire and reload.
    -- Use a common frame on both realms, including during server bone setup.
    local ang=flat:AngleEx(n)
    p:SetRenderAngles(ang)
    p:SetPoseParameter('move_x',front/math.max(speed,1))
    p:SetPoseParameter('move_y',-flat:Cross(n):Dot(v)/math.max(speed,1))
    p:SetPoseParameter('aim_pitch',math.deg(math.asin(math.Clamp(f:Dot(n),-1,1))))
    p:SetPoseParameter('aim_yaw',0)
    return speed
end
hook.Add('CalcMainActivity',id,function(p,vel)
    local s=A.Oriented(p)
    if not s then return end
    local speed=pose(p,A.Up(s,CurTime()),vel)
    if CLIENT then
        if s.wasGround==false and p:OnGround() then hook.Run('HandlePlayerLanding',p,vel,false) end
        s.wasGround=p:OnGround()
    end
    if not p:OnGround() then return ACT_MP_JUMP,-1 end
    if p:Crouching() then return speed>4 and ACT_MP_CROUCHWALK or ACT_MP_CROUCH_IDLE,-1 end
    if speed<4 then return ACT_MP_STAND_IDLE,-1 end
    return speed>p:GetWalkSpeed()*1.08 and ACT_MP_RUN or ACT_MP_WALK,-1
end)
hook.Add('UpdateAnimation',id,function(p,vel,seqSpeed)
    local s=A.Oriented(p)
    if not s then return end
    local speed=pose(p,A.Up(s,CurTime()),vel)
    local rate=seqSpeed>1 and speed>3 and p:OnGround() and math.Clamp(speed/seqSpeed,.25,1.8) or 1
    p:SetPlaybackRate(rate)
    return true
end)
-- UpdateAnimation may reset Player render angles. Reassert on the actual
-- movement/render path. No replacement model, detached arms or dummy gun.
hook.Add('PlayerPostThink',id,function(p)
    local s=A.Oriented(p)
    if not s then return end
    pose(p,A.Up(s,CurTime()),p:GetVelocity())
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
        pose(p,A.Up(s,CurTime()),p:GetVelocity())
        p:InvalidateBoneCache()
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
        p:SetRenderAngles(A.Flat(p:EyeAngles():Forward(),n):AngleEx(n))
    end)
end
