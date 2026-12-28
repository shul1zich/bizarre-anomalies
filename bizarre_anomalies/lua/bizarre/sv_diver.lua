local D=BZ.Diver
local C=D.config
local id='BZ.Diver'
D.owners={}
util.AddNetworkString('bz_diver_state')
util.AddNetworkString('bz_diver_wave')
util.AddNetworkString('bz_diver_duck')
include('bizarre/diver/sv_route.lua')

-- Opt-in, private and bounded. No extra traces, client requests or timers.
util.AddNetworkString('bz_diver_diag')
local function progress(q)
    local actual=D.Progress(q,q.p:GetPos())
    return ('depth=%.2f drop=%.1f progress=%.1f%% plan=%.1f%% dir=%d forced=%d t=%.2f corrections=%d lastDelta=%.2f'):format(
        q.depth,q.drop,actual*100,q.k*100,q.sign or 0,q.force or 0,CurTime()-q.started,q.corrections or 0,q.error or 0)
end
local function debugState(s,stage,reason,q,contact)
    local d=s.diag
    if not d or not IsValid(s.p) or s.p:IsBot() then return end
    local stamp=stage..' / '..reason
    local changed=d.stamp~=stamp
    local entry=q and q.hit or contact
    if not changed then
        if CurTime()<d.next then return end
        if stage~='move' and (not entry or d.entry and entry:DistToSqr(d.entry)<1) then return end
    end
    d.next=CurTime()+.2
    d.stamp=stamp
    d.entry=entry
    local exit=q and (q.b or q.candidate)
    local floor=q and q.floor
    local detail=stamp
    if q and q.started then
        detail=detail..'  '..progress(q)
    elseif q and q.depth then detail=detail..('  depth=%.2f'):format(q.depth) end
    if q and q.traces and stage~='move' then
        local traces=q.traces
        local info={}
        for _,k in ipairs({'front','back','down','feet'}) do
            if traces[k] then info[#info+1]=traces[k] end
        end
        if #info>0 then
            d.probes=table.concat(info,' | ')
            detail=detail..'\n'..d.probes
        end
    end
    d.detail=detail
    net.Start('bz_diver_diag')
    net.WriteUInt(1,1)
    net.WriteString(detail)
    net.WriteUInt(floor==nil and 0 or floor and 1 or 2,2)
    net.WriteUInt(exit and 2 or entry and 1 or 0,2)
    if entry then net.WriteVector(entry) end
    if exit then net.WriteVector(exit) end
    net.Send(s.p)
    if changed and (stage=='end' or stage=='start' or stage=='reverse' or stage=='abort' or stage=='deny' or stage=='duck') then
        s.p:PrintMessage(HUD_PRINTCONSOLE,'DIVER DOWN '..detail..'\n')
    end
end
local function debugOff(s)
    if not s.diag then return end
    s.diag=nil
    if not IsValid(s.p) or s.p:IsBot() then return end
    net.Start('bz_diver_diag')
    net.WriteUInt(0,1)
    net.Send(s.p)
end
concommand.Add('bz_diver_debug',function(admin,_,args)
    local p=admin
    if args[2] then
        if IsValid(admin) and not admin:IsAdmin() then return end
        p=tonumber(args[2]) and Player(tonumber(args[2]))
    end
    local s=D.owners[p]
    local text='not granted'
    if s and IsValid(p) then
        if args[1]=='1' then
            s.diag={}
            local q=D.active[p]
            debugState(s,q and 'move' or 'idle',q and 'active' or s.last or 'ready',q)
            text='ON'
        elseif args[1]=='0' then
            debugOff(s)
            text='OFF'
        else text='bz_diver_debug 1|0 [UserID]' end
    end
    if IsValid(admin) then admin:PrintMessage(HUD_PRINTCONSOLE,'DIVER DOWN '..text..'\n')
    else print('DIVER DOWN '..text) end
end)


-- Only the owner receives the two endpoints. Other clients see normal
-- Source interpolation and short, depth-tested ripples in the local PVS.
local function send(p,code,q)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_diver_state')
    net.WriteUInt(code,3)
    if code==3 or code==6 then
        for _,v in ipairs({q.a,q.b}) do
            net.WriteFloat(v.x); net.WriteFloat(v.y); net.WriteFloat(v.z)
        end
        net.WriteFloat(q.near); net.WriteFloat(q.far)
        net.WriteFloat(q.drop)
    elseif code==7 then net.WriteFloat(q.drop) end
    net.Send(p)
end
local function hint(s,code,q)
    local height
    if code==1 and q.drop>C.drop then code=7; height=math.floor(q.drop+.5) end
    if s.hint==code and s.height==height then return end
    s.hint=code; s.height=height
    send(s.p,code,q)
end
local function wave(q,far)
    local t=CurTime()
    if t<(q.waveAt or 0) then return end
    q.waveAt=t+.24
    local n=far and q.dir or -q.dir
    local pt=q.a+q.dir*(far and q.far or q.near)
    if not q.vertical then pt.z=(far and q.b.z or q.a.z)+q.hi.z*.55 end
    pt=pt+n*.65
    local rf=RecipientFilter()
    rf:AddPVS(pt+n*5)
    net.Start('bz_diver_wave')
    net.WriteVector(pt); net.WriteNormal(n)
    net.Send(rf)
end
function D.Cross(q,k,nextK)
    local a,b=k*q.length,nextK*q.length
    local entry,exit=q.near+q.radius,q.far-q.radius
    if a<exit and b>=exit then wave(q,true)
    elseif a>entry and b<=entry then wave(q,false) end
end
local function clear(s)
    s.denied=nil; s.check=nil; s.touch=nil; s.face=nil; s.preview=nil
    hint(s,0)
end
local function close(q,reason)
    D.Assign(q.p,nil)
    local s=D.owners[q.p]
    if s then
        s.last=reason
        local done=reason=='crossed' or reason=='returned'
        debugState(s,done and 'end' or 'abort',reason..(q.why and ' / '..q.why or ''),q)
        clear(s)
    end
end
local function eligible(p,t,allowDuck)
    if not BZ.Schultz.Live(p) or not p.organism.alive or p.organism.needotrub then return false,'organism' end
    if (p.InLegKick or 0)>t then return false,'kick' end
    if p:InVehicle() or p:WaterLevel()>=2 or (not allowDuck and p:Crouching()) then return false,'vehicle/water/duck' end
    if p:GetMoveType()~=(D.active[p] and MOVETYPE_NOCLIP or MOVETYPE_WALK) then return false,'movement mode changed' end
    if BZ.Axis and BZ.Axis.owners[p] and BZ.Axis.owners[p].active then return false,'OFF AXIS' end
    if BZ.Suppressed(p) or BZ.WOU.Forced(p,t) or BZ.WOU.Immobile(p,t) or BZ.WOU.FateLocked(p) then
        return false,'control locked'
    end
    if p.GetNetVar and (IsValid(p:GetNetVar('carryent')) or IsValid(p:GetNetVar('carryent2'))) then return false,'carrying' end
    local w=p:GetActiveWeapon()
    if IsValid(w) and (w.ReadyToThrow or w.InThrowing or w.SpoonTime) then return false,'grenade primed' end
    return true
end

local function begin(s,q,t)
    local p=s.p
    -- StartCommand for this first input ran before we locked the route.
    local cmd=p:GetCurrentCommand()
    q.number=cmd and cmd:CommandNumber()
    q.started=t; q.last=t
    s.request=nil; s.touch=nil; s.tap=nil; s.queue=nil; s.denied=nil; s.hint=3; s.last=nil
    D.Assign(p,q)
    debugState(s,'start','locked',q)
    send(p,q.vertical and 6 or 3,q)
    wave(q,false)
    return q
end

-- HG AntiCrouchSpam removes IN_DUCK from SetupMove for .35 s. Inspect
-- unmodified command edges here. A paired CreateMove signal recovers a
-- filtered second edge, never supplying a position or a route.
net.Receive('bz_diver_duck',function(_,p)
    local s=D.owners[p]
    if not s or s.queue or D.active[p] then return end
    local first,last=net.ReadUInt(32),net.ReadUInt(32)
    local dt=engine.TickInterval()
    if first==0 or last-first<2 or last-first>math.ceil(C.doubleTap/dt)
        or last<=(s.handled or 0) or first<=(s.invalid or 0) then return end
    s.request={first=first,last=last,expires=CurTime()+.5}
    debugState(s,'duck','client pair '..first..'/'..last)
end)
local function crouch(p,cmd)
    local s=D.owners[p]
    if not s or D.active[p] then return end
    local down=cmd:KeyDown(IN_DUCK)
    local pressed=down and not s.duck
    s.duck=down
    if not (s.tap or pressed or s.queue or s.request) then return end
    local t,num=CurTime(),cmd:CommandNumber()
    local req=s.request
    if req and (t>req.expires or num-req.last>math.ceil(.35/engine.TickInterval())) then
        s.request=nil; req=nil
        debugState(s,'duck','stale pair')
    end
    if not p:OnGround() or p:GetMoveType()~=MOVETYPE_WALK or cmd:KeyDown(IN_JUMP)
        or cmd:KeyDown(IN_ATTACK) or cmd:KeyDown(IN_ATTACK2) or cmd:KeyDown(IN_USE)
        or IsValid(p.FakeRagdoll) then
        s.invalid=num; s.tap=nil; s.queue=nil; s.request=nil
        debugState(s,'duck',not p:OnGround() and 'not grounded' or 'movement or action blocked')
        return
    end
    local paired=req and num>=req.last
    if s.tap and t-s.tap>C.doubleTap+.0001 and not paired then s.tap=nil end
    if (pressed or paired) and not s.queue then
        local ok,why=eligible(p,t,true)
        if not ok then
            s.tap=nil; s.request=nil; s.invalid=num
            debugState(s,'duck',why)
            return
        end
        if not s.tap and not paired then
            s.tap=t
            debugState(s,'duck','first press #'..num)
            return
        end
        s.tap=nil; s.request=nil; s.queue=t+.5; s.handled=num
        debugState(s,'duck',paired and 'paired input' or 'server pair')
    end
    if s.queue then cmd:RemoveKey(IN_DUCK) end
end
local function descend(s,mv,t)
    local p=s.p
    if mv:KeyDown(IN_DUCK) then mv:RemoveKeys(IN_DUCK) end
    if p:Crouching() and t<s.queue then
        debugState(s,'duck','waiting for standing hull')
        return
    end
    s.queue=nil
    local ok,why=eligible(p,t)
    local q,detail
    -- Z-City sets max speed from XY inertia, including zero at rest.
    -- The eligibility checks above already cover external immobilizers.
    if ok and p:OnGround() then
        q,why,detail=D.FloorRoute(p,mv:GetOrigin())
    end
    if q then return begin(s,q,t) end
    s.last=why or 'blocked descent'
    s.denied=t+.95
    debugState(s,'deny',s.last,detail)
    hint(s,2)
end

function D.Try(s,mv,t)
    local p=s.p
    if s.queue then return descend(s,mv,t) end
    if s.denied then
        if t<s.denied and not mv:KeyDown(IN_FORWARD) then return end
        clear(s)
    end
    if not mv:KeyDown(IN_FORWARD) or mv:KeyDown(IN_BACK) or mv:KeyDown(IN_JUMP) or mv:KeyDown(IN_DUCK)
        or not p:OnGround() then
        if s.check then clear(s) end
        s.release=nil
        if not p:OnGround() and mv:KeyDown(IN_FORWARD) then debugState(s,'idle','not grounded') end
        return
    end
    if t<(s.check or 0) then return end
    s.check=t+.12
    if s.release then
        if mv:GetOrigin():DistToSqr(s.release)<16 and s.face and D.Forward(mv):Dot(s.face)>.78 then return end
        s.release=nil
    end
    -- A native immobilizer or PARALLEL INVASION's SetupMove may zero
    -- the forward command even though the physical key is still held.
    local allowed,reason=eligible(p,t)
    if not allowed or mv:GetMaxSpeed()<=0 or mv:GetForwardSpeed()<=0 or mv:KeyDown(IN_ATTACK) or mv:KeyDown(IN_ATTACK2)
        or mv:KeyDown(IN_USE) then
        s.last=reason or 'input blocked'
        debugState(s,'idle',s.last)
        s.touch=nil; hint(s,0); return
    end
    local q,why,face,probe=D.Contact(p,mv:GetOrigin(),D.Forward(mv))
    if not q or D.Direction(q,mv)~=1 then
        if q~=nil then
            s.last=why or 'approach direction'
            debugState(s,'deny',s.last,q or probe,face)
        end
        if q==nil and p:GetVelocity():Length2DSqr()<25 then debugState(s,'idle',why,probe) end
        s.touch=nil; hint(s,q==false and 2 or 0); return
    end
    local distance=q.contact or q.near-q.radius
    -- Preview once on approach. A stationary player inching forward
    -- needn't re-run a full wall section every 120 ms. Never reuse a
    -- preview to authorize entry.
    if distance>2 and (s.hint==1 or s.hint==7) and s.face and q.dir:Dot(s.face)>.999
        and s.preview and t-s.preview<.45 then s.touch=nil; return end
    -- On first contact take the cheap measurement only. Pay for the
    -- body sweeps once when the next command confirms the same face.
    if distance<=2 and (not s.touch or q.dir:Dot(s.face)<.999) then
        s.touch=t; s.face=q.dir
        debugState(s,'probe','contact',q)
        return
    end
    local ok,why=D.Plan(q)
    if not ok then
        s.last=why
        debugState(s,'deny',why,q)
        s.touch=distance<=2 and s.touch or nil; s.check=t+.28; hint(s,2); return
    end
    -- A short deliberate press against the actual face, not a brush
    -- against a passing corner. Revalidate on the admission command.
    if distance>2 then
        s.touch=nil; s.face=q.dir; s.preview=t
        debugState(s,'probe','approach',q)
        hint(s,1,q)
        return
    end
    return begin(s,q,t)
end
local function force(q,sign)
    if q.force==sign then return end
    q.force=sign
    debugState(D.owners[q.p],'reverse',q.why or 'blocked',q)
    send(q.p,sign<0 and 4 or 5)
end
function D.Control(q,sign,t,k)
    q.last=t
    if q.vertical and q.cancel then
        q.cancel=nil
        if not q.force then q.why='jump cancel'; force(q,-1) end
    end
    if sign==0 then q.idle=q.idle or t else q.idle=nil end
    if not q.force and (t-q.started>=C.limit or q.idle and t-q.idle>=C.idle) then
        q.why=t-q.started>=C.limit and 'time limit' or 'idle'
        force(q,-1)
    end
    sign=q.force or sign
    -- Recheck once before the leading side of the hull emerges, then
    -- again at release. A newly occupied exit must not swallow a body.
    if not q.reversed and sign~=0 then
        local reach=sign>0 and q.far-q.radius or q.near+q.radius
        local outside=(k*q.length-reach)*sign>=-q.length*engine.TickInterval()/C.seconds
        if outside and q.checkedSide~=sign and t>=(q.checkAt or 0) then
            q.checkedSide=sign; q.checkAt=t+.2
            local pt,why=D.Endpoint(q,sign)
            if not pt then
                q.why=(sign>0 and 'exit / ' or 'entrance / ')..why
                q.reversed=true; force(q,-sign)
                return -sign
            end
        end
    end
    return sign
end

-- HG constructs the body before assigning FakeRagdoll, and also creates
-- one in DoPlayerDeath. Move every part by the SAME offset in that hook,
-- before the first physics step. Never call FakeUp, respawn or reset organs.
local function moveBody(rag,pt)
    local root=rag:GetPhysicsObjectNum(0)
    if not IsValid(root) then return end
    local delta=pt+vector_up*36-root:GetPos()
    for i=0,rag:GetPhysicsObjectCount()-1 do
        local ph=rag:GetPhysicsObjectNum(i)
        if IsValid(ph) then
            ph:SetPos(ph:GetPos()+delta)
            ph:Wake()
        end
    end
end
local function rescue(q,reason,rag,mv)
    local p=q.p
    if not IsValid(p) then close(q,reason); return end
    local pos=mv and mv:GetOrigin() or p:GetPos()
    local k=D.Progress(q,pos)
    -- An external teleport has already moved this player out of the
    -- segment. Never undo it or pull a fresh spawn back to an old wall.
    if pos:DistToSqr(D.Point(q,k))>16 and D.Landing(q,pos,rag,3,C.drop) then
        close(q,reason)
        return
    end
    local pt=D.Rescue(q,rag,k>.5)
    if not pt then
        -- Last resort when *all* normally clear landings have been filled
        -- since admission. Prefer static free space over solid map geometry.
        pt=q.a
        reason=reason..' (occupied fallback)'
    end
    close(q,reason)
    if IsValid(rag) then
        local out=(pt-q.a):Dot(q.dir)<q.near and -q.dir or q.dir
        pt=D.BodyRoom(q,pt,out,rag)
        moveBody(rag,pt)
    end
    if mv then
        mv:SetOrigin(pt); mv:SetVelocity(vector_origin); mv:SetFinalJumpVelocity(vector_origin)
    else
        p:SetPos(pt)
        if p:Alive() and not IsValid(rag) then p:SetLocalVelocity(vector_origin) end
    end
end
function D.Interrupted(q,mv,k)
    local p=q.p
    local pos=mv:GetOrigin()
    if not p:Alive() or IsValid(p.FakeRagdoll) or p:GetMoveType()~=MOVETYPE_NOCLIP then
        rescue(q,'body or movement mode changed',p.FakeRagdoll,mv)
        return true
    end
    local error2=pos:DistToSqr(D.Point(q,q.k))
    if error2>.01 then
        if pos:DistToSqr(D.Point(q,k))>16 and D.Landing(q,pos,nil,3,C.drop) then
            rescue(q,'external relocation',nil,mv)
            return true
        end
        q.corrections=(q.corrections or 0)+1
        q.error=math.sqrt(error2)
    end
end
function D.Finish(q,mv,sign)
    local pt,reason=D.Endpoint(q,sign)
    if not pt then
        q.why='release / '..reason
        if q.reversed or not D.Endpoint(q,-sign) then
            rescue(q,'both landings blocked',nil,mv)
            return true
        end
        -- A late obstruction reverses the same path, never clips through it.
        q.reversed=true
        force(q,-sign)
        return false
    end
    local s=D.owners[q.p]
    close(q,sign>0 and 'crossed' or 'returned')
    if sign<0 and q.force and not q.vertical then s.release=pt; s.face=q.dir end
    mv:SetOrigin(pt)
    if sign>0 and pt.z>q.ground.z+.5 then q.p:SetGroundEntity(NULL) end
    mv:SetVelocity((q.force or q.vertical) and vector_origin or q.dir*(q.length*sign/C.seconds))
    mv:SetFinalJumpVelocity(vector_origin)
    wave(q,sign>0)
    return true
end
-- Installed only while inside. Also covers clients that stop sending
-- commands and Z-City states which take over Move before our handler.
function D.Watch()
    local t=CurTime()
    for p,q in pairs(D.active) do
        if not IsValid(p) then D.Remove(p,true)
        else
            local ok,reason=eligible(p,t)
            if not ok or t-q.last>1.5 or t-q.started>C.limit+C.seconds*2+1 then
                rescue(q,reason or (t-q.last>1.5 and 'missing Move' or 'watchdog timeout'),p.FakeRagdoll)
            else
                if not q.vertical then D.PairCheck(q,t) end
                if D.owners[p].diag then debugState(D.owners[p],'move',q.why or (q.sign==0 and 'paused' or 'active'),q) end
            end
        end
    end
end

function D.Apply(p)
    if D.owners[p] or not BZ.Schultz.Live(p) or BZ.Suppressed(p) then return false end
    if not next(D.owners) then hook.Add('StartCommand',id..'.Duck',crouch,HOOK_HIGH or -1) end
    D.owners[p]={p=p,hint=0}
    BZ.SetAnomalyActive(p,'diver_down',true)
    return true
end
function D.Suppress(p)
    local s=D.owners[p]
    if not s then return end
    s.tap=nil; s.queue=nil; s.request=nil
    if D.active[p] then rescue(D.active[p],'suppressed',p.FakeRagdoll) else clear(s) end
end
function D.Remove(p,discard)
    local s=D.owners[p]
    if not s then return false end
    -- Admin removal passes the admin entity as the second argument.
    if discard==true or not IsValid(p) then
        D.Assign(p,nil)
        if IsValid(p) then clear(s) end
    else D.Suppress(p) end
    debugOff(s)
    D.owners[p]=nil
    if not next(D.owners) then hook.Remove('StartCommand',id..'.Duck') end
    BZ.SetAnomalyActive(p,'diver_down',false)
    return true
end
function D.Reset()
    for p in pairs(D.owners) do D.Remove(p) end
    D.FlushProps()
end
local function body(p,rag)
    local q=D.active[p]
    if q and IsValid(rag) then rescue(q,'ragdoll',rag) end
end
hook.Add('Ragdoll_Create',id,body)
hook.Add('Fake',id,body)
-- Z-City announces unconsciousness before both the weapon drop and the
-- final value of org.otrub. Evacuate before either can land inside BSP.
hook.Add('HG_OnOtrub',id,function(p)
    local q=D.active[p]
    if q then rescue(q,'unconscious',p.FakeRagdoll) end
end)
hook.Add('PlayerDeath',id,function(p) D.Remove(p) end)
hook.Add('PlayerSilentDeath',id,function(p) D.Remove(p) end)
hook.Add('PlayerSpawn',id,function(p) if not OverrideSpawn then D.Remove(p,true) end end)
hook.Add('PlayerDisconnected',id,function(p) D.Remove(p,true); D.ForgetProps(p) end)

-- On-demand server diagnostic, with no per-command logging or debug traffic.
concommand.Add('bz_diver_status',function(admin,_,args)
    if IsValid(admin) and not admin:IsAdmin() then return end
    local p=admin
    if args[1] then p=tonumber(args[1]) and Player(tonumber(args[1])) end
    local s,q=D.owners[p],D.active[p]
    local status='not granted'
    if s and IsValid(p) then
        status=q and (progress(q)..' '..(q.why or 'active'))
            or ('hint=%d last=%s'):format(s.hint,s.last or '-')
        if s.diag and s.diag.probes then status=status..'\n'..s.diag.probes end
    end
    local text='DIVER DOWN '..status
    if IsValid(admin) then admin:PrintMessage(HUD_PRINTCONSOLE,text..'\n') else print(text) end
end)

for _,event in ipairs({'PreCleanupMap','PostCleanupMap','OnReloaded','ShutDown','ZB_EndRound','ZB_PreRoundStart'}) do
    hook.Add(event,id,D.Reset)
end
