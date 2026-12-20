-- WONDER OF U / server lifecycle. Persistent registration is cheap, the last
-- owner releases the scheduler, combat hooks and all instance adapters.
if BZ.WOU.Reset then BZ.WOU.Reset() end
local C=BZ.WOUConfig
local W={SoundPath=BZ.WOU.SoundPath}
BZ.WOU=W
local ID='BZ.WOU'
local debugMode=CreateConVar('bz_wou_debug','0',FCVAR_NONE,'Server diagnostics for WONDER OF U',0,1)
function W.Debugging() return debugMode:GetBool() end
concommand.Add('bz_wou_debug_set',function(p,_,args)
    if IsValid(p) and not p:IsAdmin() then return end
    local enabled=tonumber(args[1])==1
    if debugMode.SetBool then debugMode:SetBool(enabled) else RunConsoleCommand('bz_wou_debug',enabled and '1' or '0') end
    local msg='[BZR WOU] debug='..tostring(enabled)
    if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,msg..'\n') else print(msg) end
end)
local function fresh()
    W.beforeDamage=setmetatable({},{__mode='k'})
    W.presses={}; W.gates={}; W.owners={}; W.victims={}; W.displaced={}; W.shots={}; W.missed={}; W.swings={}; W.artificial={}; W.rejected={}; W.equipChecks={}
    W.pickups=W.pickups or setmetatable({},{__mode='k'})
    W.reserved=setmetatable({},{__mode='k'})
    W.doorJobs={}; W.held={}; W.draws={}; W.conflicts={}; W.assists={}; W.meds={}
    W.guards={}; W.meleeGuards={}; W.throws={}; W.throwables={}; W.redirects={}; W.chains={}; W.artificialFlights={}; W.bursts={}; W.friendInput={}; W.flights={}; W.roadReady=0; W.paths=0; W.pathReset=0
    W.friendCursor=0; W.nextFriend=0; W.scans=0
end
fresh()
include('bizarre/wou/sv_intent.lua')
include('bizarre/wou/sv_sense.lua')
include('bizarre/wou/sv_director.lua')
include('bizarre/wou/sv_engine.lua')
include('bizarre/wou/sv_body.lua')
include('bizarre/wou/sv_weapon.lua')
include('bizarre/wou/sv_world.lua')
include('bizarre/wou/sv_physics.lua')
include('bizarre/wou/sv_flights.lua')
include('bizarre/wou/sv_defense.lua')
include('bizarre/wou/sv_throw.lua')
include('bizarre/wou/sv_context.lua')

local sounds={}
for k in pairs(C.Sounds) do
    local path='sound/bizarre_anomalies/'..W.SoundPath(k)
    if file.Exists(path,'GAME') then resource.AddFile(path); sounds[k]=true end
end
for _,id in ipairs({'state','cue','effect','weapon','gate','discharge'}) do util.AddNetworkString('bz_wou_'..id) end
local function client(p) return IsValid(p) and p:IsPlayer() and not p:IsBot() end
-- No target identity or score is sent to the predicted weapon.
function W.UpdateGate(p)
    if not client(p) then return end
    local needed=false
    for _,s in pairs(W.owners) do
        local a=s.pairs[p]
        if a and (a.awakened or a.ownerStarted or s.mark==a) then needed=true; break end
    end
    if (W.gates[p]==true)==needed then return end
    W.gates[p]=needed or nil
    net.Start('bz_wou_gate'); net.WriteBool(needed); net.Send(p)
end
function W.Cue(p,name)
    if not client(p) or not sounds[name] then return false end
    net.Start('bz_wou_cue'); net.WriteString(name); net.Send(p)
    return true
end
function W.Effect(p,kind,ends,value)
    if not client(p) then return end
    net.Start('bz_wou_effect'); net.WriteString(kind); net.WriteFloat(ends); net.WriteFloat(value); net.Send(p)
