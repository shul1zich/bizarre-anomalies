local A=BZ.Axis
local id='BZ.Axis'
local pending={}
for _,v in ipairs({'state','intent','effect','debug'}) do util.AddNetworkString('bz_axis_'..v) end
include('bizarre/axis/sv_ragdoll.lua')

-- A complete snapshot on grant/turn/landing/interrupt. No stream of view
-- angles. A late join gets the same time base and doesn't replay old effects.
local function vec(v) net.WriteFloat(v.x); net.WriteFloat(v.y); net.WriteFloat(v.z) end
local function snapshot(s,to,private,joining,omit)
    net.Start('bz_axis_state')
    net.WriteEntity(s.p); net.WriteBool(not s.removed)
    if not s.removed then
        net.WriteBool(s.active==true); net.WriteBool(s.paused~=nil); net.WriteBool(s.duck==true)
        vec(s.up); net.WriteFloat(s.next)
        if s.paused then net.WriteFloat(s.paused) end
        net.WriteBool(s.birth==true or joining)
        if s.birth or joining then
            for _,v in ipairs({s.lo,s.hi,s.dl,s.dh,s.eye,s.lowEye}) do vec(v) end
        end
        local r=s.turn
        net.WriteBool(r~=nil)
        if r then
            vec(r.from); vec(r.to); vec(r.axis)
            net.WriteFloat(r.start); net.WriteFloat(r.travel)
            net.WriteBool(r.free==true); net.WriteBool(r.duck==true)
            net.WriteBool(private and not r.free)
            if private and not r.free then
                vec(r.origin); vec(r.target); vec(r.feet); vec(r.inertia); vec(r.carry)
                net.WriteFloat(r.speed); net.WriteFloat(r.distance); net.WriteBool(r.grounded)
            end
        end
    end
    if omit then net.SendOmit(s.p) elseif to then net.Send(to) else net.Broadcast() end
end
function A.Sync(s,to)
    if not IsValid(s.p) then return end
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
    if IsValid(p) and IsValid(p.FakeRagdoll) then s.hull=nil end
    A.Restore(s,low)
    s.up=vector_up; s.active=false; s.turn=nil; s.paused=nil
end
function A.Abort(s,mv,n)
    -- A door, prop or other player entered a previously clear path.
    clear(s,mv,n)
    mv:SetVelocity(A.Limit(mv:GetVelocity(),s.p:GetRunSpeed()))
    s.reason='interrupted'
    A.Sync(s); effect(s,0)
end
function A.World(s)
    if not s.active then return end
    local p=s.p
    if IsValid(p.FakeRagdoll) or s.paused or p:InVehicle() then
        clear(s)
    else
        local r=A.Turn(A.Up(s,CurTime()),vector_up,p:EyeAngles():Forward(),CurTime())
        r.free=true; r.duck=s.duck or p:Crouching(); r.travel=r.duration
        s.turn=r
    end
    A.Sync(s); effect(s,3)
end
local function busy(p)
    return BZ.Mandom.IsProtected(p) or BZ.TimeStop.Frozen(p) or BZ.Erasure.IsActive(p)
        or BZ.Erasure.IsAffected(p) or BZ.Puppet.IsBusy(p) or BZ.Evade.IsCaptured(p)
        or BZ.Evade.IsLocked(p) or BZ.HipBusy(p) or BZ.Doors.Controls(p)
end
local function request(s,t)
    local p=s.p
    if s.paused or s.turn or t<s.next then return nil,'interval' end
    if p:GetMoveType()~=MOVETYPE_WALK or IsValid(p.FakeRagdoll) or p:WaterLevel()>=2
        or p:IsFrozen() or BZ.Suppressed(p) or busy(p) or not BZ.Schultz.Control(p,t) then return nil,'control' end
    return A.Select(s,p:EyeAngles():Forward(),t)
end
net.Receive('bz_axis_intent',function(_,p)
    local s=A.owners[p]
    if not s or not p:Alive() or p:InVehicle() then return end
    local t=CurTime()
    if net.ReadBool() then
        if not (s.turn and s.turn.free) then A.World(s) end
        return
    end
    if t<(s.attempt or 0) then return end
    s.attempt=t+.12
    if not s.active and not IsValid(p.FakeRagdoll) and not IsValid(p.FakeRagdollOld) and t>=s.next then
        local fresh=A.New(p)
        for k,v in pairs(fresh) do if k~='next' and k~='up' then s[k]=v end end
        s.birth=true
    end
    local r,reason=request(s,t)
    s.reason=reason
    if not r then s.birth=nil; effect(s,0); return end
    r.carry=A.Limit(A.Plane(p:GetVelocity(),r.from),p:GetRunSpeed())
    s.turn=r; s.active=true; s.next=t+A.interval
    A.Sync(s); s.birth=nil
    effect(s,1,r.target,r.to,r.travel)
end)
local serial=0
local function tick()
    for p,s in pairs(A.owners) do
        if not IsValid(p) or not p:Alive() then
            A.Remove(p)
        elseif s.active then
            local frozen=busy(p)
            if BZ.Suppressed(p) or p:InVehicle() or (not IsValid(p.FakeRagdoll) and not frozen
                and (p:WaterLevel()>=2 or p:GetMoveType()==MOVETYPE_NOCLIP or p:GetMoveType()==MOVETYPE_LADDER)) then
                A.Suppress(p)
            elseif frozen then
                if not s.paused then s.paused=CurTime(); A.Sync(s) end
            else
                if s.paused then
                    if s.turn then s.turn.start=s.turn.start+CurTime()-s.paused end
                    s.paused=nil; A.Sync(s)
                end
                A.RagTick(s)
            end
        end
    end
end
function A.Apply(p)
    if not BZ.Schultz.Live(p) or A.owners[p] or BZ.Suppressed(p) then return false end
    if not next(A.owners) then hook.Add('Tick',id,tick) end
    local s=A.New(p)
    serial=serial+1; s.grant=serial
    A.owners[p]=s
    BZ.SetAnomalyActive(p,'off_axis',true)
    s.birth=true; A.Sync(s); s.birth=nil
    return true
end
function A.Suppress(p)
    local s=A.owners[p]
    if s and s.active then clear(s); A.Sync(s) end
end
function A.Remove(p)
    local s=A.owners[p]
    if not s then return false end
    clear(s); s.removed=true; A.owners[p]=nil
    BZ.SetAnomalyActive(p,'off_axis',false)
    A.Sync(s)
    if not next(A.owners) then hook.Remove('Tick',id) end
    return true
end
function A.Reset()
    for p in pairs(A.owners) do A.Remove(p) end
    pending={}
    hook.Remove('SetupMove',id..'.join')
end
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
            A.Untrack(s); A.Restore(s,q.ducking)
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
    s.active=true; s.turn=nil; s.up=q.axis.normal
    s.hull=nil
    if not q.rag then A.Hull(s,s.up,q.ducking) end
    A.Sync(s)
end
hook.Add('PlayerSpawn',id,function(p)
    if not OverrideSpawn then A.Remove(p) end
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
    hook.Add(v,id,function(p) A.Remove(p) end)
end
for _,v in ipairs({'PreCleanupMap','PostCleanupMap','ShutDown','OnReloaded','ZB_EndRound','ZB_PreRoundStart'}) do
    hook.Add(v,id,A.Reset)
end
include('bizarre/axis/sv_admin.lua')
