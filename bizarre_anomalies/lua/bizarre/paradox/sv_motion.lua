-- BodyUpdate drives playback. Pick the actual HL2MP activity
-- from the copied model, sampling directional blends in local foot space.
local P=BZ.Paradox
local activities={idle='IDLE',walk='WALK',run='RUN',crouch='IDLE_CROUCH',sneak='WALK_CROUCH'}
local fallback={
    idle={'idle_all_01','idle_subtle','idle'},walk={'walk_all','walk_all_moderate','walk'},
    run={'run_all_01','run_all','run_melee','walk_all'},crouch={'cidle_all','crouchidle','cidle_pistol'},
    sneak={'cwalk_all','crouch_walk','walk_all'}
}
local function sequence(x,mode,hold)
    local key=mode..hold
    local v=x.seqs[key]
    if v then return v end
    local e=x.e
    local prefix='ACT_HL2MP_'..activities[mode]
    local act=_G[prefix..'_'..hold] or _G[prefix]
    local n=act and e:SelectWeightedSequence(act) or -1
    if n<0 then
        if hold~='' then n=e:LookupSequence(mode..'_'..string.lower(hold)) end
        if n<0 then
            for _,name in ipairs(fallback[mode]) do
                n=e:LookupSequence(name)
                if n>=0 then break end
            end
        end
    end
    n=math.max(0,n)
    x.seqs[key]=n
    return n
end
local function pose(e,k,v) e:SetPoseParameter(k,v) end
-- Resolve the activity on the copied rig. Never use an unrelated idle
-- sequence as a substitute on models that lack gesture animations.
function P.Laugh(x,body,t)
    local e=x.e
    if x.inv or x.order~=P.O.HUNT then return end
    P.ClearPath(x)
    e.loco:SetVelocity(vector_origin)
    local seq=ACT_GMOD_TAUNT_LAUGH and e:SelectWeightedSequence(ACT_GMOD_TAUNT_LAUGH) or -1
    if seq<0 and ACT_LAUGH then seq=e:SelectWeightedSequence(ACT_LAUGH) end
    if seq<0 then seq=e:LookupSequence('taunt_laugh') end
    if seq<0 then seq=e:LookupSequence('laugh') end
    local duration=seq>=0 and e:SequenceDuration(seq) or 0
    if duration>0 and duration<9 then
        e:ResetSequence(seq); e:SetCycle(0); e:SetPlaybackRate(1.4)
        x.sequence=nil
    else duration=0 end
    x.laugh={body=body,animated=duration>0,ends=t+(duration>0 and duration/1.4 or .8)}
    P.Voice(x,'kick',t)
end

-- Native BodyMoveXY would also call FrameAdvance and override the BLEND
-- selected here. The entity advances once, after all pose parameters.
function P.Animate(x)
    local e=x.e
    local t=CurTime()
    local dt=math.Clamp(t-(x.animationTime or t),0,.1)
    x.animationTime=t
    local velocity=e.loco:GetVelocity()
    local moving=velocity:Length2D()>6
    local yaw=x.face or (moving and velocity:Angle().y or e:GetAngles().y)
    if x.face and not x.drive then
        local facing=e:GetAngles().y
        local diff=math.AngleDifference(yaw,facing)
        if math.abs(diff)>1.5 then
            -- Hold a turn direction across the +/-180 seam.
            if math.abs(diff)>166 and x.lastTurn then diff=math.abs(diff)*x.lastTurn end
            x.lastTurn=diff<0 and -1 or 1
            local step=math.Clamp(diff,-85,85)
            e.loco:FaceTowards(e:GetPos()+Angle(0,facing+step,0):Forward()*128)
        else x.lastTurn=nil end
    end
    P.Motion(x,velocity,yaw,x.aimPitch,dt,x.low,x.head)
