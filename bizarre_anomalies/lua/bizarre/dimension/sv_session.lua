local D=BZ.Dimension
local ID='BZ.Pocket'
D.members,D.actors,D.originals,D.sessions,D.waking={},{},{},{},{}
local serial=engine.TickCount()%2147483647
for _,v in ipairs({'live','ack','sfx','challenge'}) do util.AddNetworkString('bz_pd_'..v) end
if not D.RoomAccess then include('bizarre/dimension/sv_room.lua') end
include('bizarre/dimension/sv_bodies.lua')
include('bizarre/dimension/sv_gear.lua')
include('bizarre/dimension/sv_penalties.lua')
include('bizarre/dimension/sv_stakes.lua')
include('bizarre/dimension/sv_roulette.lua')
include('bizarre/dimension/sv_words.lua')
include('bizarre/dimension/sv_powers.lua')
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
local function vitals(o)
    if not o then return '-' end
    return ('alive=%s out=%s need=%s move=%s blood=%s brain=%s o2=%s'):format(
        tostring(o.alive),tostring(o.otrub),tostring(o.needotrub),tostring(o.canmove),
        tostring(o.blood),tostring(o.brain),tostring(type(o.o2)=='table' and o.o2[1] or o.o2))
end
function D.Diagnose(s,event)
    if not D.debug then return end
    D.Log(s,('phase=%s stage=%s %s %s'):format(s.phase,s.stage,event,
        s.trial.Status and s.trial.Status(s) or ''))
    for i,m in ipairs(s.pair) do
        D.Log(s,('%s uid=%s player=%s ack=%s real[%s rag=%s] temp[%s lost=%s]'):format(
            i==1 and 'initiator' or 'target',m.uid,tostring(m.p),tostring(m.ack),
            vitals(m.real),tostring(m.rag),vitals(m.temporary),tostring(m.lost)))
    end
end
local camera={[0]='build',[4]='close before transfer',[1]='wake',[2]='close on return',[3]='release to HG'}
local function send(m,stage)
    if not valid(m.p) then return end
    local s=m.session
    net.Start('bz_pd_live')
    net.WriteUInt(s.id,32)
    net.WriteUInt(stage,3)
    if stage==0 then
        net.WriteVector(s.center)
        net.WriteUInt(s.size,12)
        net.WriteUInt((s.pair[1]==m and s.pair[2] or s.pair[1]).uid,32)
        net.WriteBool(m==s.pair[2])
        net.WriteBool(s.wordwar)
    elseif stage==1 then
        for _,actor in ipairs(s.pair) do net.WriteUInt(actor.rag:EntIndex(),16) end
    elseif stage==3 then
        local restore=m.parking and m.original and m.p:Alive() and not m.wasDown and not m.wasOut
        net.WriteBool(restore==true)
        if restore then net.WriteAngle(m.original) end
    end
    net.Send(m.p)
    if D.debug then D.Log(s,('camera uid=%s %s phase=%s'):format(m.uid,camera[stage],s.phase)) end
