local D=BZ.Dimension
local K=D.WW
local L=include('bizarre/dimension/sv_lexicon.lua')
local seat=D.Trial
local W={locked=true,stakes=true,opening=seat.opening,spacing=seat.spacing,size=seat.size,
    Arm=seat.Arm,Command=seat.Command,Equipped=seat.Equipped,CanSelect=seat.CanSelect}
D.WordTrial=W
util.AddNetworkString('bz_pd_words')
util.AddNetworkString('bz_pd_entry')
util.AddNetworkString('bz_pd_invalid')

function W.Ready() return weapons.GetStored(D.hands) end
function W.AllowDamage() return false end
function W.Check(m)
    if not IsValid(m.hands) or IsValid(m.p.FakeRagdoll) then return 'actor_lost' end
    return seat.CheckSeat(m)
end
local function warm(s,t)
    local b=s.words.lexicon
    L.Step(b,t)
    if not b.loading then s.warm=nil end
end
function W.Prepare(s)
    s.words={lexicon=L.Acquire(),used={},spent={},answers=0,seq=0}
    if s.words.lexicon.loading then s.warm=warm end
end
function W.Finish(s)
    if not s.words then return end
    L.Release(s.words.lexicon)
    s.words,s.warm=nil,nil
end
function W.Status(s)
    local g=s.words
    if not g then return 'wordwar='..s.phase end
    return ('wordwar=%s answers=%d turn=%d remaining=%.2f lexicon=%d tables=%d'):format(
        g.resume and 'round2' or s.phase,g.answers,g.owner and s.pair[g.owner].uid or 0,
        math.max(0,(g.deadline or 0)-CurTime()),g.lexicon.total,L.Users())
end

function W.Seconds(n)
    if n<20 then return 12-math.floor(n/4) end
    if n<30 then return 15 end
    if n<40 then return 12 end
    if n<50 then return 10 end
    return 8
end
local function publish(s,event,word)
    local g=s.words
    g.seq=g.seq+1
    net.Start('bz_pd_words')
    net.WriteUInt(s.id,32)
    net.WriteUInt(g.seq,32)
    net.WriteUInt(event,3)
    net.WriteBool(g.owner==2)
    net.WriteUInt(g.bonus,2)
    net.WriteUInt(g.extensions,2)
    net.WriteBool(g.skip)
    net.WriteUInt(g.answers,16)
    net.WriteFloat(g.deadline or g.resume or 0)
    net.WriteString(g.prefix)
    if word then net.WriteString(word) end
    net.Send({s.pair[1].p,s.pair[2].p})
end
local function beginTurn(s,t,event,word)
    local g=s.words
    g.deadline=t+W.Seconds(g.answers)
    g.resume=nil
    publish(s,event,word)
end
local function open(s,t)
    local g=s.words
    g.prefix='' -- nil is still loading. An empty prefix is a free opening, even after SKIP.
    beginTurn(s,t,K.start)
end
function W.Begin(s,first,advantage)
    local g=s.words
    g.owner,g.bonus=first,advantage and first or 0
    g.extensions,g.skip=advantage and 2 or 0,advantage
    -- Even on unusually slow servers the first clock only starts once ready.
    if not g.lexicon.loading then open(s,CurTime()) end
end
local function finish(s)
    local g=s.words
    -- A broken room or a missing original rag on the expiry tick is an
    -- interruption. Do not turn it into a loss between periodic checks.
    for i,panel in ipairs(s.panels) do
        if D.PanelIssue(panel) then return D.End(s,'panel_'..i) end
    end
    for _,actor in ipairs(s.pair) do
        local why=D.CheckBody(actor,CurTime())
        if why then return D.End(s,why) end
    end
    local loser=s.pair[g.owner]
    publish(s,K.timeout)
    D.Stakes.Decide(s,loser)
    loser.lost=true
    D.End(s,'word_timeout')
end
function W.Tick(s,t)
    local g=s.words
    if not g.prefix then
        if not g.lexicon.loading then open(s,t) end
    elseif g.resume then
        if t>=g.resume then beginTurn(s,t,K.resume) end
    elseif t>=g.deadline then finish(s) end
end

local function submit(m,seq,action,raw)
    local s=m.session
    local g=s.words
    local t=CurTime()
    if s.phase~='fight' or not g or not g.deadline or t>=g.deadline
        or g.seq~=seq or m~=s.pair[g.owner] then return end
    if action==K.answer then
        local word,why=L.Accept(g,raw)
        if not word then
            net.Start('bz_pd_invalid')
            net.WriteUInt(s.id,32)
            net.WriteUInt(seq,32)
            net.WriteUInt(why,3)
            net.Send(m.p)
            return
        end
        g.prefix=L.Next(g,word)
        if not g.prefix then return D.End(s,'dictionary_exhausted') end
        g.owner=3-g.owner
        if g.answers==20 then
            g.deadline,g.resume=nil,t+K.intermission
            publish(s,K.blackout,word)
        else
            beginTurn(s,t,K.accepted,word)
        end
    elseif g.owner==g.bonus then
        if action==K.extend and g.extensions>0 then
            g.extensions=g.extensions-1
            g.deadline=g.deadline+K.extra
            publish(s,K.extended)
        elseif action==K.skip and g.skip then
            g.skip=false
            g.owner=3-g.owner
            beginTurn(s,t,K.skipped)
        end
    end
end
net.Receive('bz_pd_entry',function(len,p)
    local m=D.actors[p]
    if not m or not m.session.words or len>1400 or net.ReadUInt(32)~=m.session.id then return end
    local seq,action=net.ReadUInt(32),net.ReadUInt(2)
    D.Guard(m.session,submit,m,seq,action,action==K.answer and net.ReadString() or nil)
end)
