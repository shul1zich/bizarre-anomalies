local T=BZ.TimeStop
local id='BZ.TS.World'
local function pauseOrg(q,e)
    local list=hg and hg.organism and hg.organism.list
    local org=list and list[e]
    if not org or org.owner~=e then return end
    q.org[e]=org
    list[e]=nil -- remove from the native 10 Hz simulation only, keep e.organism intact
end
local function releaseOrg(q,e)
    local org=q.org[e]
    if not org then return end
    q.org[e]=nil
    local list=hg and hg.organism and hg.organism.list
    if list and IsValid(e) and e.organism==org and org.owner==e and not list[e] then list[e]=org end
end
local function holdGrenade() return true end
local function releaseObject(q,e,s)
    q.objects[e]=nil
    for phys,state in pairs(s.bones) do T.Safe(T.Unpin,phys,state) end
    releaseOrg(q,e)
    if not IsValid(e) then return end
    local elapsed=CurTime()-s.start
    if s.grenade then
        if e.Think==holdGrenade then e.Think=s.originalThink end
        if isnumber(e.timer) then e.timer=e.timer+math.min(elapsed,math.max(0,CurTime()-e.timer)) end
        if isnumber(e.CreateTime) then e.CreateTime=e.CreateTime+elapsed end
    end
    if s.rate then e:SetPlaybackRate(s.rate) end
    if s.move and e:GetMoveType()==MOVETYPE_NONE then
        e:SetMoveType(s.move)
        e:SetLocalVelocity(s.v)
        if s.av then e:SetLocalAngularVelocity(s.av) end
    end
    if s.think then
        e:RemoveEFlags(EFL_NO_THINK_FUNCTION)
        if isnumber(s.nextThink) and s.nextThink>0 then e:NextThink(s.nextThink+elapsed)
        elseif e:IsNPC() or s.grenade or e:IsScripted() then e:NextThink(CurTime()) end
    end
end
local function pauseObject(q,e)
    if not IsValid(e) or e:IsPlayer() or e:IsWorld() or e.BZPocket or q.objects[e] or q.free[e] then return end
    local mt=e:GetMoveType()
    local npc=e:IsNPC() or e:IsNextBot()
    local rag=e:IsRagdoll()
    local class=e:GetClass()
    local grenade=class:find('^ent_hg_grenade') or (e.timeToBoom and e.Arm)
    local mover=mt==MOVETYPE_PUSH or mt==MOVETYPE_FLY or mt==MOVETYPE_FLYGRAVITY or mt==MOVETYPE_STEP
    local physical=rag or mt==MOVETYPE_VPHYSICS
    if not npc and not grenade and not mover and not physical then return end
    if e:IsWeapon() and IsValid(e:GetOwner()) then return end
    if rag then
        local p=BZ.PlayerOfBody(e)
        if p and not T.Frozen(p) then return end
    end
    if IsValid(e:GetParent()) and not grenade then return end
    if e:IsVehicle() and IsValid(e:GetDriver()) and not T.Frozen(e:GetDriver()) then return end
    local s={start=CurTime(),bones={},grenade=grenade}
    q.objects[e]=s
    if grenade and isfunction(e.Think) then
        s.originalThink=rawget(e:GetTable(),'Think')
        e.Think=holdGrenade
    end
    if e.organism then pauseOrg(q,e) end
    if physical then
        for i=0,e:GetPhysicsObjectCount()-1 do T.Pin(e:GetPhysicsObjectNum(i),s.bones) end
    end
    if npc or mover then
        s.move,s.v=mt,e:GetVelocity()
        if e.GetLocalAngularVelocity and e.SetLocalAngularVelocity then
            s.av=e:GetLocalAngularVelocity(); e:SetLocalAngularVelocity(angle_zero)
        end
        e:SetLocalVelocity(vector_origin); e:SetMoveType(MOVETYPE_NONE)
    end
    if (npc or mover) and e.GetPlaybackRate then s.rate=e:GetPlaybackRate(); e:SetPlaybackRate(0) end
    if (npc or mover or grenade or e:IsScripted()) and not e:IsEFlagSet(EFL_NO_THINK_FUNCTION) then
        s.nextThink=e:GetInternalVariable('m_flNextThink')
        s.think=true; e:AddEFlags(EFL_NO_THINK_FUNCTION)
    end