end
function P.Motion(x,velocity,yaw,pitch,dt,crouch,look)
    local e=x.e
    local speed=velocity:Length2D()
    x.velocity=velocity
    local facing=e:GetAngles().y
    local relative=math.AngleDifference(yaw,facing)
    if math.abs(relative)>164 and math.abs(x.turn)>10 then relative=x.turn<0 and -164 or 164 end
    -- Look already gives head yaw in torso coordinates while following.
    local gaze=(x.drive or x.inv) and look and look~=0 and look or relative+(look or 0)
    x.turn=math.Approach(x.turn,math.Clamp(gaze,-57,57),dt*(x.inv and 66 or 125))
    x.tilt=math.Approach(x.tilt,pitch or 0,dt*(x.inv and 44 or 102))
    x.crouch=math.Approach(x.crouch or 0,crouch and 1 or 0,dt*4.2)
    local low=x.crouch>.48
    local mode=x.inv and (speed>6 and 'walk' or 'idle') or low and (speed>6 and 'sneak' or 'crouch') or speed<6 and 'idle'
        or speed>(x.seq=='run' and 135 or 154) and 'run' or 'walk'
    if x.roam and x.roam.react=='watch' then
        -- Don't flip gait for a single near-zero velocity sample on a
        -- corner or a follower refresh. Preserve the current step phase.
        if speed>15 then x.stepUntil=CurTime()+.13 end
        if speed<9 and (x.roam.rest or CurTime()>=(x.stepUntil or 0)) then mode='idle'
        elseif speed>(x.seq=='run' and 132 or 175) then mode='run'
        else mode='walk' end
    end
    if x.laugh and x.laugh.animated then e:SetPlaybackRate(1.4); return end
    if x.kick and x.kick.sequence then
        e:SetPlaybackRate(1)
        return
    end
    local hold=x.hold or ''
    if hold=='' and speed>250 and mode=='run' then hold='FAST' end
    local copy=P.weaponEcho and x.carry and not x.carry.rag and x.carry
    -- Only keep a copied gait while the body actually moves that way.
    -- A blocked runner must return to idle, not hold a raised knee.
    if copy and (copy.seq<0 or (copy.velocity:Length2D()>6)~=(speed>6)) then copy=nil end
    local seq=copy and copy.seq or sequence(x,mode,hold)
    if seq~=x.sequence then
        local cycle=(x.seq=='walk' or x.seq=='run' or x.seq=='sneak') and e:GetCycle() or 0
        e:ResetSequence(seq); e:SetCycle(cycle)
        x.sequence=seq
    elseif speed>6 and e:GetCycle()>=.999 then
        -- Some custom player models mark their walk sequences non-looping.
        -- Rewind the completed cycle without restarting the sequence.
        e:SetCycle(0)
    end
    x.seq=mode
    local angle=speed>1 and math.AngleDifference(velocity:Angle().y,facing) or 0
    local stride=math.min(1,speed/45)
    pose(e,'move_yaw',angle)
    pose(e,'move_x',stride*math.cos(math.rad(angle)))
    pose(e,'move_y',-stride*math.sin(math.rad(angle)))
    pose(e,'head_yaw',x.turn); pose(e,'head_pitch',x.tilt)
    pose(e,'aim_yaw',x.turn*.8); pose(e,'aim_pitch',x.tilt)
    pose(e,'duck',x.crouch)
    if x.firing and (not x.netPitch or math.abs(x.netPitch-x.tilt)>1) then
        x.netPitch=x.tilt; e:SetNWFloat('BZ.PP.Pitch',x.tilt)
    end
    local rate=1
    if speed>6 then
        local ground=e:GetSequenceGroundSpeed(seq)
        if ground<1 then ground=low and 65 or mode=='run' and 225 or 105 end
        rate=math.Clamp(speed/ground,.28,1.55)
    end
    if mode=='walk' and speed<=6 then rate=.22 end
    if copy and speed<=6 and copy.pace>0 then rate=copy.pace end
    e:SetPlaybackRate(rate)
end
function P.Rest(x,dt,yaw,pitch,crouch,look)
    if x.drive or x.retry then P.ClearPath(x) end
    x.face=yaw; x.aimPitch=pitch; x.low=crouch; x.head=look
end
