local W=BZ.WOU
local function user(arg)
    local n=tonumber(arg)
    if n then
        for _,p in ipairs(player.GetAll()) do if p:UserID()==n then return p end end
    end
end
local function permitted(p)
    return W.Debugging() and (not IsValid(p) or p:IsAdmin())
end
local function display(admin,line)
    line='[BZR WOU] '..line
    if IsValid(admin) then admin:PrintMessage(HUD_PRINTCONSOLE,line..'\n') else print(line) end
end
local function remaining(t,now) return math.max((t or 0)-now,0) end
concommand.Add('bz_wou_status',function(admin,_,args)
    if not permitted(admin) then return end
    local now=CurTime()
    local function out(fmt,...) display(admin,string.format(fmt,...)) end
    out('scheduler=%s  incidents=%d  environment scans=%d',tostring(timer.Exists('BZ.WOU')),#W.events,W.scans)
    for p,s in pairs(W.owners) do
        if not args[1] or user(args[1])==p then
            out('owner=%d OMEN %.1f (CD %.1f) FATE %.1f (CD %.1f)',p:UserID(),remaining(s.omen,now),
                remaining(s.omenCD,now),remaining(s.fate,now),remaining(s.fateCD,now))
            for q,a in pairs(s.pairs) do
                if IsValid(q) and (not args[2] or user(args[2])==q) then
                    local v=W.victims[q] or {}
                    out('target=%d score=%.2f pursuit=%s reason=%s gain=%s loss=%s defense=%.1f first=%s',
                        q:UserID(),a.score,tostring(a.active),a.stop or a.reason,a.lastGain or '-',a.lastLoss or '-',
                        remaining(a.defense,now),a.initiator or '-')
                    out('aim=%.2f chase=%.2f boost=%s due=%.2f gap=%.1f critical=%.1f safe=%.1f',
                        a.aim,a.chase,tostring(W.Boosted(a,now)),remaining(a.due,now),remaining(v.gap,now),
                        remaining(v.critical,now),remaining(v.safe,now))
                    out('pending=%s selected=%s cancelled=%s history=%s',v.pending and v.pending.e.id or '-',
                        a.chosen or '-',a.cancel or '-',table.concat(a.history,', '))
                    for id,t in pairs(v.cool or {}) do if t>now then out('%s %.1f',id,t-now) end end
                    if a.options then out('last selection %s',table.concat(a.options,' | ')) end
                    if a.log then out('score trace %s',table.concat(a.log,' | ')) end
                end
            end
        end
    end
end)
-- Override the draw only, never the consent-to-pursue, physiology or cooldown checks.
concommand.Add('bz_wou_test',function(admin,_,args)
    if not permitted(admin) then return end
    local s=W.owners[user(args[1])]
    local q=user(args[2])
    if not s or not q or not W.registry[args[3]] then
        display(admin,'bz_wou_test <owner userid> <pursuer userid> <id>')
        return
    end
    local a=s.pairs[q]
    if not a or not a.active then display(admin,'No active pursuit'); return end
    local ok,reason=W.Attempt(a,W.Victim(q),CurTime(),args[3])
    display(admin,ok and ('accepted '..args[3]) or ('refused '..(reason or 'invalid state')))
end)
