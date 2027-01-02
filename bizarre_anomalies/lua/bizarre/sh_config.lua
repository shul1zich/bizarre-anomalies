BZ = BZ or {}
BZ.Version = '0.31.0'
-- CHEAP TRICK wire operations. Only ON/OFF go to the whole server.
BZ.Trick={ON=0,OFF=1,GAIN=2,CLEAR=3,RESUME=4,WATCH=5,TEAR=6,grace=10,hold=1.5}
BZ.Config = {
    Category='Bizarre Anomalies', ScanInterval=0.1, Range=1500, TouchDistance=44,
    TurnRate=290, WalkSpeed=220, MagnetSpeed=520, MagnetAcceleration=2500,
    InitialDelay=10, Rounds=3, ChecksPerRound=5, RoundSpeeds={0.75,0.95,1.15},
    HitArc=53, GreenFraction=1/3, YellowFraction=2/3, SpeedupRound=6, SpeedStep=0.15, MaxRoundSpeed=1.90, ZoneMinTravel=130, ZoneMaxTravel=220, RoundTimeout=25,
    RoundPause=2, MaxCaptivity=300, PainTarget=100,
    BotHitChance=0.65, HipSoundLevel=72, HipSoundVolume=0.85, NoticeDuration=5,
    HipMessages={on='hip.on', off='hip.off'},
    PelvisScale=Vector(1.35,1.65,1.30), ThighScale=Vector(1,1.65,1.65),
    BellyScale=Vector(1.24,1.42,1.42), RearOffset=19, HipHeight=38,
    DirtyMaterial='models/props_pipes/pipesystem01a_skin2'
}
-- Server owns this state; clients only read replicated flags for the admin UI.
function BZ.AnomalyActive(p,id) return IsValid(p) and p:GetNWBool("BZ.Anomaly."..id,false) end
local C=BZ.Config
function BZ.RoundSpeed(round)
    local base=C.RoundSpeeds[math.max(1,math.min(round,#C.RoundSpeeds))]
    return math.min(C.MaxRoundSpeed,base+math.max(0,round-C.SpeedupRound+1)*C.SpeedStep)
end
-- Equal hits and equal visible tier points are a real draw, never a hidden tiebreak.
function BZ.DuelRoundResult(a,b)
    if a.hits~=b.hits then return a.hits>b.hits and 1 or 2 end
    if a.points~=b.points then return a.points>b.points and 1 or 2 end
    return 0
end
function BZ.Body(p)
    if not IsValid(p) then return nil end
    local rag=p.FakeRagdoll
    if not IsValid(rag) then rag=p:GetNWEntity('FakeRagdoll') end
    return IsValid(rag) and rag or p
end
function BZ.PlayerOfBody(ent)
    if not IsValid(ent) then return nil end
    if ent:IsPlayer() then return ent end
    if ent:IsRagdoll() and hg and isfunction(hg.RagdollOwner) then
        local p=hg.RagdollOwner(ent)
        if IsValid(p) and p:IsPlayer() and BZ.Body(p)==ent then return p end
    end
end
function BZ.Hip(p)
    local body=BZ.Body(p)
    if not IsValid(body) then return vector_origin end
    local b=body:LookupBone('ValveBiped.Bip01_Pelvis')
    if body~=p and b then
        local m=body:GetBoneMatrix(b)
        if m then return m:GetTranslation()-m:GetUp()*C.RearOffset end
    end
    local a=p:GetAngles(); a.p=0; a.r=0
    return body:GetPos()+Vector(0,0,p:Crouching() and 23 or C.HipHeight)-a:Forward()*C.RearOffset
end
function BZ.Drive(p,cmd,target,previous)
    if not IsValid(target) or not target:Alive() then return end
    local want=(BZ.Hip(target)-p:EyePos()):Angle()
    local current=previous and Angle(previous.p,previous.y,0) or cmd:GetViewAngles()
    local step=C.TurnRate*engine.TickInterval()
    current.y=math.ApproachAngle(current.y,want.y,step)
    current.p=math.Clamp(math.ApproachAngle(current.p,want.p,step),-89,89)
    current.r=0
    cmd:SetViewAngles(current)
    p:SetEyeAngles(current)
    if BZ.Body(p)==p then
        cmd:ClearMovement(); cmd:ClearButtons(); cmd:SetForwardMove(C.WalkSpeed); cmd:AddKey(IN_FORWARD)
    else
        cmd:ClearMovement(); cmd:ClearButtons()
    end
    return current
end
function BZ.BlockCommand(cmd) cmd:ClearMovement(); cmd:ClearButtons() end
-- Identical timing/scoring on server and client. Negative input means timeout.
function BZ.ScoreCheck(seconds,distance,speed)
    if seconds~=seconds or seconds<0 or seconds>10 then return 0,0 end
    local error=math.abs(seconds*speed*360-distance)
    if error>C.HitArc*0.5 then return 0,0 end
    local fraction=error/(C.HitArc*0.5)
    if fraction<=C.GreenFraction then return 1,3 end
    if fraction<=C.YellowFraction then return 1,2 end
    return 1,1
end

-- Separate tuning for anomaly 02. Rates are ml per second, not HP damage.
BZ.VoiceConfig = {
    Range=3000, WhisperRange=100, NearDistance=300,
    BloodAmount=250, NearSeconds=6, EdgeSeconds=30,
    Interval=0.25, CompensateRegen=true,
    ReportInterval=0.10, SpeechThreshold=0.035, SpeechHold=0.35,
    ScreamThreshold=0.85, ScreamHold=0.5, ScreamRange=100, ScreamCooldown=15
}

-- Global event flags are server-owned and only set on event start/stop.
function BZ.EventActive(id) return GetGlobalBool('BZ.Event.'..id,false) end