end
function W.WeaponSync(p,w,ends,abort,present)
    if IsValid(w) and w:GetOwner()==p and w.SetNWInt then w:SetNWInt('Clip1',w:Clip1()) end
    if not client(p) or not IsValid(w) or w:GetOwner()~=p then return end
    net.Start('bz_wou_weapon')
    net.WriteEntity(w); net.WriteFloat(ends); net.WriteBool(abort)
    net.WriteFloat(w.LastReload or 0); net.WriteInt(w:Clip1(),16)
    net.WriteUInt(w.drawBullet==nil and 0 or w.drawBullet and 1 or 2,2)
    local v=W.victims[p]
    net.WriteBool(v and v.jam and v.jam.weapon==w and v.jam.manual==true or false)
    net.WriteBool(present==true)
    if abort then
        local recipients=RecipientFilter()
        recipients:AddPVS(p:GetPos()); recipients:AddPlayer(p)
        net.Send(recipients)
    else net.Send(p) end
end
local function state(s,off)
    if not client(s.p) then return end
    net.Start('bz_wou_state')
    net.WriteBool(not off)
    if not off then
        net.WriteFloat(s.omen); net.WriteFloat(s.omenCD)
        net.WriteFloat(s.fate); net.WriteFloat(s.fateCD)
        net.WriteUInt(s.strength or 0,2)
        net.WriteFloat(s.mark and s.mark.markUntil or 0); net.WriteFloat(s.bearing or 0)
    end
    net.Send(s.p)
end

W.SendState=state

function W.Authorized(s)
    return IsValid(s.w) and s.w:GetOwner()==s.p and W.owners[s.p]==s
end
function W.FateLocked(p)
    local s=W.owners[p]
    return s~=nil and s.fate>CurTime()
end

-- Stable ranking and coarse world-space bearings. Only the owner receives
-- a direction and an intensity. Never replicate the target or its distance.
local function sense(s,now)
    local best,rank,vector
    local eye=s.p:EyePos()
    for _,a in pairs(s.pairs) do
        if a.active and a.defense<=now and W.Live(a.q) and not W.Forced(a.q,now) and a.score>0 then
            local delta=BZ.Body(a.q):WorldSpaceCenter()-eye
            local value=a.score+22/(1+delta:Length()/300)+math.max(0,3-(now-a.hostile))*5
            if W.Immobile(a.q,now) then value=value-28 end
            if a==s.focus then value=value+C.OmenStick end
            if not best or value>rank or value==rank and a.q:UserID()<best.q:UserID() then
                best,rank,vector=a,value,delta
            end
        end
    end
    local strength,bearing=0,0
    if best then
        local step=C.OmenSector
        local raw=vector:Angle().y
        bearing=math.floor(raw/step+0.5)*step%360
        if best==s.focus and math.abs(math.AngleDifference(raw,s.bearing))<step*0.62 then bearing=s.bearing end
        strength=best.score>=75 and 3 or best.score>=45 and 2 or 1
    end
    local changed=s.strength~=strength or s.bearing~=bearing
    s.focus=best; s.strength=strength; s.bearing=bearing
    s.refresh=now+C.Scan
    return changed
end
local function kickGuard()
    local needed=false
    for p in pairs(W.owners) do if W.FateLocked(p) then needed=true; break end end
    BZ.Evade.SetErasureKickGuard(needed,'wou')
end

-- Long ray distinguishes an out-of-range player (invalid personal cast)
-- from an empty aim. The first solid hit is authoritative, including bodies.
local function fateTarget(s,now)
    local p=s.p
    local src=p:GetShootPos()
    local tr=util.TraceLine({start=src,endpos=src+p:GetAimVector()*32768,mask=MASK_SHOT,
        filter={p,BZ.Body(p),s.w}})
    if tr.StartSolid or tr.AllSolid then return false,'blocked' end
    local q=BZ.PlayerOfBody(tr.Entity)
    if q then
        if q==p or not W.Live(q) or W.Forced(q,now) or W.Immobile(q,now) then return false,'invalid player' end
        if (tr.HitPos and tr.HitPos:DistToSqr(src)>C.MarkRange^2)
            or BZ.Body(q):WorldSpaceCenter():DistToSqr(p:WorldSpaceCenter())>C.MarkRange^2 then
            return false,'out of range'
        end
        local a=W.Pair(s,q)
        if a.defense>now then return false,'self-defense' end
        return true,a
    end
    if tr.Hit and not tr.HitWorld then return false,'invalid target' end
    for _,a in pairs(s.pairs) do
        if W.Eligible(a,now) then return true end
    end
    return false,'no eligible pursuers'
