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
    if not a.awakened then a.retired=nil end
    a.dormant=nil
    s.mark=nil
    W.UpdateGate(a.q)
end

function W.Mark(s,a,now)
    W.Unmark(s)
    s.mark=a
    a.markUntil=now+C.MarkDuration
    W.UpdateGate(a.q)
    if not a.awakened and not a.ownerStarted then
        a.spent=nil
        a.score=0; a.active=false; a.due=nil; a.reason='dormant mark'; a.dormant=true; a.stoppedAt=nil
    end
end

-- Z-City may announce the same grant via WeaponEquip and both switch hooks,
-- before SelectWeapon / SetActiveWeapon actually succeeds. Never score a request.
function W.Equipment(p,w)
    if IsValid(w) and (W.Gun(w) or w.Heal or w.ScrappersSlot=='Medicine') then
        W.draws[p]={w=w,expires=CurTime()+C.EquipWindow}
    end
end

function W.StopPursuit(a,reason)
    a.active=false
    a.boost=nil
    a.due=nil
    a.waitBand=nil; a.physicalDue=nil; a.physicalBand=nil; a.lastDue=nil
    a.first=nil
    a.attack=0
    a.lastContact=nil
    a.stop=reason
    a.stoppedAt=a.stoppedAt or CurTime()
    local v=W.victims[a.q]
    if v and v.friendSight then
        for actor,record in pairs(v.friendSight) do if record.owner==a.owner then v.friendSight[actor]=nil end end
    end
    local testing=v and v.pending and v.pending.force
    if not testing or (reason~='disengaged' and reason~='retreat') then W.Cancel(a,reason) end
end

-- One record follows a press from StartCommand through the actual HG
-- launch callbacks and any delayed impact. Pellets share the same record.
function W.BeginInput(p,cmd)
    if not cmd.KeyDown then return end
    local w=p:GetActiveWeapon()
    if not cmd:KeyDown(IN_ATTACK) then W.presses[p]=nil
    elseif not W.presses[p] or W.presses[p].weapon~=w then W.presses[p]={weapon=w,gated=W.gates[p]}
    else W.presses[p].gated=W.gates[p] end
end

-- Retain conflict identity separately from the weight of an old pursuit.
function W.MemoryFloor(a)
    return math.min(75,a.peak or 0)*math.Clamp(1-(a.away or 0)/C.FadeTime,0,1)
end
local function resume(a,now)
    change(a,math.max(0,W.MemoryFloor(a)-a.score),'return',now)
    -- A second short retreat cannot recover an already forgotten peak.
    a.peak=a.score
    a.away=0; a.breakTime=0; a.escape=0; a.travel=0; a.escaped=nil; a.ownerClosed=nil
end

function W.Aggression(a,byOwner,kind,now,record,criticalBefore)
    local s=W.owners[a.owner]
    if not s or not W.Authorized(s) then return false,"owner lost" end
    if byOwner then
        if not a.awakened then
            a.ownerStarted=true; a.initiator='owner'; a.dormant=nil
            a.hostile=now; a.stoppedAt=now; a.defense=0
            change(a,20-a.score,'owner initiated',now)
            if s.mark==a then W.Unmark(s); W.SendState(s) end
            W.UpdateGate(a.q)
        end
        return
    end
    local hit=kind=='hit' or kind=='shotHit'
    local press=kind=='shot' and W.presses[a.q] or nil
    if not record and hit and a.action then
        local sameBurst=kind=='shotHit' and a.action.press and a.action.press==W.presses[a.q]
        if sameBurst or now-a.action.time<=(kind=='shotHit' and 0.12 or 0.8) then record=a.action end
    end
    if not record and press and a.action and a.action.press==press then record=a.action end
    if record then
        if record.hit or not hit then
            if not hit then
                a.hostile=now; a.attack=now+C.Aggression
                -- The previous round may have put the owner into critical
                -- condition. A subsequent directed automatic round is still
                -- one burst for scoring, but can now trigger LAST.
                local primary=press and IsValid(press.weapon) and press.weapon.Primary
                if primary and primary.Automatic and now>record.time and not W.LastCalamity(a,now)
                    and W.Emergency(a,now,criticalBefore) then
                    a.active=true; a.retired=nil; a.stoppedAt=nil
                    change(a,100-a.score,'LAST CALAMITY / burst',now)
                    a.peak=100
                end
            end
            return true
        end
    else
        local first=not a.awakened
        local reply=first and a.ownerStarted
        local marked=first and not reply and W.Marked(a,now) and not a.spent
        record={time=now,press=press,first=first,reply=reply,marked=marked,kind=kind}
        if a.retired and a.awakened then
            resume(a,now)
        end
        a.breakTime=0; a.escape=0; a.travel=0; a.escaped=nil; a.ownerClosed=nil
        a.action=record
        a.awakened=true; a.dormant=nil; a.initiator=a.initiator or 'pursuer'
        a.hostile=now; a.attack=now+C.Aggression; a.active=true; a.retired=nil
        a.stop=nil; a.stoppedAt=nil; a.activation=kind
        a.firstMarked=marked and now or nil
        a.firstUnmarked=first and not marked and not reply and now or nil
        if marked then a.spent=true end
        if first then
            change(a,60-a.score,reply and 'response' or 'awakening',now)
            W.First(a,now); W.UpdateGate(a.q)
            W.Cue(a.owner,'awaken'); W.Cue(a.q,'awaken')
        else change(a,C.Shot,'intent / '..kind,now) end
        if kind=='shot' or kind=='shotHit' then a.shots=a.shots+1 end
        if W.Emergency(a,now,criticalBefore) then change(a,100-a.score,'LAST CALAMITY',now) end
    end
    if hit and not record.hit and not record.blocked then
        a.impact='hit / '..record.kind
        record.hit=true; a.hits=a.hits+1
        if not record.first then change(a,C.Hit,'impact',now)
        elseif not record.reply and not record.marked then change(a,math.max(0,85-a.score),'initial impact',now) end
    end
    a.peak=math.max(a.peak or 0,a.score)
    return true