end
local function lockPlayer(q,p)
    if q.players[p] or not IsValid(p) or not p:Alive() then return end
    local s={view=p:EyeAngles(),rate=p:GetPlaybackRate(),body=BZ.Body(p)}
    q.players[p]=s
    pauseOrg(q,p)
    p:SetPlaybackRate(0)
    if p.SteamID64 then
        local name='FloorReload_'..p:SteamID64()
        if timer.Exists(name) and timer.TimeLeft(name)>0 then timer.Pause(name); s.reload=name end
    end
    for _,w in ipairs(p:GetWeapons()) do T.HoldWeapon(q,w) end
    if s.body~=p then pauseObject(q,s.body) end
    local car=p:GetVehicle()
    if IsValid(car) then pauseObject(q,car) end
end
function T.UnlockPlayer(q,p)
    local state=q.players[p]
    q.players[p]=nil
    releaseOrg(q,p)
    if state and state.reload and timer.Exists(state.reload) and timer.TimeLeft(state.reload)<=0 then
        timer.UnPause(state.reload)
    end
    if state and IsValid(p) and p:GetPlaybackRate()==0 then p:SetPlaybackRate(state.rate) end
    for w,s in pairs(q.weapons) do
        if s.owner==p then q.weapons[w]=nil; T.Safe(T.ReleaseWeapon,w,s) end
    end
end
local function bind(q,name,fn)
    q.hooks[name]=true
    hook.Add(name,id,fn,HOOK_HIGH or -1)
end
local function deny(p) if T.Frozen(p) then return false end end
local function interact(p,e)
    if T.Frozen(p) then return false end
    if not IsValid(e) or not T.world or not T.world.mobile[p] then return end
    local q=T.world
    local s=q.objects[e]
    if s and not s.grenade and not e:IsRagdoll() and not e:IsNPC() and not e:IsNextBot() then
        releaseObject(q,e,s)
        q.free[e]=p
    end
end
local function dropped(_,e)
    local q=T.world
    if not q or not IsValid(e) then return end
    local held=q.weapons[e]
    if held then q.weapons[e]=nil; T.ReleaseWeapon(e,held) end
    q.free[e]=nil; q.fresh[e]=true
