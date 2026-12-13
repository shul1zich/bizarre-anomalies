local E,C,D=BZ.Evade,BZ.EvadeConfig,BZ.Damage
local ID='BZ.Evade'; local owners={}; local running={}; local captures={}; local serial=0
-- Z-City stores ragdoll ownership in rag.ply on the server. Resolve only
-- a player's current living body, never a corpse or arbitrary owned prop.
local function playerOf(ent)
    local q=BZ.PlayerOfBody(ent)
    if IsValid(q) and q:IsPlayer() then return q end
    if not IsValid(ent) then return end
    local candidate=ent.ply
    if not IsValid(candidate) and ent.GetNWEntity then candidate=ent:GetNWEntity('ply') end
    if IsValid(candidate) and candidate:IsPlayer() and BZ.Body(candidate)==ent then return candidate end
end
local function gunEntity(ent)
    if not IsValid(ent) then return end
    if ent.ishgweapon and ent.Primary and ent.GetOwner then return ent end
    local w=ent.weapon
    if IsValid(w) and w.ishgweapon and w.Primary and w.GetOwner then return w end
end
local function activeGun(q)
    if not IsValid(q) then return end
    local w=gunEntity(q:GetActiveWeapon())
    if not w and BZ.Body(q)~=q then w=gunEntity(q.ActiveWeapon) end
    if w and w:GetOwner()==q then return w end
end
local function attackerOf(d)
    local q=playerOf(d:GetAttacker())
    if q then return q end
    local w=gunEntity(d.GetInflictor and d:GetInflictor()) or gunEntity(d:GetAttacker())
    if w then return playerOf(w:GetOwner()) end
end
resource.AddFile('sound/'..C.SoundMaster)
resource.AddFile('sound/'..C.SoundMono)
resource.AddFile('materials/bizarre_anomalies/evade_vignette.png')
for _,name in ipairs({'bz_evade_owner','bz_evade_request','bz_evade_pose','bz_evade_capture','bz_evade_sound'}) do util.AddNetworkString(name) end
local function valid(p) return IsValid(p) and p:IsPlayer() and p:Alive() end
local function allowed(p)
    return not (BZ.Erasure and BZ.Erasure.IsActive(p)) and not captures[p] and valid(p) and BZ.Body(p)==p and not p:InVehicle() and p:GetMoveType()==MOVETYPE_WALK
        and not (p.GetNetVar and p:GetNetVar('handcuffed',false))
        and not (BZ.Mandom and BZ.Mandom.IsProtected(p))
        and not (BZ.Puppet and BZ.Puppet.IsBusy(p))
        and not (BZ.HipBusy and BZ.HipBusy(p))
        and not (BZ.Debt and BZ.Debt.IsLocked(p))
end
local function sync(p,s)
    if not IsValid(p) then return end
    p:SetNWInt('BZ.Evade.Phase',s.phase); p:SetNWFloat('BZ.Evade.End',s.deadline or 0)
    p:SetNWInt('BZ.Evade.Test',s.test and 1 or 0); p:SetNWInt('BZ.Evade.Hits',s.hits or 0); p:SetNWInt('BZ.Evade.Magazine',s.capture and s.capture.clip or -1)
end
local function ownerFlag(p,on)
    if not IsValid(p) then return end
    BZ.SetAnomalyActive(p,'evade',on)
    if not p:IsBot() then net.Start('bz_evade_owner'); net.WriteBool(on); net.Send(p) end
end
-- Activation restrictions are not damage restrictions. Once armed, a transient
-- ragdoll/stance or another anomaly must not punch a hole in protection.
local function defending(p) return valid(p) and not captures[p] and not p:InVehicle() end
local function locked(p)
    local s=running[p]; return s~=nil and not (s.test and s.phase==1) and CurTime()<s.deadline and allowed(p)
end
E.IsLocked=locked
function E.IsCaptured(p) return captures[p]~=nil end
local finish,expire,stopCapture,beginCapture,pulse,finalPose,installKickGuard,releaseKickGuard
local fakeOriginal,fakeWrapper
local function releaseFakeGuard()
    if next(captures) then return end
    if BZ.Schultz and BZ.Schultz.Detach then BZ.Schultz.Detach() end
    if hg and hg.Fake==fakeWrapper then hg.Fake=fakeOriginal end
    if BZ.Schultz and BZ.Schultz.Attach then BZ.Schultz.Attach() end
    fakeOriginal,fakeWrapper=nil,nil
