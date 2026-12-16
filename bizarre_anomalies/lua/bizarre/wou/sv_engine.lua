local W,C=BZ.WOU,BZ.WOUConfig
W.events={}
W.registry={}
-- Common thresholds for natural, reactive and admin-tested incidents.
local levels={
    [20]='door_slam breaking_glass cough hand_spasm dizziness stumble falling_object rolling_object misfire',
    [45]='friendly_fire weapon_jam reload_failure medicine_drop loss_of_grip weapon_drop tripping_object flying_disaster bad_landing return_to_sender grenade_slip returning_weapon loose_weapon',
    [75]='heavy_object_fall magazine_failure unfortunate_discharge accidental_discharge leg_failure loss_of_balance wound_reopening',
    [85]='road_accident chain_reaction blackout steering_slip',
    [95]='explosive_accident empty_hope'
}
local minimum={}
for n,ids in pairs(levels) do for id in ids:gmatch('%S+') do minimum[id]=n end end
function W.Register(e)
    e.min=assert(minimum[e.id],e.id)
    e.tier=({[20]=1,[45]=2,[75]=3,[85]=4,[95]=4})[e.min]
    assert(e.id and not W.registry[e.id] and e.category and e.tier>=1 and e.tier<=4
        and e.min and e.check and e.run,'bad WOU incident')
    e.lane=W.Lane(e)
    e.weight=e.weight or 1
    e.cooldown=e.cooldown or C.RepeatGap
    W.events[#W.events+1]=e
    W.registry[e.id]=e
end

function W.Band(score)
    for i=#C.Bands,1,-1 do
        if score>=C.Bands[i].min then return C.Bands[i] end
    end
end

function W.Victim(q)
    local v=W.victims[q]
    if not v then
        v={q=q,history={},cool={},gap=0,critical=0,safe=0}
        W.victims[q]=v
    end
    return v
end

function W.Cancel(a,reason)
    local v=W.victims[a.q]
    local r=v and v.pending
    if not r or r.a~=a then return end
    v.pending=nil
    if r.e.cancel then r.e.cancel(r) end
    if reason then a.cancel=r.e.id..' / '..reason end
end

function W.Allowed(a,v,now,force,reaction,urgent)
    local s=W.owners[a.owner]
    if BZ.Suppressed and BZ.Suppressed(a.owner) then return false,'suppressed' end
    if not s or s.pairs[a.q]~=a or not W.Live(a.owner) or not W.Live(a.q)
        or not W.Authorized(s) then return false,'gone' end
    if not force and W.Window(a,now) and reaction~='grenade' then return false,'recovery window' end
    if force and not W.Debugging() then return false,'debug disabled' end
    if not force and (not a.awakened or not a.active or a.defense>now or (not reaction and not W.Band(a.score))) then return false,'inactive' end
    local storm=reaction=='emergency' and W.LastCalamity(a,now)
    if W.Forced(a.owner,now) or W.Forced(a.q,now) or not storm and (W.Immobile(a.q,now) or v.down)
        or v.safe>now and reaction=='door' then return false,'protected' end
    if reaction=='emergency' and not storm then return false,'expired' end
    if (reaction=='physical' or storm) and (v.nextPhysical or 0)>now then return false,'shared physical gap' end
    if (not force and not urgent and not reaction and v.gap>now) or v.running then return false,'victim cooldown' end
    return true
end

local function context(a,v,now,trigger)
    local q=a.q
    local vel=q:GetVelocity()
    return {director=W.DirectorContext(a,now),a=a,v=v,p=q,o=q.organism,w=q:GetActiveWeapon(),now=now,trigger=trigger,
        ground=q:IsOnGround(),speed=vel:Length2D(),vel=vel,vehicle=q:InVehicle(),
        pos=q:GetPos(),body=BZ.Body(q)}
end

local function check(e,x,force)
    local a,v=x.a,x.v
    if x.exclude and x.exclude[e] then return nil,'failed validation' end
    local conflict=W.ConflictReason(e,x)
    if conflict then return nil,conflict end
    local storm=x.reaction=='emergency' and e.physical and e.id~='road_accident'
    if not force and not x.urgent and not storm then
        if e.min>a.score then return nil,'tier' end
        if e.tier==4 and v.critical>x.now then return nil,'critical cooldown' end
        if (v.cool[e.id] or 0)>x.now or (a.cool[e.id] or 0)>x.now then return nil,'repeat cooldown' end
        if (not x.reaction or x.reaction=='physical') and not W.LastCalamity(a,x.now) and #v.history>=2 and v.history[1]==e.id and v.history[2]==e.id then
            return nil,'repetition'
        end
    end
    if x.vehicle and not e.vehicle then return nil,'vehicle' end
    if storm and (v.stormCD and (v.stormCD[e.id] or 0)>x.now) then return nil,'storm cooldown' end
    local ran,ok,obj,mul=true,true,nil,1
    -- Physical checks may trace up to five arcs, inspect bystanders or
    -- scan doors. Defer those until a candidate actually wins a draw.
    if not x.preview or e.lane~='PHYSICAL' then
        ran,ok,obj,mul=pcall(e.check,x)
    elseif e.id=='tripping_object' and (not x.ground or x.speed<100)
        or e.id=='rolling_object' and not x.ground
        or e.id=='explosive_accident' and not IsValid(v.struck)
        or e.id=='steering_slip' and not x.vehicle then return nil,'context' end
    if not ran then
        if not e.warned then
            e.warned=true
            ErrorNoHalt('[BZR WOU] '..e.id..' skipped: '..tostring(ok)..'\n')
        end
        return nil,'adapter error'
    end
    if not ok then return nil,obj or 'context' end
    local weight=e.weight*(mul or 1)
    local priority,reason=W.Priority(e,x)
    for i,id in ipairs(v.history) do
        if e.id==id then weight=weight*(i==1 and 0.15 or 0.6) end
    end
    local last=W.registry[a.history[1]]
    if last and last.category~=e.category then weight=weight*1.35 end
    return {e=e,obj=obj,weight=weight*priority,base=weight,reason=reason,priority=priority}
end

local function roll(list,total)
    local r=math.random()*total
    for _,item in ipairs(list) do
        r=r-item.weight
        if r<0 then return item end
    end
    return list[#list]
end

-- Tier odds scale by mean contextual relevance, not by number of registered events.
function W.Choose(x)
    local groups,available={},{}
    local a=x.a
    local band=W.Band(a.score)
    if not band then return end
    local storm=W.LastCalamity(a,x.now)
    local weights=storm and C.LastWeights or band.weights
    local debug=W.Debugging() and {} or nil
    a.options=debug
    x.preview=true
    for _,e in ipairs(W.events) do
        local c,reason
        if e.trigger and e.trigger~='landing' or e.id=='medicine_drop' or e.id=='door_slam' or e.id=='accidental_discharge' then
            reason='reactive only'
        elseif x.onlyPhysics and not e.physical then reason='physical lane only'
        elseif storm and not x.onlyPhysics and e.physical then reason='emergency clock'
        elseif weights[e.tier]==0 and not (x.onlyPhysics and e.physical) then reason='tier disabled'
        else c,reason=check(e,x) end
        if debug then debug[#debug+1]=e.id..'='..(c and 'ok' or tostring(reason)) end
        if c then
            local g=groups[e.tier] or {items={},total=0,base=0,weight=math.max(1,weights[e.tier])}
            g.items[#g.items+1]=c
            g.base=g.base+c.base
            g.total=g.total+c.weight
            groups[e.tier]=g
        end
    end
    x.preview=nil
    local total=0
    for i=1,4 do
        local g=groups[i]
        if g and g.total>0 then
            g.weight=g.weight*g.total/g.base
            available[#available+1]=g; total=total+g.weight
        end
    end
    if total<=0 then return end
    local g=roll(available,total)
    return roll(g.items,g.total)
end

local function remember(t,e,now)
    table.insert(t.history,1,e.id)
    t.history[C.History+1]=nil
    t.cool[e.id]=now+(e.short and e.cooldown or math.max(C.RepeatGap,e.cooldown))
    t.last=now
end

local function schedule(a,now)
    a.first=nil
    local b=W.Band(a.score)
    if not a.active or not b then a.due=nil; return end
    if W.LastCalamity(a,now) then a.waitBand=b; a.due=now+math.Rand(C.LastMin,C.LastMax); return end
    local mul=W.Boosted(a,now) and C.Boost or 1
    a.waitBand=b
    a.due=now+math.max(C.MinGap,(b.lo+math.random()*(b.hi-b.lo))/mul)
end

local function physicalTimer(a,now)
    local idx=W.Index(a,now)
    if not idx then return end
    local range=C.Physical[idx]
    local duration=math.Rand(range[1],range[2])
    if idx==6 then a.lastDue=now+duration
    else
        a.physicalBand=idx
        a.physicalDue=now+duration/(W.Boosted(a,now) and C.Boost or 1)
    end
end

function W.First(a,now)
    if not a.due then schedule(a,now) end
    if not a.physicalDue then physicalTimer(a,now) end
end

local function execute(r,trigger)
    local a,v,e,now=r.a,r.v,r.e,CurTime()
    local ok,why=W.Allowed(a,v,now,r.force,r.reaction,r.urgent)
    if not ok then
        if v.pending==r then W.Cancel(a,why) end
        return false,why
    end
    local x=context(a,v,now,trigger)
    x.reaction=r.reaction; x.force=r.force; x.plan=r.obj; x.urgent=r.urgent
    x.scenery=r.scenery
    local valid,reason=check(e,x,r.force)
    if not valid or (r.obj~=nil and r.obj~=valid.obj) or (e.trigger and trigger~=e.trigger) then
        if v.pending==r then W.Cancel(a,reason or 'changed') end
        return false,reason or 'changed'
    end
    if v.pending==r then W.Cancel(a) end
    v.running=true
    local success,result=pcall(e.run,x,valid.obj)
    v.running=nil
    if not success then
        ErrorNoHalt('[BZR WOU] '..e.id..' '..tostring(result)..'\n')
        return false,'adapter error'
    end
    if not result then a.cancel=e.id..' / execution refused'; return false,'execution refused' end
    if not W.owners[a.owner] or not W.Live(a.q) then return true end
    a.lane=e.lane; a.choice=r.reaction or valid.reason
    a.factor=valid.priority; a.refused=nil
    if e.id=='door_slam' then return true,'waiting' end
    if e.id=='friendly_fire' and W.friendInput[valid.obj.p] then return true,'waiting' end
    if (e.tier>=3 or e.physical) and r.reaction~='emergency' then v.hardUntil=now+C.MinGap end
    if not e.physical then W.RecordOutcome(v,W.Outcome(e),now) end
    W.Stat(a,'success')
    if r.alternative then W.Stat(a,'fallbackSuccess') end
    if e.physical then
        local storm=W.LastCalamity(a,now)
        v.nextPhysical=now+(storm and 0.56 or C.MinGap)
        if storm then
            v.stormCD=v.stormCD or {}
            v.stormCD[e.id]=now+(e.id=='chain_reaction' and 3.2 or 0.55)
        end
        physicalTimer(a,now)
    end
    remember(v,e,now)
    remember(a,e,now)
    if not r.reaction then
        v.gap=now+C.MinGap
        schedule(a,now)
    end
    if e.tier==4 and r.reaction~='emergency' then v.critical=now+C.CriticalGap end
    if e.trigger=='shot' or e.id=='weapon_drop' or e.id=='unfortunate_discharge' or e.id=='reload_failure' then
        W.Recover(a,now)
        -- hg.drop releases the old gun on a deferred frame. It cannot
        -- establish readiness before the handoff.
        if a.recover and (e.id=='weapon_drop' or e.id=='unfortunate_discharge') then a.droppingUntil=now+0.25 end
    end
    a.chosen=e.id
    return true
end

local function stale(r,now)
    if r.expires<=now then return 'timeout' end
    if r.weapon and (not IsValid(r.weapon) or r.weapon~=r.a.q:GetActiveWeapon()
        or r.weapon:GetOwner()~=r.a.q or r.weapon:Clip1()<=0 or r.weapon.reload or r.weapon:Clip1()~=r.clip
        or r.weapon.drawBullet~=r.chamber) then return 'weapon changed' end
    if r.e.invalid and r.e.invalid(r) then return 'context expired' end
    local ok,why=W.Allowed(r.a,r.v,now,r.force,r.reaction or r.e.trigger,r.urgent)
    if not ok then return why end
end

function W.Trigger(q,kind)
    local v=W.victims[q]
    local r=v and v.pending
    if not r or r.e.trigger~=kind then return false end
    local why=stale(r,CurTime())
    if why then W.Cancel(r.a,why); return false end
    return execute(r,kind)
end

local function dispatch(x,c,alternative)
    local a,v,now,force,reaction,urgent=x.a,x.v,x.now,x.force,x.reaction,x.urgent
    local e=c.e
    local r={a=a,v=v,e=e,obj=c.obj,expires=now+C.Pending,force=force,reaction=reaction,urgent=urgent,
        alternative=alternative,scenery=x.scenery}
    if reaction and e.trigger==reaction then return execute(r,reaction) end
    if not e.trigger then return execute(r) end
    if v.pending or not W.Allowed(a,v,now,force,reaction,urgent) then return false,'status changed' end
    if e.category=='weapon' then
        W.Unguard(a.q)
        r.weapon=x.w; r.clip=x.w:Clip1(); r.chamber=x.w.drawBullet
    end
    if e.trigger=='landing' then r.expires=now+1.2 end
    v.pending=r
    if e.arm then
        local ran,armed=pcall(e.arm,r)
        if not ran or not armed then W.Cancel(a,'adapter refused'); return false,'adapter refused' end
    end
    return true,'waiting'
end

function W.Attempt(a,v,now,requested,force,reaction,actor,exclude,urgent)
    local ok,reason=W.Allowed(a,v,now,force,reaction,urgent)
    if not ok then return false,reason end
    if v.pending and requested and W.registry[requested] and W.registry[requested].trigger
        and reaction~='friendly' then return false,'reactive slot busy' end
    local x=context(a,v,now,reaction)
    x.reaction=reaction; x.force=force; x.actor=actor; x.exclude=exclude or {}; x.urgent=urgent
    if requested then
        local e=W.registry[requested]
        if not e then return false,'unknown event' end
        local c,why=check(e,x,force)
        if W.Debugging() then a.options={requested..'='..(c and 'ok' or tostring(why))} end
        if not c then a.refused=why; return false,why end
        W.Stat(a,'scheduled')
        return dispatch(x,c)
    end
    x.onlyPhysics=reaction=='physical' or reaction=='emergency'
    x.scenery=reaction=='emergency' and (v.down or v.safe>now or W.Immobile(a.q,now))
    W.Stat(a,'scheduled')
    for i=1,C.MaxCandidates do
        local c=W.Choose(x)
        if not c then reason=reason or 'no suitable candidate'; break end
        local event=c.e
        if i>1 then W.Stat(a,'fallback') end
        -- Revalidate the global gate before every local alternative.
        local allowed,why=W.Allowed(a,v,now,false,reaction)
        if not allowed then return false,why end
        if c.e.lane=='PHYSICAL' then c,why=check(c.e,x,false) end
        local done
        if c then done,why=dispatch(x,c,i>1) end
        if done then return true,why end
        x.exclude[event]=true
        reason=why or 'context'
        W.Stat(a,'failed'); W.Stat(a,'reject/'..tostring(reason))
    end
    a.refused=reason
    if reason=='no suitable candidate' then W.Stat(a,'reject/'..reason) end
    return false,reason
end

function W.Protect(q,now,down)
    local v=W.Victim(q)
    if down and not v.down then W.RecordOutcome(v,'balance',now) end
    v.down=down
    v.safe=now+C.Recover
    if down then W.ClearEffects(v,nil,true) end
    if v.pending then W.Cancel(v.pending.a,'control changed') end
end

function W.StepVictim(v,now)
    local q=v.q
    if v.recovery and v.recovery.active then W.Window(v.recovery,now) end
    if v.cache and v.cache.expires<=now then v.cache=nil end
    if v.door and v.useUntil<=now then v.door=nil end
    if v.struck and v.struckUntil<=now then v.struck=nil end
    local down=W.Immobile(q,now) or W.Forced(q,now)
    if (down and not v.down) or (not down and v.down) then W.Protect(q,now,down) end
    if v.pending then
        local why=stale(v.pending,now)
        if why then W.Cancel(v.pending.a,why) end
    end
    W.UpdateEffects(v,now)
end

function W.StepPair(a,now)
    if BZ.Suppressed and BZ.Suppressed(a.owner) then return end
    if a.lastEnd and now>=a.lastEnd then
        a.lastEnd=nil; a.lastDue=nil; a.waitBand=nil; schedule(a,now); physicalTimer(a,now)
    end
    if not a.active then return end
    local band=W.Band(a.score)
    if not band then return end
    local v=W.Victim(a.q)
    local idx=W.Index(a,now)
    local storm=idx==6
    if not storm and a.physicalBand~=idx then
        local old=a.physicalDue
        physicalTimer(a,now)
        if old then a.physicalDue=math.min(old,a.physicalDue) end
    end
    local ok,reason=W.Allowed(a,v,now)
    if not ok or v.safe>now or (v.hardUntil or 0)>now then
        W.Stat(a,'protected',math.min(C.Scan,math.max(0,now-(a.sampled or now))))
    end
    a.sampled=now
    local key=storm and 'lastDue' or 'physicalDue'
    if not a[key] then a[key]=now end
    if now>=a[key] then
        local ran,why=W.Attempt(a,v,now,nil,false,storm and 'emergency' or 'physical')
        if ran then return end
        a.refused=why
        if not ok then W.Stat(a,'reject/'..reason) end
        a[key]=now+C.Retry
    end
    if not ok then a.refused=reason; return end
    -- HGReloading fires inside ReloadStart, before HG sets reload.
    -- Observe the populated fields once at the next scan. Bring an
    -- imminent decision into the reload instead of adding a second roll.
    local w=a.q:GetActiveWeapon()
    if IsValid(w) and isnumber(w.reload) and w.reload>now and w.LastReload and a.observedReload~=w.LastReload then
        a.observedReload=w.LastReload
        if a.due and a.due<=w.reload+C.Scan then a.due=now end
    end
    if not a.due then schedule(a,now); return end
    if not a.first and a.waitBand~=band then
        local old=a.due
        schedule(a,now)
        a.due=math.min(old,a.due)
    end
    if now<a.due then
        if W.Boosted(a,now) and a.due-now<C.WorldCache then W.World(v,now,true) end
        return
    end
    -- Short bounded retries on unsuitable geometry or a busy lane.
    local ran,why=W.Attempt(a,v,now)
    if not ran then
        a.refused=why
        a.due=now+C.Retry
    elseif why=='waiting' then a.due=now+C.Retry end
end
