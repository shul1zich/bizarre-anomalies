local A=BZ.Axis
local id='BZ.Axis'
function A.Look(forward,n)
    -- AngleEx supplies the reference up including the correct handedness
    -- when upside down. Source limits world pitch in a CUserCmd.
    local a=forward:AngleEx(n)
    a:Normalize()
    return a
end
-- Only remote bodies use Source's interpolation window. Do not filter
-- input, the predicted camera, hitboxes, or the entity's network origin.
local bodyUp=A.Up
if CLIENT then
    local interp,ratio,rate=GetConVar('cl_interp'),GetConVar('cl_interp_ratio'),GetConVar('cl_updaterate')
    local delay,refresh=0,0
    bodyUp=function(s,t)
        local r=s.turn
        if not r or s.p==LocalPlayer() or s.paused or r.hold then
            return A.Up(s,t),t
        end
        if t>=refresh then
            local interval=math.max(engine.TickInterval(),1/math.max(1,rate and rate:GetFloat() or 66))
            delay=math.Clamp(math.max(interp and interp:GetFloat() or 0,
                (ratio and ratio:GetFloat() or 1)*interval),0,.2)
            refresh=t+.5
        end
        local at=t-delay
        if s.recent and at<r.start then
            for i=#s.recent,1,-1 do
                r=s.recent[i]
                if at>=r.start then break end
            end
        end
        return A.TurnUp(r,at),at
    end
end
A.WeaponUp=bodyUp
local function pressed(p,key)
    if CLIENT and p~=LocalPlayer() then return hg.KeyDown(p,key) end
    return p:KeyDown(key)
end
-- Match HG(StartCommand): sprint requires forward + speed. Walking up a
-- wall, adrenaline and a fast walk are not sprint input. Keep native
-- crouch and weapon translations, including the slower Alt walk cycle.
function A.Gait(s,speed,duck,mv)
    if speed<=(s.moving and 3 or 6) then return 'idle' end
    if duck then return 'crouch' end
    local keys=mv or s.p
    if pressed(keys,IN_WALK) then return 'slow' end
    if pressed(keys,IN_SPEED) and pressed(keys,IN_FORWARD)
        and speed>s.p:GetWalkSpeed()*(s.gait=='run' and 1.01 or 1.08) then return 'run' end
    return 'walk'
end
-- Feet travel along a longer arc than the hull centre inside a pipe.
-- Count this distance for playback and footsteps, not for sprint input.
function A.StrideSpeed(s,v,n,speed)
    local r=s.turn
    if not r or not r.curve or r.outer or r.hold or speed<1 then return speed end
    local h=(r.duck and s.dh or s.hi).z*.5
    local radial=h*math.rad(r.angle)/r.duration
    local along=math.abs(v:Dot(n:Cross(r.axis)))
    return math.sqrt(speed*speed+radial*(2*along+radial))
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
    n=n or bodyUp(s,s.poseAt)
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
    local gait=A.Gait(s,speed,p:Crouching())
    if s.gait~=gait then s.seqSpeed=nil end
    s.gait=gait; s.moving=gait~='idle'
    local blend=s.moving and 1/math.max(speed,1) or 0
    s.modelAngle=flat:AngleEx(n)
    p:SetRenderAngles(s.modelAngle)
    local x,y=flat:Dot(v)*blend,-flat:Cross(n):Dot(v)*blend
    p:SetPoseParameter('move_x',x)
    p:SetPoseParameter('move_y',y)
    p:SetPoseParameter('move_yaw',s.moving and math.deg(math.atan2(y,x)) or 0)
    p:SetPoseParameter('aim_pitch',math.deg(math.asin(math.Clamp(f:Dot(n),-1,1))))
    p:SetPoseParameter('aim_yaw',0)
    return A.StrideSpeed(s,v,n,speed)
end
local function orient(p,s,n)
    -- HG's RunningAnim and NormAnimki can both return before our hooks
    -- during a sprint. Preserve that sequence and rate, but still orient
    -- the movement poses if neither hook ran for this simulation time.
    if s.poseAt~=CurTime() then pose(s,p:GetVelocity(),n)
    else
        s.modelAngle=heading(s,p:EyeAngles():Forward(),n):AngleEx(n)
        p:SetRenderAngles(s.modelAngle)
    end
end
local function grounded(p,s)
    local r=s.turn
    return p:OnGround() or (r~=nil and not r.catch and not r.free)
end
local function forced(p)
    return p:GetNWString('hg_CustomAnim','')~='' or p:GetNW2Var('forcedSequence')
end
local function activity(s,p,on)
    if not on then return ACT_MP_JUMP end
    if p:Crouching() then return s.moving and ACT_MP_CROUCHWALK or ACT_MP_CROUCH_IDLE end
    if not s.moving then return ACT_MP_STAND_IDLE end
    return s.gait=='run' and ACT_MP_RUN or ACT_MP_WALK