end

function W.Activate(w,kind)
    if not IsValid(w) then return false end
    local p=w:GetOwner()
    if BZ.Suppressed and BZ.Suppressed(p) then return false end
    local s=W.owners[p]
    local now=CurTime()
    if not s or w~=s.w or not W.Live(p) or p:GetActiveWeapon()~=w or p:InVehicle()
        or W.Forced(p,now) or W.Immobile(p,now) or p:GetMoveType()~=MOVETYPE_WALK then return false end
    if kind=='omen' and s.omenCD<=now then
        s.omen=now+C.Omen; s.omenCD=s.omen+C.OmenCD
        sense(s,now)
        if s.focus then W.Cue(p,'sense'); W.Cue(s.focus.q,'sense') end
    elseif kind=='fate' and s.fateCD<=now then
        local ok,target=fateTarget(s,now)
        if not ok then
            if W.Debugging() then print('[BZR WOU] owner='..p:UserID()..' mark rejected / '..target) end
            return false
        end
        if target then
            W.Mark(s,target,now); W.Cue(p,'mark'); s.fateCD=now+C.FateCD; state(s); return true
        end
        s.fate=now+C.Fate; s.fateCD=s.fate+C.FateCD; s.held=p:KeyDown(IN_ATTACK)
        W.MarkFate(s,now)
        kickGuard()
    else return false end
    state(s)
    return true
end
function W.CancelActive(p)
    local s=W.owners[p]
    if not s then return end
    local now=CurTime()
    if s.fate>now then s.fateCD=now+C.FateCD end
    if s.omen>now then s.omenCD=now+C.OmenCD end
    for _,a in pairs(s.pairs) do a.boost=nil end
    s.fate=0; s.omen=0; s.focus=nil; s.strength=0
    kickGuard(); state(s)
end

local function ownerStep(s,now)
    local p=s.p
    if s.mark and not W.Marked(s.mark,now) then W.Unmark(s); state(s) end
    if (s.omen>now or s.fate>now) and (W.Immobile(p,now) or W.Forced(p,now) or p:InVehicle()) then
        W.CancelActive(p)
    elseif s.fate>0 and now>=s.fate then
        s.fate=0; kickGuard()
    end
    if s.omen>now and s.refresh<=now and sense(s,now) then state(s) end
    if s.omen>0 and s.omen<=now then s.omen=0; s.strength=0; s.focus=nil end
    for _,a in pairs(s.pairs) do
        W.StepPair(a,now)
    end
end

local pending={}
local bound=false
local events={}
local function add(id,fn,priority)
    events[id]=true
    hook.Add(id,ID,fn,priority)
end
local function idle()
    if not bound or next(W.owners) then return end
    bound=false
    W.CleanupFlights()
    for p in pairs(W.throws) do W.ClearThrow(p) end
    for p in pairs(W.guards) do W.Unguard(p) end
    for p in pairs(W.meleeGuards) do W.ClearMelee(p) end
    timer.Remove(ID)
    for id in pairs(events) do hook.Remove(id,ID) end
    events={}
    kickGuard()
    BZ.Damage.Release('wou')
    for _,v in pairs(W.victims) do
        if v.pending then W.Cancel(v.pending.a,'last owner') end
        W.ClearEffects(v)
    end
    fresh()
end

