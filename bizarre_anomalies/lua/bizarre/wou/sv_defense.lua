local W,C=BZ.WOU,BZ.WOUConfig

function W.DefenseChance(a,now)
    if W.LastCalamity(a,now) then return 1 end
    if W.Window(a,now) then return 0 end
    local score=a.action and a.action.reply and a.action.time==now and 20 or a.score
    for _,row in ipairs(C.DefenseOdds) do if score>=row[1] then return row[2] end end
    return 0
end

-- Fake and canmove are also set for uninjured characters.
function W.Critical(p)
    local o=p.organism
    local blood=o.blood or 5000
    local severe=(o.shock or 0)>=math.max(40,(o.shock_turn or 10)*4*(1+4*(o.analgesia or 0))) or (o.pain or 0)>=80 or (o.brain or 0)>=0.65
    local injured=severe or blood<3600 or (o.bleed or 0)>10 or (o.pain or 0)>45
    return blood<2900 or severe or injured and (o.otrub or (o.consciousness or 1)<=0.4)
end

function W.LastCalamity(a,now)
    local s=W.owners[a.owner]
    return s and W.Authorized(s) and W.Live(a.owner) and a.active and (s.lastEnd or 0)>now and a.lastEnd==s.lastEnd
end
function W.Emergency(a,now,criticalBefore)
    if BZ.Suppressed and BZ.Suppressed(a.owner) then return false end
    local s=W.owners[a.owner]
    if not s or not W.Authorized(s) or not W.Live(a.owner) then return false end
    -- An impact that caused the critical injury cannot also be the finisher.
    if criticalBefore==nil then criticalBefore=W.Critical(a.owner) end
    if not a.owner.BZWOUUsedLast and criticalBefore then
        a.owner.BZWOUUsedLast=true
        s.lastEnd=now+C.LastDuration
    end
    if (s.lastEnd or 0)<=now then return false end
    if a.lastEnd~=s.lastEnd then
        a.lastDue=now; a.lastEnd=s.lastEnd; a.due=now+math.Rand(C.LastMin,C.LastMax); a.first=true
        a.recover=nil; a.window=nil; a.awaitReady=nil
    end
    return true
end

function W.Recover(a,now)
    if W.LastCalamity(a,now) then return end
    a.recover=now+C.ReadyTimeout; a.window=nil; a.awaitReady=nil
    local v=W.Victim(a.q)
    v.recovery=a
    W.StopSymptom(v)
end
function W.Window(a,now)
    if W.LastCalamity(a,now) then return false end
    local victim=W.victims[a.q]
    local other=victim and victim.recovery
    if other and other~=a and W.owners[other.owner] and W.Window(other,now) then return true end
    if a.recover or a.awaitReady then
        local p=a.q
        local w=p:GetActiveWeapon()
        local v=W.victims[p]
        local jam=v and v.jam
        local ready=(a.droppingUntil or 0)<=now and IsValid(w) and w:GetOwner()==p and not w.deploy and not w.reload
            and not (jam and jam.weapon==w and jam.ends>now) and not W.Immobile(p,now)
            and (w.ismelee2 and (not w.GetInAttack or not w:GetInAttack())
                and (not w.GetNextPrimaryFire or w:GetNextPrimaryFire()<=now)
                or W.Gun(w) and W.ArtificialReady(w,now))
        -- Cap the initial quiet period even when no weapon is equipped.
        -- A delayed reload still receives exactly one actual ready window.
        if ready then
            a.window=now+C.Window; a.recover=nil; a.awaitReady=nil
        elseif a.recover then
            if now<a.recover then return true end
            a.window=a.recover+C.Window; a.recover=nil; a.awaitReady=true
        end
    end
    if (a.window or 0)>now then return true end
    if other==a and not a.awaitReady then victim.recovery=nil end
    return false
end

function W.Defend(a,kind,now,token)
    if BZ.Suppressed and BZ.Suppressed(a.owner) then return false end
    if kind~='melee' or a.firstUnmarked==now or a.lastSwing==token then return end
    a.lastSwing=token
    local urgent=a.firstMarked==now or W.LastCalamity(a,now)
    if not urgent and (W.Window(a,now) or math.random()>=W.DefenseChance(a,now)) then return end
    local w=a.q:GetActiveWeapon()
    if not IsValid(w) or not w.ismelee2 then return end
    if W.Attempt(a,W.Victim(a.q),now,'weapon_drop',false,'melee',nil,nil,urgent) then
        a.action.blocked=true; a.reaction='melee / drop'
        return 'weapon_drop'
    end
    if w.SetInAttack then w:SetInAttack(false) end
    if hg.drop and not w.NoDrop and w:GetOwner()==a.q then hg.drop(a.q,w,nil,55) end
    W.Recover(a,now)
    a.action.blocked=true; a.reaction='melee / disarmed'
    return 'weapon_drop'
end
