local W,C=BZ.WOU,BZ.WOUConfig
-- Per-pair second buckets. No retained entity handles or per-event timers.
function W.Stat(a,key,amount)
    local t=math.floor(CurTime())
    local index=t%60+1
    a.stats=a.stats or {}
    local b=a.stats[index]
    if not b or b.second~=t then b={second=t}; a.stats[index]=b end
    b[key]=(b[key] or 0)+(amount or 1)
end
function W.Totals(a)
    local totals={}
    local cutoff=math.floor(CurTime())-60
    for _,b in pairs(a.stats or {}) do
        if b.second>cutoff then
            for key,n in pairs(b) do
                if key~='second' then totals[key]=(totals[key] or 0)+n end
            end
        end
    end
    return totals
end

local outcomes={
    stumble='balance',loss_of_balance='balance',bad_landing='balance',leg_failure='balance',door_slam='balance',
    medicine_drop='loss',weapon_drop='loss',unfortunate_discharge='loss',loss_of_grip='loss',
    dizziness='orientation',hand_spasm='orientation',blackout='balance',
    loose_weapon='impact',friendly_fire='impact',accidental_discharge='impact'
}
function W.Outcome(e)
    return outcomes[e.id] or (e.physical and 'impact') or (e.category=='weapon' and 'malfunction')
        or (e.category=='body' and 'physiology') or 'environment'
end
function W.RecordOutcome(v,kind,now)
    v.outcomes=v.outcomes or {}
    v.outcomes[kind]=now
end
function W.Index(a,now)
    if W.LastCalamity(a,now) then return 6 end
    for i=#C.Bands,1,-1 do if a.score>=C.Bands[i].min then return i end end
end
local lane={PHYSICAL=1,REACTIVE=2,PHYSIOLOGICAL=3}

-- One decision snapshot, shared across every candidate in the draw.
function W.Lane(e)
    if e.category=='body' then return 'PHYSIOLOGICAL' end
    if e.id=='loose_weapon' or e.category=='vehicle' or e.category=='world' and e.id~='door_slam' then
        return 'PHYSICAL'
    end
    return 'REACTIVE'
end

local function healing(p,w)
    if not W.Medicine(w) then return false end
    local m=W.meds[p]
    return (w.startheal and not w.endheal) or (m and m.w==w and m.held) or p:KeyDown(IN_ATTACK) or p:KeyDown(IN_ATTACK2)
end
function W.DirectorContext(a,now)
    local p,q=a.owner,a.q
    local ow,w=p:GetActiveWeapon(),q:GetActiveWeapon()
    local mult,state=1,'normal'
    if W.LastCalamity(a,now) then mult,state=4,'LAST'
    elseif W.Critical(p) or (p.organism.blood or 5000)<3600 or (p.organism.pain or 0)>45 then mult,state=2.5,'wounded'
    elseif healing(p,ow) then mult,state=2,'healing'
    elseif IsValid(ow) and ow.reload then mult,state=1.5,'reload' end
    local distance=a.distance or (BZ.Body(p):WorldSpaceCenter()-q:WorldSpaceCenter()):Length()
    local aim=a.aim>0
    local sustained=a.aim>=1.5
    local far=aim and distance>=C.Near
    local reload=IsValid(w) and w.reload
    local med=healing(q,w)
    local melee=IsValid(w) and w.ismelee2 and distance<155
    local mode=reload and 'reload' or med and 'healing' or sustained and 'sustained aim'
        or far and 'ranged aim' or aim and 'aim' or melee and 'close combat'
        or a.chase>0 and 'chase' or 'pursuit'
    return {mult=mult,state=state,mode=mode,aim=aim,sustained=sustained,far=far,
        exposed=reload or med,melee=melee,distance=distance}
end

