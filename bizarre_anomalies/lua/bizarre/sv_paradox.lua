local P,S=BZ.Paradox,BZ.Schultz
local C=P.C
local id='BZ.Parallel'
for _,v in ipairs({'state','cycle','fx','order','reveal','fire','proximity','rescue','shock'}) do util.AddNetworkString('bz_pp_'..v) end
include('bizarre/paradox/sv_space.lua')
include('bizarre/paradox/sv_nav.lua')
include('bizarre/paradox/sv_voice.lua')
include('bizarre/paradox/sv_motion.lua')
include('bizarre/paradox/sv_orders.lua')
include('bizarre/paradox/sv_pursuit.lua')
include('bizarre/paradox/sv_hunt.lua')
include('bizarre/paradox/sv_shock.lua')
include('bizarre/paradox/sv_actor.lua')
include('bizarre/paradox/sv_chance.lua')
function P.Protected(p)
    return not S.Live(p) or BZ.Mandom.IsProtected(p) or BZ.Mandom.IsProtected(BZ.Body(p))
        or BZ.TimeStop.Frozen(p) or BZ.Erasure.IsActive(p) or BZ.Erasure.IsAffected(p)
        or BZ.Puppet.IsBusy(p) or BZ.Evade.IsCaptured(p) or BZ.Evade.IsLocked(p)
        or BZ.HipBusy(p) or BZ.Doors.Controls(p)
end
local function control(s,t)
    return not BZ.TimeStop.world and not BZ.Suppressed(s.p) and S.Control(s.p,t) and not BZ.Mandom.TemporalBusy()
end
function P.Sync(s,msg)
    s.dirty=false
    local p=s.p
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_pp_state')
    net.WriteBool(not s.removed)
    if not s.removed then
        net.WriteUInt(s.choice,2); net.WriteUInt(s.focus or 0,2)
        net.WriteFloat(P.cooldown[p] or 0); net.WriteBool(BZ.Suppressed(p))
        net.WriteFloat(s.invasion); net.WriteFloat(s.swap)
        net.WriteBool(s.transit~=nil)
        if s.transit then net.WriteVector(s.transit); s.transit=nil end
        net.WriteString(msg or '')
        for i=1,2 do
            local x=s.slots[i]
            local valid=x and IsValid(x.e)
            net.WriteBool(valid and true or false)
            if valid then
                net.WriteUInt(x.e:EntIndex(),16)
                net.WriteUInt(x.serial,16); net.WriteBool(x.inv); net.WriteUInt(math.ceil(x.hp),12)
                net.WriteBool(x.nav=='blocked')
                net.WriteUInt(x.order or 0,3); net.WriteBool(x.identity~=nil); net.WriteFloat(x.warn or 0)
                net.WriteBool(x.frozen==true); net.WriteUInt(x.grenade and x.grenade.kind or 0,2)
                net.WriteBool(x.dive~=nil); net.WriteUInt(x.mode or P.standard,2)
                -- Only the owner receives this identity, never an NW field
                -- or a continuous position stream.
                if x.mode==P.curious then
                    local q=x.scout
                    if not x.frozen and S.Live(q) and not BZ.Suppressed(p) then
                        net.WriteUInt(q:EntIndex(),16); net.WriteUInt(q:UserID(),32)
                    else net.WriteUInt(0,16) end
                end
            end
        end
    end
    net.Send(p)
end
function P.FX(name,x,body,origin)
    local pos=origin or x.e:GetPos()
    local scene=name=='merge' or name=='fracture' or name=='fusion'
    if scene then
        pos=(x.e:WorldSpaceCenter()+body:WorldSpaceCenter())*.5-Vector(0,0,35)
    end
    local recipients=RecipientFilter()
    recipients:AddPAS(pos)
    recipients:AddPVS(pos)
    recipients:AddPlayer(x.s.p)
    if IsValid(x.target) then recipients:AddPlayer(x.target) end
    net.Start('bz_pp_fx')
    net.WriteUInt(P.events[name],4); net.WriteUInt(x.slot,2)
    net.WriteEntity(x.s.p); net.WriteUInt(x.e:EntIndex(),16); net.WriteUInt(x.serial,16)
    local source=body or BZ.Body(x.original)
    net.WriteUInt(IsValid(source) and source:EntIndex() or 0,16); net.WriteVector(pos)
    if name=='arrival' or name=='birth' then net.WriteFloat(x.forming-P.lockTime) end
    if scene then
        -- Body indices can disappear on Kill. Preserve the first-person
        -- recipient and the shared contact deadline across that snapshot.
        net.WriteUInt(x.target:EntIndex(),16)
        if name=='fusion' then net.WriteFloat(x.warn) end
    end
    if name=='breakup' or name=='explode' or name=='dismiss' then
        -- The actor can leave the PVS in the same snapshot as this packet.
        net.WriteString(x.e:GetModel()); net.WriteUInt(x.e:GetSkin(),10)
        net.WriteFloat(x.e:GetAngles().y); net.WriteUInt(x.e:GetSequence(),16); net.WriteFloat(x.e:GetCycle())
    end
    net.Send(recipients)
