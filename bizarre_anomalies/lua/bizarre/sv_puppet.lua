-- PUPPET MASTER: server-owned sessions, deterministic round replay, normal target usercmds.
local P,C,G=BZ.Puppet,BZ.PuppetConfig,BZ.NeuralGames
local ID='BZ.Puppet.Active'
local sessions,byPlayer,pending={},{},{}
local serial,active=0,false
local pulsePatch
local function valid(p) return IsValid(p) and p:IsPlayer() and p:Alive() end
local function human(p) return IsValid(p) and p:IsPlayer() and not p:IsBot() end
local function send(p,n,writer,unreliable)
    if not human(p) then return end
    net.Start(n,unreliable or false); writer(); net.Send(p)
end
local function tell(p,t) if human(p) then p:ChatPrint('[PUPPET MASTER] '..t) end end
local function seed() return math.random(1,2147483646) end
for _,n in ipairs({'bz_pm_book','bz_pm_select','bz_pm_state','bz_pm_round','bz_pm_result','bz_pm_submit','bz_pm_input','bz_pm_view','bz_pm_exit','bz_pm_echo','bz_pm_engage','bz_pm_whisper','bz_pm_trial','bz_pm_board_state','bz_pm_board_move','bz_pm_reveal','bz_pm_weak','bz_pm_inventory','bz_pm_inventory_request','bz_pm_inventory_select','bz_pm_fake'}) do util.AddNetworkString(n) end
-- Private, bounded identity reveal. Independent of the actual possession/knockout lifetime.
local reveals={}; local RevealID='BZ.Puppet.Reveal'
local function revealPacket(r,stop)
    send(r.b,'bz_pm_reveal',function()
        net.WriteUInt(r.id,32); net.WriteBool(stop)
        if not stop then local body=BZ.Body(r.a); if not IsValid(body) then body=r.a end
            net.WriteEntity(body); net.WriteVector(body:WorldSpaceCenter()); net.WriteString(r.name); net.WriteFloat(r.ends)
        end
    end)
end
local function clearReveal(id)
    local r=reveals[id]; if not r then return end; revealPacket(r,true); reveals[id]=nil
    if not next(reveals) then timer.Remove(RevealID); for _,ev in ipairs({'PlayerDeath','PlayerDisconnected','PlayerSpawn','Player Spawn','PreCleanupMap'}) do hook.Remove(ev,RevealID) end end
