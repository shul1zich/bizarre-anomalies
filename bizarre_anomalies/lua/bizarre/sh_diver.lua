-- DIVER DOWN. The player stays solid in MOVETYPE_WALK. Only commands on
-- the server's finite, checked segment bypass normal Source movement.
if BZ.Diver and BZ.Diver.Reset then BZ.Diver.Reset() end
local D={active={},config={seconds=4,maxDepth=160,notice=24,rise=18,drop=30,idle=.9,limit=12}}
BZ.Diver=D
local id='BZ.Diver'
local C=D.config
function D.Point(q,k)
    return q.a+(q.b-q.a)*k
end
function D.Progress(q,pos)
    return math.Clamp((pos-q.a):Dot(q.dir)/q.length,0,1)
end
function D.Forward(mv)
    return Angle(0,mv:GetMoveAngles().y,0):Forward()
end
function D.Direction(q,mv)
    local u=(mv:KeyDown(IN_FORWARD) and 1 or 0)-(mv:KeyDown(IN_BACK) and 1 or 0)
    local v=(mv:KeyDown(IN_MOVERIGHT) and 1 or 0)-(mv:KeyDown(IN_MOVELEFT) and 1 or 0)
    if u==0 and v==0 then return 0 end
    local f=D.Forward(mv)
    local dot=(f*u+f:Cross(vector_up)*v):Dot(q.dir)
    if math.abs(dot)<.35 then return 0 end
    return dot>0 and 1 or -1
end

-- Do not touch binds, weapon timers, hulls, collision groups or health.
local blocked=bit.bor(IN_ATTACK,IN_ATTACK2,IN_USE,IN_SPEED,IN_JUMP,IN_DUCK)
local function command(p,cmd)
    if D.active[p] then cmd:RemoveKey(blocked) end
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
    local empty=not next(D.active)
    D.active[p]=q
    if empty and q then
        hook.Add('StartCommand',id,command,HOOK_HIGH or -1)
        hook.Add('EntityFireBullets',id,bullets)
        hook.Add('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',id,created)
        hook.Add('HG.Plugin.List[PhysBullet].Hooks[BulletThink]',id,firstThink,HOOK_HIGH or -1)
        if SERVER then
            hook.Add('Tick',id,D.Watch)
            hook.Add('PlayerCanLegAttack',id,interaction,HOOK_HIGH or -1)
            hook.Add('PlayerUse',id,interaction,HOOK_HIGH or -1)
            hook.Add('SetupPlayerVisibility',id,visibility)
        end
    elseif not empty and not next(D.active) then
        hook.Remove('StartCommand',id)
        hook.Remove('EntityFireBullets',id)
        hook.Remove('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',id)
        hook.Remove('HG.Plugin.List[PhysBullet].Hooks[BulletThink]',id)
        if SERVER then
            hook.Remove('Tick',id)
            hook.Remove('PlayerCanLegAttack',id)
            hook.Remove('PlayerUse',id)
            hook.Remove('SetupPlayerVisibility',id)
        end
    end
end
function D.Move(p,mv)
    local q=D.active[p]
    if not q then
        if not SERVER or not D.owners[p] then return end
        q=D.Try(D.owners[p],mv,CurTime())
        if not q then return end
    end
    -- CMoveData is rewound by prediction. Derive progress from its origin
    -- on every replay instead of integrating into a Lua frame counter.
    local pos=mv:GetOrigin()
    local k=D.Progress(q,pos)
    local sign=q.force or D.Direction(q,mv)
    if SERVER then
        if D.Interrupted(q,mv,k) then return true end
        sign=D.Control(q,sign,CurTime(),k)
    elseif not p:Alive() or IsValid(p.FakeRagdoll) or p:GetMoveType()~=MOVETYPE_WALK
        or pos:DistToSqr(D.Point(q,k))>16 then
        -- A spawn or external relocation can precede the end packet.
        -- Never predict an old crossing from an unrelated origin.
        return
    end
    local nextK=math.Clamp(k+sign*engine.TickInterval()/C.seconds,0,1)
    if SERVER and ((nextK<=.000001 and sign<0) or (nextK>=.999999 and sign>0)) then
        if D.Finish(q,mv,sign) then return true end
        nextK=k
        sign=0
    end
    mv:SetOrigin(D.Point(q,nextK))
    mv:SetVelocity((q.b-q.a)*(sign/C.seconds))
    mv:SetFinalJumpVelocity(vector_origin)
    if SERVER then
        D.Cross(q,k,nextK)
    elseif IsFirstTimePredicted() then
        q.sign=sign
    end
    return true
end
hook.Add('Move',id,D.Move,HOOK_HIGH or -1)
