-- A defense roll can request real incidents only. No damage hook veto.
local W,C=BZ.WOU,BZ.WOUConfig
function W.DefenseChance(a,now)
    for _,row in ipairs(C.DefenseOdds) do
        if a.score>=row[1] then
            return math.min(C.DefenseCap,row[2]+(W.Boosted(a,now) and C.FateBonus or 0))
        end
    end
end

local choices={
    melee={'betrayal_of_weapon','loss_of_balance','flying_disaster'},
    shot={'weapon_failure','weapon_jam','misfire','flying_disaster'},
    launched={'flying_disaster'},
    grenade={'return_to_sender'}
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
    if s.defenseReady>now then return refused('owner cooldown') end
    local v=W.Victim(a.q)
    local ok,why=W.Allowed(a,v,now,false,kind)
    if not ok then return refused(why) end
    if v.pending and v.pending.force then return refused('admin reservation') end
    s.attempts=s.attempts+1
    if math.random()>=W.DefenseChance(a,now) then return refused('roll') end
    if v.pending then W.Cancel(a,'immediate threat') end
    for _,id in ipairs(choices[kind]) do
        ok,why=W.Attempt(a,v,now,id,false,kind)
        if ok then
            s.defenseReady=now+C.DefenseGap
            s.successes=s.successes+1
            a.reaction=kind..' / '..id
            return id
        end
    end
    return refused(why or 'no incident')
end
