local W,C=BZ.WOU,BZ.WOUConfig
local function user(arg)
    local n=tonumber(arg)
    if n then
        for _,p in ipairs(player.GetAll()) do if p:UserID()==n then return p end end
    end
end
local function display(admin,line)
    line='[BZR WOU] '..line
    if IsValid(admin) then admin:PrintMessage(HUD_PRINTCONSOLE,line..'\n') else print(line) end
end
local function command(name,usage,fn)
    concommand.Add(name,function(admin,_,args)
        local function out(fmt,...) display(admin,string.format(fmt,...)) end
        if IsValid(admin) and not admin:IsAdmin() then out('Только для администратора.'); return end
        if not W.Debugging() then out('На сервере отключён bz_wou_debug.'); return end
        if not fn(args,out) then out('%s %s',name,usage) end
    end)
end
local function remaining(t,now) return math.max((t or 0)-now,0) end
local function pair(args,out,create)
    local s=W.owners[user(args[1])]
    local q=user(args[2])
    if not s or not W.Authorized(s) or not W.Live(s.p) then out('Нет живого владельца с таким UserID.'); return end
    if not W.Live(q) or q==s.p then out('Нужен другой живой игрок с корректным UserID.'); return end
    local a=create and W.Pair(s,q) or s.pairs[q]
    if not a then out('Нет активной пары.'); return end
    return a
end