local function revoke(p,remove)
    local s=W.owners[p]
    if not s then return end
    for _,records in ipairs({W.bursts,W.friendInput,W.redirects,W.chains}) do
        for ent,r in pairs(records) do if r.a.owner==p then records[ent]=nil end end
    end
    W.Unmark(s)
    W.CleanupFlights(p)
    for e,j in pairs(W.doorJobs) do if j.a.owner==p then j.v.slam=nil; W.doorJobs[e]=nil end end
    W.owners[p]=nil
    for q,a in pairs(s.pairs) do W.Cancel(a,'owner removed'); W.UpdateGate(q) end
    if W.Debugging() and IsValid(p) then print('[BZR WOU] owner '..p:UserID()..' stopped') end
    for _,v in pairs(W.victims) do
        for actor,record in pairs(v.friendSight or {}) do
            if record.owner==p then v.friendSight[actor]=nil end
        end
        if v.recovery and v.recovery.owner==p then v.recovery=nil end
        W.ClearEffects(v,p)
    end
    state(s,true)
    if IsValid(s.w) then
        s.w.BZWOUOwner=nil
        if remove then s.w:Remove() end
    end
    kickGuard()
    idle()
end

function W.Release(w)
    for p,s in pairs(W.owners) do if s.w==w then revoke(p,false); return end end
end
function W.OwnerChanged(w)
    if w.BZWOUOwner and w:GetOwner()~=w.BZWOUOwner then W.Release(w) end
end
local function gone(p)
    W.Unguard(p)
    W.ClearMelee(p)
    W.CleanupFlights(p,true)
    W.ClearThrow(p)
    W.ClearContext(p); W.presses[p]=nil
    for e,j in pairs(W.doorJobs) do if j.a.q==p then W.doorJobs[e]=nil end end
    for _,records in ipairs({W.bursts,W.friendInput,W.redirects,W.chains}) do
        for ent,r in pairs(records) do
            if r.a.q==p or r.a.owner==p then records[ent]=nil end
        end
    end
    W.chains[p]=nil; W.bursts[p]=nil; W.friendInput[p]=nil; W.artificialFlights[p]=nil
    for _,s in pairs(W.owners) do
        if s.mark and s.mark.q==p then W.Unmark(s); state(s) end
        if s.pairs[p] then W.Cancel(s.pairs[p],'target gone'); s.pairs[p]=nil end
    end
    W.UpdateGate(p)
    local v=W.victims[p]
    if v then W.ClearEffects(v); W.victims[p]=nil end
    W.displaced[p]=nil; W.shots[p]=nil; W.missed[p]=nil; W.swings[p]=nil; W.artificial[p]=nil; W.rejected[p]=nil
    pending[p]=nil; W.equipChecks[p]=nil
    revoke(p,true)
