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
    local cars=0
    for _,r in ipairs(W.flights) do if r.id=='road_accident' then cars=cars+1 end end
    out('cars=%d server_timers=%d',cars,timer.Exists('BZ.WOU') and 1 or 0)
    for p,s in pairs(W.owners) do
        if not owner or owner==p then
            out('owner=%d OMEN %.1f (CD %.1f) FATE %.1f (CD %.1f)',p:UserID(),remaining(s.omen,now),
                remaining(s.omenCD,now),remaining(s.fate,now),remaining(s.fateCD,now))
            local _,mine=W.CountFlights(p)
            out('firearm decisions=%d denied=%d temporary=%d/%d',s.attempts,s.successes,mine,C.TempOwner)
            if target and not s.pairs[target] then out('Нет наблюдений для выбранной пары.') end
            for q,a in pairs(s.pairs) do
                if W.Live(p) and W.Live(q) and (not target or target==q) then
                    local v=W.victims[q] or {}
                    local w=q:GetActiveWeapon()
                    out('target=%d score=%.2f pursuit=%s reason=%s gain=%s loss=%s defense=%.1f first=%s',
                        q:UserID(),a.score,tostring(a.active),a.stop or a.reason,a.lastGain or '-',a.lastLoss or '-',
                        remaining(a.defense,now),a.initiator or '-')
                    local storm=W.LastCalamity(a,now)
                    local nextFlight=storm and a.lastDue or a.physicalDue
                    local why=a.stop or (storm and 'emergency' or a.intent and 'direct pursuit'
                        or (a.breakTime or 0)>0 and 'confirming departure' or a.active and 'proximity' or 'dormant')
                    out('passive=%s intent=%s zone=%s cause=%s break=%.1f retreat=%.1f',
                        tostring(a.awakened==true and a.active and a.score>=20),tostring(a.intent==true),
                        a.zone or 'awaiting scan',why,a.breakTime or 0,a.away or 0)
                    out('normal=%s emergency=%s LAST=%.2fs physical=%s in flight=%d',
                        a.due and 'scheduled' or 'idle',storm and 'active' or 'off',remaining(a.lastEnd,now),
                        a.active and nextFlight and string.format('%.2fs',remaining(nextFlight,now)) or '-', W.InFlight(q))
                    out('friendly_fire last refusal=%s last rejected ray=%s',a.friendReject or '-',a.friendRay or '-')
                    local d=W.DirectorContext(a,now)
                    out('director: %s / owner %s / physical x%.1f / visible=%s',d.mode,d.state,d.mult,tostring(a.visible))
                    out('away=%.1fs memoryFloor=%.1f conflictRemaining=%.1fs',a.away or 0,W.MemoryFloor(a),
                        a.active and C.Memory or remaining((a.stoppedAt or a.hostile)+C.Memory,now))
                    out('schedule=%s / ready pending=%s / shared protection=%s',
                        a.due and 'contextual draw' or 'idle',tostring(a.awaitReady==true),
                        tostring(v.recovery~=nil and v.recovery~=a))
                    out('lane=%s reason=%s weight x%.2f refused=%s chain=%d/%d',
                        a.lane or '-',a.choice or '-',a.factor or 1,a.refused or '-',a.links or 0,a.goal or 0)
                    out('awakened=%s peak=%.1f',tostring(a.awakened),a.peak or 0)
                    out('marked=%s mark=%.1f distance=%.1f weapon=%s gun=%s reload=%s shots=%d hits=%d rejected=%s',
                        tostring(W.Marked(a,now)),remaining(a.markUntil,now),
                        (BZ.Body(q):WorldSpaceCenter()-BZ.Body(p):WorldSpaceCenter()):Length(),
                        IsValid(w) and w:GetClass() or '-',tostring(not not W.Gun(w)),
                        tostring(IsValid(w) and not not w.reload),a.shots,a.hits,a.rejected or '-')
                    out('aim=%.2f chase=%.2f aggression=%.1f boost=%s due=%s gap=%.1f critical=%.1f safe=%.1f',
                        a.aim,a.chase,remaining(a.attack,now),tostring(W.Boosted(a,now)),
                        a.due and string.format('%.2f',remaining(a.due,now)) or '-',
                        remaining(v.gap,now),remaining(v.critical,now),remaining(v.safe,now))
                    out('jam=%.2f clip=%s input_blocks=%d last_command=%s',v.jam and remaining(v.jam.ends,now) or 0,IsValid(w) and w.Clip1 and tostring(w:Clip1()) or '-',a.inputBlocks or 0,tostring(a.commandBlocked))
                    out('held_blocks=%d chamber=%s reserve=%s',v.heldBlocks or 0,
                        IsValid(w) and tostring(w.drawBullet) or '-',
                        W.Gun(w) and w:GetPrimaryAmmoType()>=0 and tostring(q:GetAmmoCount(w:GetPrimaryAmmoType())) or '-')
                    out('requests=%d directed=%d engine_post=%d phys_setup=%d vetoes=%d ammo=%s',v.requests or 0,
                        a.requested or 0,v.enginePost or 0,v.physSetup or 0,v.vetoes or 0,a.ammo or '-')
                    out('trigger=%s last_remaining=%.1f projectile=%s',a.activation or '-',remaining(s.lastEnd,now),a.projectile or '-')
                    out('pending=%s selected=%s cancelled=%s history=%s',v.pending and v.pending.e.id or '-',
                        a.chosen or '-',a.cancel or '-',table.concat(a.history,', '))
                    out('reaction=%s source=%s path=%s refused=%s contacts=%d',a.reaction or '-',a.source or '-',
                        a.path or '-',a.pathRefusal or '-',a.contacts or 0)
                    if v.pending then out('awaiting=%s time=%.2f',v.pending.e.id,remaining(v.pending.expires,now)) end
                    for id,t in pairs(v.cool or {}) do if t>now then out('%s %.1f',id,t-now) end end
                    if a.options then out('last selection %s',table.concat(a.options,' | ')) end
                    out('initiator=%s mark_spent=%s last_used=%s window=%.2f recovery=%.2f door=%s',
                        a.initiator or '-',tostring(a.spent==true),tostring(a.owner.BZWOUUsedLast==true),
                        remaining(a.window,now),remaining(a.recover,now),a.doorStatus or '-')
                    local action=a.action
                    local status=a.impact or (action and (action.blocked and 'blocked' or
                        now-action.time>C.ProjectileLife and 'no confirmed hit' or 'awaiting impact') or '-')
                    out('attack=%s result=%s gate=%s friend=%s',action and action.kind or '-',status,
                        tostring(W.gates[q]==true),a.friendReason or '-')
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
    a.awakened=a.score>0; a.active=a.awakened; a.peak=a.score
    a.breakTime=0; a.escape=0; a.travel=0; a.escaped=nil; a.ownerClosed=nil; a.physicalDue=nil; a.physicalBand=nil
    a.away=0; a.due=nil; a.action=nil; a.defense=0; a.firstUnmarked=nil; a.firstMarked=nil; a.preview=nil
    a.hostile=CurTime(); a.attack=CurTime()+30; a.retired=nil; a.stop=nil
    if a.active then W.First(a,CurTime()) else W.StopPursuit(a,'admin reset') end
    a.stoppedAt=nil; a.activation='admin'; a.reason='admin'; W.UpdateGate(a.q)
    out('score=%.2f pursuit=%s',a.score,tostring(a.active))
    return true
