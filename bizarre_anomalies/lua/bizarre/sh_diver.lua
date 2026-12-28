-- DIVER DOWN. Only the server can open a finite segment. Engine free flight
-- is never used to integrate movement, even while the BSP shadow is off.
if BZ.Diver and BZ.Diver.Reset then BZ.Diver.Reset() end
local D={active={},config={seconds=4,maxDepth=160,notice=24,rise=32,drop=64,minZ=-16383,doubleTap=.30,step=18,offset=16,join=6,propReach=80,idle=.9,limit=12}}
BZ.Diver=D
include('bizarre/diver/sh_obstacles.lua')
local id='BZ.Diver'
local C=D.config
function D.Point(q,k)
    local pt=q.a+(q.b-q.a)*k
    if not q.vertical then pt.z=q.a.z+(q.b.z-q.a.z)*k*k*(3-2*k) end
    return pt
end
function D.Progress(q,pos)
    return math.Clamp((pos-q.a):Dot(q.dir)/q.length,0,1)
end
function D.Forward(mv)
    return Angle(0,mv:GetMoveAngles().y,0):Forward()
end
function D.Direction(q,mv,view)
    local u=(mv:KeyDown(IN_FORWARD) and 1 or 0)-(mv:KeyDown(IN_BACK) and 1 or 0)
    local v=(mv:KeyDown(IN_MOVERIGHT) and 1 or 0)-(mv:KeyDown(IN_MOVELEFT) and 1 or 0)
    if u==0 and v==0 then return 0 end
    local f=view and Angle(0,view.y,0):Forward() or D.Forward(mv)
    local dot=(f*u+f:Cross(vector_up)*v):Dot(q.dir)
    if math.abs(dot)<.35 then return 0 end
    return dot>0 and 1 or -1
end

-- Do not touch binds, weapon timers, hulls, collision groups or health.
local blocked=bit.bor(IN_ATTACK,IN_ATTACK2,IN_USE,IN_SPEED,IN_JUMP,IN_DUCK)
local function command(p,cmd)
    local q=D.active[p]
    if not q then return end
    -- Preserve directional buttons for a single signed axis. Clear all
    -- engine thrust, including upmove, even if a different Move hook wins.
    if q.vertical then
        q.input=1
        if SERVER and cmd:KeyDown(IN_JUMP) then q.cancel=true end
    else
        q.input=D.Direction(q,cmd,cmd:GetViewAngles())
    end
    if SERVER then q.number=cmd:CommandNumber() end
    cmd:RemoveKey(blocked)
    cmd:ClearMovement()
end
local function constrain(p,mv)
    if not D.active[p] then return end
    mv:SetForwardSpeed(0)
    mv:SetSideSpeed(0)
    mv:SetUpSpeed(0)
    mv:SetVelocity(vector_origin)
end
local function footsteps(p)
    if D.active[p] then return true end
end
local function place(q,mv)
    mv:SetOrigin(D.Point(q,q.k))
    mv:SetVelocity(q.velocity)
    mv:SetFinalJumpVelocity(vector_origin)
end
local function finish(p,mv)
    local q=D.active[p]
    if q and q.velocity then place(q,mv) end
end
local function interaction(p)
    if D.active[p] then return false end
end
-- The eye origin can lie in a solid leaf. Match the owner's visible set
-- to just the camera side while in BSP, without revealing both rooms.
local function visibility(p)
    local q=D.active[p]
    if not q then return end
    local d=(p:GetPos()-q.a):Dot(q.dir)
    if q.vertical then d=d-q.hi.z*.8 end
    if d>=q.near and d<=q.far then
        local anchor=d>(q.near+q.far)*.5 and q.b or q.a
        AddOriginToPVS(anchor+vector_up*(q.hi.z*.8))
    end
end
local function bullets(ent)
    if D.active[ent] or (IsValid(ent) and ent:IsWeapon() and D.active[ent:GetOwner()]) then return false end
end
-- Also catch direct calls to HG Shoot and queued bursts. Only mark new
-- weapon rounds. Incoming rounds and previously fired projectiles are live.
local function created(b)
    if D.active[b.Shooter] and IsValid(b.Inflictor) and b.Inflictor:IsWeapon() then
        b.bzDiverBlocked=true
        b.NoNetwork=true
    end