end
local function guardFake()
    if not hg or not isfunction(hg.Fake) or hg.Fake==fakeWrapper then return end
    if BZ.Schultz and BZ.Schultz.Detach then BZ.Schultz.Detach() end
    if hg.Fake==fakeWrapper then
        if BZ.Schultz and BZ.Schultz.Attach then BZ.Schultz.Attach() end
        return
    end
    local original=hg.Fake
    local mine
    mine=function(q,rag,noFree,force,...)
        -- The native `fake` command calls hg.Fake directly, not a hook.
        -- Do not interfere with real deaths or a stale wrapper from reload.
        if fakeWrapper==mine and captures[q] and valid(q) then
            local c=captures[q]
            -- Never block a mandatory native incapacitation, an explicit
            -- forced vehicle/admin transition, or an already supplied body.
            -- Release the burst first, then let Z-City perform its transition.
            if force or IsValid(rag) or (q.organism and q.organism.otrub) then
                stopCapture(c.s,true,false,'mandatory native ragdoll transition')
            else
                return false
            end
        end
        return original(q,rag,noFree,force,...)
    end
    fakeOriginal,fakeWrapper=original,mine; hg.Fake=mine
    if BZ.Schultz and BZ.Schultz.Attach then BZ.Schultz.Attach() end
end
local sandboxLocks={'PlayerSpawnObject','PlayerSpawnProp','PlayerSpawnRagdoll','PlayerSpawnEffect','PlayerSpawnSENT','PlayerSpawnSWEP','PlayerGiveSWEP','PlayerSpawnNPC','PlayerSpawnVehicle','CanTool','PhysgunPickup','GravGunPickupAllowed','GravGunPunt','CanProperty','CanDrive'}
local function releaseIfIdle()
    if next(running) then return end
    if E.SetErasureKickGuard then E.SetErasureKickGuard(false,'evade') elseif releaseKickGuard then releaseKickGuard() end
    D.Release('evade'); for _,h in ipairs({'StartCommand','SetupMove','PlayerCanLegAttack','PlayerSwitchWeapon','PlayerUse','PlayerDropWeapon','CanPlayerEnterVehicle','PlayerNoClip','PlayerCanPickupWeapon','Should Fake Up','EntityTakeDamage'}) do hook.Remove(h,ID) end
    for _,h in ipairs(sandboxLocks) do hook.Remove(h,ID) end
end
local function schedule(p,s)
    if s.test and s.phase==1 then return end
    if s.timer and s.timerAt<=s.deadline then return end
    if s.timer then timer.Remove(s.timer) end
    s.timerSerial=(s.timerSerial or 0)+1
    local id=s.timerBase..'.'..s.timerSerial; s.timer=id; s.timerAt=s.deadline
    timer.Create(id,math.max(0.001,s.deadline-CurTime()),1,function()
        if owners[p]~=s or s.timer~=id then return end
        s.timer=nil; expire(p,s)
    end)
end
finish=function(p,s)
    if running[p]~=s then return end
    if s.capture then stopCapture(s,false) end
    if s.test and valid(p) then
        -- Test owners re-arm without timers or cooldown sounds; the normal
        -- state machine and actual magazine consumption remain unchanged.
        if s.timer then timer.Remove(s.timer); s.timer=nil end
        s.phase=1; s.deadline=0; s.hits=0; s.pose=nil; s.nextPose=0; s.capturedOnce=nil; s.fallbackUntil=nil
        sync(p,s); return
    end
    running[p]=nil
    s.phase=3; s.deadline=CurTime()+(s.hits>0 and C.SuccessCooldown or C.MissCooldown)
    sync(p,s); schedule(p,s); releaseIfIdle()
end
expire=function(p,s)
    if not valid(p) then E.Remove(p); return end
    if CurTime()<s.deadline then schedule(p,s); return end
    if s.phase==3 then
        s.phase=0; s.deadline=0; s.hits=0; sync(p,s)
        if BZ.AudioCue then BZ.AudioCue(p,0) end
    elseif s.phase==1 or s.phase==2 then finish(p,s) end
end
-- A session owns only one actual firearm and one shooter; never reassign a
-- shooter already controlled elsewhere. Native shots consume real rounds.
local function captureNotice(q,on,p,deadline)
    if not IsValid(q) or q:IsBot() then return end
    net.Start('bz_evade_capture'); net.WriteBool(on)
    if on then net.WriteEntity(p); net.WriteFloat(deadline) end
    net.Send(q)
end
local function firearmHit(d)
    if d:IsDamageType(DMG_BULLET+DMG_BUCKSHOT) then return true end
    -- Z-City has ammunition with alternate damage flags. Only treat these
    -- as shots if the DamageInfo identifies real ammunition and its gun.
    local inf=gunEntity(d.GetInflictor and d:GetInflictor())
    local ammo=d.GetAmmoType and d:GetAmmoType()
    return type(ammo)=='number' and ammo>=0 and inf~=nil
end
local function shooterOK(q)
    return not (BZ.Erasure and BZ.Erasure.IsActive(q)) and valid(q) and not q:InVehicle() and (BZ.Body(q)~=q or q:GetMoveType()==MOVETYPE_WALK)
        and not (q.organism and q.organism.otrub)
        and not (q.GetNetVar and q:GetNetVar('handcuffed',false))
        and not (BZ.Mandom and BZ.Mandom.IsProtected(q))
        and not (BZ.Puppet and BZ.Puppet.IsBusy(q))
        and not (BZ.HipBusy and BZ.HipBusy(q))
        and not (BZ.Debt and BZ.Debt.IsLocked(q))