end)

command('bz_wou_force_last','<owner userid> <target userid>',function(args,out)
    if #args~=2 then return end
    local a=pair(args,out,true)
    if not a then return end
    local now=CurTime()
    if a.owner.BZWOUUsedLast or W.LastCalamity(a,now) then
        out('LAST already used this life'); return true
    end
    if W.Forced(a.owner,now) or W.Forced(a.q,now) then out('External control'); return true end
    -- The same per-life latch, enrollment and deadline as a native finisher.
    if not W.Emergency(a,now,true) then out('LAST refused'); return true end
    a.active=true; a.awakened=true; a.dormant=nil; a.retired=nil; a.stoppedAt=nil
    a.score=100; a.peak=100; a.hostile=now; a.away=0; a.breakTime=0; a.defense=0
    a.escaped=nil; a.ownerClosed=nil; a.escape=0; a.travel=0; a.stop=nil; a.activation='admin LAST'
    W.UpdateGate(a.q)
    out('LAST CALAMITY %.1fs',remaining(a.lastEnd,now))
    return true
end)

command('bz_wou_director_stats','<owner userid> <target userid>',function(args,out)
    if #args~=2 then return end
    local a=pair(args,out,false)
    if not a then return end
    local t=W.Totals(a)
    out('DIRECTOR STATISTICS / LAST 60 SECONDS')
    out('Scheduled=%d Successful=%d Failed candidates=%d Fallback attempts=%d Successful fallbacks=%d',
        t.scheduled or 0,t.success or 0,t.failed or 0,t.fallback or 0,t.fallbackSuccess or 0)
    out('Physical launches=%d Contacts=%d Near misses=%d Existing=%d Temporary=%d Chain links=%d Protected=%.2fs',
        t.launches or 0,t.contacts or 0,t.near or 0,t.existing or 0,t.temporary or 0,t.links or 0,t.protected or 0)
    for k,n in pairs(t) do if k:sub(1,7)=='reject/' then out('%s: %d',k:sub(8),n) end end
    out('FRIENDLY FIRE rolls=%d passed=%d last=%s refusal=%s',t.rolls or 0,t.passed or 0,a.friendReason or '-',a.friendReject or a.friendRay or '-')
    return true
end)