end
net.Receive('bz_pd_ack',function(_,p)
    local m=D.members[p]
    if not m or net.ReadUInt(32)~=m.session.id then return end
    local stage=net.ReadUInt(3)
    local phase=m.session.phase
    if stage==0 and phase=='waiting' or stage==4 and (phase=='closing' or phase=='parking')
        or stage==1 and (phase=='entering' or phase=='fight') or stage==2 and phase=='returning' then
        if D.debug and m.ack~=stage then D.Log(m.session,'camera ACK uid='..m.uid..' '..camera[stage]) end
        m.ready=CurTime()
        m.ack=stage
    end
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
    if s.phase~='returning' then D.Diagnose(s,'cleanup reason='..tostring(s.reason)) end
    s.phase='closed'
    if s.trial.Finish then D.Protect(s.trial.Finish,s) end
    -- Decide both outcomes before returning either player. Native death
    -- hooks can run synchronously inside Return.
    for _,m in ipairs(s.pair) do
        if D.RealDead(m) then s.reason='real_death' end
    end
    for _,m in ipairs(s.pair) do
        if not D.Protect(D.Return,m,cleanup) then
            s.failedReturn=true
            D.Protect(D.Rescue,m,cleanup)
        elseif m.detached and (not m.restoredPowers or not m.restoredGear) then
            s.failedReturn=true
        end
        D.Protect(D.Show,m)
        if s.invited then D.Protect(send,m,3) end
        D.members[m.p]=nil
        D.actors[m.p]=nil
    end
    for e in pairs(s.objects) do
        if valid(e) and not e:IsPlayer() and e.BZPocket==s.id then D.Protect(e.Remove,e) end
    end
    D.ReleaseRoom(s)
    D.sessions[s.id]=nil
    D.last=('#%d %s / %d + %d players=%d/%s/%d created=%d'):format(
        s.id,s.reason,s.pair[1].uid,s.pair[2].uid,s.before,tostring(s.during or '-'),player.GetCount(),s.created)
    D.Log(s,'closed '..D.last)
    idle()
    -- Both original organisms, inventories and powers have been rejoined.
    -- Death here must reach the native player death pipeline.
    if s.stakes then D.Protect(D.Stakes.Settle,s) end
end
function D.End(s,why)
    if s.disposing or s.phase=='returning' then return end
    s.reason=why
    if D.debug then D.Diagnose(s,'end reason='..why) end
    if s.phase=='fight' and (why=='temporary_death' or why=='word_timeout' or why=='real_death' or why=='admin') then
        s.leaveAt=CurTime()+D.closeTime
    end
    s.phase='returning'
    if s.invited then for _,m in ipairs(s.pair) do D.Protect(send,m,2) end end
    D.Log(s,'end at '..s.stage..' '..why)
    -- Do not mutate hg.organism.list from inside its pairs loop, damage
    -- callback, or an entity removal. Aborts bypass the transition wait.
end
function D.Cleanup(why)
    for _,s in pairs(D.sessions) do
        s.reason=why
        dispose(s,why=='map')
    end
    if why=='map' or why=='reload' or why=='shutdown' or why=='round' then
        D.Reset()
        for p,w in pairs(D.waking) do
            if why=='map' and valid(p) and p:Alive() and valid(w.rag) and p.FakeRagdoll==w.rag then
                D.Protect(D.BeforeCleanup,p)
            end
            D.waking[p]=nil
        end
    end
    if why~='admin_cleanup' then D.Penalties.Reset() end
    D.ResetCache()
    idle()
end
local function failure(s,key)
    D.End(s,key)
    local p=s.pair[1].p
    if valid(p) then BZ.Notify(p,key) end
    if valid(s.admin) and s.admin~=p then BZ.Console(s.admin,key) end
end
local function confirm(s,t,closing)
    if not s.force and s.pair[1].p:GetPos():DistToSqr(s.pair[2].p:GetPos())>D.range^2 then
        return failure(s,'pd.range')
    end
    for _,m in ipairs(s.pair) do
        local ok,why=D.Available(m.p,s)
        if not ok or m.p.organism~=m.real then
            D.Log(s,'user '..m.uid..' '..(why or 'organism changed'),true)
            return failure(s,'pd.busy')
        end
        if not D.SafeSpawn(s,m.spawn) then return failure(s,'pd.spawn') end
    end
    if not closing then
        s.phase='closing';s.stage=s.phase;s.fadeAt=t
        for _,m in ipairs(s.pair) do send(m,4) end
        return
    end
    for _,m in ipairs(s.pair) do
        s.stage='park '..m.uid
        if not D.Park(m) then return failure(s,'pd.rag') end
        if s.phase=='returning' then return end
    end
    -- hg.Fake schedules COLLISION_GROUP_IN_VEHICLE for the next frame.
    -- Leave the native rag in control until that write has completed.
    s.phase='parking'
    s.exchangeAt=math.max(s.fadeAt+D.closeTime,t+math.max(.04,engine.TickInterval()*2))
end
local function check(s,t)
    if s.phase=='returning' then
        -- Never strand a player whose client stopped acknowledging.
        if s.leaveAt and t<s.leaveAt+.55 and (t<s.leaveAt or s.pair[1].ack~=2 or s.pair[2].ack~=2) then return end
        return dispose(s)
    end
    for _,m in ipairs(s.pair) do
        if not valid(m.p) then return D.End(s,'disconnect') end
        if not m.p:Alive() or not m.real.alive or D.RealDead(m) then return D.End(s,'real_death') end
    end
    if s.phase=='search' then
        local ok,reason=D.Scan(s)
        if ok==nil then return end
        if not ok then return failure(s,reason) end
        s.phase='waiting';s.stage='client handshake';s.invited=true;s.invitedAt=t
        for _,m in ipairs(s.pair) do send(m,0) end
        return
    end
    if s.warm then s.warm(s,t) end
    if s.phase=='fight' and s.trial.Tick then
        s.trial.Tick(s,t)
        if s.phase~='fight' then return end
    end
    if t<(s.nextCheck or 0) then return end
    s.nextCheck=t+.1
    for i,e in ipairs(s.panels) do
        local issue=D.PanelIssue(e)
        if issue then D.Log(s,'panel '..i..' '..issue,true);return D.End(s,'panel_'..i) end
    end
    if s.phase=='waiting' then
        if t>s.invitedAt+8 then return failure(s,'pd.camera') end
        for _,m in ipairs(s.pair) do if not m.ready or t-m.ready>2 then return end end
        return confirm(s,t)
    end
    if s.phase=='closing' and t>=s.fadeAt+D.fallAt then return confirm(s,t,true) end
    if s.phase=='closing' then return end
    if s.phase=='parking' then
        if t>s.fadeAt+3 then return failure(s,'pd.camera') end
        if t<s.exchangeAt or s.pair[1].ack~=4 or s.pair[2].ack~=4 then return end
        for _,m in ipairs(s.pair) do
            if not valid(m.rag) or m.p.FakeRagdoll~=m.rag then return failure(s,'pd.rag') end
            -- HG applies delayed pre-transfer trauma against the entity.
            -- Leave its original organism in place until the stack is spent.
            if timer.Exists('dmgstack'..m.p:EntIndex()) then return end
            if not D.SafeSpawn(s,m.spawn) then return failure(s,'pd.spawn') end
        end
        for _,m in ipairs(s.pair) do
            s.stage='exchange '..m.uid
            D.Exchange(m)
            if s.phase=='returning' then return end
        end
        local a,b=s.pair[1].temporary,s.pair[2].temporary
        if not D.Separate(a,b) or a.blood~=b.blood or a.stamina[1]~=b.stamina[1] then
            error('unequal or shared duel physiology')
        end
        if s.trial.Prepare then s.trial.Prepare(s) end
        s.during=player.GetCount()
        s.phase='entering';s.stage=s.phase;s.enterAt=t+D.holdTime+(s.trial.opening or D.openTime)
        for _,m in ipairs(s.pair) do send(m,1) end
        -- Let the existing black frame lift first. The ten-second choice
        -- begins as the table comes into focus, while the eyes are opening.
        if s.trial.stakes then s.offerAt=s.enterAt-s.trial.opening*.48 end
        D.Log(s,'native bodies linked, players '..s.before..' -> '..s.during)
        return
    end
    for _,m in ipairs(s.pair) do
        -- Reliable admission ACKs, not an FPS/PVS lease on a living player.
        -- A missing first frame still rolls both transfers back safely.
        if s.phase=='entering' and m.ack~=1 and t-m.ready>5+(s.trial.opening or 0) then
            return D.End(s,'camera')
        end
        local why=D.CheckBody(m,t)
        if why then return D.End(s,why) end
    end
    if s.offerAt and t>=s.offerAt then
        s.offerAt=nil
        D.Stakes.Open(s,t)
    end
    if s.phase=='entering' and t>=s.enterAt then
        for _,m in ipairs(s.pair) do
            if m.ack~=1 then return end
            if not s.trial.Equipped(m) then return failure(s,'pd.actor') end
        end
        s.phase=s.stakes and 'betting' or 'fight'
        s.stage=s.phase
        D.Diagnose(s,'both awake')
        if not s.stakes and s.trial.Begin then s.trial.Begin(s) end
    end
    if s.phase=='betting' or s.phase=='reveal' then
        D.Stakes.Advance(s,t)
    end
end
local function tick()
    local t=CurTime()
    D.SearchBudget()
    D.FlushChildren()
    for _,s in pairs(D.sessions) do D.Guard(s,check,s,t) end
    for p,w in pairs(D.waking) do D.Protect(D.CheckWake,p,w,t) end
    if not next(D.sessions) then idle() end
end
local function stop(p,reason)
    local m=D.members[p]
    if m then D.End(m.session,reason) end
end
local function attach()
    if installed then return true end
    if not BZ.Damage.Acquire('dimension',D.Barrier) then return false end
    installed=true
    D.AttachPhysiology()
    D.BindBoundary(add)
    -- Keep native input for real bodies. Each trial owns its temporary
    -- carrier's movement policy and never proxies input to another client.
    add('StartCommand',function(p,cmd)
        local m=D.members[p]
        if m and m.link and m.session.trial.Command then return m.session.trial.Command(m,cmd) end
        if m and (m.parking or m.session.phase=='closing') and m.session.phase~='fight' then
            cmd:ClearButtons();cmd:ClearMovement();cmd:SetImpulse(0)
        end
    end)
    add('PlayerDeath',function(p) stop(p,'real_death') end)
    add('PlayerSilentDeath',function(p) stop(p,'real_death') end)
    add('PlayerDisconnected',function(p)
        D.ForgetViewer(p)
        local m=D.members[p]
        if not m then return end
        -- The native PlayerDisconnected hook may have deregistered
        -- this Player first. In that order, never put it back in list.
        local removed=not hg.organism.list[p]
        m.session.reason='disconnect'
        D.End(m.session,'disconnect')
        dispose(m.session)
        if removed and hg.organism.list[p] then hg.organism.Remove(p) end
        D.waking[p]=nil
    end)
    add('PlayerSpawn',function(p)
        if not OverrideSpawn then stop(p,'respawn') end
    end)
    add('Tick',tick)
    return true
end
local function build(s)
    if not attach() then D.Log(s,'could not acquire damage barrier',true);return false,'pd.native' end
    D.BeginSearch(s)
    return true
end
function D.Start(a,b,force,admin,wordwar)
    local trial=wordwar and D.WordTrial or D.Trial
    local function reject(key,why)
        D.Log({id='start',admin=admin or a},'rejected '..key..' '..why)
        return false,key
    end
    if game.SinglePlayer() then return reject('pd.native','solo requires bz_dimension_room_test') end
    local h=hg and hg.organism
    if not h or not h.module or not h.module.pulse or not h.module.pulse[2] then
        return reject('pd.native','missing hg.organism.module.pulse[2]')
    end
    if not h.list or not h.Add or not h.Clear or not h.Remove then return reject('pd.native','missing organism API') end
    if not hg.RenewInv or not hg.ragdollFake or not hg.Fake or not hg.FakeUp then return reject('pd.native','missing inventory/fake API') end
    if not trial.Ready() then return reject(wordwar and 'ww.native' or 'pd.native','missing trial weapon or hands') end
    if D.testRoom then return reject('pd.busy','run bz_dimension_room_remove first') end
    if a==b or OverrideSpawn then return reject('pd.busy','same player or technical spawn') end
    if BZ.Suppressed(a) then return reject('pd.busy','owner suppressed') end
    local okOwner,ownerWhy=D.Available(a)
    if not okOwner then return reject('pd.busy','owner '..ownerWhy) end
    local okTarget,targetWhy=D.Available(b)
    if not okTarget then return reject('pd.busy','target '..targetWhy) end
    if not force and a:GetPos():DistToSqr(b:GetPos())>D.range^2 then return reject('pd.range','target too far') end
    serial=(serial+1)%4294967296
    local s={id=serial,trial=trial,wordwar=wordwar==true,phase='search',stage='preflight',objects={},private={},pair={},before=player.GetCount(),created=0,force=force,admin=admin or a}
    D.sessions[s.id]=s
    for i,p in ipairs({a,b}) do
        local m={session=s,p=p,uid=p:UserID(),real=p.organism}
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
function D.Activate(p,expected,wordwar)
    if not D.Owns(p,p:GetActiveWeapon()) or D.members[p] then return end
    local q=D.Target(p)
    -- Never silently challenge a different person if two silhouettes cross
    -- between the highlighted frame and receipt of the single click.
    if not q or expected and q:UserID()~=expected then BZ.Notify(p,'pd.target');return end
    local ok,why=D.Start(p,q,false,nil,wordwar)
    if not ok then BZ.Notify(p,why) end
end

net.Receive('bz_pd_challenge',function(_,p)
    local uid=net.ReadUInt(32)
    D.Activate(p,uid,net.ReadBool())
end)

-- Permanent lifecycle hooks carry no polling cost.
hook.Add('PreCleanupMap',ID,function() D.Cleanup('map') end)
hook.Add('ZB_EndRound',ID,function() D.Cleanup('round') end)
hook.Add('ZB_PreRoundStart',ID,function() D.Cleanup('round') end)
hook.Add('ShutDown',ID,function() D.Cleanup('shutdown') end)
hook.Add('OnReloaded',ID,function() D.Cleanup('reload') end)
include('bizarre/dimension/sv_anomaly.lua')
include('bizarre/dimension/sv_admin.lua')
