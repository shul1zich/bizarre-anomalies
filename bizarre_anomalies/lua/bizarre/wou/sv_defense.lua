-- A defense roll can request real incidents only. No damage hook veto.
local W,C=BZ.WOU,BZ.WOUConfig
function W.DefenseChance(a,now)
    for _,row in ipairs(C.DefenseOdds) do
        if a.score>=row[1] then
            return math.min(C.DefenseCap,row[2]+(W.Boosted(a,now) and C.FateBonus or 0))
        end
    end
end

-- A voluntary uninjured Fake is not an unlimited emergency button.
function W.LastCalamity(a,now)
    local s=W.owners[a.owner]
    if not s or not a.active or not a.awakened or a.defense>now or a.firstUnmarked==now
        or (s.lastReady or 0)>now or not W.Live(a.owner) then return false end
    local o=a.owner.organism
    return o.otrub or o.incapacitated or o.canmove==false or (o.blood or 5000)<2700
        or (o.pain or 0)>75 or (BZ.Body(a.owner)~=a.owner and (o.pain or 0)>25)
end

local choices={
    melee={'betrayal_of_weapon','loss_of_balance','flying_disaster'},
    shot={'misfire','weapon_jam','weapon_failure','magazine_failure','empty_hope','flying_disaster'},
    launched={'flying_disaster'},
    grenade={'return_to_sender','grenade_slip'},
    throwable={'returning_weapon'}
}

function W.Defend(a,kind,now,token)
    local s=W.owners[a.owner]
    if not s then return end
    local function refused(reason)
        a.reaction=kind..' / '..reason
    end
    if a.lastKind==kind and a.lastToken==token then return refused('duplicate') end
    a.lastKind=kind; a.lastToken=token
    if a.defense>now then return refused('self-defense') end
    if a.firstUnmarked==now then return refused('first unmarked attack') end
    local emergency=W.LastCalamity(a,now)
    local urgent=a.firstMarked==now or emergency
    if s.defenseReady>now and kind~='shot' and kind~='grenade' and kind~='throwable' and not urgent then return refused('owner cooldown') end
    local v=W.Victim(a.q)
    local ok,why=W.Allowed(a,v,now,false,kind,urgent)
    if not ok then return refused(why) end
    if v.pending and v.pending.force then return refused('admin reservation') end
    s.attempts=s.attempts+1
    if not urgent and kind~='grenade' and kind~='throwable' and math.random()>=(kind=='shot' and math.max(a.score>=95 and 0.97 or 0.85,W.DefenseChance(a,now)) or W.DefenseChance(a,now)) then return refused('roll') end
    if v.pending then W.Cancel(v.pending.a,'immediate threat') end
    if W.assists[a.q] then W.Cancel(W.assists[a.q].a,'participant under attack defense') end
    local candidates=choices[kind] or {}
    if kind=='shot' and a.score>=65 and math.random()<0.12 then candidates={'magazine_failure','empty_hope','misfire','weapon_jam'} end
    for _,id in ipairs(candidates) do
        ok,why=W.Attempt(a,v,now,id,false,kind,nil,nil,urgent or kind=='shot' or kind=='grenade' or kind=='throwable')
        if ok then
            s.defenseReady=now+C.DefenseGap
            if emergency then s.lastReady=now+C.LastGap end
            s.successes=s.successes+1
            a.reaction=kind..' / '..id
            return id
        end
    end
    return refused(why or 'no incident')
end