end
local function aim(q,p)
    local origin=q:EyePos()
    local rag=BZ.Body(q)
    if rag~=q and IsValid(rag) and rag.GetAttachment and rag.LookupAttachment then
        local att=rag:GetAttachment(rag:LookupAttachment('eyes'))
        if att then origin=att.Pos end
    end
    local c=captures[q]
    local desired=(BZ.EvadeTrackedPoint(c,p,CurTime())-origin):Angle()
    return c and BZ.EvadeSmoothAngle(c,desired,q.EyeAngles and q:EyeAngles() or desired,CurTime()) or desired
end
stopCapture=function(s,grace,complete,reason)
    local c=s.capture; if not c then return end
    s.capture=nil; s.lastReason=reason or (complete and 'magazine empty' or 'capture released'); if captures[c.q]==c then captures[c.q]=nil end
    timer.Remove(c.id)
    if IsValid(c.q) and c.fakeUntil and c.q.fakecd==c.fakeUntil then c.q.fakecd=c.oldFakeCD end
    releaseFakeGuard()
    if IsValid(c.w) and c.w.NoDrop==true then c.w.NoDrop=c.noDrop end
    if IsValid(c.q) then captureNotice(c.q,false) end
    if grace and running[c.p]==s then
        if complete and allowed(c.p) then finalPose(c.p,s) end
        s.deadline=CurTime()+C.Gap; sync(c.p,s); schedule(c.p,s)
    end
end
-- In this Z-City revision PrimaryAttack(broadcast) calls Shoot() without
-- override. Shoot(true) is the native forced path; it runs PrimaryShoot,
-- ammo decrement, recoil and effects, then we send the original broadcast.
local function nativeShot(w)
    if isfunction(w.Shoot) then
        local before=w:Clip1()
        local result=w:Shoot(true)
        if IsValid(w) and w:Clip1()<before then
            net.Start('hgwep shoot',true); net.WriteEntity(w); net.WriteBool(true); net.WriteBool(true); net.Broadcast()
        end
        return result
    end
    -- Compatible fallback for older or custom HG weapons.
    return w:PrimaryAttack(true)
end
local function blockFake(c,now)
    guardFake()
    -- Also deny the stock `fake` console command before it reaches hg.Fake.
    -- Preserve a longer cooldown applied by another mechanic.
    if not c.fakeUntil or c.q.fakecd~=c.fakeUntil then c.oldFakeCD=c.q.fakecd end
    c.fakeUntil=math.max(now+0.3,c.oldFakeCD or 0)
    c.q.fakecd=c.fakeUntil
end
local function captureTick(c)
    local q,p,w,s=c.q,c.p,c.w,c.s; local now=CurTime()
    if captures[q]~=c then timer.Remove(c.id); return end
    if not defending(p) or not shooterOK(q) or not IsValid(w) or w:GetOwner()~=q or activeGun(q)~=w or now>=c.cap then
        stopCapture(s,true,false,'invalid participant/weapon or capture limit'); return
    end
    blockFake(c,now)
    local n=w:Clip1()
    if n<c.clip then
        local spent=c.clip-n; c.lastProgress=now; c.clip=n; sync(p,s)
        -- The triggering round was already animated before its native ammo
        -- decrement. Later asynchronously fired rounds must also get a pose.
        if not c.initialRoundPending or spent>1 then
            local success,why=pcall(pulse,p,s,q,now,true,spent-(c.initialRoundPending and 1 or 0))
            if not success then ErrorNoHalt('[BZR EVADE] delayed shot pose: '..tostring(why)..'\n') end
        end
        c.initialRoundPending=false
    end
    if n<=0 then stopCapture(s,true,true); return end
    if now-c.lastProgress>c.stall then stopCapture(s,true,false,'native weapon stalled'); return end
    -- Set server aim independently of client mouse and call the original
    -- firearm attack on its native cadence (also works for semi-auto guns).
    q:SetEyeAngles(aim(q,p))
    if now<c.nextShot or w:GetNextPrimaryFire()>now then return end
    local primary=w.Primary or {}
    if (primary.Next or 0)>now or (primary.NextFire or 0)>now then return end
    c.nextShot=now+math.max(C.FireStep,(tonumber(primary.Wait) or 0.1)*0.85)
    c.initialRoundPending=false
    local ok,err=pcall(nativeShot,w)
    if not ok then ErrorNoHalt('[BZR EVADE] native shot: '..tostring(err)..'\n'); stopCapture(s,true,false,'native weapon error'); return end
    if captures[q]~=c then return end -- synchronous damage/death may end it
    if not IsValid(w) then stopCapture(s,true); return end
    local after=w:Clip1()
    if after<n then
        c.lastProgress=now; c.clip=after; sync(p,s)
        -- A real forced shot may miss naturally. Still animate the dodge,
        -- but the rate limiter prevents duplicates on a successful hit.
        local success,why=pcall(pulse,p,s,q,now,true,n-after)
        if not success then ErrorNoHalt('[BZR EVADE] forced pose: '..tostring(why)..'\n') end
    end
    if after<=0 then stopCapture(s,true,true) end
