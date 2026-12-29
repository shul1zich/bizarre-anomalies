local D=BZ.Dimension
local ID='BZ.Pocket'
D.members,D.actors,D.sessions,D.waking={},{},{},{}
local serial=engine.TickCount()%2147483647
for _,v in ipairs({'state','ready','input','action','sfx','pulse'}) do util.AddNetworkString('bz_pd_'..v) end
if not D.RoomAccess then include('bizarre/dimension/sv_room.lua') end
include('bizarre/dimension/sv_bodies.lua')
include('bizarre/dimension/sv_input.lua')
include('bizarre/dimension/sv_boundary.lua')
local valid=IsValid
local installed,events=false,{}
local function add(k,fn)
    events[k]=true
    hook.Add(k,ID,fn)
end
function D.Protect(fn,...)
    local ok,a,b=xpcall(fn,debug.traceback,...)
    if not ok then ErrorNoHalt('[POCKET] '..tostring(a)..'\n') end
    return ok,a,b
end
function D.Guard(s,fn,...)
    local ok,a,b=D.Protect(fn,...)
    if not ok then D.Log(s,'exception in '..s.phase..' '..tostring(a),true);D.End(s,'error'); return false,'pd.error' end
    return a,b
end
local function send(m,stage)
    if not valid(m.p) then return end
    local s=m.session
    net.Start('bz_pd_state')
    net.WriteUInt(s.id,32)
    net.WriteUInt(stage,2)
    if stage==0 then
        net.WriteVector(s.center)
        net.WriteUInt(s.size,12)
        net.WriteBool(m==s.pair[1])
        for _,q in ipairs(s.pair) do
            net.WriteUInt(q.bot:EntIndex(),16)
            net.WriteUInt(q.bot:UserID(),32)
        end
    end
    net.Send(m.p)
end
local function pulse(m,now)
    local o=m.temporary
    local out=o.otrub and true or false
    if out==m.out and now<(m.heartbeat or 0) then return end
    m.out,m.heartbeat=out,now+.8
    net.Start('bz_pd_pulse')
    net.WriteUInt(m.session.id,32)
    net.WriteBool(out)
    net.Send(m.p)
end
net.Receive('bz_pd_ready',function(_,p)
    local m=D.members[p]
    if not m or net.ReadUInt(32)~=m.session.id then return end
    if not net.ReadBool() then D.End(m.session,'camera'); return end
    m.camera=net.ReadBool() and net.ReadVector() or nil
    m.ready=CurTime()
end)

local function idle()
    if next(D.sessions) then return end
    if installed then
        installed=false
        D.DetachPhysiology()
        D.FreeBoundary()
        BZ.Damage.Release('dimension')
        for k in pairs(events) do
            if k~='Tick' then hook.Remove(k,ID) end
        end
    end
    if not next(D.waking) then hook.Remove('Tick',ID) end
end
local function dispose(s,cleanup)
    if s.disposing then return end
    s.disposing=true
    s.phase='closed'
    for _,m in ipairs(s.pair) do
        D.Protect(D.Unlink,m,cleanup)
        if s.invited then D.Protect(send,m,3) end
        D.members[m.p]=nil
    end
    for _,m in ipairs(s.pair) do
        D.Protect(D.DisposeBot,m)
        if m.bot then D.actors[m.bot]=nil end
    end
    for e in pairs(s.objects) do
        if valid(e) and not e:IsPlayer() and e.BZPocket==s.id then D.Protect(e.Remove,e) end
    end
    D.sessions[s.id]=nil
    D.last=('#%d %s / %d + %d'):format(s.id,s.reason,s.pair[1].uid,s.pair[2].uid)
    D.Log(s,'closed '..s.reason)
    idle()
end

-- Death hooks run before Z-City has assigned the corpse organism and
-- moved the inventory. Finish outside those hooks, after the return fade.
function D.End(s,why)
    if s.disposing or s.phase=='returning' then return end
    local active=s.linked
    s.phase='returning'
    s.reason=why
    if not active then D.Log(s,'aborted before link in '..tostring(s.stage or 'setup')..' '..tostring(why),true) end
    s.removeAt=CurTime()+(active and D.fade or 0)
    if active then for _,m in ipairs(s.pair) do D.Protect(send,m,2) end end
    D.Log(s,'returning '..why)
end
function D.Cleanup(why)
    for _,s in pairs(D.sessions) do
        s.reason=why
        dispose(s,why=='map')
    end
    if why=='map' or why=='reload' or why=='shutdown' or why=='round' then
        for p,w in pairs(D.waking) do
            if why=='map' and valid(p) and p:Alive() and valid(w.rag) and p.FakeRagdoll==w.rag then
                D.Protect(hg.FakeUp,p,true,true)
            end
            D.waking[p]=nil
        end
    end
    D.ResetCache()
    idle()
