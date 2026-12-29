local E,C,D=BZ.Erasure,BZ.ErasureConfig,BZ.Damage
local ID='BZ.Erasure'
local sessions,affected,ready,grants,pending={},{},{},{},{}
local cooldownTimers={}
local skipReady,skipTimers,previews={},{},{}
local clearSkip
local serial=0
local finish,bind,unbind,bindLife,unbindLife
local function alive(p) return IsValid(p) and p:IsPlayer() and not p.BZPocket and not p.BZPocketLink and p:Alive() end
local function playerOf(e)
    local p=BZ.PlayerOfBody(e)
    if IsValid(p) then return p end
    if IsValid(e) and IsValid(e.ply) and e.ply:IsPlayer() and BZ.Body(e.ply)==e then return e.ply end
end
function E.IsActive(p) return sessions[p]~=nil end
function E.IsAffected(p) return affected[p]~=nil end
local function blocked(p)
    return (BZ.Mandom and BZ.Mandom.IsProtected(p))
        or (BZ.Evade and (BZ.Evade.IsCaptured(p) or BZ.Evade.IsLocked(p)))
        or (BZ.Puppet and BZ.Puppet.IsBusy(p)) or (BZ.HipBusy and BZ.HipBusy(p))
        or (BZ.Debt and BZ.Debt.IsLocked(p))
end
local function eligible(p)
    return alive(p) and BZ.Body(p)==p and not IsValid(p.OldRagdoll) and not IsValid(p.FakeRagdollOld) and not p:InVehicle()
        and p:GetMoveType()==MOVETYPE_WALK and not p:GetNWBool('BZ.Erasure.Active',false)
        and p:GetMaterial()~='NULL' and not p.Abnormalties_Invisible
        and not (p.organism and (p.organism.otrub or p.organism.incapacitated))
        and not (p.GetNetVar and (p:GetNetVar('handcuffed',false) or p:GetNetVar('disappearance',false))) and not blocked(p)
end
util.AddNetworkString('bz_erasure_fx'); util.AddNetworkString('bz_erasure_presence')
for _,f in ipairs({'start.wav','end.wav','ambient.wav'}) do
    resource.AddFile('sound/bizarre_anomalies/erasure/'..f)