end
beginCapture=function(p,s,d,now)
    if not firearmHit(d) then return false end
    local q=attackerOf(d)
    if not shooterOK(q) or captures[q] or q.suiciding then s.lastReason='shooter unavailable'; return false end
    local other=running[q]
    if other and not (other.test and other.phase==1) then s.lastReason='shooter already evading'; return false end
    local w=activeGun(q)
    if not IsValid(w) or (not isfunction(w.Shoot) and not isfunction(w.PrimaryAttack)) or w:Clip1()<=0 then
        s.lastReason='unsupported/empty active weapon'; return false
    end
    -- Do not confiscate a different weapon if a delayed projectile arrived.
    local inf=gunEntity(d.GetInflictor and d:GetInflictor())
    if IsValid(inf) and inf~=w then s.lastReason='shot from previous weapon'; return false end
    local wait=math.max(0.025,tonumber(w.Primary.Wait) or 0.15)
    local c={p=p,q=q,w=w,s=s,id=s.timerBase..'.Capture',clip=w:Clip1(),lastProgress=now,nextShot=now+0.16,
        initialRoundPending=true,cap=now+math.min(C.MaxCapture,math.max(6,w:Clip1()*wait*1.8+5)),stall=math.max(C.Stall,wait*3),noDrop=w.NoDrop}
    s.capture=c; s.capturedOnce=true; s.lastReason='capture active'; captures[q]=c; w.NoDrop=true; s.deadline=c.cap+C.Gap
    s.capturesStarted=(s.capturesStarted or 0)+1
    blockFake(c,now)
    captureNotice(q,true,p,c.cap)
    timer.Create(c.id,C.FireStep,0,function()
        local ok,err=pcall(captureTick,c)
        if not ok then
            if captures[q]==c then stopCapture(s,true,false,'capture tick error: '..tostring(err)) end
            ErrorNoHalt('[BZR EVADE] capture tick: '..tostring(err)..'\\n')
        end
    end)
    return true
end
local function attack(d,p)
    if d:GetDamage()<=0 then return false end
    local a=d:GetAttacker(); local q=attackerOf(d)
    if q==p or a==p or (not q and (not IsValid(a) or (a.IsWorld and a:IsWorld()))) then return false end
    -- Environmental falls, poison, existing bleed and fire ticks are not dodges.
    return firearmHit(d) or d:IsDamageType(DMG_CLUB+DMG_SLASH+DMG_BLAST+DMG_ENERGYBEAM+DMG_SHOCK)
end
local function destination(p,a,s)
    local from=p:GetPos()
    if BZ.Body(p)~=p or not p:IsOnGround() or (p.GetVelocity and p:GetVelocity():LengthSqr()>C.RunSpeed^2) then return from end
    local axis=p:GetForward()
    if IsValid(a) then axis=from-a:WorldSpaceCenter() end
    axis.z=0; if axis:LengthSqr()<1 then axis=p:GetForward(); axis.z=0 end
    if axis:LengthSqr()<1 then return from end
    axis:Normalize(); local side=Vector(-axis.y,axis.x,0)
    local mins,maxs=p:GetHull(); if p:Crouching() then mins,maxs=p:GetHullDuck() end
    local dist=not s.pose and C.Distance or C.ChainDistance
    if dist<=0 then return from end
    -- Sweep the full hull both sideways and onto ground. Never cross a wall,
    -- drop off a ledge, or place the player inside another solid entity.
    for _,sign in ipairs({s.side,-s.side}) do
        for _,factor in ipairs({1,0.60}) do
            local to=from+side*(dist*sign*factor)
            local tr=util.TraceHull({start=from,endpos=to,mins=mins,maxs=maxs,filter=p,mask=MASK_PLAYERSOLID})
            if not tr.Hit and not tr.StartSolid and not tr.AllSolid then
                local floor=util.TraceHull({start=to+Vector(0,0,3),endpos=to-Vector(0,0,18),mins=mins,maxs=maxs,filter=p,mask=MASK_PLAYERSOLID})
                if floor.Hit and not floor.StartSolid and not floor.AllSolid and floor.HitNormal.z>=0.65 then
                    local spot=floor.HitPos+Vector(0,0,0.5)
                    local test=util.TraceHull({start=spot,endpos=spot,mins=mins,maxs=maxs,filter=p,mask=MASK_PLAYERSOLID})
                    if not test.Hit and not test.StartSolid and not test.AllSolid and util.IsInWorld(spot) then
                        s.side=-sign; return spot
                    end
                end
            end
        end
    end
    return from
end
local function sendPose(p,idx,before,after,now,first)
    local recipients=RecipientFilter(); recipients:AddAllPlayers()
    net.Start('bz_evade_pose'); net.WriteEntity(p); net.WriteUInt(idx,C.PoseBits); net.WriteVector(before); net.WriteVector(after); net.WriteFloat(now); net.WriteBool(first); net.Send(recipients)
end
finalPose=function(p,s)
    if not s.pose or not s.style then return end
    local now=CurTime(); local pos=p:GetPos(); s.lastVisual=now
    sendPose(p,C.FinalFlag+BZ.EvadeStyles[s.style].final,pos,pos,now,false)