end
local function failure(s,key)
    D.End(s,key)
    local p=s.pair[1].p
    if valid(p) then BZ.Notify(p,key) end
    if valid(s.admin) and s.admin~=p then BZ.Console(s.admin,key) end
end
local function confirm(s,t)
    if not s.force and s.pair[1].p:GetPos():DistToSqr(s.pair[2].p:GetPos())>D.range^2 then
        return failure(s,'pd.range')
    end
    for _,m in ipairs(s.pair) do
        s.stage='confirm user '..m.uid
        local ok,reason=D.Confirm(m)
        if not ok then return failure(s,reason) end
    end
    local a,b=s.pair[1].temporary,s.pair[2].temporary
    if a==b or a.stamina==b.stamina or a.blood~=b.blood or a.stamina[1]~=b.stamina[1] then
        D.Log(s,'temporary organisms share state or have unequal blood/stamina',true)
        return failure(s,'pd.actor')
    end
    for _,m in ipairs(s.pair) do
        s.stage='link user '..m.uid
        if not D.Link(m) then return failure(s,'pd.rag') end
    end
    s.linked=true
    s.phase='entering'
    s.enterAt=t+D.fade
    for _,m in ipairs(s.pair) do send(m,1);pulse(m,t) end
    D.Log(s,'real bodies linked')
end
local function check(s,t)
    if s.phase=='returning' then
        if t>=s.removeAt then dispose(s) end
        return
    end
    if s.phase=='search' then
        local ok,reason=D.Scan(s)
        if ok==nil then return end
        if not ok then return failure(s,reason) end
        s.phase='building';s.stage='bot creation'
        D.Log(s,'room '..tostring(s.center)..' size '..s.size)
    end
    -- Player creation runs outside SWEP prediction / CUserCmd processing.
    -- Recheck actor and slot reservations before the first engine spawn.
    if s.phase=='building' then
        if game.MaxPlayers()-player.GetCount()<2 then return failure(s,'pd.slots') end
        for _,m in ipairs(s.pair) do
            local available,why=D.Available(m.p,s)
            if not available or m.p.organism~=m.real then
                D.Log(s,'user '..m.uid..' '..(why or 'organism changed'),true)
                return failure(s,'pd.busy')
            end
        end
        for i,m in ipairs(s.pair) do
            s.stage='spawn bot '..i
            if not D.MakeBot(m,i) then return failure(s,'pd.actor') end
            D.Log(s,s.stage..' ok '..tostring(m.bot))
        end
        s.phase='loadout';s.stage=s.phase;D.Log(s,'two bots created, checking physiology and bats')
        s.nextCheck=t+engine.TickInterval()*2
        return
    end
    for _,m in ipairs(s.pair) do
        local p,b=m.p,m.bot
        if not valid(p) then return D.End(s,'disconnect') end
        if not p:Alive() or not m.real.alive then return D.End(s,'real_death') end
        if not valid(b) or not b:Alive() then return D.End(s,'temporary_death') end
    end
    if s.phase=='loadout' then
        if t<s.nextCheck then return end
        for _,m in ipairs(s.pair) do
            s.stage='prepare bot for user '..m.uid
            if not D.PrepareBot(m) then return failure(s,'pd.actor') end
            D.Log(s,s.stage..' ok')
        end
        s.phase='waiting';s.stage=s.phase;D.Log(s,'waiting for both camera acknowledgements')
        s.invited=true
        s.invitedAt=t
        for _,m in ipairs(s.pair) do send(m,0) end
        return
    end
    if s.phase=='waiting' and t>s.invitedAt+8 then return failure(s,'pd.camera') end
    if t<s.nextCheck then return end
    s.nextCheck=t+.1
    for i,e in ipairs(s.panels) do
        local issue=D.PanelIssue(e)
        if issue then D.Log(s,'panel '..i..' '..issue,true);return D.End(s,'panel_'..i) end
    end
    for _,m in ipairs(s.pair) do
        local p,b=m.p,m.bot
        if b.organism~=m.temporary or not m.temporary.alive then return D.End(s,'temporary_death') end
        if hg.organism.list[b]~=m.temporary or t-m.lastTemp>2 then return D.End(s,'temporary_physiology') end
        if not D.Inside(s,BZ.Body(b):WorldSpaceCenter(),2) then return D.End(s,'escaped') end
        if not D.CheckActor(m) then return failure(s,'pd.actor') end
        if valid(b.bull) then D.Mark(s,b.bull) end
        if s.linked then
            if m.real~=p.organism or not valid(m.rag) or p.FakeRagdoll~=m.rag
                or m.rag.organism~=m.real then return D.End(s,'integrity') end
            if BZ.TimeStop.Frozen(p) then m.lastOrg=t
            elseif t-m.lastOrg>2 then return D.End(s,'physiology') end
            if t-m.ready>5 then return D.End(s,'camera') end
            pulse(m,t)
        end
    end
    if s.phase=='waiting' then
        for _,m in ipairs(s.pair) do if not m.ready or t-m.ready>2 then return end end
        confirm(s,t)
    elseif s.phase=='entering' and t>=s.enterAt then s.phase='fight';D.Log(s,'fight') end