end
local function firstThink(b)
    if b.bzDiverBlocked then
        if not b.Removed then b:Remove() end
        return false
    end
end
function D.Assign(p,q)
    local old=D.active[p]
    if SERVER and old then D.PairEnd(old) end
    if SERVER and old and old.mode and IsValid(p) and p:GetMoveType()==MOVETYPE_NOCLIP then
        p:SetMoveType(old.mode)
    end
    local empty=not next(D.active)
    D.active[p]=q
    if empty and q then
        hook.Add('StartCommand',id,command,HOOK_HIGH or -1)
        hook.Add('SetupMove',id,constrain,HOOK_HIGH or -1)
        hook.Add('PlayerFootstep',id,footsteps,HOOK_HIGH or -1)
        hook.Add('EntityFireBullets',id,bullets)
        hook.Add('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',id,created)
        hook.Add('HG.Plugin.List[PhysBullet].Hooks[BulletThink]',id,firstThink,HOOK_HIGH or -1)
        if SERVER then
            hook.Add('Tick',id,D.Watch)
            hook.Add('PlayerNoClip',id,interaction,HOOK_HIGH or -1)
            hook.Add('FinishMove',id,finish,HOOK_LOW or 1)
            hook.Add('PlayerCanLegAttack',id,interaction,HOOK_HIGH or -1)
            hook.Add('PlayerUse',id,interaction,HOOK_HIGH or -1)
            hook.Add('SetupPlayerVisibility',id,visibility)
        end
    elseif not empty and not next(D.active) then
        hook.Remove('StartCommand',id)
        hook.Remove('SetupMove',id)
        hook.Remove('PlayerFootstep',id)
        hook.Remove('EntityFireBullets',id)
        hook.Remove('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',id)
        hook.Remove('HG.Plugin.List[PhysBullet].Hooks[BulletThink]',id)
        if SERVER then
            hook.Remove('Tick',id)
            hook.Remove('PlayerNoClip',id)
            hook.Remove('FinishMove',id)
            hook.Remove('PlayerCanLegAttack',id)
            hook.Remove('PlayerUse',id)
            hook.Remove('SetupPlayerVisibility',id)
        end
    end
    if SERVER and q then
        -- Source CBasePlayer::VPhysicsShadowUpdate can put a walking
        -- player back at lastValidPosition even after a custom Move.
        q.mode=p:GetMoveType()
        q.k=0
        p:SetMoveType(MOVETYPE_NOCLIP)
        if not q.vertical then D.PairStart(q) end
    end
end
function D.Move(p,mv)
    local q=D.active[p]
    if not q then
        if not SERVER or not D.owners[p] then return end
        q=D.Try(D.owners[p],mv,CurTime())
        if not q then return end
    end
    -- Only prediction derives k from the rewound origin. The server
    -- integrates the accepted route independently of physics corrections.
    local pos=mv:GetOrigin()
    local measured=D.Progress(q,pos)
    local k=SERVER and q.k or measured
    local sign=q.force or q.input or (q.vertical and 1) or D.Direction(q,mv)
    q.input=nil
    if SERVER then
        if D.Interrupted(q,mv,measured) then return true end
        if q.number and q.number>0 and q.number==q.applied then
            place(q,mv)
            return true
        end
        q.applied=q.number
        sign=D.Control(q,sign,CurTime(),k)
    elseif not p:Alive() or IsValid(p.FakeRagdoll) or
        (p:GetMoveType()~=MOVETYPE_WALK and p:GetMoveType()~=MOVETYPE_NOCLIP)
        or pos:DistToSqr(D.Point(q,k))>16 then
        return
    end
    local nextK=math.Clamp(k+sign*engine.TickInterval()/C.seconds,0,1)
    if SERVER and ((nextK<=.000001 and sign<0) or (nextK>=.999999 and sign>0)) then
        if D.Finish(q,mv,sign) then return true end
        nextK=k
        sign=0
    end
    q.k=nextK
    q.velocity=(q.b-q.a)*(sign/C.seconds)
    if not q.vertical then q.velocity.z=q.velocity.z*6*nextK*(1-nextK) end
    place(q,mv)
    if SERVER then
        q.sign=sign
        D.Cross(q,k,nextK)
    elseif IsFirstTimePredicted() then
        q.sign=sign
    end
    return true
end
hook.Add('Move',id,D.Move,HOOK_HIGH or -1)
