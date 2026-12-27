-- Only a lethal player hit on a live ordinary actor enters here. A killer
-- has one envelope (even across owners), but one count per summoner.
local P,C=BZ.Paradox,BZ.Paradox.C.shock
local counts,active={},{}
local id='BZ.Parallel.Shock'
local function ease(f)
    f=math.Clamp(f,0,1)
    return f*f*(3-2*f)
end
local function level(a,t)
    if t>=a.untilTime then return 1-ease((t-a.untilTime)/C.release) end
    return a.initial+(1-a.initial)*ease((t-a.start)/C.rise)
end
-- sv_pain derives pain from avgpain after applying analgesia/adrenaline.
-- Keep painadd, shock, wounds and drug state entirely native. Track only
-- our actual contribution; never restore a stale pre-hit pain snapshot.
local function apply(a,o,gain)
    if a.org~=o then a.org=o; a.added=0 end
    if not o or not isnumber(o.avgpain) then a.added=0; return end
    local base=math.max(0,o.avgpain-a.added)
    a.added=math.min(C.strength*gain,math.max(0,C.limit-base))
    o.avgpain=base+a.added
end
-- MANDOM stores whole organism snapshots. Never bake transient pain
-- into one, or subtract the old contribution from a rewound wound.
function P.ShockSnapshot(p,out)
    local a=active[p]
    if not a or a.org~=p.organism or not out.avgpain then return end
    out.avgpain=math.max(0,out.avgpain-a.added)
    local native=out.avgpain*math.max(.75,1-(out.adrenaline or 0)/4)*math.max(0,1-(out.analgesia or 0))
    if out.pain then out.pain=math.min(out.pain,native) end
end
function P.ShockRestored(p)
    local a=active[p]
    if a then a.added=0 end
end
local function stop(p)
    local a=active[p]
    if not a then return end
    if IsValid(p) and p.organism==a.org then apply(a,a.org,0) end
    active[p]=nil
    if not next(active) then timer.Remove(id) end
end
local function update()
    local t=CurTime()
    for p,a in pairs(active) do
        if not BZ.Schultz.Live(p) or not p.organism.alive then stop(p)
        elseif not BZ.Mandom.IsProtected(p) and not BZ.Mandom.IsProtected(BZ.Body(p))
            and not BZ.TimeStop.Frozen(p) and not BZ.TimeStop.Frozen(BZ.Body(p)) then
            if t>=a.untilTime+C.release then stop(p)
            else apply(a,p.organism,level(a,t)) end
        end
    end
end
local function notify(p,deadline)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_pp_shock')
    net.WriteFloat(deadline)
    net.Send(p)
end
function P.ForgetKiller(p,disconnect)
    stop(p)
    if counts[p] and not disconnect then notify(p,0) end
    counts[p]=nil
    if disconnect then
        for _,list in pairs(counts) do list[p]=nil end
    end
end
function P.ResetShock()
    for p in pairs(counts) do P.ForgetKiller(p) end
end
function P.RecordTarget(s,p)
    s.hits=s.hits or {}
    s.ordinal=(s.ordinal or 0)+1
    s.hits[p]=s.ordinal
end
function P.OnDoubleKill(x,d)
    local s,p=x.s,d:GetAttacker()
    if IsValid(p) and not p:IsPlayer() then p=BZ.PlayerOfBody(p) or p:GetOwner() end
    if not BZ.Schultz.Live(p) or p==s.p or s.clearing or s.removed or BZ.Suppressed(s.p) then return end
    local t=CurTime()
    local list=counts[p] or {}
    counts[p]=list
    list[s.p]=math.min(C.threshold,(list[s.p] or 0)+1)
    if list[s.p]>=C.threshold then
        local a=active[p] or {added=0}
        a.initial=a.start and level(a,t) or 0
        a.start=t; a.untilTime=t+C.hold
        if not next(active) then timer.Create(id,.1,0,update) end
        active[p]=a
    end
    notify(p,t+C.visual)
    P.RecordTarget(s,p)
    if s.p:IsBot() then return end
    s.marks[p]=t+P.C.mark
    net.Start('bz_pp_reveal')
    net.WriteUInt(p:EntIndex(),16); net.WriteUInt(p:UserID(),32); net.WriteFloat(s.marks[p])
    net.Send(s.p)
end