end
function P.Use(s,t,redirect)
    if not redirect and s.choice==3 and BZ.Body(s.p)~=s.p then return P.Rescue(s) end
    if not control(s,t) then return false,'busy' end
    if not redirect and s.choice==1 and s.hunter then
        P.Destroy(s.hunter,'dismiss')
        return true,'cancel'
    end
    local target,i=P.Aim(s.p,false,not redirect and s.choice==3,redirect)
    if (redirect or s.choice~=3) and target and P.Protected(target) then return false,'busy' end
    if redirect then
        if not target and i>0 then s.focus=i; return true,'focus' end
        local x=s.slots[s.focus]
        if not x or x.inv or not IsValid(x.e) then return false,'empty' end
        P.Retarget(x,target)
        return true,target and 'bound' or 'cancel'
    end
    if s.choice==1 then
        if t<s.invasion then return false,'busy' end
        target=target or P.LastHit(s)
        if not target then return false,'target' end
        if P.Protected(target) then return false,'busy' end
        local slot=P.FreeSlot(s)
        if not slot then return false,'full' end
        if not P.Spawn(s,slot,target,t,true) then return false,'space' end
    elseif s.choice==2 then
        local slot=P.FreeSlot(s)
        if not slot then return false,'full' end
        if not P.Spawn(s,slot,target,t) then return false,'space' end
    else
        if t<s.swap then return false,'busy' end
        local x=i>0 and s.slots[i] or P.Candidates(s,false)[1]
        if not x then return false,'empty' end
        local plan=P.SwapPlan(s,x)
        if not plan then return false,'space' end
        if not P.Exchange(s,x,plan,t,false) then return false,'space' end
        s.focus=x.slot; s.swap=t+C.swap.cd
    end
    return true
end
local function clearInput(s)
    s.tap=nil; s.action=nil
end
local pending=false
local function queueRescue(s,body,n)
    if s.action and s.action.rescue or not P.CanSave(s) then return end
    s.tap=nil; s.action={tick=n,body=body,rescue=true}; pending=true
end
-- Bind edge survives Z-City clearing user commands while unconscious.
-- The body index ties a delayed packet to this fall, never a later one.
net.Receive('bz_pp_rescue',function(bits,p)
    local s=P.owners[p]
    if bits~=16 or not s or s.choice~=3 then return end
    local body=BZ.Body(p)
    if IsValid(body) and body~=p and body:EntIndex()==net.ReadUInt(16) then queueRescue(s,body,engine.TickCount()) end
end)
local function press(p,key)
    local s=P.owners[p]
    if not s or key~=IN_USE then return end
    local n,t=engine.TickCount(),CurTime()
    if s.keyTick==n or s.rescuedAt and t-s.rescuedAt<.25 then return end
    if s.choice==3 and BZ.Body(p)~=p and not p:KeyDown(IN_WALK) then
        queueRescue(s,BZ.Body(p),n)
        return
    end
    if s.used==n then return end
    s.keyTick=n
    if not control(s,t) then clearInput(s); return end
    local body=BZ.Body(p)
    local alt=p:KeyDown(IN_WALK)
    if body~=p and (not s.tap or s.tap.body~=body or s.tap.alt~=alt or t-s.tap.t>S.C.doubleTap) then
        s.tap={body=body,t=t,alt=alt}
        return
    end
    s.tap=nil; s.action={tick=n,body=body,redirect=alt}; pending=true
