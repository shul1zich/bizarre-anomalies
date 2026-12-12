-- Pair state is server-only. A mark grants eligibility, not proof that its
-- target started a conflict. Only attacks change the initiator.
local W,C=BZ.WOU,BZ.WOUConfig

function W.Pair(s,q)
    local a=s.pairs[q]
    if not a then
        a={owner=s.p,q=q,score=0,aim=0,chase=0,active=false,history={},cool={},
            defense=0,attack=0,seen=-100,hostile=-100,reason='neutral',shots=0,hits=0}
        s.pairs[q]=a
    end
    return a
end

local function change(a,amount,why,now)
    local before=a.score
    a.score=math.Clamp(before+amount,0,100)
    a.reason=why
    if a.score~=before then
        if amount>0 then a.lastGain=why else a.lastLoss=why end
        if W.Debugging() then
            a.log=a.log or {}
            table.insert(a.log,1,string.format('%.2f %s %.2f -> %.2f',now,why,before,a.score))
            a.log[9]=nil
        end
    end
end

function W.Marked(a,now) return (a.markUntil or 0)>now end

function W.Unmark(s)
    local a=s.mark
    if not a then return end
    a.markUntil=nil
    a.markStart=nil
    a.held=nil
    a.equipped=nil
    a.switch=nil
    a.nextDraw=nil
    a.retired=nil
    a.dormant=nil
    s.mark=nil
end

function W.Mark(s,a,now)
    W.Unmark(s)
    s.mark=a
    a.markUntil=now+C.MarkDuration
    a.markStart=now
    a.held=a.q:GetActiveWeapon()
    a.retired=nil
    a.stop=nil
    change(a,C.MarkBonus,'mark',now)
    -- A close target is immediately eligible. At range wait for evidence.
    if not W.Immobile(a.q,now) and BZ.Body(a.q):WorldSpaceCenter():DistToSqr(BZ.Body(s.p):WorldSpaceCenter())<=C.Near^2 then
        a.active=true
        a.stop=nil
    end
    if a.active then W.First(a,now) else a.dormant=true end
end

-- Z-City may announce the same grant via WeaponEquip and both switch hooks,
-- before SelectWeapon / SetActiveWeapon actually succeeds. Never score a request.
function W.Equipment(p,w,grant)
    if IsValid(w) and (W.Gun(w) or w.Heal) then W.draws[p]={w=w,expires=CurTime()+C.EquipWindow} end
    for _,s in pairs(W.owners) do
        local a=s.mark
        if a and a.q==p and W.Marked(a,CurTime()) then
            local hint={w=w,expires=CurTime()+C.EquipWindow}
            a[grant and 'equipped' or 'switch']=hint
            W.equipChecks[p]=hint
        end
    end
end

local function armed(w)
    return W.Gun(w) or (IsValid(w) and w.ismelee2 and w:GetClass():sub(1,10)~='weapon_bz_')
end
function W.ObserveWeapon(a,w,now,near,blocked)
    if not W.Marked(a,now) then return end
    if a.equipped and a.equipped.expires<now then a.equipped=nil end
    if a.switch and a.switch.expires<now then a.switch=nil end
    if a.held==w then return end
    a.held=w
    if blocked or a.defense>now or not near or (a.nextDraw or 0)>now
        or not armed(w) or w:GetOwner()~=a.q then return end
    local why=a.equipped and a.equipped.w==w and 'auto equip'
        or a.switch and a.switch.w==w and 'draw' or 'active weapon'
    a.equipped=nil
    a.switch=nil
    a.nextDraw=now+C.DrawGap
    a.retired=nil
    change(a,C.DrawBonus,why,now)
end

-- Only after a real equipment notification. Catch confirmed short switches
-- between the 5 Hz samples without a timer or per-tick roster scan.
function W.ConfirmEquip(p,now)
    local hint=W.equipChecks[p]
    if hint.expires<=now or not W.Live(p) or not IsValid(hint.w) then W.equipChecks[p]=nil; return end
    if p:GetActiveWeapon()~=hint.w or hint.w:GetOwner()~=p then return end
    W.equipChecks[p]=nil
    local blocked=W.Forced(p,now) or W.Immobile(p,now)
    for owner,s in pairs(W.owners) do
        if s.mark and s.mark.q==p and W.Live(owner) then
            local near=p:WorldSpaceCenter():DistToSqr(BZ.Body(owner):WorldSpaceCenter())<=C.Near^2
            W.ObserveWeapon(s.mark,hint.w,now,near,blocked or W.Forced(owner,now))
        end
    end
end

function W.StopPursuit(a,reason)
    a.active=false
    a.boost=nil
    a.due=nil
    a.waitBand=nil
    a.first=nil
    a.attack=0
    a.lastContact=nil
    a.stop=reason
    local v=W.victims[a.q]
    local testing=v and v.pending and v.pending.force
    if not testing or (reason~='disengaged' and reason~='retreat') then W.Cancel(a,reason) end
end

local function clearEvidence(a)
    a.aim=0
    a.chase=0
    a.lastAim=nil
    a.lastMove=nil
    a.track=nil
    a.lastSpecific=nil
end