end
function T.Pause(q)
    q.hooks,q.fresh,q.free,q.org,q.objects,q.players,q.weapons={},{},{},{},{},{},{}
    q.hits,q.count,q.carry={},0,{}
    T.HoldBullets(q)
    BZ.Damage.Acquire('timestop',T.Damage)
    bind(q,'EntityTakeDamage',T.Damage)
    bind(q,'Player Spawn',function(p)
        if not OverrideSpawn then q.fresh[p]=true end
    end)
    bind(q,'EntityFireBullets',T.Fire)
    bind(q,'OnEntityCreated',function(e) q.fresh[e]=true end)
    bind(q,'PlayerUse',function(p,e)
        if T.Frozen(p) then return false end
        if IsValid(e) and (e:IsWeapon() or e:IsVehicle() or e:GetClass():find('door',1,true)
            or (q.objects[e] and q.objects[e].move==MOVETYPE_PUSH)) then interact(p,e) end
    end)
    bind(q,'PlayerCanPickupWeapon',function(p,w)
        -- Let Spawn/Give build a new native inventory before lockPlayer captures it.
        if q.players[p] then return false end
        if q.mobile[p] then interact(p,w) end
    end)
    bind(q,'GravGunOnPickedUp',interact)
    bind(q,'OnPlayerPhysicsPickup',interact)
    bind(q,'OnPhysgunPickup',interact)
    bind(q,'PhysgunDrop',dropped)
    bind(q,'OnPlayerPhysicsDrop',dropped)
    bind(q,'GravGunOnDropped',dropped)
    bind(q,'PlayerDroppedWeapon',dropped)
    bind(q,'WeaponEquip',function(w,p)
        local state=q.weapons[w]
        if state and state.owner~=p then
            q.weapons[w]=nil
            T.ReleaseWeapon(w,state)
        end
        if q.objects[w] then releaseObject(q,w,q.objects[w]) end
        if q.players[p] then T.HoldWeapon(q,w) end
    end)
    for _,event in ipairs({'Should Fake Up','CanPlayerEnterVehicle','PlayerNoClip','PlayerCanLegAttack','PhysgunPickup','GravGunPickupAllowed'}) do
        bind(q,event,deny)
    end
    bind(q,'PlayerDropWeapon',function(p) if T.Frozen(p) then return true end end)
    bind(q,'PlayerSwitchWeapon',function(p) if q.players[p] then return true end end)
    bind(q,'StartCommand',function(p,cmd)
        local s=q.players[p]
        if s then T.LockCommand(cmd,s.view) end
    end)
    bind(q,'SetupMove',function(p,mv)
        if q.players[p] then mv:SetForwardSpeed(0); mv:SetSideSpeed(0); mv:SetUpSpeed(0) end
    end)
    bind(q,'Move',function(p,mv)
        if q.players[p] then mv:SetVelocity(vector_origin); return true end
    end)
    bind(q,'Org Think',function(p) if q.org[p] then return true end end)
    bind(q,'EntityEmitSound',function(data)
        local e=data.Entity
        if q.players[e] or q.objects[e] or q.weapons[e] then return false end
    end)
    for _,p in ipairs(player.GetAll()) do if T.Frozen(p) then lockPlayer(q,p) end end
    for _,e in ipairs(ents.GetAll()) do pauseObject(q,e) end
end
function T.Step(q,t)
    for p,untilTime in pairs(q.mobile) do
        if t>=untilTime or not T.Live(p) or not T.owners[p] or BZ.Suppressed(p) then
            q.mobile[p]=nil
            lockPlayer(q,p)
            for e,who in pairs(q.free) do if who==p then q.free[e]=nil; q.fresh[e]=true end end
            q.carry[p]=nil
        else
            -- Z-City hands use CarryEnt instead of Source's physics pickup hooks.
            local w=p:GetActiveWeapon()
            local held=IsValid(w) and w.CarryEnt or nil
            if q.carry[p]~=held then
                local previous=q.carry[p]
                if previous and q.free[previous]==p then dropped(p,previous) end
                q.carry[p]=held
                if held then interact(p,held) end
            end
        end
    end
    for e in pairs(q.fresh) do
        q.fresh[e]=nil
        if IsValid(e) then
            if e:IsPlayer() then
                if T.Frozen(e) then lockPlayer(q,e) end
            else pauseObject(q,e) end
        end
    end
    for p,s in pairs(q.players) do
        if IsValid(p) then
            local body=BZ.Body(p)
            if body~=s.body then
                s.body=body
                if body~=p then pauseObject(q,body) end
            end
        end
    end
end
function T.Thaw(q,discard)
    for name in pairs(q.hooks) do hook.Remove(name,id) end
    T.Safe(BZ.Damage.Release,'timestop')
    T.Safe(T.ReleaseBullets,q,CurTime())
    for w,s in pairs(q.weapons) do T.Safe(T.ReleaseWeapon,w,s) end
    q.weapons={}
    for p in pairs(q.players) do T.Safe(T.UnlockPlayer,q,p) end
    for e,s in pairs(q.objects) do T.Safe(releaseObject,q,e,s) end
    for e in pairs(q.org) do T.Safe(releaseOrg,q,e) end
    -- A temporary WOU prop must not expire in mid-air during the pause.
    for _,f in ipairs(BZ.WOU and BZ.WOU.flights or {}) do
        local dt=CurTime()-math.max(q.start,f.started or q.start)
        for _,k in ipairs({'started','ends','sampleAt'}) do if f[k] then f[k]=f[k]+dt end end
    end
    if not discard then for _,h in ipairs(q.hits) do T.Safe(T.Replay,h) end end
end