end
local function nativeUse(p,e)
    local s=P.owners[p]
    if not s or not IsValid(e) or e:IsWorld() or e.BZParallel or e:IsPlayer() or e:IsRagdoll() then return end
    if s.action and s.action.rescue then return end
    s.used=engine.TickCount()
    clearInput(s)
end
net.Receive('bz_pp_cycle',function(bits,p)
    local s=P.owners[p]
    local t=CurTime()
    if bits~=1 or not s or t<(s.nextCycle or 0) or not control(s,t) then return end
    s.nextCycle=t+.04; clearInput(s)
    local step=net.ReadBool() and -1 or 1
    s.choice=(s.choice-1+step)%3+1
    -- LAST CHANCE must already have been selected before the fall.
    if s.choice==3 and BZ.Body(p)~=p then s.choice=(2+step)%3+1 end
    P.Sync(s)
end)
-- MOVE adds the rendered point and door index for authoritative re-tracing.
net.Receive('bz_pp_order',function(bits,p)
    local t,s=CurTime(),P.owners[p]
    if (bits~=38 and bits~=150) or not s or t<(s.nextOrder or 0) or not control(s,t) then return end
    s.nextOrder=t+.12
    local slot=net.ReadUInt(2)
    local idx=net.ReadUInt(16)
    local serial=net.ReadUInt(16)
    local action=net.ReadUInt(4)
    local hint
    if bits==150 then
        if action~=P.O.MOVE then return end
        hint={pos=Vector(net.ReadFloat(),net.ReadFloat(),net.ReadFloat()),index=net.ReadUInt(16)}
    end
    local x=s.slots[slot]
    if not x or x.dead or x.serial~=serial or not IsValid(x.e) or x.e:EntIndex()~=idx then return end
    local ok,reason
    if action==P.O.ENGAGE and not P.weaponEcho then return end
    if action==P.dismiss then
        clearInput(s)
        P.Destroy(x,'dismiss')
        return
    elseif x.inv then return
    elseif action==P.frag or action==P.flash then
        ok,reason=P.GiveGrenade(x,action==P.frag and 1 or 2)
    elseif action==P.replace then
        ok=P.Spawn(s,slot,nil,t,false,x)
        if not ok then reason='space' end
    elseif P.orders[action] or P.variants[action] then
        ok,reason=P.Command(x,action,hint)
    else return end
    if ok then s.focus=slot; clearInput(s) end
    P.Sync(s,reason)
end)
local function dispatch(s,t)
    if s.tap and (s.tap.body~=BZ.Body(s.p) or t-s.tap.t>S.C.doubleTap or not control(s,t)) then s.tap=nil end
    local a=s.action
    if not a or engine.TickCount()<=a.tick then return end
    s.action=nil
    if a.body~=BZ.Body(s.p) or not a.rescue and s.used==a.tick then return end
    local _,msg=P.Use(s,t,a.redirect)
    P.Sync(s,msg)