end
pulse=function(p,s,a,now,round,roundCount)
    -- Play each accepted dodge independently of the visual pose throttle.
    -- No pitch variation, truncation or shared replacement channel.
    local recipients=RecipientFilter(); recipients:AddPVS(p:GetPos()); recipients:AddPlayer(p)
    if IsValid(a) and a.IsPlayer and a:IsPlayer() then recipients:AddPlayer(a) end
    net.Start('bz_evade_sound'); net.WriteEntity(p); net.WriteEntity(IsValid(a) and a or NULL)
    net.WriteVector(p:GetPos()); net.WriteUInt(math.min(255,roundCount or 1),8); net.Send(recipients)
    if not round and now<(s.nextPose or 0) then return end
    s.nextPose=now+C.PoseInterval
    local before=p:GetPos(); local after=destination(p,a,s)
    if before:DistToSqr(after)>1 then p:SetPos(after) end
    local first=not s.pose; local side=0
    if first then
        s.olderPose=nil
        local roll=math.random(1,12)
        for i,group in ipairs(BZ.EvadeStyles) do roll=roll-group.weight; if roll<=0 then s.style=i; break end end
        if IsValid(a) then
            local incoming=a:WorldSpaceCenter()-before; incoming.z=0; local f=p:GetForward()
            if incoming:LengthSqr()>1 then
                incoming:Normalize(); local cross=f.x*incoming.y-f.y*incoming.x
                if cross>0.22 then side=-1 elseif cross< -0.22 then side=1 end
            end
        end
    end
    local idx=BZ.EvadeBurstPose(s.style or 1,s.pose,side,math.random(0,BZ.EvadeLegacyPoses() and 11 or 119),s.olderPose)
    s.olderPose=s.pose; s.pose=idx; s.lastVisual=now
    sendPose(p,idx,before,after,now,first)
    if s.capture then BZ.EvadeAimStep(s.capture,p,idx,now) end
end
-- Successful close-range dodge disarms the actual attacking weapon and
-- knocks the attacker down via Z-City, after its damage/trace stack unwinds.
local counterPending=setmetatable({},{__mode='k'})
local function meleeCounter(q,d)
    if not valid(q) or counterPending[q] or not hg or not isfunction(hg.Fake) or not timer.Simple then return end
    local inf=d.GetInflictor and d:GetInflictor()
    local w=inf
    if IsValid(w) and not (w.IsPlayer and w:IsPlayer()) and w.weapon and IsValid(w.weapon) then w=w.weapon end
    if not (IsValid(w) and w.IsWeapon and w:IsWeapon() and w.GetOwner and w:GetOwner()==q) then w=nil end
    if IsValid(w) then
        local class=w:GetClass()
        if class=='weapon_hands_sh' or class=='weapon_hg_coolhands' or w.NoDrop then w=nil end
    end
    local token={}; counterPending[q]=token
    local function stillValid()
        return counterPending[q]==token and valid(q) and not (BZ.Erasure and BZ.Erasure.IsActive(q))
    end
    local function knock()
        if not stillValid() then if counterPending[q]==token then counterPending[q]=nil end; return end
        counterPending[q]=nil
        if BZ.Body(q)==q and not q:InVehicle() then hg.Fake(q,nil,false,true) end
    end
    timer.Simple(0,function()
        if not stillValid() then if counterPending[q]==token then counterPending[q]=nil end; return end
        if IsValid(w) and w:GetOwner()==q and not w.NoDrop then
            -- hg.drop itself defers its native drop by one tick. Give it
            -- time to finish before switching the attacker to ragdoll.
            if isfunction(hg.drop) then hg.drop(q,w)
            elseif q.DropWeapon then q:DropWeapon(w) end
            timer.Simple(0.08,knock)
        else knock() end
    end)
