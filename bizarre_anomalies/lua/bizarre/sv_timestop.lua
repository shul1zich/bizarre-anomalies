local T=BZ.TimeStop
local C=T.C
local id='BZ.TS'
T.owners={}
for _,name in ipairs({'press','state','phase','trace','lock'}) do util.AddNetworkString('bz_ts_'..name) end
include('bizarre/timestop/sv_hits.lua')
include('bizarre/timestop/sv_world.lua')

function T.Live(p) return BZ.Schultz.Live(p) and p.organism.alive end
function T.Busy() return T.world~=nil or T.prep~=nil or T.releasing==true end
function T.Frozen(p)
    local q=T.world
    return q~=nil and IsValid(p) and p:IsPlayer() and p:Alive() and not p.BZPocket and not q.mobile[p]
end
local function eligible(p,t)
    return T.Live(p) and not BZ.Suppressed(p) and BZ.Schultz.Control(p,t)
end
local function sync(p)
    if not IsValid(p) or p:IsBot() then return end
    local s=T.owners[p]
    net.Start('bz_ts_state'); net.WriteBool(s~=nil)
    if s then net.WriteFloat(s.score); net.WriteFloat(s.ready); net.WriteFloat(s.failed or 0) end
    net.Send(p)
end
local function phase(stage,q,recipient)
    net.Start('bz_ts_phase')
    net.WriteUInt(stage,2) -- 0 release, 1 wind, 2 held, 3 abort
    if stage==1 or stage==2 then
        net.WriteUInt(q.owner:EntIndex(),16)
        net.WriteFloat(q.start); net.WriteFloat(q.ends)
        net.WriteVector(BZ.Body(q.owner):WorldSpaceCenter())
        if stage==2 then
            for p,untilTime in pairs(q.mobile) do
                net.WriteUInt(p:EntIndex(),16); net.WriteFloat(untilTime)
            end
            net.WriteUInt(0,16)
        end
    end
    if recipient then net.Send(recipient) else net.Broadcast() end
