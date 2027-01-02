return function(D,a,b,c,d,enter,recv,advance,clear,check,packets,patient,humans,timers)
    local K,W=D.WW,D.WordTrial
    local original=file
    local loads=0
    file={Read=function(path,realm)
        assert(realm=='LUA')
        loads=loads+1
        local f=assert(io.open('lua/'..path,'rb'))
        local text=f:read('*a')
        f:close()
        return text
    end}
    for i,t in ipairs({12,11,10,9,8}) do
        check(W.Seconds(i*4-4)==t and W.Seconds(i*4-1)==t)
    end
    for i,t in ipairs({15,12,10,8}) do
        check(W.Seconds(i*10+10)==t and W.Seconds(i*10+19)==t)
    end
    local function play(p,q,one,two)
        local x,y,s=enter(p,q,function(s,stage)
            if stage=='betting' then
                if one then recv('bid',p,s.id,one) end
                if two then recv('bid',q,s.id,two) end
            end
        end,true)
        check(not s.game and s.words and s.trial==W and s.words.deadline)
        check(x.p:GetActiveWeapon()==x.hands and y.p:GetActiveWeapon()==y.hands)
        check(hook.Run('PlayerCanHearPlayersVoice',p,q)==true)
        return s,s.words
    end
    local function act(s,action,w,player,seq)
        local g=s.words
        recv('entry',player or s.pair[g.owner].p,s.id,seq or g.seq,action,w)
    end
    local penalties={}
    local normal=D.Penalties.Apply
    D.Penalties.Apply=function(p,k)
        check(not D.actors[p] and not D.members[p] and not p.BZPocketLink)
        penalties[#penalties+1]={p,k}
    end
    local s,g=play(a,b,1,4)
    check(g.owner==2 and g.bonus==2 and g.extensions==2 and g.skip)
    local deadline,seq=g.deadline,g.seq
    act(s,K.extend,nil,a)
    check(g.deadline==deadline)
    recv('play',b,s.id,seq,D.RR.double)
    check(g.seq==seq and not s.game)
    advance(math.floor((deadline-CurTime())/.11))
    check(CurTime()<deadline and deadline-CurTime()<.12)
    act(s,K.extend);act(s,K.extend,nil,b,seq)
    check(g.deadline==deadline+12 and g.extensions==1)
    act(s,K.extend);act(s,K.extend)
    check(g.extensions==0 and g.deadline==deadline+24)
    -- Overlapping games share only the immutable lookup. No transfer of history.
    local other,h=play(c,d)
    check(g.lexicon==h.lexicon and loads==1 and g.lexicon.refs==2)
    check(h.owner==1 and h.bonus==0 and not h.skip and h.extensions==0)
    act(other,K.skip)
    check(h.owner==1)
    check(g.prefix=='' and h.prefix=='')
    g.prefix='а'
    local wrong=g.deadline
    act(s,K.answer,'мяч')
    local message=packets[#packets]
    check(message[1]=='bz_pd_invalid' and message.to==b and message[4]==3)
    check(g.answers==0 and g.deadline==wrong)
    act(s,K.answer,' Автомат ')
    check(g.answers==1 and g.owner==1 and g.prefix=='т' and g.deadline==CurTime()+12)
    check(g.used['автомат'] and not h.used['автомат'])
    act(other,K.answer,'автомат')
    check(h.answers==1 and h.owner==2)
    D.End(other,'admin');advance(16)
    check(g.lexicon.refs==1 and not other.words and #penalties==0)
    act(s,K.answer,'танцевать')
    check(g.owner==2 and g.prefix=='т')
    act(s,K.answer,'ТАНЦЕВАТЬ')
    check(packets[#packets][4]==2 and g.answers==2)
    g.answers=19;g.prefix='и'
    act(s,K.answer,'игра')
    check(not g.deadline and g.resume==CurTime()+K.intermission and g.prefix=='ра')
    act(s,K.answer,'работа')
    advance(23);check(not g.deadline and g.answers==20)
    advance(1);check(g.deadline==CurTime()+15 and g.owner==1)
    act(s,K.answer,'рыба');check(g.owner==1 and g.answers==20)
    act(s,K.answer,'работа')
    check(g.owner==2 and g.answers==21 and g.prefix=='та')
    advance(10)
    act(s,K.skip)
    check(g.owner==1 and not g.skip and g.prefix=='та' and g.answers==21)
    check(g.used['игра'] and g.deadline==CurTime()+15)
    act(s,K.answer,'танец')
    check(g.prefix=='ц' and g.owner==2)
    act(s,K.skip);check(g.owner==2)
    D.End(s,'admin');clear()
    check(not s.words and g.lexicon.refs==0 and #penalties==0)

    -- A live roulette table can coexist with a word table and never gets cards.
    s,g=play(a,b,2,1)
    act(s,K.extend);act(s,K.extend)
    local _,_,room=enter(c,d)
    check(room.game and not room.words and not s.game and loads==2)
    recv('entry',c,room.id,1,K.answer,'я')
    check(room.game and room.trial==D.Trial and not room.words)
    D.End(room,'admin')
    D.End(s,'disconnect')
    clear()
    check(#penalties==0)
    s,g=play(a,b)
    s.panels[3]:Remove()
    g.deadline=CurTime()
    advance(2);clear()
    check(not s.words and #penalties==0)
    -- Chain 55 real dictionary answers through the network receiver. No
    -- forced prefixes or score edits in this match, even for round two.
    s,g=play(a,b)
    local alpha=include('bizarre/locale/wordwar_letters.lua')
    for n=1,55 do
        local start=alpha.Head(g.prefix) or 'и'
        local candidate
        for word in pairs(g.lexicon.words[start]) do
            local _,prefix=alpha.Head(word)
            if not g.used[word] and (g.prefix=='' or start==g.prefix or prefix==g.prefix)
                and (not candidate or word<candidate) then candidate=word end
        end
        check(candidate and g.deadline==CurTime()+W.Seconds(n-1))
        local revision=g.seq
        act(s,K.answer,candidate)
        check(g.answers==n and g.seq==revision+1)
        if n==20 then
            check(g.resume and not g.deadline)
            advance(24)
        end
    end
    check(g.deadline==CurTime()+8)
    D.End(s,'admin');clear()
    local function drop(q)
        D.Penalties.Reset()
        hg.organism.list[q]=nil;q:Remove();table.remove(humans)
        clear()
    end
    for _,cause in ipairs({'disconnect','real_death'}) do
        local q=patient(false,'interrupt',Vector(410,0,0))
        s,g=play(q,a,5,1)
        if cause=='disconnect' then hook.Run('PlayerDisconnected',q)
        else s.pair[1].real.alive=false end
        advance(20)
        check(s.reason==cause and not s.words and #penalties==0 and a.alive)
        drop(q)
    end
    local remove=BZ.RemovePlayerAnomalies
    for stake=1,5 do
        local q=patient(false,'word loser',Vector(410,0,0))
        local o=q.organism
        local item=q:Give('weapon_bandage_sh')
        q:SetAmmo(37,8)
        local before=0
        BZ.RemovePlayerAnomalies=function(p)
            check(p==q and p:Alive() and p.organism==o and not D.members[p] and not p.BZPocketLink)
            before=before+1
        end
        local record=D.Penalties.Apply
        D.Penalties.Apply=function(p,k) record(p,k);normal(p,k) end
        s,g=play(q,a,stake,stake)
        check(g.owner==1 and not g.skip and g.extensions==0)
        g.deadline=CurTime()
        act(s,K.answer,'арбуз')
        check(g.answers==0)
        advance(1)
        check(s.phase=='returning' and s.reason=='word_timeout' and s.stakes.loser.p==q)
        advance(20)
        check(#penalties==stake and penalties[stake][1]==q and penalties[stake][2]==stake)
        check(not s.words and not s.stakes and not a.deaths and a.alive)
        if stake<=2 then
            check(timers['BZ.Pocket.Penalty.'..q:UserID()..'.'..stake] and IsValid(item))
        elseif stake==3 then check(o.blood==3500 and q.alive)
        elseif stake==4 then check(not IsValid(item) and not next(q:GetAmmo()))
        else check(before==1 and q.deaths==1 and not q.alive) end
        D.Penalties.Apply=record
        drop(q)
    end
    BZ.RemovePlayerAnomalies=remove
    D.Penalties.Apply=normal
    file=original
end