end
local function tick()
    local t=CurTime()
    D.SearchBudget()
    for _,s in pairs(D.sessions) do D.Guard(s,check,s,t) end
    for p,w in pairs(D.waking) do D.Protect(D.CheckWake,p,w,t) end
    if not next(D.sessions) then idle() end
end
local function stop(p,reason)
    local m=D.members[p] or D.actors[p]
    if m then D.End(m.session,reason) end
end
local function died(p)
    local m=D.members[p] or D.actors[p]
    if m and m.session.phase~='building' then stop(p,m.bot==p and 'temporary_death' or 'real_death') end
end
local function attach()
    if installed then return true end
    if not BZ.Damage.Acquire('dimension',D.Barrier) then return false end
    installed=true
    D.AttachPhysiology()
    D.BindBoundary(add)
    add('StartCommand',D.Command)
    add('PlayerDeath',died)
    add('PlayerSilentDeath',died)
    add('PlayerDisconnected',function(p) stop(p,'disconnect') end)
    add('PlayerSpawn',function(p)
        if OverrideSpawn then return end
        if D.creating then D.ClaimBot(p) end
        local m=D.members[p] or D.actors[p]
        if m and m.session.phase~='building' then stop(p,'respawn') end
    end)
    add('PlayerDeathThink',function(p) if D.actors[p] then return false end end)
    add('Tick',tick)
    return true
end
local function build(s)
    if not attach() then D.Log(s,'could not acquire damage barrier',true);return false,'pd.native' end
    D.BeginSearch(s)
    return true
end
function D.Start(a,b,force,admin)
    local function reject(key,why)
        D.Log({id='start',admin=admin or a},'rejected '..key..' '..why)
        return false,key
    end
    if game.SinglePlayer() then return reject('pd.native','solo requires bz_dimension_room_test') end
    local h=hg and hg.organism
    if not h or not h.module or not h.module.metabolism or not h.module.metabolism[2] then
        return reject('pd.native','missing hg.organism.module.metabolism[2]')
    end
    if not h.list or not h.Clear then return reject('pd.native','missing organism list/Clear') end
    if not hg.CreateInv or not hg.Fake or not hg.FakeUp then return reject('pd.native','missing CreateInv/Fake/FakeUp') end
    if not player.CreateNextBot then return reject('pd.native','missing player.CreateNextBot') end
    if not weapons.GetStored(D.bat) then return reject('pd.native','missing '..D.bat) end
    if D.testRoom then return reject('pd.busy','run bz_dimension_room_remove first') end
    if a==b or OverrideSpawn then return reject('pd.busy','same player or technical spawn') end
    if BZ.Suppressed(a) then return reject('pd.busy','owner suppressed') end
    local okOwner,ownerWhy=D.Available(a)
    if not okOwner then return reject('pd.busy','owner '..ownerWhy) end
    local okTarget,targetWhy=D.Available(b)
    if not okTarget then return reject('pd.busy','target '..targetWhy) end
    if not force and a:GetPos():DistToSqr(b:GetPos())>D.range^2 then return reject('pd.range','target too far') end
    if game.MaxPlayers()-player.GetCount()<2 then return reject('pd.slots','two free bot slots required') end
    serial=(serial+1)%4294967296
    local s={id=serial,phase='search',stage='preflight',objects={},pair={},force=force,admin=admin or a}
    D.sessions[s.id]=s
    for i,p in ipairs({a,b}) do
        local m={session=s,p=p,uid=p:UserID(),real=p.organism,input={}}
        s.pair[i]=m
        D.members[p]=m
    end
    local ok,why=D.Guard(s,build,s)
    if not ok then
        s.reason=why
        dispose(s)
        return false,why
    end
    return true
end
function D.Activate(p)
    local q=D.Target(p)
    if not q then BZ.Notify(p,'pd.target');return end
    local ok,why=D.Start(p,q)
    if not ok then BZ.Notify(p,why) end
end

-- Permanent lifecycle hooks carry no polling cost.
hook.Add('PreCleanupMap',ID,function() D.Cleanup('map') end)
hook.Add('ZB_EndRound',ID,function() D.Cleanup('round') end)
hook.Add('ZB_PreRoundStart',ID,function() D.Cleanup('round') end)
hook.Add('ShutDown',ID,function() D.Cleanup('shutdown') end)
hook.Add('OnReloaded',ID,function() D.Cleanup('reload') end)
include('bizarre/dimension/sv_admin.lua')
