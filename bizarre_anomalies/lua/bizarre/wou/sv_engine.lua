local W,C=BZ.WOU,BZ.WOUConfig
W.events={}
W.registry={}
-- Common thresholds for natural, reactive and admin-tested incidents.
local levels={
    [20]='door_slam breaking_glass cough hand_spasm dizziness stumble falling_object rolling_object misfire',
    [45]='weapon_jam reload_failure medicine_drop loss_of_grip weapon_drop tripping_object flying_disaster bad_landing return_to_sender grenade_slip returning_weapon loose_weapon',
    [75]='heavy_object_fall magazine_failure weapon_failure betrayal_of_weapon unfortunate_discharge accidental_discharge friendly_fire leg_failure loss_of_balance wound_reopening',
    [95]='road_accident chain_reaction explosive_accident blackout empty_hope steering_slip'
}
local minimum={}
for n,ids in pairs(levels) do for id in ids:gmatch('%S+') do minimum[id]=n end end
function W.Register(e)
    e.min=assert(minimum[e.id],e.id)
    e.tier=({[20]=1,[45]=2,[75]=3,[95]=4})[e.min]
    assert(e.id and not W.registry[e.id] and e.category and e.tier>=1 and e.tier<=4
        and e.min and e.check and e.run,'bad WOU incident')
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
    if not s or s.pairs[a.q]~=a or not W.Live(a.owner) or not W.Live(a.q)
        or not W.Authorized(s) then return false,'gone' end
    if not force and W.Window(a,now) and reaction~='grenade' then return false,'recovery window' end
    if force and not W.Debugging() then return false,'debug disabled' end
    if not force and (not a.awakened or not a.active or a.defense>now or (not reaction and not W.Band(a.score))) then return false,'inactive' end
    if W.Forced(a.owner,now) or W.Forced(a.q,now) or W.Immobile(a.q,now)
        or v.down or (not force and not urgent and v.safe>now) then return false,'protected' end
    if (not force and not urgent and not reaction and v.gap>now) or v.running then return false,'victim cooldown' end
    if reaction~='door' and v.pending and v.pending.a~=a then return false,'reserved' end
    return true
end

local function context(a,v,now,trigger)
    local q=a.q
    local vel=q:GetVelocity()
    return {a=a,v=v,p=q,o=q.organism,w=q:GetActiveWeapon(),now=now,trigger=trigger,
        ground=q:IsOnGround(),speed=vel:Length2D(),vel=vel,vehicle=q:InVehicle(),
        pos=q:GetPos(),body=BZ.Body(q)}
end

local function check(e,x,force)
    local a,v=x.a,x.v
    if x.exclude and x.exclude[e] then return nil,'failed validation' end
    if not force and x.v.safe>x.now and e.tier>=2 and x.reaction~='shot' and x.reaction~='grenade' then return nil,'ragdoll recovery' end
    if not force and not x.urgent then
        local counter=x.reaction=='melee' and e.id=='loss_of_balance'
        if not counter and (e.min>a.score or W.Band(a.score).weights[e.tier]==0) then return nil,'tier' end
        if e.tier==4 and v.critical>x.now then return nil,'critical cooldown' end
        if (v.cool[e.id] or 0)>x.now or (a.cool[e.id] or 0)>x.now then return nil,'repeat cooldown' end
        if not e.short and #v.history>=2 and v.history[1]==e.id and v.history[2]==e.id then
            return nil,'repetition'
        end
    end
    if x.vehicle and not e.vehicle then return nil,'vehicle' end
    local ran,ok,obj,mul=pcall(e.check,x)
    if not ran then
        if not e.warned then
            e.warned=true
            ErrorNoHalt('[BZR WOU] '..e.id..' skipped: '..tostring(ok)..'\n')
        end
        return nil,'adapter error'
    end
    if not ok then return nil,obj or 'context' end
    local weight=e.weight*(mul or 1)
    if W.LastCalamity(a,x.now) and e.physical then weight=weight*4 end
    for i,id in ipairs(v.history) do
        if e.id==id then weight=weight*(i==1 and 0.15 or 0.6) end
    end
    local last=W.registry[a.history[1]]
    if last and last.category~=e.category then weight=weight*1.35 end
    return {e=e,obj=obj,weight=weight}
end