command('bz_wou_status','[owner userid] [target userid]',function(args,out)
    if #args>2 then return end
    local now=CurTime()
    local owner,target=user(args[1]),user(args[2])
    if args[1] and not W.owners[owner] then out('Владелец не найден.'); return end
    if args[2] and not target then out('Игрок не найден.'); return end
    out('scheduler=%s incidents=%d environment scans=%d',tostring(timer.Exists('BZ.WOU')),#W.events,W.scans)
    out('temporary=%d/%d flights=%d/%d paths=%d/%d',W.CountFlights(),C.TempGlobal,#W.flights,C.MaxFlights,W.paths,C.MaxPaths)
    for p,s in pairs(W.owners) do
        if not owner or owner==p then
            out('owner=%d OMEN %.1f (CD %.1f) FATE %.1f (CD %.1f)',p:UserID(),remaining(s.omen,now),
                remaining(s.omenCD,now),remaining(s.fate,now),remaining(s.fateCD,now))
            local _,mine=W.CountFlights(p)
            out('defense attempts=%d success=%d CD=%.2f temporary=%d/%d',s.attempts,s.successes,
                remaining(s.defenseReady,now),mine,C.TempOwner)
            if target and not s.pairs[target] then out('Нет наблюдений для выбранной пары.') end
            for q,a in pairs(s.pairs) do
                if IsValid(q) and (not target or target==q) then
                    local v=W.victims[q] or {}
                    local w=q:GetActiveWeapon()
                    out('target=%d score=%.2f pursuit=%s reason=%s gain=%s loss=%s defense=%.1f first=%s',
                        q:UserID(),a.score,tostring(a.active),a.stop or a.reason,a.lastGain or '-',a.lastLoss or '-',
                        remaining(a.defense,now),a.initiator or '-')
                    out('marked=%s mark=%.1f distance=%.1f weapon=%s gun=%s reload=%s shots=%d hits=%d rejected=%s',
                        tostring(W.Marked(a,now)),remaining(a.markUntil,now),
                        (BZ.Body(q):WorldSpaceCenter()-BZ.Body(p):WorldSpaceCenter()):Length(),
                        IsValid(w) and w:GetClass() or '-',tostring(not not W.Gun(w)),
                        tostring(IsValid(w) and not not w.reload),a.shots,a.hits,a.rejected or '-')
                    out('aim=%.2f chase=%.2f aggression=%.1f boost=%s due=%s gap=%.1f critical=%.1f safe=%.1f',
                        a.aim,a.chase,remaining(a.attack,now),tostring(W.Boosted(a,now)),
                        a.due and string.format('%.2f',remaining(a.due,now)) or '-',
                        remaining(v.gap,now),remaining(v.critical,now),remaining(v.safe,now))
                    out('pending=%s selected=%s cancelled=%s history=%s',v.pending and v.pending.e.id or '-',
                        a.chosen or '-',a.cancel or '-',table.concat(a.history,', '))
                    out('reaction=%s source=%s path=%s refused=%s contacts=%d',a.reaction or '-',a.source or '-',
                        a.path or '-',a.pathRefusal or '-',a.contacts or 0)
                    if v.pending then out('awaiting=%s time=%.2f',v.pending.e.id,remaining(v.pending.expires,now)) end
                    for id,t in pairs(v.cool or {}) do if t>now then out('%s %.1f',id,t-now) end end
                    if a.options then out('last selection %s',table.concat(a.options,' | ')) end
                    if a.log then out('score trace %s',table.concat(a.log,' | ')) end
                end
            end
        end
    end
    for q,d in pairs(W.rejected) do
        if q and IsValid(q) and (not target or target==q or owner==q) then
            out('attacker=%d last rejected=%s',q:UserID(),d.last)
        end
    end
    return true
end)

command('bz_wou_setscore','<owner userid> <target userid> <value>',function(args,out)
    local n=tonumber(args[3])
    if #args~=3 or not n or n~=n or math.abs(n)==math.huge then return end
    local a=pair(args,out,true)
    if not a then return end
    a.score=math.Clamp(n,0,100)
    a.reason='admin'
    out('score=%.2f pursuit=%s',a.score,tostring(a.active))
    return true
end)

local descriptions={
    stumble='идёт по земле',cough='может кашлять',dizziness='нет сильной дезориентации',
    hand_spasm='целится из HG',loss_of_balance='бежит',leg_failure='в движении',
    bad_landing='в воздухе, затем приземление',wound_reopening='есть открытая рана',
    loss_of_grip='лестница или перенос предмета',blackout='критическая физиология рядом с порогом шока',
    steering_slip='водитель движущегося Glide',misfire='заряженный HG, следующая попытка выстрела',
    weapon_jam='заряженный HG, следующая попытка выстрела',weapon_failure='заряженный HG, следующая попытка выстрела',
    reload_failure='идёт штатная перезарядка HG',weapon_drop='доступный предмет в инвентаре HG',
    accidental_discharge='движение с совместимым заряженным HG без PhysBullet',
    door_slam='открытая дверь на пути',door_impact='рядом поворотная дверь',
    door_collapse='подходящая закрытая дверь карты',breaking_glass='рядом разрушаемое стекло',
    falling_object='свободная траектория падения',heavy_object_fall='свободное место для тяжёлого предмета',
    flying_disaster='свободная дуга полёта',road_accident='ровная полоса под открытым небом',
    betrayal_of_weapon='холодное оружие HG в руках',unfortunate_discharge='заряженный HG, только выпадение',
    return_to_sender='бросок HG в сторону владельца',chain_reaction='свободный путь для двух предметов',
    grenade_slip='обычный бросок HG',medicine_drop='медикамент HG в руках',
    friendly_fire='третий игрок с заряженным HG без недавнего конфликта',
    tripping_object='бег рядом с малым предметом',rolling_object='катящийся предмет на уклоне',
    explosive_accident='недавно задетый объект карты без посторонних рядом'
}
command('bz_wou_list','',function(args,out)
    if #args>0 then return end
    out('incidents=%d',#W.events)
    for _,e in ipairs(W.events) do out('%s [%d] %s',e.id,e.min,descriptions[e.id] or e.category) end
    return true
end)

local function test(force)
    return function(args,out)
        if #args~=3 and not (force and #args==4 and args[3]=='friendly_fire') then return end
        local actor=args[4] and user(args[4])
        if args[4] and not actor then out('Нет третьего участника с таким UserID.'); return true end
        local e=W.registry[args[3]]
        if not e then out('Неизвестное бедствие. См. bz_wou_list.'); return end
        local a=pair(args,out,force)
        if not a then return end
        local v=W.Victim(a.q)
        if force and e.category=='world' then v.cache=nil end
        local ok,why=W.Attempt(a,v,CurTime(),e.id,force,nil,actor)
        if not ok then
            if why=='execution refused' and e.category=='world' and a.pathRefusal then why=a.pathRefusal end
            out('%s refused / %s',e.id,tostring(why))
        elseif e.trigger then
            local action=e.trigger=='shot' and 'попытка выстрела' or 'приземление'
            if e.trigger=='grenade' then
                action=e.id=='grenade_slip' and 'бросок гранаты HG' or 'бросок гранаты HG в сторону владельца'
            elseif e.trigger=='friendly' then
                action='естественное наведение игрока '..v.pending.obj.p:UserID()..' на преследователя'
            end
            out('%s armed / ожидается %s, до %.1f с',e.id,action,v.pending.expires-CurTime())
        else out('%s executed',e.id) end
        return true
    end
end
command('bz_wou_test','<owner userid> <target userid> <incident id>',test(false))
command('bz_wou_force','<owner userid> <target userid> <incident id> [friendly_fire actor userid]',test(true))