end
local function clearFor(p)
    local ids={}; for id,r in pairs(reveals) do if not p or r.a==p or r.b==p then ids[#ids+1]=id end end
    for _,id in ipairs(ids) do clearReveal(id) end
end
local function reveal(s,duration)
    if not valid(s.a) or not valid(s.b) or not human(s.b) then return end
    local r={id=s.id,a=s.a,b=s.b,name=s.a:Nick(),ends=CurTime()+duration}; reveals[r.id]=r; revealPacket(r,false)
    if timer.Exists(RevealID) then return end
    timer.Create(RevealID,0.5,0,function()
        local ids={}; for id,v in pairs(reveals) do if CurTime()>=v.ends or not valid(v.a) or not valid(v.b) then ids[#ids+1]=id else revealPacket(v,false) end end
        for _,id in ipairs(ids) do clearReveal(id) end
    end)
    hook.Add('PlayerDeath',RevealID,clearFor); hook.Add('PlayerDisconnected',RevealID,clearFor)
    hook.Add('PlayerSpawn',RevealID,function(p) if not OverrideSpawn then clearFor(p) end end)
    hook.Add('Player Spawn',RevealID,function(p) if not OverrideSpawn then clearFor(p) end end)
    hook.Add('PreCleanupMap',RevealID,function() clearFor() end)
end
function P.IsBusy(p) local s=byPlayer[p]; return s~=nil and (s.phase~=3 or s.a==p) end
function P.IsControlling(p) local s=byPlayer[p]; return s and s.a==p and s.phase~=3 or false end
local function observing(s) return s.phase==5 or s.phase==6 end
local function fighting(s) return s.phase==1 or s.phase==2 end
local function locked(p)
    local s=byPlayer[p]; return s and s.a==p
end
local function dominated(p)
    local s=byPlayer[p]; return s and s.b==p and (s.phase==2 or s.phase==1) and s or nil
end
local function protected(p)
    return BZ.Mandom and BZ.Mandom.IsProtected and (BZ.Mandom.IsProtected(p) or BZ.Mandom.IsProtected(BZ.Body(p)))
end
local function eligible(p)
    return valid(p) and type(p.organism)=='table' and p.organism.owner==p and not p.organism.otrub and not p:InVehicle()
        and not p:IsFrozen() and p:GetViewEntity()==p and not p:GetNWBool('BZ.Hidden',false) and not protected(p) and not (BZ.HipBusy and BZ.HipBusy(p))
        and BZ.Body(p)==p and p:GetMoveType()==MOVETYPE_WALK
end
function P.Authorized(p,w) return IsValid(p) and IsValid(w) and (p:IsAdmin() or w.BZPuppetAuthorized==p or pending[p]==true) end
local function restorePulse()
    if pulsePatch then
        local t=pulsePatch.table
        if t[2]==pulsePatch.wrapper then t[2]=pulsePatch.original end
        pulsePatch=nil
    end
end
local function updatePulse()
    local need=false; for _,s in pairs(sessions) do if s.phase==3 then need=true; break end end
    if not need then restorePulse(); return end
    local t=hg and hg.organism and hg.organism.module and hg.organism.module.pulse
    if not t or not isfunction(t[2]) then return end
    if pulsePatch then return end -- never wrap an unknown hot-reload chain recursively
    local original=t[2]
    local wrapper=function(owner,org,...)
        local result=original(owner,org,...)
        local s=byPlayer[owner]
        if s and s.a==owner and s.phase==3 and CurTime()<s.untilTime then s.forcedOtrub=not org.needotrub; org.needotrub=true; org.needfake=true end
        return result
    end
    pulsePatch={table=t,original=original,wrapper=wrapper}; t[2]=wrapper
end
-- MANDOM restores real wounds, not this anomaly's synthetic 30s stun.
function P.NormalizeOrganismSnapshot(p,out)
    local s=byPlayer[p]; if not s or s.a~=p or s.phase~=3 then return end
    if out.stun==s.stunSet then out.stun=s.oldStun end
    if s.forcedOtrub then out.otrub=false; out.needotrub=false; out.uncon_timer=0 end
end
local function pose(s)
    local rag=s.rag; local center=IsValid(rag) and rag:WorldSpaceCenter() or s.a:GetPos()
    local result={}
    if IsValid(rag) then
        for i=0,math.min(31,rag:GetPhysicsObjectCount()-1) do
            local ph=rag:GetPhysicsObjectNum(i)
            if IsValid(ph) then result[#result+1]={i=i,pos=ph:GetPos()-center,ang=ph:GetAngles()} end
        end
    end
    return result
end
local function state(s,p,mode,reason)
    local ghost=mode==1 or mode==2 or mode==4 -- victim-only pose; mode 4 is post-defeat echo
    local role=p==s.a and 1 or 2
    local bones=ghost and role==2 and pose(s) or {}
    send(p,'bz_pm_state',function()
        net.WriteUInt(s.id,32); net.WriteUInt(mode,3); net.WriteUInt(role,2)
        net.WriteEntity(IsValid(s.a) and s.a or NULL); net.WriteEntity(IsValid(s.b) and s.b or NULL)
        net.WriteEntity(IsValid(s.rag) and s.rag or NULL); net.WriteFloat(s.untilTime or 0); net.WriteUInt(s.control or 50,7)
        net.WriteAngle(s.angle or Angle(0,0,0)); net.WriteString(reason or '')
        net.WriteString(s.model or ''); net.WriteUInt(s.skin or 0,8); local groups=s.groups or {}; net.WriteUInt(#groups,6)
        for _,g in ipairs(groups) do net.WriteUInt(g.i,5); net.WriteUInt(g.value,8) end
        net.WriteUInt(#bones,6)
        for _,b in ipairs(bones) do net.WriteUInt(b.i,5); net.WriteVector(b.pos); net.WriteAngle(b.ang) end
    end)
end
local function restoreView(s)
    if IsValid(s.a) and (s.a:GetViewEntity()==s.b or not IsValid(s.a:GetViewEntity())) then s.a:SetViewEntity(IsValid(s.oldView) and s.oldView or s.a) end
end
local hooks={}
local function add(ev,fn) hooks[ev]=true; hook.Add(ev,ID,fn) end
local function stopIdle()
    if next(sessions) then return end
    timer.Remove(ID); for ev in pairs(hooks) do hook.Remove(ev,ID) end; hooks={}; active=false; restorePulse()
end
local function finish(s,reason,skipUp)
    if not s or s.done then return end
    if s.phase==2 and not skipUp and valid(s.a) and valid(s.b) and reason~='СБРОС АНОМАЛИИ' and reason~='СВЯЗЬ ПРЕРВАНА' then reveal(s,10) end
    if s.phase==3 and reason=='СОЗНАНИЕ ВОССТАНОВЛЕНО' and valid(s.a) then send(s.a,'bz_pm_weak',function() net.WriteUInt(s.lostBlood or 0,11) end) end
    s.done=true; sessions[s.id]=nil; if byPlayer[s.a]==s then byPlayer[s.a]=nil end; if byPlayer[s.b]==s then byPlayer[s.b]=nil end; restoreView(s)
    for _,p in ipairs({s.a,s.b}) do
        if IsValid(p) and (p~=s.b or not s.defenderDetached) then p:SetNWBool('BZ.Puppet.Busy',false); if p==s.a or not observing(s) then state(s,p,0,reason) end end
    end
    if IsValid(s.a) then
        local org=s.a.organism
        if org and s.stunSet and org==s.stunOrg and org.stun==s.stunSet then org.stun=s.oldStun end
        -- Do not force a medically injured character to stand; native checks decide.
        if not skipUp and valid(s.a) and IsValid(s.a.FakeRagdoll) and hg and isfunction(hg.FakeUp) and not protected(s.a) then
            local a=s.a
            timer.Simple(0.25,function()
                if valid(a) and not byPlayer[a] and not protected(a) and IsValid(a.FakeRagdoll) then
                    local ok,err=pcall(hg.FakeUp,a,false,false)
                    if not ok then ErrorNoHalt('[BZR Puppet] FakeUp: '..tostring(err)..'\n') end
                end
            end)
        end
    end
    updatePulse(); stopIdle()
end
local function detachDefender(s,reason)
    if s.defenderDetached then return end; s.defenderDetached=true
    if byPlayer[s.b]==s then byPlayer[s.b]=nil end
    if IsValid(s.b) then s.b:SetNWBool('BZ.Puppet.Busy',false); state(s,s.b,0,reason) end
end
function P.CancelPlayer(p,why,skipUp)
    local s=byPlayer[p]; if not s then return end
    if s.phase==3 and p==s.b then detachDefender(s,why or 'ЭХО ИСЧЕЗЛО') else finish(s,why or 'СВЯЗЬ ПРЕРВАНА',skipUp) end
end
local function result(s,pa,pb,winner)
    for _,p in ipairs({s.a,s.b}) do send(p,'bz_pm_result',function()
        net.WriteUInt(s.id,32); net.WriteUInt(s.round,4); net.WriteUInt(pa,7); net.WriteUInt(pb,7)
        net.WriteUInt(s.control,7); net.WriteUInt(winner or 0,2); net.WriteFloat(s.pauseUntil)
    end) end
end
-- Only public cells and this recipient's own mine travel over the network.
local function boardSend(s)
    local m=s.board
    for role,p in ipairs({s.a,s.b}) do send(p,'bz_pm_board_state',function()
        net.WriteUInt(s.id,32); net.WriteUInt(s.round,4); net.WriteUInt(m.serial,6); net.WriteUInt(m.turn,2); net.WriteFloat(m.deadline)
        net.WriteBool(m.done or false); net.WriteUInt(m.loser or 0,2); net.WriteBool(m.placing); net.WriteBool(m.collision or false)
        net.WriteUInt(m.mines[role] or 0,5); net.WriteUInt(m.last or 0,6); net.WriteUInt(m.moves,5)
        for i=1,G.BoardCount(m.kind) do net.WriteUInt(m.cells[i] or 0,2) end
    end) end
end
local function boardEnd(s)
    local m=s.board; if m.resultAt then return end
    local a,b=G.BoardFinish(m,m.loser); m.deadline=CurTime(); m.resultAt=CurTime()+1.1
    s.results[s.a]=a; s.results[s.b]=b; boardSend(s)
end
local function boardMove(s,role,i,now)
    local m=s.board
    if not G.BoardMove(m,role,i,now) then return end
    m.botAt=now+0.65+math.Rand(0,0.35)
    if m.done then boardEnd(s) else boardSend(s) end
end
local function boardTick(s,now)
    local m=s.board; if m.done or now<s.start then return end
    if now>=s.ends then boardEnd(s); return end
    for role,p in ipairs({s.a,s.b}) do
        if (m.placing and not m.mines[role] or not m.placing and m.turn==role) and (now>=m.deadline or p:IsBot() and now>=(m.botAt or s.start+0.75)) then
            local choices=G.BoardChoices(m,role)
            if #choices>0 then boardMove(s,role,choices[math.random(1,#choices)],now) else boardEnd(s) end
            return
        end
    end
end
local function newRound(s,startAt)
    s.round=s.round+1
    if not s.bag or #s.bag==0 then s.bag=G.Bag(seed(),s.lastGame) end
    local kind=table.remove(s.bag,1); s.lastGame=kind
    s.seed=seed(); s.spec=G.Spec(kind,s.seed,s.round); s.start=startAt or CurTime()+C.Lead; s.ends=s.start+s.spec.steps/G.Hz; s.deadline=s.ends+C.Grace; s.results={}; s.details={}; s.trialAt={}; s.board=nil
    if G.IsBoard(kind) then s.board=G.BoardNew(kind,math.random(1,2),s.start) end
    for _,p in ipairs({s.a,s.b}) do
        if p:IsBot() then
            if G.IsBoard(kind) then -- bot takes real turns
            elseif kind<=2 then s.results[p],s.details[p]=G.Replay(s.spec,G.BotEdges(s.spec,seed(),C.BotSkill))
            else s.results[p],s.details[p]=G.BotTrial(s.spec,seed(),C.BotSkill) end
        else send(p,'bz_pm_round',function()
            net.WriteUInt(s.id,32); net.WriteUInt(s.round,4); net.WriteUInt(kind,4); net.WriteUInt(s.seed,31); net.WriteFloat(s.start); net.WriteUInt(s.control,7)
        end) end
    end
    if G.IsBoard(kind) then boardSend(s) end
end
-- Observation never writes target commands or starts a round. Only the owner may engage.
local function engage(s)
    if not s or s.phase~=6 or CurTime()<(s.arrivedAt or 0) then return false end
    s.phase=1; s.control=50; s.round=0; s.untilTime=CurTime()+C.MaxDuel
    s.angle=s.b:EyeAngles(); s.input=nil; s.yaw=0; s.pitch=0; s.selectSlot=nil
    s.echoAt=CurTime()+0.3; s.chaos=nil
    state(s,s.a,1,'ВТОРЖЕНИЕ НАЧАТО'); state(s,s.b,1,'ЧУЖОЕ СОЗНАНИЕ ОБНАРУЖЕНО'); newRound(s)
    return true
end
local function quietExit(s)
    if s.phase==6 and valid(s.b) then
        send(s.b,'bz_pm_whisper',function() net.WriteUInt(math.random(1,4),3) end)
    end
    finish(s,'СВЯЗЬ РАЗОРВАНА')
end
local function conclude(s,winner)
    if winner==1 then
        s.phase=2; s.control=100; s.untilTime=CurTime()+C.Possession; s.spec=nil
        state(s,s.a,2,'СОЗНАНИЕ ЗАХВАЧЕНО'); state(s,s.b,2,'КОНТРОЛЬ ПОТЕРЯН')
    else
        s.phase=3; s.control=0; s.untilTime=CurTime()+C.Knockout; s.spec=nil; restoreView(s)
        local org=s.a.organism
        if org then
            if type(org.blood)=='number' and not s.bloodPaid then s.bloodPaid=true; local old=org.blood; org.blood=math.max(0,old-1500); s.lostBlood=math.floor(old-org.blood+0.5); end
            s.stunOrg=org; s.oldStun=org.stun or 0; s.stunSet=math.max(s.oldStun,s.untilTime); org.stun=s.stunSet; s.a.fullsend=true end
        updatePulse(); state(s,s.a,3,'ВТОРЖЕНИЕ ОТРАЖЕНО'); state(s,s.b,4,'ВТОРЖЕНИЕ ОТРАЖЕНО'); reveal(s,60)
    end
end
local function closeRound(s)
    local pa,pb=s.results[s.a] or 0,s.results[s.b] or 0
    pa,pb=G.Compare(s.spec,pa,pb,s.details[s.a],s.details[s.b])
    local winner; s.control,winner=G.Control(s.control,pa,pb,s.round,s.spec.kind)
    s.pauseUntil=CurTime()+(winner and C.FinalPause or C.Intermission)
    result(s,pa,pb,winner)
    if winner then s.finalWinner=winner; s.finalAt=s.pauseUntil; s.spec=nil else newRound(s,s.pauseUntil) end
end
local function integrity(s)
    if not valid(s.a) or not IsValid(s.rag) or BZ.Body(s.a)~=s.rag or s.a:GetNWBool('BZ.Hidden',false) or protected(s.a) then return false end
    if s.phase==3 then
        if not s.defenderDetached and (not valid(s.b) or protected(s.b)) then detachDefender(s,'ЭХО ИСЧЕЗЛО') end
        return true
    end
    if not valid(s.b) or s.b:GetNWBool('BZ.Hidden',false) or protected(s.b) then return false end
    if s.phase~=3 then
        if (s.phase~=5 and s.a:GetViewEntity()~=s.b) or s.b:InVehicle() or s.a:InVehicle() then return false end
        if type(s.b.organism)~='table' or s.b.organism.otrub or (s.b:GetMoveType()==MOVETYPE_NOCLIP and BZ.Body(s.b)==s.b) then return false end
        -- Injured target ragdolls remain controllable through the native fake controls.
    end
    return true
end
local function update()
    local now=CurTime(); local list={}; for _,s in pairs(sessions) do list[#list+1]=s end
    for _,s in ipairs(list) do
        if not s.done then
            if not integrity(s) then finish(s,'СВЯЗЬ ПРЕРВАНА',protected(s.a) or protected(s.b))
            else
                -- Native CanControlFake early-exits before synchronizing the hidden player.
                if s.a:GetPos():DistToSqr(s.rag:GetPos())>64 then s.a:SetPos(s.rag:GetPos()) end
                if s.phase==5 then
                    if now>=s.untilTime then
                        s.phase=6; s.arrivedAt=now+C.ArrivalTime; s.untilTime=s.arrivedAt+C.ObserveTime
                        s.angle=s.b:EyeAngles(); s.a:SetViewEntity(s.b); state(s,s.a,6,'ТИХОЕ НАБЛЮДЕНИЕ')
                    end
                elseif s.phase==6 then
                    s.angle=s.b:EyeAngles()
                    if now>=s.untilTime then quietExit(s) elseif s.a:IsBot() and now>=s.arrivedAt then engage(s) end
                elseif s.phase==1 then
                    if s.finalWinner then
                        if now>=s.finalAt then conclude(s,s.finalWinner) end
                    elseif now>=s.untilTime then
                        s.finalWinner=s.control>50 and 1 or 2; s.finalAt=now+C.FinalPause; s.pauseUntil=s.finalAt; s.untilTime=s.finalAt+1; s.spec=nil
                        result(s,s.results[s.a] or 0,s.results[s.b] or 0,s.finalWinner)
                    else
                        if G.IsBoard(s.spec.kind) then boardTick(s,now) end
                        local both=s.results[s.a]~=nil and s.results[s.b]~=nil
                        local a,b=s.details[s.a],s.details[s.b]
                        local early=s.spec.kind>2 and both and a and b and a.finish and b.finish and now>=s.start+math.max(a.finish,b.finish)/G.Hz+0.65
                        if G.IsBoard(s.spec.kind) then if s.board.done and s.board.resultAt and now>=s.board.resultAt then closeRound(s) end
                        elseif early or now>=s.ends and (both or now>=s.deadline) then closeRound(s) end
                    end
                elseif now>=s.untilTime then finish(s,s.phase==3 and 'СОЗНАНИЕ ВОССТАНОВЛЕНО' or 'ВРЕМЯ ЗАХВАТА ИСТЕКЛО') end
                if not s.done and not s.defenderDetached and not observing(s) and s.echoAt and now>=s.echoAt then
                    s.echoAt=nil; local bones=pose(s)
                    send(s.b,'bz_pm_echo',function() net.WriteUInt(s.id,32); net.WriteUInt(#bones,6); for _,b in ipairs(bones) do net.WriteUInt(b.i,5); net.WriteVector(b.pos); net.WriteAngle(b.ang) end end)
                end
                if not s.done and s.phase~=3 and s.phase~=5 and now>=(s.nextView or 0) then
                    s.nextView=now+C.ViewRate
                    local body=BZ.Body(s.b); local ang=s.angle; local pos=s.b:EyePos()
                    if body~=s.b and IsValid(body) then local att=body:LookupAttachment('eyes'); local v=att and att>0 and body:GetAttachment(att); if v then pos=v.Pos else pos=body:WorldSpaceCenter() end end
                    for _,p in ipairs(observing(s) and {s.a} or {s.a,s.b}) do send(p,'bz_pm_view',function()
                        net.WriteUInt(s.id,32); net.WriteAngle(ang); net.WriteVector(pos); net.WriteEntity(s.b:GetActiveWeapon()); net.WriteBool(body~=s.b); net.WriteBool(s.phase==1 and s.chaos and s.chaos.snap==true or false)
                    end,true) end
                end
            end
        end
    end
end
local function selectRemote(s,slot)
    if not slot or slot==0 or CurTime()<(s.nextSelect or 0) or s.phase~=2 then return end
    s.nextSelect=CurTime()+0.22
    if slot==-3 then
        local w=s.b:GetActiveWeapon(); if IsValid(w) and not w.NoDrop and w:GetClass()~='weapon_hands_sh' then
            if hg and isfunction(hg.drop) then hg.drop(s.b,w) else s.b:DropWeapon(w) end
        end; return
    end
    local ws={}; for _,w in ipairs(s.b:GetWeapons()) do if IsValid(w) and w:GetClass()~=C.Class then ws[#ws+1]=w end end
    table.sort(ws,function(a,b) if a:GetSlot()==b:GetSlot() then if a:GetSlotPos()==b:GetSlotPos() then return a:EntIndex()<b:EntIndex() end; return a:GetSlotPos()<b:GetSlotPos() end; return a:GetSlot()<b:GetSlot() end)
    local current=s.b:GetActiveWeapon(); local pick
    if slot==-1 or slot==-2 then
        local idx=0; for i,w in ipairs(ws) do if w==current then idx=i end end
        if #ws>0 then pick=ws[((idx-1+(slot==-1 and 1 or -1))%#ws)+1] end
    else
        local group={}; local idx=0
        for _,w in ipairs(ws) do if w:GetSlot()==slot-1 then group[#group+1]=w; if w==current then idx=#group end end end
        if #group>0 then pick=group[idx%#group+1] end
    end
    if IsValid(pick) and pick~=current then s.selecting=true; s.b:SelectWeapon(pick:GetClass()); s.selecting=nil end
end
local function cmdCapture(cmd)
    return {f=math.Clamp(cmd:GetForwardMove(),-10000,10000),side=math.Clamp(cmd:GetSideMove(),-10000,10000),up=math.Clamp(cmd:GetUpMove(),-10000,10000),buttons=bit.band(cmd:GetButtons(),P.AllMask),at=CurTime()}
end
local function command(p,cmd)
    local s=byPlayer[p]; if not s then return end
    if s.a==p then
        if p:IsBot() and s.phase==2 then
            s.input=cmdCapture(cmd); s.yaw=math.Clamp((s.yaw or 0)-cmd:GetMouseX()/50,-90,90); s.pitch=math.Clamp((s.pitch or 0)+cmd:GetMouseY()/50,-90,90)
        end
        cmd:ClearButtons(); cmd:ClearMovement(); cmd:SetImpulse(0); return
    end
    if not fighting(s) then return end
    if protected(p) or not valid(s.a) or not valid(s.b) then return end
    if s.phase==1 then
        -- Continuous, bounded head motion; the full-loss countdown is the only frantic stage.
        local now=CurTime(); local power=math.Clamp(s.control/100,0,1)
        local q=s.chaos
        if not q then q={at=now,base=Angle(s.angle.p,s.angle.y,0),phase=0,power=0,violent=0,yaw=0,pitch=0}; s.chaos=q end
        local dt=math.Clamp(now-q.at,0,0.05); q.at=now
        local final=s.finalWinner==1 and s.finalAt and now<s.finalAt
        q.snap=final==true
        q.power=q.power+(power-q.power)*(1-math.exp(-dt*3))
        q.violent=q.violent+((final and 1 or 0)-q.violent)*(1-math.exp(-dt*5))
        local v=q.violent; local pwr=q.power
        q.phase=q.phase+dt*(2.1+1.9*pwr+5*v)
        local ph=q.phase; local amp=3+37*pwr^1.5+55*v
        local yaw=amp*(0.78*math.sin(ph)+0.22*math.sin(ph*1.63+0.7))
        local pitch=(3+15*pwr+38*v)*(0.72*math.sin(ph*0.83+0.5)+0.28*math.sin(ph*1.38))
        -- Limit per-second angular change even if the server misses a command.
        local rate=(75+110*pwr+480*v)*dt
        q.yaw=q.yaw+math.Clamp(yaw-q.yaw,-rate,rate); q.pitch=q.pitch+math.Clamp(pitch-q.pitch,-rate,rate)
        if final then
            -- Discontinuous orientation cuts are deliberately restricted to the successful handover.
            if now>=(q.cutAt or 0) then
                q.cutAt=now+math.Rand(0.075,0.17)
                q.cutYaw=(q.cutYaw or q.base.y)+(math.random(0,1)==0 and -1 or 1)*math.Rand(105,178)
                q.cutPitch=math.Rand(-76,76)
            end
            s.angle=Angle(math.Clamp(q.cutPitch+math.sin(now*31)*11,-87,87),(q.cutYaw+math.sin(now*38)*18+180)%360-180,0)
        else
            q.cutAt=nil; q.cutYaw=nil; q.cutPitch=nil
            s.angle=Angle(math.Clamp(q.base.p+q.pitch,-72,72),(q.base.y+q.yaw+180)%360-180,0)
        end
        cmd:ClearMovement(); cmd:ClearButtons(); cmd:SetImpulse(0)
        if BZ.Body(p)==p and power>=0.25 then
            local motion=final and 350 or 45*pwr
            cmd:SetForwardMove(math.sin(ph*0.65)*motion); cmd:SetSideMove(math.sin(ph*0.92+1)*motion)
            if final and now>=(q.jumpAt or 0) then cmd:AddKey(IN_JUMP); q.jumpAt=now+math.Rand(0.25,0.45) end
        end
        -- Keep the old occasional involuntary firing, without camera cuts or forced falls.
        if power>=0.5 and now>=(q.shotAt or 0) then
            q.shotAt=now+math.Rand(0.9,1.8); local w=p:GetActiveWeapon()
            if math.random()<0.42*power and IsValid(w) and (w.Base=='weapon_base' or w:IsScripted()) and w:Clip1()>0 then cmd:AddKey(IN_ATTACK) end
        end
        cmd:SetViewAngles(s.angle); if BZ.Body(p)~=p then p:SetEyeAngles(s.angle) end
        return
    end
    local power=1
    local v=cmdCapture(cmd); local a=s.input
    if not a or CurTime()-a.at>C.InputTimeout then a={f=0,side=0,up=0,buttons=0}; s.yaw=0; s.pitch=0 end
    local f=v.f*(1-power)+a.f*power; local side=v.side*(1-power)+a.side*power; local up=v.up*(1-power)+a.up*power
    local motion=bit.band(power>0.5 and a.buttons or v.buttons,P.MoveMask)
    motion=bit.band(motion,bit.bnot(bit.bor(IN_FORWARD,IN_BACK,IN_MOVELEFT,IN_MOVERIGHT)))
    if f>1 then motion=bit.bor(motion,IN_FORWARD) elseif f< -1 then motion=bit.bor(motion,IN_BACK) end
    if side>1 then motion=bit.bor(motion,IN_MOVERIGHT) elseif side< -1 then motion=bit.bor(motion,IN_MOVELEFT) end
    local buttons=bit.bor(motion,bit.band(power>=0.75 and a.buttons or v.buttons,P.ActionMask))
    
    local yaw=math.Clamp(s.yaw or 0,-45,45); local pitch=math.Clamp(s.pitch or 0,-45,45)
    -- Consume mouse deltas smoothly over the following commands, never accumulate without bounds.
    local fraction=math.min(1,engine.TickInterval()/C.InputRate)
    s.yaw=(s.yaw or 0)-yaw*fraction; s.pitch=(s.pitch or 0)-pitch*fraction
    local dy=math.Clamp(-cmd:GetMouseX()/50,-45,45)*(1-power)+yaw*fraction*power
    local dp=math.Clamp(cmd:GetMouseY()/50,-45,45)*(1-power)+pitch*fraction*power
    s.angle=Angle(math.Clamp(s.angle.p+dp,-89,89),(s.angle.y+dy+180)%360-180,0)
    cmd:SetViewAngles(s.angle); cmd:SetForwardMove(f); cmd:SetSideMove(side); cmd:SetUpMove(up); cmd:SetButtons(buttons)
    if power>=0.75 then cmd:SetImpulse(0) end
    if s.selectSlot then local slot=s.selectSlot; s.selectSlot=nil; selectRemote(s,slot) end
    -- Keep native ragdoll aiming and server weapon traces on the resolved view.
    if BZ.Body(p)~=p then p:SetEyeAngles(s.angle) end
end
local function startHooks()
    if active then return end; active=true
    add('StartCommand',command)
    add('SetupMove',function(p,mv) if locked(p) then mv:SetForwardSpeed(0); mv:SetSideSpeed(0); mv:SetUpSpeed(0); mv:SetVelocity(vector_origin) end end)
    add('CanControlFake',function(p) if locked(p) then return false end end)
    add('Should Fake Up',function(p) if locked(p) then return false end end)
    add('PlayerUse',function(p) if locked(p) or (byPlayer[p] and byPlayer[p].b==p and byPlayer[p].phase==1) then return false end end)
    add('PlayerCanPickupWeapon',function(p) if locked(p) then return false end end)
    add('PlayerSwitchWeapon',function(p,old,new) local s=dominated(p); if locked(p) or (s and not s.selecting) then return true end end)
    add('CanPlayerEnterVehicle',function(p) if (byPlayer[p] and fighting(byPlayer[p])) or locked(p) then return false end end)
    add('PlayerNoClip',function(p,on) if on and (locked(p) or (byPlayer[p] and fighting(byPlayer[p]))) then return false end end)
    add('SetupPlayerVisibility',function(p)
        local s=byPlayer[p]; if s and s.a==p and s.phase~=3 and valid(s.b) then
            local body=BZ.Body(s.b); if IsValid(body) and not body:TestPVS(p) then AddOriginToPVS(body:WorldSpaceCenter()) end
        end
    end)
    -- Stock voice cannot move the speaker entity. Route remotely as non-spatial voice, keep real identities.
    add('HG_PlayerCanHearPlayersVoice',function(listener,speaker)
        local ls,ss=byPlayer[listener],byPlayer[speaker]
        if ss and ss.phase==3 and speaker==ss.a then return false,false end
        if ss and speaker==ss.a and ss.phase~=3 then
            if observing(ss) then return false,false end
            if listener==ss.b then return true,false end
            if not fighting(ss) or not valid(listener) then return false,false end
            local pos=BZ.Body(ss.b):WorldSpaceCenter(); local l=BZ.Body(listener)
            return IsValid(l) and l:WorldSpaceCenter():DistToSqr(pos)<(speaker.ChatWhisper and 100 or 3000)^2 and l:TestPVS(BZ.Body(ss.b)),false
        end
        if ls and listener==ls.a and ls.phase~=3 then
            if speaker==ls.b then return true,false end
            if not valid(speaker) or not valid(ls.b) then return false,false end
            local body=BZ.Body(ls.b); local talk=BZ.Body(speaker)
            return IsValid(talk) and IsValid(body) and talk:WorldSpaceCenter():DistToSqr(body:WorldSpaceCenter())<(speaker.ChatWhisper and 100 or 3000)^2 and talk:TestPVS(body),false
        end
    end)
    add('PlayerDeath',function(p) local s=byPlayer[p]; if s then P.CancelPlayer(p,'СВЯЗЬ ПОТЕРЯНА',s.a==p) end end)
    add('PlayerDisconnected',function(p) local s=byPlayer[p]; if s then P.CancelPlayer(p,'СВЯЗЬ ПОТЕРЯНА',s.a==p) end end)
    add('PlayerSpawn',function(p) if not OverrideSpawn then P.CancelPlayer(p,'НОВАЯ ЖИЗНЬ',true) end end)
    add('Player Spawn',function(p) if not OverrideSpawn then P.CancelPlayer(p,'НОВАЯ ЖИЗНЬ',true) end end)
    add('EntityRemoved',function(e) local list={}; for _,s in pairs(sessions) do if e==s.rag then list[#list+1]=s end end; for _,s in ipairs(list) do finish(s,'СВЯЗЬ ПОТЕРЯНА',e==s.rag) end end)
    add('PreCleanupMap',function() P.Reset(true) end); add('PostCleanupMap',function() P.Reset(true) end)
    timer.Create(ID,0.05,0,function()
        local ok,err=pcall(update)
        if not ok then ErrorNoHalt('[BZR Puppet] '..tostring(err)..'\n'); P.Reset(true) end
    end)
end
function P.Suppress(p)
    if byPlayer[p] and byPlayer[p].a==p then P.CancelPlayer(p,'FINAL REQUIEM') end
end
function P.Begin(w,b)
    if BZ.Suppressed and BZ.Suppressed(IsValid(w) and w:GetOwner()) then return false end
    if not IsValid(w) or w:GetClass()~=C.Class then return false end
    local a=w:GetOwner()
    if not eligible(a) or not eligible(b) or a==b or byPlayer[a] or byPlayer[b] or not P.Authorized(a,w) or a:GetActiveWeapon()~=w then tell(a,'Сознание недоступно.'); return false end
    local count=0; for _ in pairs(sessions) do count=count+1 end; if count>=C.MaxSessions then tell(a,'Слишком много активных связей.'); return false end
    if not hg or not isfunction(hg.Fake) or not isfunction(hg.FakeUp) then tell(a,'Z-CITY не готов.'); return false end
    local oldView=a:GetViewEntity(); local ok,err=pcall(hg.Fake,a,nil,true,true); local rag=a.FakeRagdoll
    if not ok or not IsValid(rag) then tell(a,'Не удалось создать рэгдолл.'); if not ok then ErrorNoHalt(tostring(err)..'\n') end; return false end
    serial=(serial%4294967295)+1
    local s={id=serial,a=a,b=b,rag=rag,model=rag:GetModel() or a:GetModel(),skin=math.Clamp(rag:GetSkin(),0,255),phase=5,control=0,round=0,untilTime=CurTime()+C.EntryTime,angle=b:EyeAngles(),yaw=0,pitch=0,oldView=oldView}
    sessions[s.id]=s; byPlayer[a]=s; byPlayer[b]=s
    local started,why=pcall(function()
        a:SetNWBool('BZ.Puppet.Busy',true); b:SetNWBool('BZ.Puppet.Busy',true)
        s.groups={}; for i=0,math.min(31,rag:GetNumBodyGroups()-1) do s.groups[#s.groups+1]={i=i,value=math.Clamp(rag:GetBodygroup(i),0,255)} end
        startHooks()
        state(s,a,5,'ПОГРУЖЕНИЕ')
    end)
    if not started then ErrorNoHalt('[BZR Puppet] begin: '..tostring(why)..'\n'); finish(s,'ОШИБКА ЗАХВАТА'); return false end
    -- The session owns the link, not the weapon. Intentional removal cannot cancel it.
    if IsValid(w) then w:Remove() end
    return true
end
function P.Open(w)
    if BZ.Suppressed and BZ.Suppressed(IsValid(w) and w:GetOwner()) then return false end
    local p=IsValid(w) and w:GetOwner()
    if not eligible(p) or byPlayer[p] or not P.Authorized(p,w) or p:GetActiveWeapon()~=w then return false end
    if (p.BZPuppetBookAt or 0)>CurTime() then return false end; p.BZPuppetBookAt=CurTime()+0.5
    local list={}; for _,b in ipairs(player.GetAll()) do if b~=p and valid(b) then list[#list+1]=b end end
    send(p,'bz_pm_book',function()
        net.WriteEntity(w); net.WriteUInt(math.min(#list,255),8)
        for i=1,math.min(#list,255) do local b=list[i]; net.WriteEntity(b); net.WriteBool(eligible(b) and not byPlayer[b]) end
    end)
    return true
end
net.Receive('bz_pm_select',function(len,p)
    if len>128 or not valid(p) or (p.BZPuppetSelectAt or 0)>CurTime() then return end; p.BZPuppetSelectAt=CurTime()+0.5
    local w,b=net.ReadEntity(),net.ReadEntity(); if IsValid(w) and w:GetClass()==C.Class and w:GetOwner()==p then P.Begin(w,b) end
end)
net.Receive('bz_pm_submit',function(len,p)
    local s=byPlayer[p]; if not s or s.phase~=1 or not s.spec or s.spec.kind>2 or s.finalWinner or len<44 or len>44+G.MaxEdges*G.EdgeBits or s.results[p]~=nil then return end
    local id,r,n=net.ReadUInt(32),net.ReadUInt(4),net.ReadUInt(8)
    if id~=s.id or r~=s.round or n>G.MaxEdges or len~=44+n*G.EdgeBits or CurTime()<s.ends-0.10 or CurTime()>s.deadline then return end
    local edges={}; for i=1,n do edges[i]=net.ReadUInt(G.EdgeBits) end
    local score,detail=G.Replay(s.spec,edges); if score~=nil then s.results[p]=score; s.details[p]=detail end
end)
-- Bounded, round-tagged events. Mouse samples are quantized and replayed; no client-supplied score.
net.Receive('bz_pm_board_move',function(len,p)
    local s=byPlayer[p]; if len~=48 or not s or s.phase~=1 or not s.spec or not G.IsBoard(s.spec.kind) or s.finalWinner or not s.board or s.board.done then return end
    local id,r,serial,i=net.ReadUInt(32),net.ReadUInt(4),net.ReadUInt(6),net.ReadUInt(6)
    local m=s.board; local now=CurTime(); local role=p==s.a and 1 or 2
    if id~=s.id or r~=s.round or serial~=m.serial or now<s.start or now>=m.deadline then return end
    boardMove(s,role,i,now)
end)
net.Receive('bz_pm_trial',function(len,p)
    local s=byPlayer[p]; if not s or s.phase~=1 or not s.spec or s.spec.kind<=2 or G.IsBoard(s.spec.kind) or s.finalWinner or s.results[p]~=nil or len<47 or len>47+G.MaxEvents*G.EventBits then return end
    local now=CurTime(); s.trialAt=s.trialAt or {}; if now<(s.trialAt[p] or 0) then return end; s.trialAt[p]=now+0.12
    local id,r,n=net.ReadUInt(32),net.ReadUInt(4),net.ReadUInt(11)
    if id~=s.id or r~=s.round or n>G.MaxEvents or len~=47+n*G.EventBits or CurTime()<s.start or CurTime()>s.deadline then return end
    local events={}; local latest=math.floor((CurTime()-s.start+0.12)*G.Hz)
    for i=1,n do local k=net.ReadUInt(12); if k>latest then return end; events[i]={k,net.ReadUInt(4),net.ReadUInt(12),net.ReadUInt(12)} end
    local score,detail=G.ReplayTrial(s.spec,events)
    if score~=nil and (CurTime()>=s.ends-0.10 or detail.finish and detail.finish<=latest) then s.results[p]=score; s.details[p]=detail end
end)
local function possession(p,id)
    local s=byPlayer[p]; if s and s.a==p and s.phase==2 and s.id==id and integrity(s) then return s end
end
net.Receive('bz_pm_inventory_request',function(len,p)
    if len~=32 then return end; local s=possession(p,net.ReadUInt(32)); if not s or CurTime()<(s.invAt or 0) then return end; s.invAt=CurTime()+0.4
    local list={}; for _,w in ipairs(s.b:GetWeapons()) do if IsValid(w) and w:GetClass()~=C.Class and #list<80 then list[#list+1]=w end end
    send(p,'bz_pm_inventory',function() net.WriteUInt(s.id,32); net.WriteUInt(#list,7); for _,w in ipairs(list) do net.WriteString(w:GetClass()); net.WriteString(string.sub(w:GetPrintName() or w:GetClass(),1,128)); net.WriteInt(math.Clamp(w:Clip1(),-1,32767),16) end end)
end)
net.Receive('bz_pm_inventory_select',function(len,p)
    if len<40 or len>1200 then return end; local s=possession(p,net.ReadUInt(32)); if not s or CurTime()<(s.nextSelect or 0) then return end
    local class=net.ReadString(); local w=s.b:GetWeapon(class); if not IsValid(w) or class==C.Class then return end
    s.nextSelect=CurTime()+0.22; s.selecting=true; s.b:SelectWeapon(class); s.selecting=nil
end)
net.Receive('bz_pm_fake',function(len,p)
    if len~=32 then return end; local s=possession(p,net.ReadUInt(32)); if not s or CurTime()<(s.fakeAt or 0) then return end; s.fakeAt=CurTime()+0.8
    s.selecting=true; if IsValid(s.b.FakeRagdoll) then hg.FakeUp(s.b) else hg.Fake(s.b) end; s.selecting=nil
end)
net.Receive('bz_pm_input',function(len,p)
    local s=byPlayer[p]; if not s or s.a~=p or s.phase~=2 or len~=32+16*5+32+5 then return end
    local now=CurTime(); if now<(s.inputAt or 0) then return end
    local id,seq=net.ReadUInt(32),net.ReadUInt(16)
    if id~=s.id or s.seq and ((seq-s.seq)%65536==0 or (seq-s.seq)%65536>32768) then return end
    s.seq=seq; s.inputAt=now+0.02
    local f,side,yaw,pitch=net.ReadInt(16),net.ReadInt(16),net.ReadInt(16),net.ReadInt(16)
    local buttons,slot=net.ReadUInt(32),net.ReadInt(5)
    s.input={f=math.Clamp(f,-10000,10000),side=math.Clamp(side,-10000,10000),up=0,buttons=bit.band(buttons,P.AllMask),at=now}
    s.yaw=math.Clamp((s.yaw or 0)+math.Clamp(yaw/100,-90,90),-90,90); s.pitch=math.Clamp((s.pitch or 0)+math.Clamp(pitch/100,-90,90),-90,90)
    if slot>=-3 and slot<=10 and slot~=0 then s.selectSlot=slot end
end)
net.Receive('bz_pm_exit',function(len,p)
    local s=byPlayer[p]; if len==32 and s and s.a==p and s.phase~=3 and net.ReadUInt(32)==s.id then
        if observing(s) then quietExit(s) else finish(s,'НЕТРАННЕР РАЗОРВАЛ СВЯЗЬ') end
    end
end)
net.Receive('bz_pm_engage',function(len,p)
    local s=byPlayer[p]
    if len==32 and s and s.a==p and s.phase==6 and net.ReadUInt(32)==s.id and integrity(s) then engage(s) end
end)
function P.Give(p)
    if not valid(p) then return false end
    pending[p]=true; local ok,w=pcall(p.Give,p,C.Class); pending[p]=nil
    if not ok then return false end; if not IsValid(w) then w=p:GetWeapon(C.Class) end
    if not IsValid(w) then return false end; w.BZPuppetAuthorized=p; return true
end
function P.Equip(w,p)
    if not IsValid(p) or not p:IsPlayer() then return end
    if pending[p] then w.BZPuppetAuthorized=p end
    if not P.Authorized(p,w) then timer.Simple(0,function() if IsValid(w) and w:GetOwner()==p and not P.Authorized(p,w) then w:Remove() end end) end
end
function P.OwnerChanged(w)
    local old=w.BZPuppetAuthorized
    if IsValid(old) and old~=w:GetOwner() then w.BZPuppetAuthorized=nil end
end
function P.Reset(skipUp)
    clearFor()
    local list={}; for _,s in pairs(sessions) do list[#list+1]=s end
    for _,s in ipairs(list) do finish(s,'СБРОС АНОМАЛИИ',skipUp==true) end
    stopIdle()
    return true
end
hook.Add('PlayerCanPickupWeapon','BZ.Puppet.Permission',function(p,w) if IsValid(w) and w:GetClass()==C.Class and not P.Authorized(p,w) then return false end end)
concommand.Add('bz_puppet_status',function(p)
    if IsValid(p) and not p:IsAdmin() then return end
    local function out(t) if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,t..'\n') else print(t) end end
    if not next(sessions) then out('[BZR] PUPPET MASTER: нет активных связей.') end
    for _,s in pairs(sessions) do out(string.format('#%d %s -> %s | phase=%d | round=%d | control=%d | left=%.1fs',s.id,s.a:Nick(),s.b:Nick(),s.phase,s.round,s.control,s.untilTime-CurTime())) end
end)
-- Explicit admin-only testing path for bots; same permission and eligibility checks.
concommand.Add('bz_puppet_start',function(p,_,args)
    if IsValid(p) and not p:IsAdmin() then return end
    local a,b; for _,q in ipairs(player.GetAll()) do if q:UserID()==tonumber(args[1]) then a=q end; if q:UserID()==tonumber(args[2]) then b=q end end
    if valid(a) and valid(b) then P.Begin(a:GetWeapon(C.Class),b) end
end)