end
function W.Reset()
    local list={}
    for p in pairs(W.owners) do list[#list+1]=p end
    for _,p in ipairs(list) do revoke(p,true) end
    pending={}
    idle()
    fresh()
end

function W.Displaced(p)
    if not bound then return end
    W.displaced[p]=CurTime()+C.Lost
    for _,s in pairs(W.owners) do
        for q,a in pairs(s.pairs) do
            if q==p or s.p==p then
                a.track=nil; a.chase=0; a.aim=0
                W.StopPursuit(a,'forced displacement')
            end
        end
    end
end

local last
function W.Tick()
    if BZ.TimeStop and BZ.TimeStop.world then last=CurTime(); return end
    local now=CurTime()
    local dt=math.Clamp(now-last,0,C.Scan*2)
    last=now; W.scans=0
    for p,r in pairs(W.artificialFlights) do if r.expires<now then W.artificialFlights[p]=nil end end
    for p,row in pairs(W.conflicts) do
        for target,expires in pairs(row) do if expires<=now then row[target]=nil end end
        if not next(row) then W.conflicts[p]=nil end
    end
    for p,r in pairs(W.guards) do
        if r.expires<=now or not IsValid(r.weapon) or not W.Live(p) or p:GetActiveWeapon()~=r.weapon then W.Unguard(p) end
    end
    for p,r in pairs(W.meleeGuards) do
        if not W.Live(p) or not IsValid(r.w) or p:GetActiveWeapon()~=r.w then W.ClearMelee(p) end
    end
    for p,s in pairs(W.owners) do
        if not W.Live(p) then gone(p)
        elseif not W.Authorized(s) then revoke(p,false) end
    end
    if not bound then return end
    for q,v in pairs(W.victims) do
        if not W.Live(q) then gone(q) else W.StepVictim(v,now) end
    end
    for p,s in pairs(W.owners) do
        for q,a in pairs(s.pairs) do
            if not W.Live(q) then
                if s.mark==a then W.Unmark(s); state(s) end
                W.Cancel(a,'gone'); s.pairs[q]=nil
            end
        end
    end
    W.Scan(now,dt)
    W.CheckDoors(now)
    for _,s in pairs(W.owners) do ownerStep(s,now) end
end
local function tryCommandShot(p,cmd,now)
    if not cmd or not cmd.KeyDown or not cmd:KeyDown(IN_ATTACK) then return false end
    local ok,blocked=pcall(W.CommandShot,p,cmd,now)
    if ok then return blocked end
    if (W.nextInputError or 0)<=now then
        W.nextInputError=now+1
        ErrorNoHalt('[BZR WOU] input / '..tostring(blocked)..'\n')
    end
    return false
end
local function command(p,cmd)
    W.BeginInput(p,cmd)
    local v=W.victims[p]
    if v and v.jam and (v.jam.ends<=CurTime() or not IsValid(v.jam.weapon) or v.jam.weapon:GetOwner()~=p) then
        W.UpdateEffects(v,CurTime())
    end
    if W.FateLocked(p) then
        local s=W.owners[p]
        if cmd.KeyDown and cmd:KeyDown(IN_ATTACK) then
            if not s.held then W.Activate(s.w,'omen') end
            s.held=true
        else s.held=nil end
        cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2)
        if IN_GRENADE1 then cmd:RemoveKey(IN_GRENADE1) end
        if IN_GRENADE2 then cmd:RemoveKey(IN_GRENADE2) end
        cmd:SetImpulse(0)
        local w=W.owners[p].w
        if IsValid(w) then
            cmd:SelectWeapon(w)
            if p:GetActiveWeapon()~=w and w:GetOwner()==p and not W.Immobile(p,CurTime()) then p:SetActiveWeapon(w) end
        end
    else
        W.GuardMelee(p,p:GetActiveWeapon())
        W.ContextCommand(p,cmd,CurTime())
        if W.FriendlyInput(p,cmd,CurTime()) then return end
        W.ClearJamInput(p,cmd,CurTime())
        local v=W.victims[p]
        if v and v.jam and v.jam.ends>CurTime() and p:GetActiveWeapon()==v.jam.weapon then
            if cmd:KeyDown(IN_ATTACK) then v.heldBlocks=(v.heldBlocks or 0)+1 end
            cmd:RemoveKey(IN_ATTACK)
        elseif not tryCommandShot(p,cmd,CurTime()) then W.Guard(p) end
    end
end
local function deny(p) if W.FateLocked(p) then return false end end
local function switch(p,_,new)
    if W.FateLocked(p) and new~=W.owners[p].w then return true end
    W.Unguard(p)
    W.ClearThrow(p)
    W.ClearMelee(p)
    W.Equipment(p,new)
    local v=W.victims[p]
    if v and v.pending and v.pending.weapon and v.pending.weapon~=new then W.Cancel(v.pending.a,'switch') end
end
local function control(p,down)
    if not IsValid(p) then return end
    if W.owners[p] and down then W.CancelActive(p) end
    W.Protect(p,CurTime(),down)
    for _,s in pairs(W.owners) do
        local a=s.pairs[p]
        if a and a.awakened and a.active then
            -- Native Fake/Fake Up are transient; don't erase actual hostility.
            a.attack=math.max(a.attack or 0,CurTime()+C.Aggression)
            if not down then W.First(a,CurTime()) end
        end
    end
end
local function removed(ent)
    for _,v in pairs(W.victims) do
        if v.pending and (v.pending.weapon==ent or v.pending.obj==ent) then W.Cancel(v.pending.a,'entity removed') end
        if v.jam and v.jam.weapon==ent then v.jam=nil end
        if v.door==ent then v.door=nil end
        if v.slam==ent then v.slam=nil end
        if v.struck==ent then v.struck=nil end
        if v.steer and v.steer.car==ent then v.steer=nil end
    end
    W.doorJobs[ent]=nil; W.pickups[ent]=nil; W.throwables[ent]=nil; W.redirects[ent]=nil
    W.reserved[ent]=nil
    if ent.BZWOUOwner then W.Release(ent) end
