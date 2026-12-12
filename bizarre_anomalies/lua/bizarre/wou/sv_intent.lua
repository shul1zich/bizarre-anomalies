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
    if not a.awakened then a.retired=nil end
    a.dormant=nil
    s.mark=nil
end

function W.Mark(s,a,now)
    W.Unmark(s)
    s.mark=a
    a.markUntil=now+C.MarkDuration
    a.markStart=now
    a.held=a.q:GetActiveWeapon()
    if not a.awakened then
        a.score=0; a.active=false; a.due=nil; a.reason='dormant mark'; a.dormant=true; a.stoppedAt=nil
    end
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
    if not a.awakened then return end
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
    a.stoppedAt=a.stoppedAt or CurTime()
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
        if a.defense>now or (not a.active and a.hostile+C.Conflict<=now) then
            a.defense=now+C.Defense
            a.initiator='owner'
            a.hostile=-100
            a.seen=-100
            clearEvidence(a)
            W.StopPursuit(a,'self-defense')
            a.awakened=nil; a.peak=nil; a.score=0
            W.ClearEffects(W.Victim(a.q),a.owner)
            local s=W.owners[a.owner]
            if s and s.mark==a then W.Unmark(s); W.SendState(s) end
        end
        return
    end
    if a.defense>now then return false,'self-defense' end
    local first=not a.awakened
    local marked=W.Marked(a,now)
    local previous=a.lastAttackAt or -100
    a.awakened=true; a.dormant=nil; a.initiator='pursuer'
    a.hostile=now; a.attack=now+C.Aggression; a.active=true; a.retired=nil; a.stop=nil; a.stoppedAt=nil
    a.activation=kind
    if first then
        change(a,(marked and 60 or 100)-a.score,'awakening',now)
        a.firstMarked=marked and now or nil
        a.firstUnmarked=not marked and now or nil
        a.lastAttackAt=now
        W.First(a,now)
    elseif now-previous>=0.35 and (kind=='shot' or kind=='swing' or not a.preview or now-a.preview>C.ProjectileLife) then
        change(a,100-a.score,'repeat attack',now); a.lastAttackAt=now
    end
    if kind=='shot' or kind=='shotHit' then
        if (a.nextShot or 0)<=now then a.shots=a.shots+1; a.nextShot=now+C.Burst end
    end
    if kind=='hit' or kind=='shotHit' then
        if (a.nextHit or 0)<=now then a.hits=a.hits+1; a.nextHit=now+C.Burst end
    end
    a.peak=math.max(a.peak or 0,a.score)
    return true
end

function W.StepIntent(a,x,now,dt)
    if not a.awakened then return end
    if a.defense>now then W.StopPursuit(a,'self-defense'); a.retired=true; return end
    if x.blocked then return end
    if now-(a.stoppedAt or a.hostile)>C.Memory and not a.active then
        a.awakened=nil; a.peak=nil; a.score=0; a.reason='forgotten'; return
    end
    W.ObserveWeapon(a,x.weapon,now,x.distance and x.distance<=C.Near,x.retreat or a.retired)
    if x.retreat and not x.aim and now-a.hostile>C.Lost then
        a.retired=true; W.StopPursuit(a,'retreat'); change(a,-C.Decay*dt,'retreat',now); return
    end
    local pursuing=x.visible and x.moving and (x.closing or x.focus)
    local close=x.distance and x.distance<=C.Near*2
    if a.retired and (x.aim or pursuing or (close and x.moving and x.closing)) then
        change(a,math.max(a.score,math.min(a.peak or 0,75))-a.score,'return',now)
        a.retired=nil; a.stoppedAt=nil; a.active=true; W.First(a,now)
    end
    if not a.retired and (a.attack>now or x.aim or pursuing or close) then
        a.active=true; a.stop=nil; a.stoppedAt=nil
        local rate=(x.aim and C.MarkAimRate or 0)+(pursuing and C.ApproachRate or 0)
        if x.distance and x.distance<=C.Near and armed(x.weapon) then rate=rate+C.ArmedRate end
        change(a,math.min(C.RateCap,rate)*dt,'pursuit',now)
        a.peak=math.max(a.peak or 0,a.score)
    else
        if a.active then W.StopPursuit(a,'disengaged') end
        a.retired=true; change(a,-C.Decay*dt,'disengaged',now)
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