end
resource.AddFile('materials/bizarre_anomalies/erasure_vignette.png')
resource.AddFile('materials/bizarre_anomalies/erasure_cut.png')
resource.AddFile('materials/bizarre_anomalies/erasure_field.png')
resource.AddFile('materials/bizarre_anomalies/erasure_marker.png')
resource.AddFile('materials/bizarre_anomalies/kc_space.vmt')
resource.AddFile('materials/bizarre_anomalies/kc_space.vtf')
local function notify(p,s,role)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_erasure_fx'); net.WriteUInt(s.id,32); net.WriteUInt(role,2)
    if role==1 then
        net.WriteFloat(s.ends)
        net.WriteUInt(#s.targets,8)
        for _,v in ipairs(s.targets) do
            net.WriteEntity(v.p); net.WriteVector(v.pos); net.WriteAngle(v.ang)
            net.WriteString(v.model or ''); net.WriteUInt(v.skin or 0,8)
            net.WriteUInt(v.seq or 0,16); net.WriteFloat(v.cycle or 0)
            net.WriteUInt(#v.groups,8); for _,g in ipairs(v.groups) do net.WriteUInt(g,8) end
        end
    end
    net.Send(p)
end
local function presence(p,on,recipient)
    if not IsValid(p) then return end
    net.Start('bz_erasure_presence'); net.WriteEntity(p); net.WriteBool(on)
    if IsValid(recipient) then net.Send(recipient) else net.Broadcast() end
end
local function syncReady(p,t)
    if cooldownTimers[p] then timer.Remove(cooldownTimers[p]); cooldownTimers[p]=nil end
    if not IsValid(p) then ready[p]=nil; return end
    ready[p]=t>CurTime() and t or nil; p:SetNWFloat('BZ.Erasure.Ready',t)
    if t>CurTime() then
        local id=ID..'.CD.'..p:EntIndex(); cooldownTimers[p]=id
        timer.Create(id,t-CurTime(),1,function()
            if ready[p]~=t then return end
            ready[p]=nil; cooldownTimers[p]=nil
            if alive(p) then p:SetNWFloat('BZ.Erasure.Ready',0); if IsValid(grants[p]) and BZ.AudioCue then BZ.AudioCue(p,0) end end
        end)
    end
end
local function snapshot(p,b)
    local groups={}
    for i=0,math.min(b:GetNumBodyGroups(),64)-1 do groups[#groups+1]=math.Clamp(b:GetBodygroup(i),0,255) end
    -- Store position only for gameplay. Animation fields are visual-only.
    return {p=p,body=b,pos=b:GetPos(),center=b:WorldSpaceCenter(),ang=b:GetAngles(),
        model=b:GetModel(),skin=math.Clamp(b:GetSkin(),0,255),seq=math.Clamp(b:GetSequence(),0,65535),
        cycle=b:GetCycle(),groups=groups,rag=b~=p}
end
-- Current pose, current inventory, current health. Never restore eye angles.
local function clearHull(p,b,pos,mins,maxs)
    if util.IsInWorld and not util.IsInWorld(pos) then return false end
    local tr=util.TraceHull({start=pos,endpos=pos,mins=mins,maxs=maxs,mask=MASK_PLAYERSOLID,filter={p,b}})
    return not tr.StartSolid and not tr.AllSolid and not tr.Hit
end
local function ragParts(b)
    local out={}
    for i=0,b:GetPhysicsObjectCount()-1 do
        local ph=b:GetPhysicsObjectNum(i)
        if IsValid(ph) then
            local mins,maxs=ph:GetAABB()
            -- Use extents rather than absolute coordinates (some physics
            -- implementations report a translated AABB).
            local pos=ph:GetPos()
            local lo,hi=Vector(0,0,0),Vector(0,0,0)
            if ph.LocalToWorld then
                for _,x in ipairs({mins.x,maxs.x}) do for _,y in ipairs({mins.y,maxs.y}) do for _,z in ipairs({mins.z,maxs.z}) do
                    local d=ph:LocalToWorld(Vector(x,y,z))-pos
                    lo.x=math.min(lo.x,d.x); lo.y=math.min(lo.y,d.y); lo.z=math.min(lo.z,d.z)
                    hi.x=math.max(hi.x,d.x); hi.y=math.max(hi.y,d.y); hi.z=math.max(hi.z,d.z)
                end end end
            else
                local size=(maxs-mins)*0.5
                local r=math.max(size.x,size.y,size.z,2)
                lo,hi=Vector(-r,-r,-r),Vector(r,r,r)
            end
            out[#out+1]={ph=ph,pos=pos,mins=lo,maxs=hi}
        end
    end
    return out
end
E.RagParts=ragParts -- also used to preflight both ends of a PARALLEL PARADOX exchange
local function returnTarget(v)
    local p=v.p
    if not alive(p) or (BZ.Mandom and BZ.Mandom.IsProtected(p)) then return false end
    -- A vehicle is not rewound. Release its passenger first; never move the vehicle.
    if p:InVehicle() then p:ExitVehicle(); if p:InVehicle() then return false end end
    local b=BZ.Body(p); if not IsValid(b) then return false end
    local rag=b~=p
    if rag and constraint and constraint.HasConstraints(b) then return false end
    local anchor=v.pos
    -- A standing -> rag transition aligns current body centre with original centre.
    if rag~=v.rag then anchor=v.center-(b:WorldSpaceCenter()-b:GetPos()) end
    local mins,maxs
    if not rag then
        if p:Crouching() then mins,maxs=p:GetHullDuck() else mins,maxs=p:GetHull() end
    end
    local parts=rag and ragParts(b)
    if rag and #parts==0 then return false end
    local origin=b:GetPos()
    local function try(pos)
        if rag then
            local delta=pos-origin
            for _,part in ipairs(parts) do
                if not clearHull(p,b,part.pos+delta,part.mins,part.maxs) then return false end
            end
        else
            if not clearHull(p,b,pos,mins,maxs) then return false end
        end
        return true
    end
    local chosen
    -- Exact location first, then bounded local search. Never force a blocked teleport.
    -- No trace through the intervening space: this is a rewind, not a dash.
    for _,z in ipairs({0,8,18,32,48}) do
        if try(anchor+Vector(0,0,z)) then chosen=anchor+Vector(0,0,z); break end
        for radius=16,C.MaxReturnOffset,16 do
            for i=0,7 do
                local a=i*math.pi/4
                local candidate=anchor+Vector(math.cos(a)*radius,math.sin(a)*radius,z)
                if try(candidate) then chosen=candidate; break end
            end
            if chosen then break end
        end
        if chosen then break end
    end
    if not chosen then return false end
    if BZ.WOU and BZ.WOU.Displaced then BZ.WOU.Displaced(p) end
    if rag then
        local delta=chosen-origin
        for _,part in ipairs(parts) do part.ph:SetPos(part.pos+delta); if part.ph:IsMotionEnabled() then part.ph:Wake() end end
        p:SetPos(chosen)
    else
        p:SetPos(chosen)
    end
    return true
end
E.ReturnTarget=returnTarget
-- Z-City's own hg.renderOverride returns before drawing weapons, armor and body
-- when material is NULL. Keep entity networking intact for reliable restoration.
local function hide(p,s)
    s.material=p:GetMaterial(); s.custom=p:GetCustomCollisionCheck(); s.fakecd=p.fakecd
    s.fakeUntil=s.ends+0.1; p.fakecd=math.max(p.fakecd or 0,s.fakeUntil)
    s.noDrop={}
    for _,w in ipairs(p:GetWeapons()) do s.noDrop[w]={value=w.NoDrop}; w.NoDrop=true end
    p:SetNWBool('BZ.Erasure.Active',true)
    s.disappearance=p.GetNetVar and p:GetNetVar('disappearance',nil)
    if p.SetNetVar then p:SetNetVar('disappearance',true) end
    s.shadowDisabled=p.GetInternalVariable and p:GetInternalVariable('m_bDisableShadows') or false
    p:DrawShadow(false)
    local held=p:GetActiveWeapon()
    if IsValid(held) and held.DrawShadow then
        s.shadowWeapon=held
        s.weaponShadowDisabled=held.GetInternalVariable and held:GetInternalVariable('m_bDisableShadows') or false
        held:DrawShadow(false)
    end
    p:SetMaterial('NULL'); p:SetCustomCollisionCheck(true); p:CollisionRulesChanged()
    s.existingFires={}
    for k,v in pairs(p.fires or {}) do
        if IsValid(k) then s.existingFires[k]=true end
        if IsValid(v) then s.existingFires[v]=true end
    end
    s.hidden={}
    local function child(e)
        if not IsValid(e) or s.hidden[e]~=nil then return end
        s.hidden[e]=e:GetNoDraw(); e:SetNoDraw(true)
        for _,c in ipairs(e:GetChildren()) do child(c) end
    end
    -- Held SWEP is already invisible and Z-City skips its holstered render.
    -- Do not SetNoDraw on inventory weapons: that can stop transmission to owner.
    for _,w in ipairs(p:GetWeapons()) do for _,e in ipairs(w:GetChildren()) do child(e) end end
    for _,e in ipairs(p:GetChildren()) do if not e:IsWeapon() then child(e) end end
    if p.DropObject then p:DropObject() end
    if p:FlashlightIsOn() then p:Flashlight(false) end
    presence(p,true)
end
local function reveal(p,s)
    for e,old in pairs(s.hidden or {}) do if IsValid(e) then e:SetNoDraw(old) end end
    for w,old in pairs(s.noDrop or {}) do if IsValid(w) and w.NoDrop==true then w.NoDrop=old.value end end
    if not IsValid(p) then return end
    if p:GetMaterial()=='NULL' then p:SetMaterial(s.material or '') end
    local b=BZ.Body(p); if IsValid(b) and b~=p and b:GetMaterial()=='NULL' then b:SetMaterial(s.material or '') end
    if p.fakecd==s.fakeUntil then p.fakecd=s.fakecd end
    p:SetNWBool('BZ.Erasure.Active',false)
    if p.SetNetVar and p:GetNetVar('disappearance',nil)==true then p:SetNetVar('disappearance',s.disappearance) end
    p:SetCustomCollisionCheck(s.custom==true); p:CollisionRulesChanged()
    p:DrawShadow(not s.shadowDisabled)
    if IsValid(s.shadowWeapon) and s.shadowWeapon.DrawShadow then s.shadowWeapon:DrawShadow(not s.weaponShadowDisabled) end
    presence(p,false)
end
local function cancelDamage(body,d)
    if D.IsReplaying and D.IsReplaying() then return end
    local attacker=playerOf(d:GetAttacker())
    if attacker and sessions[attacker] and d:IsDamageType(DMG_CLUB+DMG_SLASH) then
        local inf=d:GetInflictor()
        if inf==attacker or (IsValid(inf) and inf:IsWeapon() and inf:GetOwner()==attacker) then
            d:SetDamage(0); d:SetDamageForce(vector_origin); return true
        end
    end
    local p=playerOf(body)
    local s=p and sessions[p]
    if not s or CurTime()>=s.ends or not alive(p) then return end
    -- Existing physiological harm is not erased. Never enable GodMode.
    local a=d:GetAttacker()
    if s.existingFires and s.existingFires[d:GetInflictor()] then return end
    if d:IsDamageType(DMG_DROWN+DMG_POISON+DMG_NERVEGAS+DMG_RADIATION)
        and (not IsValid(a) or a==p or a==body or a:IsWorld()) then return end
    -- Native periodic organism damage is self/world generic; leave it intact.
    if d:GetDamageType()==DMG_GENERIC and (a==p or a==body or not IsValid(a) or a:IsWorld()) then return end
    if (a==p or a==body) and not d:IsDamageType(DMG_BULLET+DMG_BUCKSHOT+DMG_BLAST+DMG_CLUB+DMG_SLASH+DMG_CRUSH+DMG_FALL) then return end
    d:SetDamage(0); d:SetDamageForce(vector_origin)
    PenetrationGlobal=nil; MaxPenLenGlobal=nil
    return true
end
E.CancelDamage=cancelDamage
local function intercept(nextDamage,b,d)
    if cancelDamage(b,d) then return true end
    return nextDamage(b,d)
end
-- Preserve existing bullet filters, including Z-City's LuaBullets table/entity/function.
local function bulletFilter(ent,data)
    local owner=playerOf(data.Attacker) or playerOf(ent)
    if not owner and IsValid(ent) and ent.GetOwner then owner=playerOf(ent:GetOwner()) end
    -- Do not erase projectiles launched before activation.
    if owner and sessions[owner] and (ent==owner or ent:IsWeapon()) then return false end
    local old=data.Filter or data.Attacker or owner or ent
    data.Filter=function(e)
        local p=playerOf(e)
        if p and sessions[p] then return false end
        if isfunction(old) then return old(e) end
        if istable(old) then for _,v in pairs(old) do if v==e then return false end end; return true end
        return old~=e
    end
    -- Z-City reads the mutated table directly. Do not short-circuit its NPC/weapon hooks.
end
local denyHooks={'PlayerUse','PlayerCanPickupWeapon','PlayerCanPickupItem','CanPlayerEnterVehicle','PlayerCanLegAttack',
    'PlayerSpawnObject','PlayerSpawnProp','PlayerSpawnRagdoll','PlayerSpawnEffect','PlayerSpawnSENT','PlayerSpawnSWEP',
    'PlayerGiveSWEP','PlayerSpawnNPC','PlayerSpawnVehicle','CanTool','PhysgunPickup','GravGunPickupAllowed','GravGunPunt',
    'CanProperty','CanDrive','AllowPlayerPickup','CanEquipArmor'}
local function deny(p) if sessions[p] then return false end end
local netGuards={}
local nativeNet={'ply_take_item','ni_selectweapon','hg_drop_equipment','hg_add_equipment'}
local function bindNativeInventory()
    if not net.Receivers then return end
    for _,name in ipairs(nativeNet) do
        local old=net.Receivers[name]
        if isfunction(old) and (not netGuards[name] or old~=netGuards[name].mine) then
            local mine=function(len,p,...)
                if sessions[p] then return end
                return old(len,p,...)
            end
            netGuards[name]={old=old,mine=mine}; net.Receive(name,mine)
        end
    end
end
local function unbindNativeInventory()
    for name,v in pairs(netGuards) do
        if net.Receivers and net.Receivers[name]==v.mine then net.Receive(name,v.old) end
        netGuards[name]=nil
    end
end
local function command(p,cmd)
    local s=sessions[p]; if not s then return end
    local pressed=cmd:KeyDown(IN_ATTACK)
    local stop=pressed and not s.held and CurTime()-s.started>=C.Early
    s.held=pressed
    local buttons=bit.band(cmd:GetButtons(),bit.bor(IN_FORWARD,IN_BACK,IN_MOVELEFT,IN_MOVERIGHT,IN_JUMP,IN_DUCK,IN_SPEED,IN_WALK))
    cmd:SetButtons(buttons); cmd:SetImpulse(0)
    if cmd.SelectWeapon then cmd:SelectWeapon(s.weapon) end
    if stop then finish(p,s,true,'manual') end
end
bind=function()
    if not D.Acquire('erasure',intercept) then return false end
    if BZ.Evade and BZ.Evade.SetErasureKickGuard then BZ.Evade.SetErasureKickGuard(true) end
    bindNativeInventory()
    hook.Add('PlayerInitialSpawn',ID,function(q)
        timer.Simple(0.7,function() if IsValid(q) then for p in pairs(sessions) do presence(p,true,q) end end end)
    end)
    hook.Add('EntityTakeDamage',ID,cancelDamage,HOOK_HIGH or -1)
    hook.Add('EntityFireBullets',ID,bulletFilter,HOOK_HIGH or -1)
    hook.Add('StartCommand',ID,command,HOOK_HIGH or -1)
    hook.Add('PlayerSwitchWeapon',ID,function(p,old,new) if sessions[p] and new~=sessions[p].weapon then return true end end,HOOK_HIGH or -1)
    hook.Add('Fake',ID,function(p,rag)
        local s=sessions[p]
        if s then
            -- A mandatory native ragdoll transition (existing trauma) wins.
            if IsValid(rag) and rag:GetMaterial()=='NULL' then rag:SetMaterial(s.material or '') end
            finish(p,s,true,'native ragdoll')
        end
    end)
    hook.Add('HG_CanDoPhrase',ID,function(p) if sessions[p] then return true end end)
    hook.Add('HG_PlayerCanHearPlayersVoice',ID,function(listener,talker) if sessions[talker] and listener~=talker then return false,false end end)
    hook.Add('PlayerNoClip',ID,function(p,on) if sessions[p] and on then return false end end)
    hook.Add('PlayerSwitchFlashlight',ID,function(p,on) if sessions[p] and on then return false end end,HOOK_HIGH or -1)
    hook.Add('PlayerFootstep',ID,function(p)
        if sessions[p] and not (hook.GetTable().PlayerFootstep or {}).CustomFootstep2sad then return true end
    end,HOOK_HIGH or -1)
    hook.Add('HG_PlayerFootstep',ID,function(p) if sessions[p] then return true end end,HOOK_HIGH or -1)
    hook.Add('EntityEmitSound',ID,function(t)
        local p=playerOf(t.Entity)
        if p and sessions[p] then return false end
    end,HOOK_HIGH or -1)
    hook.Add('PlayerCanHearPlayersVoice',ID,function(listener,talker) if sessions[talker] and listener~=talker then return false,false end end)
    hook.Add('ShouldCollide',ID,function(a,b)
        local p,q=playerOf(a),playerOf(b)
        if p and q and (sessions[p] or sessions[q]) then return false end
    end)
    for _,h in ipairs(denyHooks) do hook.Add(h,ID,deny,HOOK_HIGH or -1) end
    -- No player-wide scan: only active sessions. Mandatory physiological
    -- incapacitation ends erasure instead of keeping a visible live ragdoll hidden.
    timer.Create(ID,0.05,0,function()
        local list={}
        for p,s in pairs(sessions) do
            if not alive(p) or not IsValid(s.weapon) or s.weapon:GetOwner()~=p or BZ.Body(p)~=p
                or p:GetActiveWeapon()~=s.weapon or p:InVehicle() or blocked(p)
                or (p.organism and p.organism.otrub) or CurTime()>=s.ends then list[#list+1]={p,s} end
        end
        for _,v in ipairs(list) do finish(v[1],v[2],true,'expiry/interruption') end
        if next(sessions) then D.Verify() end
    end)
    return true
end
unbind=function()
    if next(sessions) then return end
    D.Release('erasure'); timer.Remove(ID); unbindNativeInventory()
    if BZ.Evade and BZ.Evade.SetErasureKickGuard then BZ.Evade.SetErasureKickGuard(false) end
    for _,h in ipairs(denyHooks) do hook.Remove(h,ID) end
    for _,h in ipairs({'PlayerInitialSpawn','EntityTakeDamage','EntityFireBullets','StartCommand','PlayerSwitchWeapon','PlayerNoClip',
        'PlayerFootstep','HG_PlayerFootstep','EntityEmitSound','PlayerCanHearPlayersVoice','ShouldCollide','Fake','HG_CanDoPhrase','HG_PlayerCanHearPlayersVoice','PlayerSwitchFlashlight'}) do hook.Remove(h,ID) end
end
finish=function(p,s,rewind,why)
    if sessions[p]~=s then return false end
    sessions[p]=nil
    -- Restore visibility even if a target adapter throws. Each target is independent.
    local ok,err=pcall(reveal,p,s)
    if not ok then ErrorNoHalt('[BZR ERASURE] reveal: '..tostring(err)..'\n') end
    if IsValid(p) then notify(p,s,0); syncReady(p,CurTime()+C.Cooldown) end
    for _,v in ipairs(s.targets) do
        local q=v.p
        if affected[q]==s then
            affected[q]=nil
            if alive(q) then
                if rewind then
                    local success,why=pcall(returnTarget,v)
                    if not success then ErrorNoHalt('[BZR ERASURE] return: '..tostring(why)..'\n') end
                end
                -- Silent rewind: no victim-side audiovisual signal.
            end
        end
    end
    unbind()
    return true
end
function E.TemporalBusy() return next(sessions)~=nil or next(previews)~=nil end
function E.Toggle(w)
    if BZ.TimeStop and BZ.TimeStop.Busy() then return false end
    if not IsValid(w) then return false end
    if BZ.Suppressed and BZ.Suppressed(w:GetOwner()) then return false end
    local p=w:GetOwner(); if not IsValid(p) then return false end; local s=sessions[p]
    if s then if s.weapon==w and CurTime()-s.started>=C.Early then return finish(p,s,true,'manual') end; return false end
    if previews[p] or not eligible(p) or grants[p]~=w or p:GetActiveWeapon()~=w or affected[p] or (ready[p] or 0)>CurTime() then return false end
    if not next(sessions) and not bind() then return false end
    serial=serial+1
    s={id=serial,weapon=w,started=CurTime(),ends=CurTime()+C.Duration,held=true,targets={}}
    sessions[p]=s
    local origin=p:WorldSpaceCenter()
    for _,q in ipairs(player.GetAll()) do
        if q~=p and alive(q) and not affected[q] and not sessions[q] and not (q.GetNetVar and q:GetNetVar('disappearance',false)) and not (BZ.Mandom and BZ.Mandom.IsProtected(q)) and #s.targets<255 then
            local b=BZ.Body(q)
            if IsValid(b) and b:GetMaterial()~='NULL' and not q.Abnormalties_Invisible and origin:DistToSqr(b:WorldSpaceCenter())<=C.Radius^2 then
                local ok,v=pcall(snapshot,q,b)
                if ok then s.targets[#s.targets+1]=v; affected[q]=s
                else ErrorNoHalt('[BZR ERASURE] snapshot: '..tostring(v)..'\n') end
            end
        end
    end
    local ok,err=pcall(hide,p,s)
    if not ok then ErrorNoHalt('[BZR ERASURE] start: '..tostring(err)..'\n'); finish(p,s,false,'start error'); return false end
    notify(p,s,1)
    return true
end

-- INSTANT ERASURE: no history buffer or world tick. Use native weapon timing
-- and the currently observed movement speed, on demand only.
local function travelAllowed(p) return E.CanTravel(p) and not blocked(p) end
local function budget(p,choose) return travelAllowed(p) and E.SkipBudget(p,choose) or 0 end
local function route(p,dir,distance) return E.SkipRoute(p,dir,distance) end
local function shotCount(w,now)
    if not IsValid(w) or not w.Clip1 or not w.SetClip1 or not isfunction(w.Shoot)
        or not isfunction(w.FireBullet) or not w.Primary or w.reload then return 0 end
    local wait=tonumber(w.Primary.Wait)
    local nextShot=tonumber(w.Primary.Next)
    if not wait or wait<=0 or not nextShot or nextShot<=0 then return 0 end
    local interval=wait*1.1 -- homigrad_base:Shoot's native cadence.
    local last=nextShot-interval
    if last>now+0.001 or now-last>0.5 or (w.LastPrimaryDryFire or 0)>last then return 0 end
    return math.min(math.max(0,w:Clip1()),math.max(0,math.floor(C.SkipSeconds/interval)))
end
E.SkipShotCount=shotCount
local function spend(w,count,now)
    if count<=0 or not IsValid(w) then return end
    local clip=math.max(0,w:Clip1()-count)
    -- The elapsed interval is erased: consume simulated shots atomically,
    -- without spawning a burst of simultaneous projectiles or replaying audio.
    w:SetClip1(clip)
    if w.SetNWInt then w:SetNWInt('Clip1',clip) end
    if clip==0 then w.drawBullet=false end
    -- Do not reset unrelated weapon timers or reserve ammo.
end
clearSkip=function(p,reset)
    if previews[p] then
        local w=previews[p].weapon
        previews[p]=nil; if IsValid(w) then w.BZSkipPreview=nil end
        if not next(previews) then hook.Remove('KeyRelease',ID..'.SkipRelease') end
    end
    if reset then
        if skipTimers[p] then timer.Remove(skipTimers[p]); skipTimers[p]=nil end
        skipReady[p]=nil
        if IsValid(p) then p:SetNWFloat('BZ.Erasure.SkipReady',0) end
    end
end
local function startSkipCD(p)
    local untilAt=CurTime()+C.SkipCooldown
    skipReady[p]=untilAt; p:SetNWFloat('BZ.Erasure.SkipReady',untilAt)
    local id=ID..'.SkipCD.'..p:EntIndex(); skipTimers[p]=id
    timer.Create(id,C.SkipCooldown,1,function()
        if skipReady[p]~=untilAt then return end
        skipTimers[p]=nil; skipReady[p]=nil
        if alive(p) and IsValid(grants[p]) then
            p:SetNWFloat('BZ.Erasure.SkipReady',0)
            if BZ.AudioCue then BZ.AudioCue(p,0) end
        end
    end)
end
local function canSkip(p,w)
    if BZ.TimeStop and BZ.TimeStop.Busy() then return false end
    if BZ.Suppressed and BZ.Suppressed(p) then return false end
    return eligible(p) and grants[p]==w and p:GetActiveWeapon()==w and not affected[p]
        and not sessions[p] and (skipReady[p] or 0)<=CurTime()
end
function E.BeginSkip(w)
    if not IsValid(w) then return false end
    local p=w:GetOwner()
    if not canSkip(p,w) or previews[p] then return false end
    previews[p]={weapon=w,started=CurTime()}
    w.BZSkipPreview=true
    hook.Add('KeyRelease',ID..'.SkipRelease',function(q,key)
        local pending=previews[q]
        if key==IN_ATTACK2 and pending then E.SkipThink(pending.weapon,true) end
    end)
    return true
end
local function executeSkip(p,w,held)
    if not canSkip(p,w) then return false end
    local now=CurTime(); local origin=p:WorldSpaceCenter()
    local plan={}
    -- All target origins and velocities captured before any mutation.
    for _,q in ipairs(player.GetAll()) do
        if q~=p and alive(q) and not sessions[q] and not affected[q]
            and not (q.GetNetVar and q:GetNetVar('disappearance',false)) and not (BZ.Mandom and BZ.Mandom.IsProtected(q)) and not blocked(q) then
            local body=BZ.Body(q)
            if IsValid(body) and origin:DistToSqr(body:WorldSpaceCenter())<=C.Radius^2 then
                local gun=q:GetActiveWeapon()
                local dest
                if travelAllowed(q) then dest=route(q,q:GetVelocity(),budget(q,false)) end
                plan[#plan+1]={p=q,pos=dest,gun=gun,count=shotCount(gun,now)}
            end
        end
    end
    local own=held and E.AimedRoute(p) or route(p,p:GetVelocity(),budget(p,false))
    -- Recheck every final position, since another planned teleport can occupy it.
    local function move(q,pos)
        if not pos or not travelAllowed(q) or q:GetPos():DistToSqr(pos)<0.01 then return end
        local mins,maxs
        if q:Crouching() then mins,maxs=q:GetHullDuck() else mins,maxs=q:GetHull() end
        if clearHull(q,q,pos,mins,maxs) then
            if BZ.WOU and BZ.WOU.Displaced then BZ.WOU.Displaced(q) end
            q:SetPos(pos)
        end
    end
    move(p,own)
    for _,v in ipairs(plan) do
        if alive(v.p) then
            move(v.p,v.pos)
            if v.p:GetActiveWeapon()==v.gun then spend(v.gun,v.count,now) end
        end
    end
    startSkipCD(p)
    serial=serial+1; notify(p,{id=serial},3)
    return true
end
E.ExecuteSkip=executeSkip
function E.SkipThink(w,released)
    if not IsValid(w) then return end
    local p=w:GetOwner(); local state=previews[p]
    if not state or state.weapon~=w then return end
    if not canSkip(p,w) then clearSkip(p,false); return end
    local now=CurTime()
    if released or not p:KeyDown(IN_ATTACK2) then
        local held=now-state.started>=C.HoldDelay
        clearSkip(p,false)
        executeSkip(p,w,held); return
    end
    -- No traces, no packets, no server-side preview coordinates while held.
    -- Only the button-release edge runs the authoritative simulation.
end
function E.CancelSkip(w)
    if IsValid(w) then local p=w:GetOwner(); if previews[p] and previews[p].weapon==w then clearSkip(p,false) end end
end

function E.Suppress(p)
    if previews[p] then clearSkip(p,false) end
    if sessions[p] then finish(p,sessions[p],true,'suppressed') end
end
function E.Release(w)
    for p,s in pairs(sessions) do if s.weapon==w then finish(p,s,true,'weapon removed'); break end end
    for p,v in pairs(grants) do if v==w then if clearSkip then clearSkip(p,true) end; syncReady(p,0); grants[p]=nil; break end end
    if unbindLife then unbindLife() end
end
function E.Give(p)
    if not alive(p) then return false end
    pending[p]=true
    local ok,w=pcall(p.Give,p,C.Class)
    pending[p]=nil
    if not ok then return false end
    if not IsValid(w) then w=p:GetWeapon(C.Class) end
    if not IsValid(w) then return false end
    grants[p]=w; w.BZErasureAuthorized=p
    if bindLife then bindLife() end
    return true
end
function E.Equip(w,p)
    if pending[p] then grants[p]=w; w.BZErasureAuthorized=p; if bindLife then bindLife() end end
    if grants[p]~=w then timer.Simple(0,function() if IsValid(w) and w:GetOwner()==p and grants[p]~=w then w:Remove() end end) end
end
function E.OwnerChanged(w)
    if w.BZErasureAuthorized and w:GetOwner()~=w.BZErasureAuthorized then E.Release(w); w.BZErasureAuthorized=nil end
end
local function gone(p)
    if clearSkip then clearSkip(p,true) end
    if sessions[p] then finish(p,sessions[p],true,'owner gone') end
    if affected[p] then affected[p]=nil end
    syncReady(p,0)
    ready[p]=nil
end
function E.Reset()
    local list={}; for p,s in pairs(sessions) do list[#list+1]={p,s} end
    for _,v in ipairs(list) do finish(v[1],v[2],false,'reset') end
    local listWeapons={}; for p,w in pairs(grants) do listWeapons[#listWeapons+1]=w; syncReady(p,0); clearSkip(p,true) end
    for p in pairs(cooldownTimers) do syncReady(p,0) end
    for _,w in ipairs(listWeapons) do if IsValid(w) then w:Remove() end end
    grants={}; ready={}; affected={}; unbind(); if unbindLife then unbindLife() end
end
local lifeBound=false
unbindLife=function()
    if next(grants) or not lifeBound then return end
    lifeBound=false
    for _,h in ipairs({'DoPlayerDeath','PlayerDeath','PlayerDisconnected','PlayerSpawn','Player Spawn','PreCleanupMap'}) do
        hook.Remove(h,ID..'.Life')
    end
    hook.Remove('PlayerCanPickupWeapon',ID..'.Permission')
end
bindLife=function()
    if lifeBound then return end
    lifeBound=true
    hook.Add('DoPlayerDeath',ID..'.Life',gone)
    hook.Add('PlayerDeath',ID..'.Life',gone)
    hook.Add('PlayerDisconnected',ID..'.Life',function(p) gone(p); grants[p]=nil; pending[p]=nil; unbindLife() end)
    local function spawned(p) if not OverrideSpawn then gone(p) end end
    hook.Add('PlayerSpawn',ID..'.Life',spawned); hook.Add('Player Spawn',ID..'.Life',spawned)
    hook.Add('PreCleanupMap',ID..'.Life',E.Reset)
    hook.Add('PlayerCanPickupWeapon',ID..'.Permission',function(p,w)
        if IsValid(w) and w:GetClass()==C.Class and grants[p]~=w and not pending[p] then return false end
    end)
end
concommand.Add('bz_erasure_status',function(p)
    if IsValid(p) and not p:IsAdmin() then return end
    local count=0; for q,s in pairs(sessions) do count=count+1; print('[BZR ERASURE]',q,s.ends-CurTime(),#s.targets) end
    print('[BZR ERASURE] active sessions:',count)
    for q,w in pairs(grants) do
        if IsValid(q) and IsValid(w) then print('[BZR ERASURE] grant',q,'LMB CD',math.max(0,(ready[q] or 0)-CurTime()),'RMB CD',math.max(0,(skipReady[q] or 0)-CurTime()),'preview',previews[q]~=nil) end
    end
end)
