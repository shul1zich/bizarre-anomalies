-- Pair state is private to the server. No tick counts, networking or random
-- incident choices in the evidence accumulator.
local W,C=BZ.WOU,BZ.WOUConfig

function W.Pair(s,q)
    local a=s.pairs[q]
    if not a then
        a={owner=s.p,q=q,score=0,aim=0,chase=0,active=false,history={},cool={},
            defense=0,attack=0,seen=-100,hostile=-100,reason='neutral'}
        s.pairs[q]=a
    end
    return a
end

local function change(a,amount,why,now)
    local before=a.score
    a.score=math.min(100,math.max(0,before+amount))
    if a.score~=before then
        a.reason=why
        if amount>0 then a.lastGain=why else a.lastLoss=why end
        if W.Debugging() then
            a.log=a.log or {}
            table.insert(a.log,1,string.format('%.2f %s %.2f -> %.2f',now,why,before,a.score))
            a.log[9]=nil
        end
    end
end

function W.StopPursuit(a,reason)
    a.active=false
    a.boost=nil
    a.due=nil
    a.waitBand=nil
    a.attack=0
    a.stop=reason
    W.Cancel(a,reason)
end

local function clearEvidence(a)
    a.aim=0
    a.chase=0
    a.lastAim=nil
    a.lastMove=nil
    a.track=nil
    a.lastSpecific=nil
end

-- Keep the initiator through pauses in a fight, including a defensive reply.
function W.Aggression(a,byOwner,kind,now)
    if byOwner then
        if a.defense>now or a.hostile+C.Conflict<=now then
            a.defense=now+C.Defense
            a.initiator='owner'
            a.hostile=-100
            a.seen=-100
            clearEvidence(a)
            W.StopPursuit(a,'self-defense')
        end
        return
    end
    if a.defense>now then return end
    a.initiator='pursuer'
    a.hostile=now
    a.attack=now+C.Aggression
    a.active=true
    a.stop=nil
    -- Independent gates let a hit after a miss count once, including callbacks
    -- arriving in reverse order. A melee swing is evidence, not a gunshot.
    if (kind=='shot' or kind=='shotHit') and (a.nextShot or 0)<=now then
        a.nextShot=now+C.Burst
        change(a,C.Shot,'shot',now)
    end
    if (kind=='hit' or kind=='shotHit') and (a.nextHit or 0)<=now then
        a.nextHit=now+C.Burst
        change(a,C.Hit,'direct hit',now)
    end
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
    -- Running parallel, or following someone through one bend in a narrow
    -- corridor, is insufficient. Require personal interest as well.
    local specific=x.returned or x.matched or now-a.hostile<C.HistorySeconds
        or (a.aim>=C.AimTime and x.aim) or (x.closing and x.focus and x.intercept)
    if following and specific then a.lastSpecific=now end
    if x.retreat or not following then a.lastSpecific=nil end
    local chase=accumulate(a,'chase','lastMove',following,C.ChaseTime,now,dt)
    local aiming=x.aim and x.visible and a.aim>=C.AimTime
    local pursuing=following and a.lastSpecific and now-a.lastSpecific<C.Contact and a.chase>=C.ChaseTime
    if pursuing or aiming or (a.attack>now and not x.retreat) then
        a.active=true
        a.stop=nil
        if pursuing and chase>0 then change(a,C.ChaseRate*chase,'pursuit',now) end
        if aiming and aim>0 then change(a,C.AimRate*aim,'aim',now) end
    else
        if a.active or a.boost or a.due then W.StopPursuit(a,'disengaged') end
        change(a,-C.Decay*dt,'disengaged',now)
    end
end

function W.Boosted(a,now)
    return a.active and (a.boost or 0)>now and a.score>=C.FateMin and a.defense<=now
end

function W.MarkFate(s,now)
    for _,a in pairs(s.pairs) do
        if a.active and a.score>=C.FateMin and a.defense<=now then
            a.boost=s.fate
            if a.due and a.due>now then a.due=now+(a.due-now)/C.Boost end
        end
    end
end
