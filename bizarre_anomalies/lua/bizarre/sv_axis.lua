local A=BZ.Axis
local id='BZ.Axis'
local pending={}
local observed=setmetatable({},{__mode='k'})
for _,v in ipairs({'state','intent','effect','debug','verify','observe'}) do util.AddNetworkString('bz_axis_'..v) end
include('bizarre/axis/sv_ragdoll.lua')
include('bizarre/axis/sv_steps.lua')
include('bizarre/axis/sv_hitboxes.lua')
include('bizarre/axis/sv_hit_debug.lua')
include('bizarre/axis/sv_ballistics.lua')

-- A snapshot on grant, turn, pause or interruption. No stream of view
-- angles. A late join gets the same time base and doesn't replay old effects.
local function vec(v) net.WriteFloat(v.x); net.WriteFloat(v.y); net.WriteFloat(v.z) end
local function snapshot(s,to,private,joining,omit)
    net.Start('bz_axis_state')
    net.WriteEntity(s.p); net.WriteBool(not s.removed)
    if not s.removed then
        net.WriteBool(s.active==true); net.WriteBool(s.paused~=nil); net.WriteBool(s.duck==true)
        vec(s.up)
        if s.paused then net.WriteFloat(s.paused) end
        net.WriteBool(s.birth==true or joining)
        if s.birth or joining then
            for _,v in ipairs({s.lo,s.hi,s.dl,s.dh,s.eye,s.lowEye}) do vec(v) end
        end
        local r=s.turn
        net.WriteBool(r~=nil)
        if r then
            vec(r.from); vec(r.to); vec(r.axis)
            net.WriteFloat(r.start); net.WriteFloat(r.duration)
            net.WriteBool(r.free==true); net.WriteBool(r.duck==true)
            net.WriteBool(r.outer==true); net.WriteBool(r.catch==true); net.WriteBool(r.curve==true)
            net.WriteBool(r.reverse==true); net.WriteBool(r.hold~=nil)
            if r.hold then net.WriteFloat(r.hold) end
            net.WriteBool(private and not r.free)
            if private and not r.free then
                vec(r.origin); vec(r.contact); vec(r.carry); vec(r.drift); vec(r.exit)
                if r.outer then vec(r.edge)
                elseif not r.catch then vec(r.forward); net.WriteFloat(r.height); net.WriteFloat(r.radius)
                    -- Signed distance suffices to reconstruct the plane.
                    net.WriteFloat(r.plane and (r.origin-r.plane):Dot(r.from) or r.height) end
            end
        end
    end
    if omit then net.SendOmit(s.p) elseif to then net.Send(to) else net.Broadcast() end
end
function A.Sync(s,to)
    if not to then A.Hits.Track(s) end
    if not IsValid(s.p) then return end
    -- A state packet referencing a player not created on this client yet
    -- decodes as NULL. The PVS marker lets that client request a fresh copy.
    if not to and s.p.SetNW2Bool and s.advertised~=(s.active==true and not s.removed) then
        s.advertised=s.active==true and not s.removed
        s.p:SetNW2Bool('BZ.Axis.active',s.advertised)
    end
    -- Observers need rotation and posture only. Never broadcast trajectory
    -- coordinates across the map. The owner predicts the swept path.
    if not to and s.turn and not s.turn.free and not s.p:IsBot() then
        snapshot(s,s.p,true,false,false)
        snapshot(s,nil,false,false,true)
    else
        snapshot(s,to,to==s.p,to~=nil,false)
    end
end
local function effect(s,kind,x,n,value)
    net.Start('bz_axis_effect')
    net.WriteEntity(s.p); net.WriteUInt(kind,3)
    if kind==1 or kind==2 then
        net.WriteVector(x); net.WriteNormal(n); net.WriteFloat(value)
        net.WriteFloat(CurTime())
        local nearby=RecipientFilter()
        nearby:AddPVS(x); nearby:AddPVS(s.p:GetPos()); nearby:AddPlayer(s.p)
        net.Send(nearby)
    else net.Send(s.p) end