end
function W.BlockMelee(ent,d)
    local p=BZ.PlayerOfBody(d:GetAttacker())
    if not p or not W.FateLocked(p) or not d:IsDamageType(DMG_CLUB+DMG_SLASH) then return end
    local inf=d:GetInflictor()
    if inf==p or (IsValid(inf) and inf:IsWeapon() and inf:GetOwner()==p) then
        d:SetDamage(0); d:SetDamageForce(vector_origin)
        return true
    end
end

-- Engine post hook counts completed traces. PhysBullet has a separate
-- setup event (pellets included). Never add the two channels together.
function W.NoteBullet(p,phys)
    if not W.Live(p) then return end
    local v=W.Victim(p)
    local key=phys and 'physSetup' or 'enginePost'
    v[key]=(v[key] or 0)+1
end
-- Life scope survives SWEP removal, re-grant and anomaly resets.
hook.Add('PlayerSpawn','BZ.WOU.Life',function(p)
    if not OverrideSpawn then p.BZWOUUsedLast=nil; p.BZWOUIntro=nil end
end)
local function bind()
    if bound then return true end
    if not BZ.Damage.Acquire('wou',W.BlockMelee) then return false end
    bound=true
    local function died(p)
        for owner,s in pairs(W.owners) do
            local a=s.pairs[p]
            if a and a.active and a.awakened and W.Live(owner) then W.Cue(owner,'death') end
        end
        gone(p)
    end
    add('DoPlayerDeath',died); add('PlayerDeath',died); add('PlayerDisconnected',gone)
    local function spawned(p) if not OverrideSpawn then gone(p) end end
    add('PlayerSpawn',spawned); add('Player Spawn',spawned)
    for _,id in ipairs({'PreCleanupMap','PostCleanupMap','ShutDown','ZB_EndRound','ZB_PreRoundStart','OnReloaded'}) do add(id,W.Reset) end
    add('EntityRemoved',removed)
    add('PlayerCanPickupWeapon',function(p,w)
        if W.FateLocked(p) or (IsValid(w) and w:GetClass()==C.Class and not pending[p]
            and (not W.owners[p] or W.owners[p].w~=w)) then return false end
    end)
    local function temporary(_,e) if IsValid(e) and e.BZWOUTemp then return false end end
    add('PhysgunPickup',temporary)
    add('GravGunPickupAllowed',temporary)
    add('AllowPlayerPickup',temporary)
    add('WeaponEquip',function(w,p) W.Equipment(p,w) end)
    add('PlayerSwitchWeapon',switch,HOOK_HIGH or -1)
    add('PlayerSwitchInFake',switch,HOOK_HIGH or -1)
    add('PlayerCanLegAttack',deny,HOOK_HIGH or -1)
    add('CanPlayerEnterVehicle',deny)
    add('GravGunPunt',deny)
    add('StartCommand',command,HOOK_HIGH or -1)
    add('SetupMove',function(p,mv,cmd)
        local v=W.victims[p]; local j=v and v.jam
        if cmd and cmd.KeyDown and cmd:KeyDown(IN_ATTACK) and not W.FateLocked(p) and not W.InputArtificial(p,CurTime()) then tryCommandShot(p,cmd,CurTime()) end
        v=W.victims[p]; j=v and v.jam
        if j and j.ends>CurTime() and p:GetActiveWeapon()==j.weapon and not W.InputArtificial(p,CurTime()) then
            if cmd then cmd:RemoveKey(IN_ATTACK) end
            if mv.GetButtons and mv.SetButtons and bit then mv:SetButtons(bit.band(mv:GetButtons(),bit.bnot(IN_ATTACK))) end
        end
    end)
    add('PlayerPostThink',function(p) if W.Live(p) then W.ObserveMelee(p,CurTime()); W.Guard(p); W.GuardThrow(p,p:GetActiveWeapon()) end end)
    add('OnEntityCreated',W.ObserveThrow)
    add('Tick',function()
        -- Failure of one physical adapter must not starve the projectile and
        -- friendly input stages for the remainder of the round.
        local now=CurTime()
        for _,stage in ipairs({W.PhysicsTick,W.StepDoors,W.StepThrowables,W.StepRedirects,W.StepChains,W.StepBursts,W.StepFriendlyInput,W.ScanFriends}) do
            local ok,err=pcall(stage,now)
            if not ok and (W.nextPhysicsError or 0)<=now then W.nextPhysicsError=now+1; ErrorNoHalt('[BZR WOU] physics stage '..tostring(err)..'\n') end
        end
    end)
    add('PreHomigradDamage',function(target,d,_,body)
        local q=BZ.PlayerOfBody(body) or BZ.PlayerOfBody(target)
        if d and W.owners[q] and W.Live(q) then W.beforeDamage[d]=W.Critical(q) end
    end,HOOK_HIGH or -1)
    add('HomigradDamage',W.OnDamage,HOOK_HIGH or -1)
    add('EntityTakeDamage',W.Struck)
    add('PostEntityFireBullets',function(ent,data)
        if data and (data.penetrated or 0)==0 then W.NoteBullet(BZ.PlayerOfBody(data.Attacker) or BZ.PlayerOfBody(ent),false) end
    end)
    add('EntityFireBullets',W.OnShot,HOOK_HIGH or -1)
    add('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]',function(b) W.OnShot(b.Shooter,b,true) end)
    -- Map buttons and Z-City may open the door through an input without
    -- returning to the regular PlayerUse hook.
    add('AcceptInput',function(e,name,activator)
        if (name=='Open' or name=='OpenAwayFrom' or name=='Toggle') and W.Live(activator) then
            W.Used(activator,e)
        end
    end)
    add('PlayerUse',function(p,e)
        if W.FateLocked(p) and IsValid(e) and not (hgIsDoor and hgIsDoor(e)) then return false end
        if IsValid(e) and e.BZWOUTemp then return false end
        W.Used(p,e)
    end)
    add('HG_MovementCalc_2',W.Move)
    add('Fake',function(p) control(p,true) end)
    add('Fake Up',function(p) control(p,false) end)
    add('HG_OnOtrub',function(p) control(p,true) end)
    add('HG_OnWakeOtrub',function(p) control(p,false) end)
    add('OnPlayerHitGround',W.Landing)
    add('HGReloading',function(w)
        local v=W.victims[w:GetOwner()]
        if v and v.pending and v.pending.weapon==w then W.Cancel(v.pending.a,'reload') end
    end)
    last=CurTime()
    timer.Create(ID,C.Scan,0,function()
        local ok,err=pcall(W.Tick)
        if not ok then
            -- One adapter error must not silently delete every player's curse.
            if (W.nextTickError or 0)<=CurTime() then W.nextTickError=CurTime()+2; ErrorNoHalt('[BZR WOU] tick '..tostring(err)..'\n') end
        end
    end)
    return true
end

function W.Equip(w,p)
    if pending[p] then w.BZWOUOwner=p; return end
    if W.owners[p] and W.owners[p].w==w then return end
    timer.Simple(0,function()
        if IsValid(w) and (not W.owners[p] or W.owners[p].w~=w) then w:Remove() end
    end)
end
function W.Give(p)
    if not W.Live(p) or not hg or not hg.organism or not hg.GetCurrentCharacter then return false end
    local old=W.owners[p]
    if old and W.Authorized(old) then return true end
    if old then revoke(p,true) end
    if not bind() then return false end
    pending[p]=true
    local ok,w=pcall(p.Give,p,C.Class)
    pending[p]=nil
    if ok and not IsValid(w) then w=p:GetWeapon(C.Class) end
    if not ok or not IsValid(w) or w:GetOwner()~=p then idle(); return false end
    w.BZWOUOwner=p
    local s={p=p,w=w,pairs={},attempts=0,successes=0,omen=0,omenCD=0,fate=0,fateCD=0}
    W.owners[p]=s
    state(s)
    if not p.BZWOUIntro and W.Cue(p,'grant') then p.BZWOUIntro=true end
    return true
end
include('bizarre/wou/sv_debug.lua')