end
local function intercept(nextDamage,body,d)
    local attacker=attackerOf(d)
    -- Do not allow attacks already scheduled by the native melee system to
    -- escape the input lock. Existing bleed / projectiles already fired remain.
    if attacker and (locked(attacker) or captures[attacker]) and not firearmHit(d) and d:IsDamageType(DMG_CLUB+DMG_SLASH) then
        d:SetDamage(0); d:SetDamageForce(vector_origin); return true
    end
    local p=playerOf(body)
    if BZ.Erasure and p and BZ.Erasure.IsActive(p) then
        if BZ.Erasure.CancelDamage(body,d) then return true end
    end
    local cap=attacker and captures[attacker]
    -- Controlled shots must never injure a bystander, even if the native
    -- muzzle points elsewhere due to recoil or a ragdoll weapon transform.
    if cap and p~=cap.p and firearmHit(d) then
        PenetrationGlobal=nil; MaxPenLenGlobal=nil
        d:SetDamage(0); d:SetDamageForce(vector_origin); return true
    end
    local s=p and running[p]
    if not s then return nextDamage(body,d) end
    s.seen=(s.seen or 0)+1
    local now=CurTime()
    local testReady=s.test and s.phase==1
    -- Process an expired test burst synchronously, so a late timer cannot
    -- create one vulnerable hit between consecutive test sessions.
    if not testReady and now>=s.deadline then
        finish(p,s); testReady=s.test and s.phase==1
        if not testReady then return nextDamage(body,d) end
    end
    if not defending(p) or not attack(d,p) then return nextDamage(body,d) end
    local bullet=firearmHit(d)
    local first=s.phase==1
    -- Authoritative cancellation comes before any weapon/net/visual work.
    PenetrationGlobal=nil; MaxPenLenGlobal=nil
    d:SetDamage(0); d:SetDamageForce(vector_origin)
    if first then
        s.phase=2; s.capturedOnce=nil; s.fallbackUntil=now+C.Window
        s.deadline=now+C.Gap
    end
    s.hits=s.hits+1; s.blocked=(s.blocked or 0)+1
    local captured=false
    if bullet and not s.capture and not s.capturedOnce then
        s.attempts=(s.attempts or 0)+1
        local ok,result=pcall(beginCapture,p,s,d,now)
        captured=ok and result==true
        if not ok then
            s.lastReason='capture setup error'
            if s.capture then stopCapture(s,true,false,s.lastReason) end
            ErrorNoHalt('[BZR EVADE] capture setup: '..tostring(result)..'\\n')
        end
        if not captured and not s.capturedOnce then
            s.deadline=math.min(s.fallbackUntil or now+C.Window,now+C.Gap)
        end
    end
    sync(p,s); schedule(p,s)
    local ownRound=s.capture and attacker==s.capture.q and not first and not captured
    local ok,err=true,nil
    if not ownRound then ok,err=pcall(pulse,p,s,d:GetAttacker(),now) end
    if not ok then ErrorNoHalt('[BZR EVADE] pose: '..tostring(err)..'\\n') end
    if not bullet and attacker and d:IsDamageType(DMG_CLUB+DMG_SLASH) then meleeCounter(attacker,d) end
    if first and not captured and not bullet then finish(p,s) end
    return true
end

-- Native Z-City kick performs its push, impact sound and hg.Fake outside
-- EntityTakeDamage. Resolve its actual hit trace before those side effects.
-- Wrap only the native kick's 0.33 callback and only its synchronous trace.
local erasureKick=false; local evadeKick=false; local wouKick=false
local kickWrapped=setmetatable({},{__mode='k'})
local kickTables=setmetatable({},{__mode='k'})
local kickMeta,kickOriginal,kickWrapper
local kickNames={kick_pistol_base=true,kick_pistol_base_crouch=true,curbstomp_base=true,kick_pistol_25_base=true,kick_pistol_45_base=true}
local function wrapKick(p)
    local callbacks=p.CustomAnimCallbacks
    if not callbacks or not isfunction(callbacks[0.33]) or not p.GetNWString or not kickNames[p:GetNWString('hg_CustomAnim','')] then return end
    local original=callbacks[0.33]
    if kickWrapped[original] then return end
    local wrapped=function(attacker,...)
        if wouKick and BZ.WOU and BZ.WOU.FateLocked(attacker) then return end
        if not next(running) and not erasureKick then return original(attacker,...) end
        if BZ.Erasure and BZ.Erasure.IsActive(attacker) then return end
        local trace=util.TraceHull; local checked=false
        util.TraceHull=function(data)
            local tr=trace(data)
            if checked then return tr end
            checked=true
            local victim=tr.Hit and playerOf(tr.Entity)
            local erased=victim and BZ.Erasure and BZ.Erasure.IsActive(victim)
            if not victim or (not erased and not running[victim] and not captures[attacker]) then return tr end
            if BZ.Mandom and BZ.Mandom.IsProtected(tr.Entity) then return tr end
            local d=DamageInfo()
            d:SetAttacker(attacker); d:SetInflictor(attacker)
            d:SetDamage(1); d:SetDamageType(DMG_CLUB); d:SetDamageForce(vector_origin)
            d:SetDamagePosition(tr.HitPos)
            if erased or intercept(function() end,tr.Entity,d) then
                -- Return the same shape as a native miss. The callback
                -- never reaches AddForceRag, TakeDamageInfo or the fake timer.
                local miss={}
                for k,v in pairs(tr) do miss[k]=v end
                miss.Hit=false; miss.HitWorld=false; miss.HitNonWorld=false; miss.Entity=NULL
                miss.Fraction=1; miss.HitPos=data.endpos
                return miss
            end
            return tr
        end
        local ok,err=pcall(original,attacker,...)
        util.TraceHull=trace
        if not ok then ErrorNoHalt('[BZR EVADE] kick callback: '..tostring(err)..'\\n') end
    end
    kickWrapped[wrapped]=true; kickTables[callbacks]={old=original,new=wrapped}; callbacks[0.33]=wrapped