end
function A.Contact(s,r)
    if r.catch or r.curve or r.angle<8 or CurTime()<(s.dustAt or 0) then return end
    s.dustAt=CurTime()+.15
    local _,offset=A.Box(s,r.from,r.duck)
    effect(s,1,r.origin-offset,r.from,r.angle)
end
function A.Land(s,pos,n,speed)
    local p=s.p
    if not p:Alive() then return end
    effect(s,2,pos,n,speed)
    -- Move returns true, so the engine's CheckFalling was bypassed.
    local wet=p:WaterLevel()>0
    if not hook.Run('OnPlayerHitGround',p,wet,false,speed) and not wet and speed>580 and p:Alive() then
        local damage=hook.Run('GetFallDamage',p,speed)
        if isnumber(damage) and damage>0 then
            local d=DamageInfo()
            d:SetDamage(damage); d:SetDamageType(DMG_FALL)
            d:SetAttacker(game.GetWorld()); d:SetInflictor(game.GetWorld()); d:SetDamagePosition(pos)
            p:TakeDamageInfo(d)
        end
    end
end
-- Event-only diagnostics. Preserve the last stop across activations,
-- independently of motion prediction's transient rejection reason.
function A.Record(s,reason,stopped)
    s.event=reason
    if stopped then s.lastStop=reason end
    if s.debug then
        print(('[OFF AXIS %.3f] %s #%d %s | normal=%s'):format(
            CurTime(),tostring(s.p),s.grant,reason,tostring(A.Up(s,CurTime()))))
    end
end
local function clear(s,mv,n)
    local p=s.p
    local low
    if s.active and IsValid(p) and p:Alive() and not p:InVehicle() and not IsValid(p.FakeRagdoll) then
        local x=mv and mv:GetOrigin() or p:GetPos()
        local y,trapped
        y,low,trapped=A.Exit(s,x,n or A.Up(s,CurTime()))
        -- Some horizontal crawlspaces cannot fit even an upright duck hull.
        -- Release as a native physical body, never warp to the far side.
        if trapped and hg and hg.Fake then
            s.exiting=true
            hg.Fake(p,nil,true,true)
            s.exiting=nil
        end
        if mv then mv:SetOrigin(y)
        elseif x:DistToSqr(y)>.001 then p:SetPos(y) end
        if not mv and not IsValid(p.FakeRagdoll) then
            local a=p:EyeAngles()
            p:SetEyeAngles(Angle(a.p,a.y,0))
        end
    end
    A.Untrack(s)
    A.Restore(s,low)
    A.Forget(s)
    s.up=vector_up; s.active=false; s.turn=nil; s.paused=nil
end
function A.Abort(s,mv,n,reason)
    A.Record(s,'emergency: '..reason,true)
    -- A door, prop or other player entered a previously clear path.
    clear(s,mv,n)
    mv:SetVelocity(A.Limit(mv:GetVelocity(),s.p:GetRunSpeed()))
    s.reason=reason
    A.Sync(s); effect(s,0)
end
function A.World(s,reason)
    if not s.active then return end
    A.Record(s,reason or 'toggle off',true)
    local p=s.p
    if IsValid(p.FakeRagdoll) or s.paused or p:InVehicle() or A.Up(s,CurTime()).z>.99999 then
        clear(s)
    else
        local r=A.Turn(A.Up(s,CurTime()),vector_up,p:EyeAngles():Forward(),CurTime())
        s.up=r.from; r.free=true; r.duck=s.duck or p:Crouching()
        s.turn=r
    end
    A.Sync(s); effect(s,3)
end
local function busy(p)
    return BZ.Mandom.IsProtected(p) or BZ.TimeStop.Frozen(p) or BZ.Erasure.IsActive(p)
        or BZ.Erasure.IsAffected(p) or BZ.Puppet.IsBusy(p) or BZ.Evade.IsCaptured(p)
        or BZ.Evade.IsLocked(p) or BZ.HipBusy(p) or BZ.Doors.Controls(p)
