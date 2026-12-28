local D=BZ.Diver
local C=D.config
local id='BZ.Diver'
D.owners={}
util.AddNetworkString('bz_diver_state')
util.AddNetworkString('bz_diver_wave')
include('bizarre/diver/sv_route.lua')

-- Only the owner receives the two endpoints. Other clients see normal
-- Source interpolation and short, depth-tested ripples in the local PVS.
local function send(p,code,q)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_diver_state')
    net.WriteUInt(code,3)
    if code==3 then
        for _,v in ipairs({q.a,q.b}) do
            net.WriteFloat(v.x); net.WriteFloat(v.y); net.WriteFloat(v.z)
        end
        net.WriteFloat(q.near); net.WriteFloat(q.far)
    end
    net.Send(p)
end
local function hint(s,code)
    if s.hint==code then return end
    s.hint=code
    send(s.p,code)
end
local function wave(q,far)
    local t=CurTime()
    if t<(q.waveAt or 0) then return end
    q.waveAt=t+.24
    local n=far and q.dir or -q.dir
    local pt=q.a+q.dir*(far and q.far or q.near)
    pt.z=(far and q.b.z or q.a.z)+q.hi.z*.55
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
    s.check=nil; s.touch=nil; s.face=nil; s.preview=nil
    hint(s,0)
end
local function close(q,reason)
    D.Assign(q.p,nil)
    local s=D.owners[q.p]
    if s then
        s.last=reason
        clear(s)
    end
end
local function eligible(p,t)
    if not BZ.Schultz.Live(p) or not p.organism.alive or p.organism.needotrub or (p.InLegKick or 0)>t
        or p:InVehicle() or p:WaterLevel()>=2
        or p:GetMoveType()~=MOVETYPE_WALK or p:Crouching() or (BZ.Axis and BZ.Axis.owners[p] and BZ.Axis.owners[p].active)
        or BZ.Suppressed(p) or BZ.WOU.Forced(p,t) or BZ.WOU.Immobile(p,t) or BZ.WOU.FateLocked(p) then return false end
    if p.GetNetVar and (IsValid(p:GetNetVar('carryent')) or IsValid(p:GetNetVar('carryent2'))) then return false end
    local w=p:GetActiveWeapon()
    return not IsValid(w) or not (w.ReadyToThrow or w.InThrowing or w.SpoonTime)
end

function D.Try(s,mv,t)
    local p=s.p
    if not mv:KeyDown(IN_FORWARD) or mv:KeyDown(IN_BACK) or mv:KeyDown(IN_JUMP) or mv:KeyDown(IN_DUCK)
        or not p:OnGround() then
        if s.check then clear(s) end
        s.release=nil
        return
    end
    if t<(s.check or 0) then return end
    if s.release then
        if mv:GetOrigin():DistToSqr(s.release)<16 and s.face and D.Forward(mv):Dot(s.face)>.78 then return end
        s.release=nil
    end
    s.check=t+.12
    -- A native immobilizer or PARALLEL INVASION's SetupMove may zero
    -- the forward command even though the physical key is still held.
    if not eligible(p,t) or mv:GetMaxSpeed()<=0 or mv:GetForwardSpeed()<=0 or mv:KeyDown(IN_ATTACK) or mv:KeyDown(IN_ATTACK2)
        or mv:KeyDown(IN_USE) then
        s.touch=nil; hint(s,0); return
    end
    local q=D.Contact(p,mv:GetOrigin(),D.Forward(mv))
    if not q or D.Direction(q,mv)~=1 then
        if q==false then s.last='surface' end
        s.touch=nil; hint(s,q==false and 2 or 0); return
    end
    -- Preview once on approach. A stationary player inching forward
    -- needn't re-run a full wall section every 120 ms. Never reuse a
    -- preview to authorize entry.
    if q.near-q.radius>2 and s.hint==1 and s.face and q.dir:Dot(s.face)>.999
        and s.preview and t-s.preview<.45 then s.touch=nil; return end
    local ok,why=D.Plan(q)
    if not ok then
        s.last=why
        s.touch=nil; s.check=t+.28; hint(s,2); return
    end
    -- A short deliberate press against the actual face, not a brush
    -- against a passing corner. Revalidate on the admission command.
    if q.near-q.radius>2 or not s.touch or q.dir:Dot(s.face)<.999 then
        s.touch=q.near-q.radius<=2 and t or nil
        s.face=q.dir; s.preview=t
        hint(s,1)
        return
    end
    q.started=t; q.last=t
    s.touch=nil; s.hint=3
    D.Assign(p,q)
    send(p,3,q)
    wave(q,false)
    return q