local descriptions={
    stumble='идёт по земле',cough='может кашлять',dizziness='нет сильной дезориентации',
    hand_spasm='целится из HG',loss_of_balance='бежит',leg_failure='в движении',
    bad_landing='в воздухе, затем приземление',wound_reopening='есть открытая рана',
    loss_of_grip='лестница или перенос предмета',blackout='уже есть кровопотеря, боль или шок',
    steering_slip='водитель движущегося Glide',misfire='заряженный HG, следующая попытка выстрела',magazine_failure='заряженный магазин',empty_hope='заряженный магазин, поддерживаемый резерв',
    weapon_jam='заряженный HG, следующая попытка выстрела',
    reload_failure='идёт штатная перезарядка HG',weapon_drop='доступный предмет в инвентаре HG',
    accidental_discharge='заряженный HG, в том числе PhysBullet',
    door_slam='открытая дверь на пути или попытка открыть дверь',
    breaking_glass='рядом разрушаемое стекло',
    falling_object='свободная траектория падения',heavy_object_fall='свободное место для тяжёлого предмета',
    flying_disaster='свободная дуга полёта',road_accident='ровная полоса под открытым небом',
    unfortunate_discharge='заряженный HG, выпадение и выстрел',loose_weapon='заряженное свободное огнестрельное оружие рядом',
    return_to_sender='бросок гранаты HG',returning_weapon='бросок ent_throwable (топор/копьё)' ,chain_reaction='свободная траектория для серии предметов',
    grenade_slip='обычный бросок HG',medicine_drop='медикамент HG в руках',
    friendly_fire='третий игрок с заряженным HG без недавнего конфликта',
    tripping_object='бег рядом с малым предметом',rolling_object='физический предмет на свободной траектории',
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
        if force and v.pending then W.Cancel(v.pending.a,'admin replacement') end
        if force and (e.category=='world') then v.cache=nil end
        local ok,why=W.Attempt(a,v,CurTime(),e.id,force,nil,actor)
        if not ok then
            if why=='execution refused' and e.category=='world' and a.pathRefusal then why=a.pathRefusal end
            out('%s refused / %s',e.id,tostring(why))
        elseif e.trigger then
            local action=e.trigger=='shot' and 'попытка выстрела' or 'приземление'
            if e.trigger=='grenade' then
                action=e.id=='grenade_slip' and 'бросок гранаты HG' or 'бросок гранаты HG в сторону владельца'
            elseif e.trigger=='throwable' then action='метание оружия HG'
            elseif e.trigger=='friendly' then
                action='естественное наведение игрока '..v.pending.obj.p:UserID()..' на преследователя'
            end
            out('%s armed / ожидается %s, до %.1f с',e.id,action,v.pending.expires-CurTime())
        elseif e.physical or e.id=='unfortunate_discharge' then
            out('%s / %s',e.id,a.path or 'prepared')
        elseif e.id=='medicine_drop' or e.id=='weapon_drop' then out('%s / hg.drop requested',e.id)
        elseif e.id=='door_slam' then out('door_slam waiting / open then close') else out('%s started',e.id) end
        return true
    end
end
command('bz_wou_test','<owner userid> <target userid> <incident id>',test(false))
command('bz_wou_force','<owner userid> <target userid> <incident id> [friendly_fire actor userid]',test(true))