end
local nextStep,first=0,0
local work={}
local function tick()
    local t=CurTime()
    local step=t>=nextStep
    if not step and not pending then return end
    pending=false
    for p,s in pairs(P.owners) do
        if not S.Live(p) then P.Remove(p)
        else
            if s.tap or s.action then dispatch(s,t) end
            if s.action then pending=true end
            if step then
                P.CleanFalls(s,t)
                for q,untilTime in pairs(s.marks) do if untilTime<=t or not S.Live(q) then s.marks[q]=nil end end
                if s.suppressed~=BZ.Suppressed(p) then s.suppressed=BZ.Suppressed(p); s.dirty=true end
                for _,x in pairs(s.slots) do work[#work+1]=x end
            end
        end
    end
    if not step then return end
    nextStep=t+C.step
    P.paths=C.pathBudget; P.traces=C.traceBudget
    local count=#work
    -- Rotate the head of the queue, so one crowded corridor cannot monopolise path builds.
    for i=1,count do
        local j=1+(first+i-1)%count
        local x=work[j]
        work[j]=nil
        if not x.dead then
            local ok,err=pcall(P.Update,x,t)
            if not ok then
                P.Destroy(x,'expired')
                ErrorNoHalt('[PARALLEL] actor '..tostring(err)..'\n')
            end
        end
    end
    P.Proximity(t)
    if count>0 then first=(first+1)%count end
    for _,s in pairs(P.owners) do if s.dirty then P.Sync(s) end end
end
local function visibility(p)
    local s=P.owners[p]
    if not s then return end
    for q,untilTime in pairs(s.marks) do
        if untilTime>CurTime() and S.Live(q) then AddOriginToPVS(BZ.Body(q):WorldSpaceCenter()) end
    end
    for _,x in pairs(s.slots) do
        local q=x.scout
        if q and not x.frozen and S.Live(q) then
            local body=BZ.Body(q)
            if not p:TestPVS(body) then AddOriginToPVS(body:WorldSpaceCenter()) end
        end
        if x.dive and IsValid(x.dive.rag) then AddOriginToPVS(x.dive.rag:WorldSpaceCenter()) end
        if IsValid(x.e) and not p:TestPVS(x.e) then AddOriginToPVS(x.e:WorldSpaceCenter()) end
    end
end
local events={EntityFireBullets=P.Shot,['HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]']=P.PhysicalShot,
    ShouldCollide=P.DoorCollision,Tick=tick,KeyPress=press,PlayerUse=nativeUse,SetupPlayerVisibility=visibility,HomigradDamage=P.Confirm}
local function bind(enable)
    if enable and not BZ.Damage.Acquire('paradox',P.Intercept) then return false end
    for name,fn in pairs(events) do
        if enable then hook.Add(name,id,fn,HOOK_HIGH or -1) else hook.Remove(name,id) end
    end
    if not enable then BZ.Damage.Release('paradox') end
    return true
end
function P.Apply(p)
    if not P.HasMesh() or not S.Live(p) or P.owners[p] or S.owners[p] or BZ.Revenant.owners[p] then return false end
    if not next(P.owners) and not bind(true) then return false end
    local s={p=p,choice=1,invasion=0,swap=0,slots={},marks={},falls={},debris={},suppressed=BZ.Suppressed(p)}
    P.owners[p]=s
    BZ.SetAnomalyActive(p,'parallel_paradox',true)
    P.Sync(s)
    return true
end
function P.Suppress(p)
    local s=P.owners[p]
    if not s then return end
    clearInput(s)
    s.clearing=true; s.hits=nil
    P.CleanFalls(s,math.huge); s.marks={}
    for i=1,2 do P.Destroy(s.slots[i],'expired') end
    s.clearing=nil
    P.Sync(s)
end
function P.Remove(p)
    local s=P.owners[p]
    if not s then return false end
    s.removed=true
    P.Suppress(p)
    P.owners[p]=nil
    BZ.SetAnomalyActive(p,'parallel_paradox',false)
    if not next(P.owners) then bind(false) end
    return true
end
local function gone(p,disconnect)
    P.ForgetKiller(p,disconnect==true)
    P.Remove(p)
    for _,s in pairs(P.owners) do
        if s.marks[p] then
            s.marks[p]=nil
            if IsValid(p) and IsValid(s.p) then
                net.Start('bz_pp_reveal')
                net.WriteUInt(p:EntIndex(),16); net.WriteUInt(p:UserID(),32); net.WriteFloat(0)
                net.Send(s.p)
            end
        end
        if s.hits then s.hits[p]=nil end
        for i=1,2 do
            local x=s.slots[i]
            if x and x.mode==P.curious and x.roam and x.roam.person==p then
                P.Retarget(x,nil,P.O.MIMIC,nil,P.curious)
            elseif x and x.target==p then
                if x.inv then P.Destroy(x,'dismiss') else P.Retarget(x,nil,x.search and P.O.HUNT) end
            end
        end
    end
end
function P.Reset()
    P.ResetShock()
    for p in pairs(P.owners) do P.Remove(p) end
    P.Silence()
    pending=false; nextStep=0; work={}
end
local function resetRound()
    P.Reset()
    P.cooldown={}
end
for _,event in ipairs({'PlayerDeath','PlayerSilentDeath'}) do hook.Add(event,id,gone) end
hook.Add('PlayerDisconnected',id,function(p) gone(p,true); P.cooldown[p]=nil end)
hook.Add('PlayerSpawn',id,function(p) if not OverrideSpawn then gone(p) end end)
for _,event in ipairs({'PreCleanupMap','PostCleanupMap','ShutDown','ZB_EndRound','ZB_PreRoundStart','OnReloaded'}) do hook.Add(event,id,resetRound) end
include('bizarre/paradox/sv_debug.lua')