end

function W.StepIntent(a,x,now,dt)
    if not a.awakened and not a.ownerStarted then return end
    if a.defense>now then W.StopPursuit(a,'self-defense'); a.retired=true; return end
    if x.blocked then a.aim=0; a.chase=0; return end
    a.aim=x.aim and a.aim+dt or 0
    a.chase=x.moving and (x.closing or x.focus) and a.chase+dt or 0
    a.distance=x.distance
    a.visible=x.visible
    if now-(a.stoppedAt or a.hostile)>C.Memory and not a.active then
        a.awakened=nil; a.ownerStarted=nil; a.initiator=nil; a.peak=nil; a.action=nil; a.awaitReady=nil; a.recover=nil; a.window=nil; a.away=0; a.breakTime=0; a.escape=0; a.travel=0; a.escaped=nil; a.ownerClosed=nil
        a.score=0; a.reason='forgotten'; a.preview=nil; W.UpdateGate(a.q); return
    end
    if not a.awakened then return end
    local distance=x.distance or math.huge
    local old=a.zone
    if distance<=C.ZoneInner or old=='inside' and distance<C.ZoneInner+C.ZoneMargin then
        a.zone='inside'
    elseif distance>C.ZoneOuter or old=='outside' and distance>C.ZoneOuter-C.ZoneMargin then
        a.zone='outside'
    else a.zone='transition' end
    local chase=x.visible and x.moving and (x.closing or x.focus)
    local intent=x.aim or chase
    a.intent=intent or false
    if W.LastCalamity(a,now) then return end
    if x.uncertain and not intent then return end
    -- A retreat is measured against the runner's own travel as well as range.
    -- A following owner cannot keep a fleeing player cursed by matching speed.
    if not intent and x.followed and (x.outward or 0)>C.MinSpeed then
        a.escape=(a.escape or 0)+dt
        a.travel=(a.travel or 0)+math.min(440,x.outward)*dt
        if a.escape>=C.EscapeTime and a.travel>=C.ZoneInner then a.escaped=true end
    else a.escape=0; a.travel=0 end
    local leaving=not intent and (a.zone=='outside' or a.escaped)
    if a.retired then
        if x.followed and not x.moving then a.ownerClosed=true end
        local returned=distance<=C.ZoneInner and not a.escaped and (not a.ownerClosed or x.moving)
        if intent or returned or a.escaped and x.moving and x.closing then
            resume(a,now)
            a.retired=nil; a.stoppedAt=nil; a.active=true; W.First(a,now)
        end
    elseif leaving then
        a.breakTime=math.min(C.BreakTime,(a.breakTime or 0)+dt)
        if (a.breakTime>=C.BreakTime or a.escaped) and now-a.hostile>=C.BreakTime then
            a.retired=true; W.StopPursuit(a,'retreat')
        end
    else a.breakTime=0 end
    if a.retired then
        a.away=math.min(C.FadeTime,(a.away or 0)+dt)
        change(a,-C.Decay*dt,'retreat',now)
        return
    end
    a.active=true; a.stop=nil; a.stoppedAt=nil
    a.away=0
    local rate=(x.aim and C.AimRate or 0)+(chase and C.ChaseRate or 0)
    if rate>0 then change(a,rate*dt,'pursuit',now) end
    a.peak=math.max(a.peak or 0,a.score)
end

function W.Boosted(a,now)
    if not a.active or a.defense>now then return false end
    return (a.boost or 0)>now and a.score>=C.FateMin
end

function W.Eligible(a,now)
    return a.active and a.score>=C.FateMin and a.defense<=now and W.Live(a.q)
        and not W.Forced(a.q,now) and not W.Immobile(a.q,now)
end

function W.MarkFate(s,now)
    for _,a in pairs(s.pairs) do
        if W.Eligible(a,now) then
            a.boost=s.fate
            if a.physicalDue and a.physicalDue>now then a.physicalDue=now+(a.physicalDue-now)/C.Boost end
            if not a.first and a.due and a.due>now then a.due=now+(a.due-now)/C.Boost end
        end
    end
end