end
function T.Add(p,points)
    local s=T.owners[p]
    if not s then return false end
    s.score=math.Clamp(s.score+points,0,C.thresholds[#C.thresholds])
    sync(p)
    return true
end
function T.Interrupt()
    local q=T.prep
    if not q then return end
    T.prep=nil
    hook.Remove('Tick',id)
    local s=T.owners[q.owner]
    if s then s.failed=CurTime(); s.ready=s.failed+C.penalty; sync(q.owner) end
    phase(3)
end
function T.Finish(discard)
    if T.prep then T.Interrupt(); return end
    local q=T.world
    if not q then return end
    -- Detach first. A lethal queued hit can re-enter Remove/PlayerDeath.
    T.world=nil; T.releasing=true
    hook.Remove('Tick',id)
    local s=T.owners[q.owner]
    if s then s.failed=nil; s.ready=CurTime()+q.cooldown end
    T.Safe(phase,0)
    T.Safe(T.Thaw,q,discard)
    T.releasing=false
    T.Safe(sync,q.owner)
end
local function tick()
    local t=CurTime()
    local q=T.world
    if q then
        if t>=q.ends or not T.Live(q.owner) or BZ.Suppressed(q.owner) then T.Finish(); return end
        T.Step(q,t)
        return
    end
    local prep=T.prep
    if not prep then return end
    local p=prep.owner
    if not T.owners[p] or not eligible(p,t) then T.Interrupt(); return end
    if t<prep.ends then return end
    local rank=T.Level(T.owners[p].score)
    q={owner=p,start=t,ends=t+C.duration[rank],cooldown=C.cooldown[rank],mobile={}}
    for other,s in pairs(T.owners) do
        if eligible(other,t) then q.mobile[other]=math.min(q.ends,t+C.duration[T.Level(s.score)]) end
    end
    T.prep=nil; T.world=q
    phase(2,q)
    T.Pause(q)
end
local function watch()
    if not T.Safe(tick) then T.Finish() end
end
function T.Start(p)
    local s=T.owners[p]
    local t=CurTime()
    if not s or T.Busy() or t<s.ready or not eligible(p,t) then return false end
    for _,other in ipairs({BZ.Mandom,BZ.Erasure,BZ.Evade,BZ.Debt}) do
        if other.TemporalBusy() then return false end
    end
    T.prep={owner=p,start=t,ends=t+C.preparation,impact=0}
    hook.Add('Tick',id,watch)
    phase(1,T.prep)
    return true
end
net.Receive('bz_ts_press',function(_,p)
    local s=T.owners[p]
    if not s or (s.pressed or 0)>CurTime() then return end
    s.pressed=CurTime()+.2
    T.Start(p)
end)
function T.Apply(p)
    if BZ.Mandom and BZ.Mandom.Has and BZ.Mandom.Has(p) then return false end
    if not T.Live(p) or T.owners[p] then return false end
    T.owners[p]={score=0,ready=0}
    BZ.SetAnomalyActive(p,'time_stop',true)
    hook.Add('HomigradDamage',id,T.Injury)
    sync(p)
    return true
end
function T.Suppress(p)
    if T.prep and T.prep.owner==p then T.Interrupt() end
    local q=T.world
    if not q then return end
    if q.owner==p then T.Finish()
    elseif q.mobile[p] then
        q.mobile[p]=0
        if IsValid(p) then net.Start('bz_ts_lock'); net.WriteUInt(p:EntIndex(),16); net.Broadcast() end
        if not T.Safe(T.Step,q,CurTime()) then T.Finish() end
    end
end
function T.Remove(p)
    if not T.owners[p] then return false end
    T.owners[p]=nil
    T.Suppress(p)
    BZ.SetAnomalyActive(p,'time_stop',false)
    sync(p)
    if not next(T.owners) then hook.Remove('HomigradDamage',id) end
    return true
end
function T.Reset()
    T.Finish(true)
    for p in pairs(T.owners) do T.Remove(p) end
end
local function gone(p)
    T.Remove(p)
    local q=T.world
    if q then
        q.mobile[p]=nil
        T.UnlockPlayer(q,p)
        -- Z-City clears and reuses an organism on spawn. Don't replay across lives.
        for _,h in ipairs(q.hits) do if h.p==p then h.ent=nil end end
    end
end
for _,event in ipairs({'PlayerDeath','PlayerSilentDeath'}) do hook.Add(event,id,gone) end
hook.Add('PlayerDisconnected',id,function(p)
    -- Native organism.Remove may have run while its temporary list slot was empty.
    if T.world then T.world.org[p]=nil end
    gone(p)
end)
hook.Add('PlayerSpawn',id,function(p)
    if OverrideSpawn then
        -- Both FakeUp and REINCARNATION use this flag. Reconcile next tick,
        -- after the new organism and inventory exist, without revoking a same-life grant.
        if T.world then T.world.fresh[p]=true end
        return
    end
    gone(p)
    local q=T.world
    if q then
        q.fresh[p]=true
        if not p:IsBot() then phase(2,q,p) end
    end
end)
for _,event in ipairs({'PreCleanupMap','PostCleanupMap','ShutDown','ZB_EndRound','ZB_PreRoundStart','OnReloaded'}) do
    hook.Add(event,id,T.Reset)
end

local function status(p)
    local s=T.owners[p]
    local q=T.world or T.prep
    return ('[TIME STOP] %s | %s | %s'):format(tostring(p),s and
        ('level=%d points=%.1f cd=%.2f'):format(T.Level(s.score),s.score,math.max(0,s.ready-CurTime())) or 'unassigned',
        q and ('%s owner=%s left=%.2f queued=%d'):format(T.world and 'held' or 'wind',tostring(q.owner),q.ends-CurTime(),#(q.hits or {})) or 'idle')
end
local commands={
    give=T.Apply,remove=T.Remove,start=T.Start,
    restore=function() T.Finish(); return true end,
    status=function() return true end,
    level=function(p,n)
        if not T.owners[p] or not C.thresholds[n] then return false end
        return T.Add(p,C.thresholds[n]-T.owners[p].score)
    end,
    progress=function(p,n) return n and T.Add(p,n) end
}
for key,fn in pairs(commands) do
    concommand.Add('bz_ts_'..key,function(admin,_,args)
        if IsValid(admin) and not admin:IsAdmin() then return end
        local p=args[1] and Player(tonumber(args[1]) or -1) or admin
        local ok=fn(p,tonumber(args[2]))
        local msg=(ok and '' or 'Refused. ')..status(p)
        if IsValid(admin) then admin:PrintMessage(HUD_PRINTCONSOLE,msg..'\n') else print(msg) end
    end)
end