end
installKickGuard=function()
    if kickWrapper then return end
    -- Cover newly initiated kicks and kicks already in windup at activation.
    local meta=FindMetaTable and FindMetaTable('Player')
    if meta and isfunction(meta.LegAttack) and meta.LegAttack~=kickWrapper then
        local orig=meta.LegAttack
        kickWrapper=function(p,...)
            local ret=orig(p,...); wrapKick(p); return ret
        end
        kickMeta,kickOriginal=meta,orig; meta.LegAttack=kickWrapper
    end
    hook.Add('CalcMainActivity',ID..'.Kick',function(p) wrapKick(p) end,HOOK_HIGH or -1)
end
releaseKickGuard=function()
    hook.Remove('CalcMainActivity',ID..'.Kick')
    for callbacks,entry in pairs(kickTables) do
        if callbacks[0.33]==entry.new then callbacks[0.33]=entry.old end
        kickTables[callbacks]=nil
    end
    if kickMeta and kickMeta.LegAttack==kickWrapper then kickMeta.LegAttack=kickOriginal end
    kickMeta,kickOriginal,kickWrapper=nil,nil,nil
end

function E.SetErasureKickGuard(on,source)
    local before=erasureKick or evadeKick or wouKick
    if source=='evade' then evadeKick=on elseif source=='wou' then wouKick=on else erasureKick=on end
    local after=erasureKick or evadeKick or wouKick
    if after and not before then installKickGuard()
    elseif before and not after then releaseKickGuard() end
end
local function startRunning()
    if not D.Acquire('evade',intercept) then return false end
    E.SetErasureKickGuard(true,'evade')
    -- ULib can reorder or replace the named native callback. A high-priority
    -- standalone hook catches damage before organism processing; the existing
    -- router remains a fallback on ordinary GMod hook libraries.
    local function pass() end
    hook.Add('EntityTakeDamage',ID,function(body,d)
        if D.IsReplaying and D.IsReplaying() then return end
        if BZ.Mandom and BZ.Mandom.IsProtected(body) then return end
        return intercept(pass,body,d)
    end,HOOK_HIGH or -1)
    local nextVerify=0
    hook.Add('StartCommand',ID,function(p,cmd)
        local c=captures[p]
        if (c or running[p]) and CurTime()>=nextVerify then
            nextVerify=CurTime()+0.05
            D.Verify()
        end
        if c then
            if not shooterOK(p) or not defending(c.p) then stopCapture(c.s,true,false,'invalid participant'); return end
            cmd:ClearButtons(); cmd:ClearMovement(); cmd:SetImpulse(0)
            if cmd.SetMouseX then cmd:SetMouseX(0); cmd:SetMouseY(0) end
            blockFake(c,CurTime()); cmd:SetViewAngles(aim(p,c.p)); cmd:AddKey(IN_ATTACK2)
            return
        end
        local s=running[p]; if not s then return end
        if s.test and s.phase==1 then return end
        if CurTime()>=s.deadline then finish(p,s); return end
        if not locked(p) then return end
        cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2)
    end)
    hook.Add('SetupMove',ID,function(p,mv)
        if captures[p] then
            mv:SetForwardSpeed(0); mv:SetSideSpeed(0); mv:SetUpSpeed(0)
            if BZ.Body(p)==p then mv:SetVelocity(vector_origin) end
        end
    end)
    hook.Add('PlayerCanLegAttack',ID,function(p) if locked(p) or captures[p] then return false end end)
    hook.Add('PlayerSwitchWeapon',ID,function(p) if captures[p] then return true end end)
    hook.Add('PlayerDropWeapon',ID,function(p) if captures[p] and valid(p) then return true end end)
    for _,h in ipairs({'PlayerUse','CanPlayerEnterVehicle','PlayerCanPickupWeapon','Should Fake Up'}) do
        hook.Add(h,ID,function(p) if captures[p] then return false end end)
    end
    for _,h in ipairs(sandboxLocks) do hook.Add(h,ID,function(p) if captures[p] then return false end end,HOOK_HIGH or -1) end
    hook.Add('PlayerNoClip',ID,function(p,on) if captures[p] and on then return false end end)
    return true
end
function E.Activate(p)
    local s=owners[p]; if not s or s.phase~=0 or not allowed(p) then return false end
    if not next(running) then if not startRunning() then return false end
    elseif not D.Acquire('evade',intercept) then return false end
    s.phase=1; s.hits=0; s.pose=nil; s.capturedOnce=nil; s.fallbackUntil=nil; s.lastReason='armed'; s.side=math.random(0,1)==0 and -1 or 1
    s.nextPose=0; s.deadline=CurTime()+C.Window; running[p]=s
    sync(p,s); schedule(p,s); return true
end
local function clearPose(p,s)
    if IsValid(p) and s.lastVisual and CurTime()-s.lastVisual<C.FinalLife+C.TrailLife+0.10 then
        local at=p:GetPos(); local rf=RecipientFilter(); rf:AddAllPlayers()
        net.Start('bz_evade_pose'); net.WriteEntity(p); net.WriteUInt(0,C.PoseBits); net.WriteVector(at); net.WriteVector(at); net.WriteFloat(CurTime()); net.WriteBool(false); net.Send(rf)
    end
    s.lastVisual=nil