function W.Aggression(a,byOwner,kind,now)
    if byOwner then
        if a.defense>now or a.hostile+C.Conflict<=now then
            a.defense=now+C.Defense
            a.initiator='owner'
            a.hostile=-100
            a.seen=-100
            clearEvidence(a)
            W.StopPursuit(a,'self-defense')
            local s=W.owners[a.owner]
            if s and s.mark==a then W.Unmark(s); W.SendState(s) end
        end
        return
    end
    if a.defense>now then return false,'self-defense' end
    local first=a.attack<=now and not a.first
    a.dormant=nil
    a.initiator='pursuer'
    a.hostile=now
    a.attack=now+C.Aggression
    a.active=true
    a.retired=nil
    a.stop=nil
    local credited=false
    if (kind=='shot' or kind=='shotHit') and (a.nextShot or 0)<=now then
        a.nextShot=now+C.Burst
        a.shots=a.shots+1
        change(a,C.Shot,'shot',now)
        credited=true
    end
    if (kind=='hit' or kind=='shotHit') and (a.nextHit or 0)<=now then
        a.nextHit=now+C.Burst
        a.hits=a.hits+1
        change(a,C.Hit,'direct hit',now)
        credited=true
    end
    if first then W.First(a,now) end
    if not credited and kind~='swing' then return false,'burst gate' end
    return true
end

local function accumulate(a,key,stamp,confirmed,threshold,now,dt)
    if not confirmed then
        if not a[stamp] or now-a[stamp]>C.Lost then a[key]=0 end
        return 0
    end
    a[stamp]=now
    local prev=a[key]
    a[key]=prev+dt
    return math.max(0,a[key]-threshold)-math.max(0,prev-threshold)
end

function W.StepIntent(a,x,now,dt)
    local marked=W.Marked(a,now)
    if marked then dt=math.min(dt,now-a.markStart) end
    local near=marked and x.distance and x.distance<=C.Near
    if marked then W.ObserveWeapon(a,x.weapon,now,near,x.blocked or x.retreat) end
    if x.blocked or a.defense>now then
        clearEvidence(a)
        a.seen=-100
        W.StopPursuit(a,x.blocked or 'self-defense')
        change(a,-C.Decay*dt,'cooling',now)
        return
    end
    if x.visible then a.seen=now end
    local aim=accumulate(a,'aim','lastAim',x.aim and x.visible,C.AimTime,now,dt)
    local following=x.moving and now-a.seen<=C.Contact and not x.retreat
    local specific=x.returned or x.matched or now-a.hostile<C.HistorySeconds
        or (a.aim>=C.AimTime and x.aim) or (x.closing and x.focus and x.intercept)
    if following and specific then a.lastSpecific=now end
    if x.retreat or not following then a.lastSpecific=nil end
    local chase=accumulate(a,'chase','lastMove',following,C.ChaseTime,now,dt)
    local aiming=x.aim and x.visible and a.aim>=C.AimTime
    local pursuing=following and a.lastSpecific and now-a.lastSpecific<C.Contact and a.chase>=C.ChaseTime
    local approach=marked and following and (x.closing or pursuing)
    if aiming or approach then a.retired=nil end
    if x.retreat and not aiming and now-a.hostile>C.Lost then
        a.dormant=nil
        a.retired=marked or nil
        W.StopPursuit(a,'retreat')
        change(a,-C.Decay*dt,'retreat',now)
        return
    end
    local close=near and not a.retired
    if pursuing or aiming or approach or close or a.attack>now then
        a.dormant=nil
        if not a.active and marked then W.First(a,now) end
        a.active=true
        a.stop=nil
        a.lastContact=now
        if marked then
            local rate,why=0,'aggression'
            if approach or pursuing then rate,why=C.ApproachRate,'approach'
            elseif close and x.distance<=C.Close then rate,why=C.CloseRate,'close'
            elseif close then rate,why=C.NearRate,'near' end
            if close and armed(x.weapon) then rate=rate+C.ArmedRate; why=why..'+armed' end
            local gain=rate*dt
            if aiming then gain=gain+C.MarkAimRate*aim; why=why..'+aim' end
            change(a,math.min(C.RateCap*dt,gain),why,now)
        else
            a.reason='aggression'
            if pursuing and chase>0 then change(a,C.ChaseRate*chase,'pursuit',now) end
            if aiming and aim>0 then change(a,C.AimRate*aim,'aim',now) end
        end
    elseif marked and a.dormant then
        -- A stationary remote target has not yet joined or left a pursuit.
        a.reason='awaiting approach'
    elseif a.active and (marked or not a.markUntil) and now-(a.lastContact or -100)<=C.Lost then
        a.reason='brief pause'
    else
        if a.active or a.boost or a.due then W.StopPursuit(a,'disengaged') end
        change(a,-C.Decay*dt,'disengaged',now)
    end
end

function W.Boosted(a,now)
    if not a.active or a.defense>now then return false end
    if W.Marked(a,now) then
        local s=W.owners[a.owner]
        return s~=nil and s.mark==a and s.fate>now
    end
    return (a.boost or 0)>now and a.score>=C.FateMin
end

function W.Eligible(a,now)
    return a.active and a.score>=C.FateMin and a.defense<=now and W.Live(a.q)
        and not W.Forced(a.q,now) and not W.Immobile(a.q,now)
end

function W.MarkFate(s,now)
    for _,a in pairs(s.pairs) do
        if W.Marked(a,now) or W.Eligible(a,now) then
            a.boost=s.fate
            if not a.first and a.due and a.due>now then a.due=now+(a.due-now)/C.Boost end
        end
    end
end