end
net.Receive('bz_axis_observe',function(_,viewer)
    local p=net.ReadEntity()
    local s=A.owners[p]
    if not s or not s.active or viewer==p then return end
    local seen=observed[viewer] or setmetatable({},{__mode='k'})
    if (seen[p] or 0)>CurTime() then return end
    observed[viewer]=seen
    seen[p]=CurTime()+.3
    A.Sync(s,viewer)
end)
-- Only an unacknowledged client prediction asks for a fresh snapshot.
-- Never trust a client-supplied normal, position or speed.
net.Receive('bz_axis_verify',function(_,p)
    local s=A.owners[p]
    if not s or CurTime()<(s.checkAt or 0) then return end
    s.checkAt=CurTime()+.5
    A.Record(s,'prediction resync')
    A.Sync(s,p)
end)
net.Receive('bz_axis_intent',function(_,p)
    local s=A.owners[p]
    if not s or not p:Alive() or p:InVehicle() then return end
    local t=CurTime()
    if t<(s.attempt or 0) then return end
    s.attempt=t+A.debounce
    if s.active then
        if not (s.turn and s.turn.free) then A.World(s) end
        return
    end
    if p:GetMoveType()~=MOVETYPE_WALK or IsValid(p.FakeRagdoll) or IsValid(p.FakeRagdollOld)
        or p:WaterLevel()>=2 or p:IsFrozen() or BZ.Suppressed(p) or busy(p)
        or not BZ.Schultz.Control(p,t) then
        s.reason='control'; A.Record(s,'activation blocked'); effect(s,0)
        return
    end
    A.Forget(s)
    for k,v in pairs(A.New(p)) do s[k]=v end
    s.active=true; s.duck=p:Crouching(); s.floor=p:OnGround() and game.GetWorld() or nil
    s.birth=true; A.Sync(s); s.birth=nil
    A.Record(s,'toggle on')
    effect(s,4)
end)
local function stopReason(p,frozen)
    if BZ.Suppressed(p) then return 'FINAL REQUIEM' end
    if p:InVehicle() then return 'vehicle' end
    if frozen or IsValid(p.FakeRagdoll) then return end
    local mode=p:GetMoveType()
    if mode==MOVETYPE_NOCLIP then
        -- hg.SetFreemove uses a temporary noclip hull while getting up.
        if OverrideSpawn or IsValid(p.FakeRagdollOld) or IsValid(p.OldRagdoll) then return end
        return 'noclip'
    end
    if mode==MOVETYPE_LADDER then return 'ladder' end
    if p:WaterLevel()>=2 then return 'submerged' end
end
local serial=0
local function tick()
    for p,s in pairs(A.owners) do
        if not IsValid(p) or not p:Alive() then
            A.Remove(p,IsValid(p) and 'death (tick)' or 'invalid owner')
        elseif s.active then
            local frozen=busy(p) or (not IsValid(p.FakeRagdoll) and p:IsFrozen())
            local reason=stopReason(p,frozen)
            if reason then
                A.Suppress(p,reason)
            elseif frozen then
                if not s.paused then A.RestoreGrip(s);s.paused=CurTime(); A.Record(s,'paused'); A.Sync(s) end
            else
                if s.paused then
                    if s.turn then
                        local elapsed=CurTime()-s.paused
                        s.turn.start=s.turn.start+elapsed
                        if s.turn.hold then s.turn.hold=s.turn.hold+elapsed end
                    end
                    s.paused=nil; A.Record(s,'resumed'); A.Sync(s)
                end
                A.RagTick(s)
            end
            A.Hits.Track(s)
        end
    end