end
function E.Remove(p)
    if captures[p] then stopCapture(captures[p].s,true) end
    local s=owners[p]; if not s then return false end
    if s.capture then stopCapture(s,false) end
    owners[p]=nil; running[p]=nil; if s.timer then timer.Remove(s.timer); s.timer=nil end
    clearPose(p,s)
    s.phase=0; s.deadline=0; s.hits=0; s.test=nil; sync(p,s); ownerFlag(p,false)
    releaseIfIdle()
    if not next(owners) then
        for _,h in ipairs({'DoPlayerDeath','PlayerDeath','PlayerDisconnected','PlayerSpawn','Player Spawn','PreCleanupMap','PostCleanupMap'}) do hook.Remove(h,ID) end
    end
    return true
end
function E.Reset() counterPending=setmetatable({},{__mode='k'}); local list={}; for p in pairs(owners) do list[#list+1]=p end; for _,p in ipairs(list) do E.Remove(p) end end
function E.Apply(p)
    if not valid(p) or owners[p] then return false end
    if not next(owners) then
        hook.Add('DoPlayerDeath',ID,function(p) E.Remove(p) end); hook.Add('PlayerDeath',ID,function(p) E.Remove(p) end); hook.Add('PlayerDisconnected',ID,function(p) E.Remove(p) end)
        local function spawned(p) if not OverrideSpawn then E.Remove(p) end end
        hook.Add('PlayerSpawn',ID,spawned); hook.Add('Player Spawn',ID,spawned)
        hook.Add('PreCleanupMap',ID,E.Reset); hook.Add('PostCleanupMap',ID,E.Reset)
    end
    serial=serial+1; local s={phase=0,deadline=0,hits=0,timerBase=ID..'.'..serial}; owners[p]=s
    sync(p,s); ownerFlag(p,true); return true
end
-- Optional QA entry point. Only the removable server command calls this.
-- No new hook/timer family; test mode is cleared by all normal removal paths.
function E.IsTest(p) return owners[p]~=nil and owners[p].test==true end
function E.SetTest(p,on)
    if not valid(p) then return false end
    local s=owners[p]
    if not on then
        if not s or not s.test then return false end
        if s.testGranted then return E.Remove(p) end
        if s.capture then stopCapture(s,false) end
        if s.timer then timer.Remove(s.timer); s.timer=nil end
        clearPose(p,s)
        running[p]=nil; s.test=nil; s.testGranted=nil
        s.phase=0; s.deadline=0; s.hits=0; s.pose=nil; s.nextPose=0
        sync(p,s); releaseIfIdle(); return true
    end
    if s and s.test then
        -- Explicit ON is idempotent and can repair a replaced native hook.
        if not D.Acquire('evade',intercept) then return false end
        return true
    end
    if not allowed(p) then return false end
    local grantedHere=not s
    if grantedHere then if not E.Apply(p) then return false end; s=owners[p] end
    if not next(running) then
        if not startRunning() then if grantedHere then E.Remove(p) end; return false end
    elseif not D.Acquire('evade',intercept) then
        if grantedHere then E.Remove(p) end; return false
    end
    if s.capture then stopCapture(s,false) end
    if s.timer then timer.Remove(s.timer); s.timer=nil end
    s.test=true; s.testGranted=grantedHere; s.phase=1; s.deadline=0; s.hits=0
    s.pose=nil; s.nextPose=0; s.capturedOnce=nil; s.fallbackUntil=nil; s.lastReason='test armed'; s.side=math.random(0,1)==0 and -1 or 1
    running[p]=s; sync(p,s); return true
end
net.Receive('bz_evade_request',function(_,p) E.Activate(p) end)
concommand.Add('bz_evade',function(p) E.Activate(p) end)
local function status(p)
    local s=owners[p]; local router,rebinds=D.Status()
    local c=captures[p]
    if not s then return '[BZR EVADE] not granted; captured='..tostring(c~=nil)..' router='..router end
    return string.format('[BZR EVADE] phase=%d test=%s hits=%d remaining=%.2f clip=%d router=%s/%d seen=%d blocked=%d attempts=%d captures=%d reason=%s',
        s.phase,tostring(s.test==true),s.hits,math.max(0,s.deadline-CurTime()),s.capture and s.capture.clip or -1,router,rebinds,
        s.seen or 0,s.blocked or 0,s.attempts or 0,s.capturesStarted or 0,s.lastReason or 'not armed (press ALT)')
end
concommand.Add('bz_evade_status',function(p,_,args)
    local target=p; local query=args and args[1]
    if query then
        if IsValid(p) and (not p.IsAdmin or not p:IsAdmin()) then return end
        target=nil
        for _,q in ipairs(player.GetAll()) do
            if tostring(q:UserID())==query or string.lower(q:Nick())==string.lower(query) then target=q; break end
        end
    end
    if not IsValid(target) then return end
    local msg=status(target)
    if IsValid(p) then p:ChatPrint(msg); if p.PrintMessage and HUD_PRINTCONSOLE then p:PrintMessage(HUD_PRINTCONSOLE,msg) end
    else print(msg) end
end)