end
A.OnWalker('CalcMainActivity',id,function(p,vel)
    local s=A.Oriented(p)
    if not s or forced(p) then return end
    pose(s,vel)
    local on=grounded(p,s)
    if CLIENT then
        if s.wasGround==false and on then hook.Run('HandlePlayerLanding',p,vel,false) end
        s.wasGround=on
    end
    return activity(s,p,on),-1
end)
-- HG may select RUN from world speed alone, or IDLE from zero XY on
-- a wall. Translate a corrected base activity through the weapon once.
A.OnWalker('TranslateActivity',id,function(p,act)
    local s=A.Oriented(p)
    if not s or (act~=ACT_MP_RUN and act~=ACT_HL2MP_RUN_FAST and act~=ACT_MP_WALK
        and act~=ACT_MP_STAND_IDLE and act~=ACT_MP_CROUCH_IDLE and act~=ACT_MP_CROUCHWALK) then return end
    if forced(p) then return end
    if s.poseAt~=CurTime() then pose(s,p:GetVelocity()) end
    local wanted=activity(s,p,grounded(p,s))
    if act==wanted or (act==ACT_HL2MP_RUN_FAST and wanted==ACT_MP_RUN) then return end
    return hook.Run('TranslateActivity',p,wanted) or wanted
end)
A.OnWalker('UpdateAnimation',id,function(p,vel,seqSpeed)
    local s=A.Oriented(p)
    if not s or forced(p) then return end
    local speed=pose(s,vel)
    local rate=1
    if s.moving and grounded(p,s) then
        if seqSpeed and seqSpeed>1 then s.seqSpeed=seqSpeed end
        local base=s.seqSpeed or (s.gait=='run' and p:GetRunSpeed() or p:GetWalkSpeed())
        rate=math.Clamp(speed/math.max(1,base),.2,1.8)
    else s.seqSpeed=nil end
    p:SetPlaybackRate(rate)
    return true
end)
-- Source resets render angles after animation. Reassert orientation only,
-- leaving HG's TPIK and native weapon layers intact.
A.OnWalker('PlayerPostThink',id,function(p)
    local s=A.Oriented(p)
    if not s then return end
    orient(p,s,bodyUp(s,CurTime()))
    -- HG can reset collision bounds independently of SetHull on getup.
    -- Preserve the same broad phase as Move for native shots and melee.
    if SERVER and not s.paused and s.bounds and p:GetMoveType()==MOVETYPE_WALK and p.GetCollisionBounds then
        local lo,hi=p:GetCollisionBounds()
        if lo:DistToSqr(s.boxMin)>.001 or hi:DistToSqr(s.boxMax)>.001 then
            p:SetCollisionBounds(s.boxMin,s.boxMax)
        end
    end
end)
A.OnWalker('StartCommand',id,function(p,cmd)
    local s=A.Active(p)
    if not s then return end
    A.BindGun(s)
    local view=cmd:GetViewAngles()
    local aligned=A.Look(view:Forward(),A.Up(s,CurTime()))
    view.r=aligned.r
    cmd:SetViewAngles(view)
end)

if CLIENT then
    -- The network origin is already the interpolated foot pivot (Move writes
    -- centre minus rotated offset). Rotating about OBB centre, adding a second
    -- offset or lerping GetPos again would put the feet through the brush.
    -- Player:SetRenderAngles rotates the native skeleton. Entity's
    -- separate Lua override feeds GetAngles() to HG's accessory models.
    local meta=FindMetaTable and FindMetaTable('Entity')
    local function restore(p,s)
        if not s.override then return end
        if IsValid(p) and meta.GetRenderAngles(p)==s.override then
            meta.SetRenderAngles(p,s.priorAngle)
        end
        s.override=nil; s.priorAngle=nil
    end
    local function present(p,s)
        A.BindGun(s)
        local n,at=bodyUp(s,CurTime())
        if p~=LocalPlayer() then
            if s.turn and not s.turn.hold and not s.paused and at>=s.turn.start+s.turn.duration then
                s.up=n; s.turn=nil; s.recent=nil
            end
            A.Hull(s,n,p:Crouching())
            -- The upright culling box can be wholly behind the ceiling.
            if not s.drawMin and p.GetRenderBounds then
                s.drawMin,s.drawMax=p:GetRenderBounds()
                local r=math.max(s.hi.z+s.radius,s.drawMin:Length(),s.drawMax:Length())
                p:SetRenderBounds(Vector(-r,-r,-r),Vector(r,r,r))
            end
        end
        orient(p,s,n)
        -- Invalidate BEFORE RenderOverride reads bone 1 / RenderWeapons.
        -- Never rebuild after HG has solved TPIK or scaled the head.
        if p~=LocalPlayer() then
            if meta and meta.GetRenderAngles and meta.SetRenderAngles then
                if not s.override then s.priorAngle=meta.GetRenderAngles(p) end
                s.override=s.modelAngle
                meta.SetRenderAngles(p,s.override)
            end
            if p.InvalidateBoneCache then p:InvalidateBoneCache() end
        end
        s.drawFrame=FrameNumber and FrameNumber()
    end
    A.OnWalker('PreRender',id,function()
        for p,s in pairs(A.owners) do
            if s.active and IsValid(p) then
                if A.Oriented(p) and not (p.IsDormant and p:IsDormant()) then
                    present(p,s)
                else
                    A.ReleaseGun(s)
                    if s.drawMin then A.ReleaseBounds(s) end
                end
            end
        end
    end)
    -- Fallback for non-HG draws / a client starting transmission mid-frame.
    A.OnWalker('PrePlayerDraw',id,function(p)
        local s=A.Oriented(p)
        if s and (not s.drawFrame or s.drawFrame~=FrameNumber()) then present(p,s) end
    end)
    A.OnWalker('PostRender',id,function()
        for p,s in pairs(A.owners) do if s.override then restore(p,s) end end
    end)
    function A.ReleaseBounds(s)
        restore(s.p,s)
        if s.drawMin and IsValid(s.p) then s.p:SetRenderBounds(s.drawMin,s.drawMax) end
        s.drawMin=nil; s.drawMax=nil; s.drawFrame=nil
    end
end