end
function A.Apply(p)
    if not BZ.Schultz.Live(p) or A.owners[p] or BZ.Suppressed(p) then return false end
    if not next(A.owners) then hook.Add('Tick',id,tick) end
    local s=A.New(p)
    serial=serial+1; s.grant=serial
    A.owners[p]=s
    A.WalkersChanged()
    A.Record(s,'granted')
    BZ.SetAnomalyActive(p,'off_axis',true)
    s.birth=true; A.Sync(s); s.birth=nil
    return true
end
function A.Suppress(p,reason)
    local s=A.owners[p]
    if s and s.active then
        A.Record(s,reason or (BZ.Suppressed(p) and 'FINAL REQUIEM' or 'suppressed'),true)
        clear(s); A.Sync(s)
    end
end
function A.Remove(p,reason)
    local s=A.owners[p]
    if not s then return false end
    A.Record(s,type(reason)=='string' and reason or 'removed',true)
    clear(s); s.removed=true; A.owners[p]=nil
    A.WalkersChanged()
    BZ.SetAnomalyActive(p,'off_axis',false)
    A.Sync(s)
    if not next(A.owners) then hook.Remove('Tick',id) end
    return true
end
local function reset(reason)
    A.Hits.ClearDebug()
    for p in pairs(A.owners) do A.Remove(p,reason or 'reload') end
    pending={}
    hook.Remove('SetupMove',id..'.join')
end
A.Reset=reset
-- MANDOM stores hulls. Only resume a frame belonging to this exact grant.
function A.Snapshot(p,q)
    local s=A.owners[p]
    if not s or not s.active then return end
    q.axis={grant=s.grant,normal=A.Up(s,CurTime()),lo=s.lo,hi=s.hi,dl=s.dl,dh=s.dh,
        eye=s.eye,lowEye=s.lowEye,radius=s.radius}
end
function A.Rewind(p,q)
    local s=A.owners[p]
    if not q.axis then
        if s and s.active then
            A.Record(s,'MANDOM inactive frame',true)
            A.Untrack(s); A.Restore(s,q.ducking); A.Forget(s)
            s.active=false; s.turn=nil; s.up=vector_up
            A.Sync(s)
        end
        return
    end
    local old=q.axis
    if not s or s.grant~=old.grant or BZ.Suppressed(p) then
        local temp={p=p,lo=old.lo,hi=old.hi,dl=old.dl,dh=old.dh,eye=old.eye,lowEye=old.lowEye,
            radius=old.radius,active=true,hull=q.axis.normal,up=q.axis.normal,duck=q.ducking}
        clear(temp)
        return
    end
    A.Forget(s)
    s.active=true; s.turn=nil; s.up=q.axis.normal
    A.Record(s,'MANDOM active frame')
    s.hull=nil
    if not q.rag then A.Hull(s,s.up,q.ducking) end
    A.Sync(s)
end
hook.Add('PlayerSpawn',id,function(p)
    if not OverrideSpawn then A.Remove(p,'PlayerSpawn') end
end)
hook.Add('PlayerInitialSpawn',id,function(p)
    if not next(A.owners) then return end
    pending[p]=true
    hook.Add('SetupMove',id..'.join',function(who,_,cmd)
        if not pending[who] or cmd:IsForced() then return end
        pending[who]=nil
        if not next(pending) then hook.Remove('SetupMove',id..'.join') end
        for _,s in pairs(A.owners) do A.Sync(s,who) end
    end)
end)
hook.Add('PlayerDisconnected',id..'.join',function(p)
    pending[p]=nil
    if not next(pending) then hook.Remove('SetupMove',id..'.join') end
end)
for _,v in ipairs({'PlayerDeath','PlayerSilentDeath','PlayerDisconnected'}) do
    hook.Add(v,id,function(p) A.Remove(p,v) end)
end
for _,v in ipairs({'PreCleanupMap','PostCleanupMap','ShutDown','OnReloaded','ZB_EndRound','ZB_PreRoundStart'}) do
    hook.Add(v,id,function() reset(v) end)
end
include('bizarre/axis/sv_admin.lua')