local function roll(list,total)
    local r=math.random()*total
    for _,item in ipairs(list) do
        r=r-item.weight
        if r<0 then return item end
    end
    return list[#list]
end

-- Two separate draws: adding more events to a tier cannot change that tier's odds.
function W.Choose(x)
    local groups,available={},{}
    local a=x.a
    local band=W.Band(a.score)
    if not band then return end
    local debug=W.Debugging() and {} or nil
    a.options=debug
    for _,e in ipairs(W.events) do
        local c,reason
        if (e.trigger and e.trigger~='landing') or e.id=='medicine_drop' or e.id=='door_slam' or e.id=='accidental_discharge' then reason='reactive only' else c,reason=check(e,x) end
        if debug then debug[#debug+1]=e.id..'='..(c and 'ok' or tostring(reason)) end
        if c then
            local g=groups[e.tier] or {items={},total=0,weight=band.weights[e.tier]}
            g.items[#g.items+1]=c
            g.total=g.total+c.weight
            groups[e.tier]=g
        end
    end
    local total=0
    for i=1,4 do
        local g=groups[i]
        if g and g.total>0 then available[#available+1]=g; total=total+g.weight end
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

function W.First(a,now)
    if not a.due then schedule(a,now) end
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
    remember(v,e,now)
    remember(a,e,now)
    if not r.reaction then
        v.gap=now+C.MinGap
        schedule(a,now)
    end
    if e.tier==4 then v.critical=now+C.CriticalGap end
    if e.trigger=='shot' or e.id=='weapon_drop' or e.id=='unfortunate_discharge' or e.id=='betrayal_of_weapon' or e.id=='reload_failure' then W.Recover(a,now) end
    a.chosen=e.id
    return true
end

local function stale(r,now)
    if r.expires<=now then return 'timeout' end
    if r.weapon and (not IsValid(r.weapon) or r.weapon~=r.a.q:GetActiveWeapon()
        or r.weapon:GetOwner()~=r.a.q or r.weapon:Clip1()<=0 or r.weapon.reload or r.weapon:Clip1()~=r.clip
        or r.weapon.drawBullet~=r.chamber) then return 'weapon changed' end
    if r.e.invalid and r.e.invalid(r) then return 'context expired' end
    local a=r.a
    if not r.force and W.Live(a.q) and W.Live(a.owner) then
        local delta=BZ.Body(a.owner):WorldSpaceCenter()-a.q:WorldSpaceCenter()
        if now-a.hostile>C.Lost and a.track and a.track.dist and delta:Length()>a.track.dist
            and a.q:GetVelocity():Dot(delta:GetNormalized())< -C.MinSpeed and a.q:GetAimVector():Dot(delta)<0 then
            return 'retreat'
        end
    end
    local ok,why=W.Allowed(r.a,r.v,now,r.force,r.reaction,r.urgent)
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

function W.Attempt(a,v,now,requested,force,reaction,actor,exclude,urgent)
    local ok,reason=W.Allowed(a,v,now,force,reaction,urgent)
    if not ok or (v.pending and reaction~='door') or W.assists[a.q] then return false,reason or 'reserved' end
    local x=context(a,v,now,reaction)
    x.reaction=reaction; x.force=force; x.actor=actor; x.exclude=exclude; x.urgent=urgent
    local c
    if requested then
        local event=W.registry[requested]
        if not event then return false,'unknown event' end
        c,reason=check(event,x,force)
        if W.Debugging() then a.options={requested..'='..(c and 'ok' or tostring(reason))} end
    else c=W.Choose(x) end
    if not c then return false,reason or 'no suitable event' end
    local e=c.e
    local r={a=a,v=v,e=e,obj=c.obj,expires=now+C.Pending,force=force,reaction=reaction,urgent=urgent}
    if reaction and e.trigger==reaction then return execute(r,reaction) end
    if not e.trigger then
        local ran,why=execute(r)
        if not ran and not requested and (why=='execution refused' or why=='adapter error') then
            local excluded=exclude or {}
            excluded[e]=true
            local count=0; for _ in pairs(excluded) do count=count+1 end
            if count<3 then return W.Attempt(a,v,now,nil,false,nil,nil,excluded) end
        end
        return ran,why
    end
    if v.pending or not W.Allowed(a,v,now,force) then return false,'status changed' end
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
    return true
end

function W.Protect(q,now,down)
    local v=W.Victim(q)
    v.down=down
    v.safe=now+C.Recover
    if down then W.ClearEffects(v) end
    if v.pending then W.Cancel(v.pending.a,'control changed') end
end

function W.StepVictim(v,now)
    local q=v.q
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
    if a.lastEnd and now>=a.lastEnd then
        a.lastEnd=nil; a.waitBand=nil; schedule(a,now)
    end
    if not a.active then return end
    local band=W.Band(a.score)
    if not band then return end
    local v=W.Victim(a.q)
    if not W.Allowed(a,v,now) or v.pending then return end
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
    schedule(a,now)
    if W.LastCalamity(a,now) then
        local ids={'flying_disaster','heavy_object_fall','chain_reaction','road_accident','loose_weapon'}
        local offset=math.random(#ids)
        for i=1,#ids do
            if W.Attempt(a,v,now,ids[(offset+i-2)%#ids+1]) then return end
        end
    end
    W.Attempt(a,v,now)
end