-- Do not feed these factors into the direct-attack refusal roll.
function W.Priority(e,x)
    local d=x.director
    local id=e.id
    local factor,reason=1,d.mode
    local running=x.speed>=140
    if e.lane=='PHYSICAL' then
        factor=d.exposed and 1.65 or 1
        if id=='loose_weapon' then factor=factor*3; reason='loaded loose gun'
        elseif id=='chain_reaction' and (x.v.contact or 0)>x.now then factor=factor*5; reason='recent contact'
        elseif id=='flying_disaster' and d.far then factor=factor*2.7
        elseif (id=='falling_object' or id=='heavy_object_fall') and d.sustained then factor=factor*3
        elseif running and (id=='tripping_object' or id=='rolling_object' or id=='road_accident') then factor=factor*2.4
        elseif id=='breaking_glass' then factor=factor*1.3 end
    elseif id=='hand_spasm' then
        factor=(d.sustained and 4 or d.aim and 2 or 1)*(d.far and 1.6 or 1)*math.min(2,d.mult)
    elseif id=='dizziness' and d.far then factor=2.8
    elseif id=='weapon_drop' then factor=d.sustained and 4 or d.melee and 2 or 0.6
    elseif id=='reload_failure' then factor=4
    elseif id=='wound_reopening' then factor=2; reason='existing wound'
    elseif id=='blackout' then factor=3; reason='near collapse'
    elseif id=='loss_of_grip' then factor=3; reason='ladder or carried object'
    elseif id=='bad_landing' then factor=4; reason='airborne'
    elseif id=='loss_of_balance' and (d.melee or running) then factor=3
    elseif (id=='leg_failure' or id=='stumble') and running then factor=2.5 end
    if x.a.score>=85 and factor>1 then factor=factor*1.2 end
    if e.lane=='PHYSICAL' then factor=factor*d.mult end
    if d.state=='LAST' then
        if id=='chain_reaction' then factor=factor*4
        elseif id=='weapon_drop' then factor=factor*6 end
    end
    if x.v.outcomes and (x.v.outcomes.near or -100)+5>x.now and e.physical then
        if id=='falling_object' or id=='heavy_object_fall' then factor=factor*1.6 end
    end
    local recent=x.v.outcomes and x.v.outcomes[W.Outcome(e)]
    if recent and x.now-recent<8 then factor=factor*0.25 end
    local row=C.Lanes[W.Index(x.a,x.now) or 1]
    return factor*(row[lane[e.lane]]/30),reason
end

-- One arbiter per victim, including simultaneous owners. Pending weapon
-- adapters do not own the movement or physics lanes.
function W.ConflictReason(e,x)
    local v=x.v
    if x.force or x.reaction=='grenade' or x.reaction=='shot' or x.reaction=='melee' then return end
    if x.reaction=='friendly' and e.id=='friendly_fire' then return end
    if x.scenery and e.id~='flying_disaster' and e.id~='falling_object' and e.id~='heavy_object_fall' then return 'peripheral only' end
    if e.id=='chain_reaction' and W.chains[x.p] then return 'chain in progress' end
    if x.reaction=='emergency' and e.physical and e.id~='road_accident' and e.id~='tripping_object' then return end
    if v.outcomes and W.Outcome(e)=='loss' and (v.outcomes.loss or -100)+4>x.now then return 'recent item loss' end
    if v.safe>x.now and e.id~='cough' then return 'ragdoll recovery' end
    if e.id=='door_slam' then return end
    if W.assists[x.p] and e.lane=='REACTIVE' then return 'participating in friendly fire' end
    if v.pending and (not x.plan or x.plan~=v.pending.obj) and (e.trigger or e.category=='weapon') then return 'reserved' end
    if (v.hardUntil or 0)>x.now and e.id~='cough' then return 'other impact' end
    if W.chains[x.p] and e.lane~='REACTIVE' then return 'chain in progress' end
    if v.symptom and (e.lane=='PHYSIOLOGICAL' or e.tier>=3) then return 'symptom active' end
    if v.slow and e.lane=='PHYSIOLOGICAL' then return 'already slowed' end
end