end
local function force(q,sign)
    if q.force==sign then return end
    q.force=sign
    send(q.p,sign<0 and 4 or 5)
end
function D.Control(q,sign,t,k)
    q.last=t
    if sign==0 then q.idle=q.idle or t else q.idle=nil end
    if not q.force and (t-q.started>=C.limit or q.idle and t-q.idle>=C.idle) then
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
            if not D.Landing(q,sign>0 and q.b or q.a) then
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
    if mv:GetOrigin():DistToSqr(D.Point(q,k))>16 or not p:Alive() or IsValid(p.FakeRagdoll)
        or p:GetMoveType()~=MOVETYPE_WALK then
        rescue(q,'interrupted',p.FakeRagdoll,mv)
        return true
    end
end
function D.Finish(q,mv,sign)
    local dest=sign>0 and q.b or q.a
    local pt=D.Landing(q,dest)
    if not pt then
        if q.reversed or not D.Landing(q,sign>0 and q.a or q.b) then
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
    if sign<0 and q.force then s.release=pt; s.face=q.dir end
    mv:SetOrigin(pt)
    mv:SetVelocity(q.force and vector_origin or (q.b-q.a)*(sign/C.seconds))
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
        elseif not eligible(p,t) or t-q.last>1.5 or t-q.started>C.limit+C.seconds*2+1 then
            rescue(q,'control lost',p.FakeRagdoll)
        end
    end
end

function D.Apply(p)
    if D.owners[p] or not BZ.Schultz.Live(p) or BZ.Suppressed(p) then return false end
    D.owners[p]={p=p,hint=0}
    BZ.SetAnomalyActive(p,'diver_down',true)
    return true
end
function D.Suppress(p)
    local s=D.owners[p]
    if not s then return end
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
    D.owners[p]=nil
    BZ.SetAnomalyActive(p,'diver_down',false)
    return true
end
function D.Reset()
    for p in pairs(D.owners) do D.Remove(p) end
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
hook.Add('PlayerDisconnected',id,function(p) D.Remove(p,true) end)

-- On-demand server diagnostic, with no per-command logging or debug traffic.
concommand.Add('bz_diver_status',function(admin,_,args)
    if IsValid(admin) and not admin:IsAdmin() then return end
    local p=admin
    if args[1] then p=tonumber(args[1]) and Player(tonumber(args[1])) end
    local s,q=D.owners[p],D.active[p]
    local status='not granted'
    if s and IsValid(p) then
        status=q and ('depth=%.1f progress=%.1f%% forced=%d elapsed=%.2f'):format(q.far-q.near,
            D.Progress(q,p:GetPos())*100,q.force or 0,CurTime()-q.started)
            or ('hint=%d last=%s'):format(s.hint,s.last or '-')
    end
    local text='DIVER DOWN '..status
    if IsValid(admin) then admin:PrintMessage(HUD_PRINTCONSOLE,text..'\n') else print(text) end
end)

for _,event in ipairs({'PreCleanupMap','PostCleanupMap','OnReloaded','ShutDown','ZB_EndRound','ZB_PreRoundStart'}) do
    hook.Add(event,id,D.Reset)
end
