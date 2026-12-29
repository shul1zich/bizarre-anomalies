-- DEBT: store input trauma, then submit it to Z-CITY once on settlement.
-- No global godmode, organism replacement, or permanent damage hooks.
local D,C,G,R=BZ.Debt or {},BZ.DebtConfig,BZ.DamageGeometry,BZ.Damage
BZ.Debt=D
local ID='BZ.Debt'; local owners={}; local proxy; local refreshTimer
util.AddNetworkString('bz_debt_owner')
local function valid(p)
    return IsValid(p) and p:IsPlayer() and not p.BZPocket and p:Alive() and type(p.organism)=='table' and p.organism.owner==p
end
local function bodyOf(p)
    if not valid(p) then return end
    local b=BZ.Body(p)
    if IsValid(b) and type(b.organism)=='table' and b:GetMaterial()~='NULL' then return b end
end
local function protected(p,b)
    return BZ.Mandom and (BZ.Mandom.IsProtected(p) or BZ.Mandom.IsProtected(b))
end
local function sendOwner(p,on)
    if not IsValid(p) then return end
    p:SetNWBool('BZ.Anomaly.debt',on)
    if not p:IsBot() then net.Start('bz_debt_owner'); net.WriteBool(on); net.Send(p) end
end
local function sync(p,s)
    if not IsValid(p) then return end
    p:SetNWInt('BZ.Debt.Phase',s.phase or 0) -- 0 idle, 1 collecting, 2 settling, 3 cooldown
    p:SetNWFloat('BZ.Debt.End',s.deadline or 0)
    p:SetNWFloat('BZ.Debt.Amount',s.amount or 0)
    p:SetNWInt('BZ.Debt.Hits',s.hits or 0)
    p:SetNWInt('BZ.Debt.Parts',s.parts or 0)
    p:SetNWString('BZ.Debt.Target',s.targetName or '')
end
-- Keep inventory intact; only the currently held weapon is restricted.
local function locked(p)
    local s=owners[p]; return s~=nil and (s.phase==1 or s.phase==2)
end
D.IsLocked=locked
local function hands(p)
    local w=p:GetWeapon('weapon_hands_sh')
    if not IsValid(w) then w=p:GetWeapon('weapon_hg_coolhands') end
    return w
end
local function preserveHolster(s,w)
    if not IsValid(w) or not w.NoHolster then return end
    s.holsterFlags=s.holsterFlags or {}; if s.holsterFlags[w]==nil then s.holsterFlags[w]=w.NoHolster end
    w.NoHolster=false -- native Z-City would otherwise drop it upon forced holster
end
local function forceHands(p)
    if not IsValid(p) or not p:Alive() then return end
    local s=owners[p]; if not s then return end
    if not s.lockStarted then
        s.lockStarted=true; s.previousWeapon=p:GetActiveWeapon()
        for _,w in ipairs(p:GetWeapons()) do preserveHolster(s,w) end
    end
    local w=hands(p)
    if not IsValid(w) and not s.triedHands then s.triedHands=true; w=p:Give('weapon_hands_sh'); if not IsValid(w) then w=hands(p) end end
    if not IsValid(w) then p:SetActiveWeapon(NULL); return end
    if p:GetActiveWeapon()~=w then preserveHolster(s,p:GetActiveWeapon()); p:SelectWeapon(w:GetClass()); p:SetActiveWeapon(w) end
    if w.SetFists and w.GetFists and w:GetFists() then w:SetFists(false) end
end
local function unlock(p,s)
    if not s.lockStarted then return end
    local previous=s.previousWeapon
    if IsValid(p) and p:Alive() then
        -- Restore the prior weapon before restoring its native NoHolster flag.
        if not IsValid(previous) or previous:GetOwner()~=p then
            for w in pairs(s.holsterFlags or {}) do if IsValid(w) and w:GetOwner()==p then previous=w; break end end
        end
        if IsValid(previous) and previous:GetOwner()==p then p:SelectWeapon(previous:GetClass()); p:SetActiveWeapon(previous) end
    end
    for w,flag in pairs(s.holsterFlags or {}) do if IsValid(w) and w.NoHolster==false then w.NoHolster=flag end end
    s.holsterFlags=nil; s.previousWeapon=nil; s.lockStarted=nil; s.triedHands=nil
end
local function clear(s)
    s.queue={}; s.amount=0; s.hits=0; s.parts=0; s.groups={}; s.target=nil; s.targetName=nil; s.index=nil
end
local function cooldown(p,s)
    if BZ.AudioCue then BZ.AudioCue(p,2) end
    clear(s); s.phase=3; s.deadline=CurTime()+C.Cooldown; unlock(p,s); sync(p,s)
end
local function stopIfIdle()
    if next(owners) then return end
    timer.Remove(ID)
    for _,h in ipairs({'ScalePlayerDamage','StartCommand','PlayerSwitchWeapon','PlayerCanLegAttack','WeaponEquip','PlayerDeath','PlayerDisconnected','PlayerSpawn','Player Spawn','PreCleanupMap','PostCleanupMap'}) do hook.Remove(h,ID) end
    R.Release('debt')
    if IsValid(proxy) then proxy:Remove() end; proxy=nil
end
function D.Remove(p)
    local s=owners[p]; if not s then return false end
    owners[p]=nil; unlock(p,s)
    if BZ.AudioCue then BZ.AudioCue(p,2) end
    if IsValid(p) then sync(p,{}); sendOwner(p,false) end
    stopIfIdle(); if refreshTimer then refreshTimer() end; return true
end
function D.Reset()
    local list={}; for p in pairs(owners) do list[#list+1]=p end
    for _,p in ipairs(list) do D.Remove(p) end
    stopIfIdle(); return true
end
local function begin(p,s,target)
    if s.phase~=1 or #s.queue==0 then return false end
    s.phase=2; s.deadline=0; s.target=target; s.targetName=IsValid(target) and target:Nick() or '?'; s.index=1
    sync(p,s)
    if BZ.AudioCue then
        BZ.AudioCue(p,target~=p and 3 or 2)
        if target~=p then BZ.AudioCue(target,4) end
    end
    return true
end
local fields={'Penetration','PenetrationSize','MaxPenLen','ShockMultiplier','BleedMultiplier','PainMultiplier','ImmobilizationMul','HurtMultiplier','BreakBoneMul','RubberBullets','slash','poisoned2'}
local bulletFields={PenetrationSize='Diameter'}
local function metadata(dmg)
    local attacker,inf=dmg:GetAttacker(),dmg:GetInflictor()
    if not IsValid(inf) or inf:IsPlayer() then inf=IsValid(attacker) and attacker:IsPlayer() and attacker:GetActiveWeapon() or attacker end
    if IsValid(inf) and IsValid(inf.weapon) then inf=inf.weapon end
    local data={}
    if IsValid(inf) then
        local bullet=type(inf.bullet)=='table' and inf.bullet or nil
        for _,k in ipairs(fields) do
            local v=bullet and bullet[bulletFields[k] or k]; if v==nil then v=inf[k] end
            if isnumber(v) or isbool(v) then data[k]=v end
        end
        if inf.poisoned2 and dmg:IsDamageType(DMG_SLASH) then inf.poisoned2=nil end
        if bullet and isnumber(bullet.dmgtype) then data.dmgtype=bullet.dmgtype end
    end
    -- These one-shot globals are consumed by the native handler, even on a delayed hit.
    if isnumber(PenetrationGlobal) then data.Penetration=PenetrationGlobal; PenetrationGlobal=nil end
    if isnumber(MaxPenLenGlobal) then data.MaxPenLen=MaxPenLenGlobal; MaxPenLenGlobal=nil end
    return data
end
local function intercept(original,e,dmg)
    local p=BZ.PlayerOfBody(e); local s=p and owners[p]
    if not s or not valid(p) or s.phase~=1 or CurTime()>=s.deadline then return original(e,dmg) end
    local b=bodyOf(p)
    if not b or p.organism.godmode or protected(p,b) or dmg:GetDamage()<=0 or dmg:IsDamageType(DMG_CRUSH) or dmg:IsDamageType(DMG_DISSOLVE) then return original(e,dmg) end
    local inf=dmg:GetInflictor()
    -- Map kill triggers have semantics that cannot be replayed as ordinary trauma.
    if IsValid(inf) and inf:GetClass()=='trigger_hurt' then return original(e,dmg) end
    local hint=s.hint; s.hint=nil
    local group=hint and hint.tick==engine.TickCount() and hint.pos:DistToSqr(dmg:GetDamagePosition())<=4 and b==p and hint.group or nil
    local ok,geometry=pcall(G.Capture,b,dmg,group)
    if not ok or not geometry then return original(e,dmg) end
    local meta=metadata(dmg)
    local amount=dmg:GetDamage()
    local record={geometry=geometry,amount=amount,type=meta.dmgtype or dmg:GetDamageType(),attacker=dmg:GetAttacker(),ammo=dmg:GetAmmoType(),meta=meta}
    s.queue[#s.queue+1]=record; s.amount=s.amount+amount; s.hits=s.hits+1
    local part=geometry.group and geometry.group~=HITGROUP_GENERIC and geometry.group or geometry.name or 'unknown'
    if not s.groups[part] then s.groups[part]=true; s.parts=s.parts+1 end
    dmg:SetDamage(0); dmg:SetDamageForce(vector_origin)
    if #s.queue>=C.MaxHits then begin(p,s,p) else sync(p,s) end
    return true
end
local function getProxy()
    if IsValid(proxy) then return proxy end
    proxy=ents.Create('info_target')
    if not IsValid(proxy) then return end
    proxy:SetNoDraw(true); proxy:Spawn(); return proxy
end
local function replay(b,hit)
    local pos,force,reported=G.Resolve(b,hit.geometry)
    if not pos then return false,'geometry' end
    local inf=getProxy(); if not IsValid(inf) then return false,'proxy' end
    for _,k in ipairs(fields) do inf[k]=hit.meta[k] end
    -- An old weapon or projectile may no longer exist. The proxy preserves the
    -- native penetration parameters without creating a second flying bullet.
    local dmg=DamageInfo()
    dmg:SetDamage(hit.amount); dmg:SetDamageType(hit.type); dmg:SetDamagePosition(pos); dmg:SetReportedPosition(reported); dmg:SetDamageForce(force)
    dmg:SetAttacker(IsValid(hit.attacker) and hit.attacker or game.GetWorld()); dmg:SetInflictor(inf)
    if hit.ammo and hit.ammo>=0 then dmg:SetAmmoType(hit.ammo) end
    -- No stale bullet metadata or global penetration overrides from other hits.
    local oldPen,oldMax=PenetrationGlobal,MaxPenLenGlobal; PenetrationGlobal=nil; MaxPenLenGlobal=nil
    local ok,err=R.Replay(b,dmg)
    PenetrationGlobal,MaxPenLenGlobal=oldPen,oldMax
    return ok,err
end
local function step(p,s)
    if not valid(p) then D.Remove(p); return end
    local now=CurTime()
    if locked(p) then forceHands(p) end
    if s.phase==3 and now>=s.deadline then s.phase=0; s.deadline=0; sync(p,s); if BZ.AudioCue then BZ.AudioCue(p,0) end; return end
    if s.phase==1 and now>=s.deadline then
        if #s.queue==0 then
            local b=bodyOf(p) or p
            sound.Play('bizarre_anomalies/debt/transfer.wav',b:GetPos(),78,100,1)
            D.Remove(p) -- stop clock and release lock before death hooks
            p:Kill()
            if IsValid(p) and hg and hg.ExplodeHead then hg.ExplodeHead(p) end
            return
        end
        begin(p,s,p)
    end
    if s.phase~=2 then return end
    local target=s.target
    if not valid(target) then
        if s.index==1 and target~=p then target=p; s.target=p; s.targetName=p:Nick(); sync(p,s) else cooldown(p,s); return end
    end
    if not R.Ready() then return end
    for _=1,C.Batch do
        if owners[p]~=s then return end
        if not valid(target) then cooldown(p,s); return end
        local b=bodyOf(target)
        if not b then
            -- Do not attack a captive hidden body; if still captive, wait for release.
            return
        end
        if protected(target,b) then return end
        local hit=s.queue[s.index]
        if not hit then cooldown(p,s); return end
        local ok,done,why=pcall(replay,b,hit)
        if not ok or not done then
            if ok and (why=='geometry' or why=='proxy') and s.index==1 and target~=p then s.target=p; s.targetName=p:Nick(); sync(p,s); return end
            if not ok or why~='geometry' then ErrorNoHalt('[BZR DEBT] replay: '..tostring(ok and why or done)..'\n') end
            -- Never retry a hit after an unknown error: it may have partially applied.
            if ok and why=='proxy' then return end
            if ok and why=='geometry' and target~=p then
                local own=bodyOf(p)
                if own and not protected(p,own) then pcall(replay,own,hit) end
            end
        end
        s.index=s.index+1
        if s.index>#s.queue and owners[p]==s then cooldown(p,s); return end
    end
end
-- Owner lifecycle hooks stay installed while granted; periodic work only
-- exists while a debt window, settlement or cooldown is actually running.
refreshTimer=function()
    local work=false; for _,s in pairs(owners) do if s.phase~=0 then work=true; break end end
    if not work then timer.Remove(ID); return end
    if timer.Exists(ID) then return end
    timer.Create(ID,C.Interval,0,function()
        for p,s in pairs(owners) do
            if s.phase~=0 then
            local ok,err=pcall(step,p,s)
            if not ok then ErrorNoHalt('[BZR DEBT] '..tostring(err)..'\n'); D.Remove(p) end
            end
        end
        local settling=false; for _,s in pairs(owners) do if s.phase==2 then settling=true; break end end
        if not settling and IsValid(proxy) then proxy:Remove(); proxy=nil end
        refreshTimer()
    end)
end
local function start()
    if not R.Acquire('debt',intercept) then return false end
    hook.Add('StartCommand',ID,function(p,cmd)
        if not locked(p) then return end
        cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2)
        local w=hands(p)
        if IsValid(w) and p:GetActiveWeapon()~=w then cmd:SelectWeapon(w); forceHands(p) end
    end)
    hook.Add('PlayerSwitchWeapon',ID,function(p,old,new)
        if locked(p) and new~=hands(p) then return true end
    end)
    hook.Add('PlayerCanLegAttack',ID,function(p) if locked(p) then return false end end)
    hook.Add('WeaponEquip',ID,function(w,p) if locked(p) then preserveHolster(owners[p],w) end end)
    hook.Add('ScalePlayerDamage',ID,function(p,g,dmg)
        local s=owners[p]; if s and s.phase==1 and CurTime()<s.deadline and g~=HITGROUP_GENERIC then s.hint={group=g,pos=dmg:GetDamagePosition(),tick=engine.TickCount()} end
    end)
    hook.Add('PlayerDeath',ID,function(p) D.Remove(p) end); hook.Add('PlayerDisconnected',ID,function(p) D.Remove(p) end)
    local function spawned(p) if not OverrideSpawn then D.Remove(p) end end
    hook.Add('PlayerSpawn',ID,spawned); hook.Add('Player Spawn',ID,spawned)
    hook.Add('PreCleanupMap',ID,function() D.Reset() end); hook.Add('PostCleanupMap',ID,function() D.Reset() end)
    return true
end
function D.Apply(p)
    if not bodyOf(p) or owners[p] then return false end
    if not next(owners) and not start() then return false end
    local s={phase=0,deadline=0}; clear(s); owners[p]=s; sync(p,s); sendOwner(p,true); return true
end
-- Explicit activation; granting the anomaly alone never absorbs damage.
function D.Suppress(p)
    local s=owners[p]
    if s and s.phase==1 then
        if #s.queue>0 then begin(p,s,p) else cooldown(p,s) end
    end
end
function D.TemporalBusy() for p in pairs(owners) do if locked(p) then return true end end; return false end
function D.Activate(p)
    if BZ.TimeStop and BZ.TimeStop.Busy() then return false end
    if BZ.Suppressed and BZ.Suppressed(p) then return false end
    if BZ.WOU and BZ.WOU.FateLocked and BZ.WOU.FateLocked(p) then return false end
    if BZ.Erasure and BZ.Erasure.IsActive(p) then return false end
    if BZ.Evade and BZ.Evade.IsCaptured and BZ.Evade.IsCaptured(p) then return false end
    local s=owners[p]; if not s or s.phase~=0 or not valid(p) then return false end
    local b=bodyOf(p); if not b or protected(p,b) or p:InVehicle() then return false end
    if not R.Ready() then return false end
    clear(s); s.hint=nil; s.nextTouch=nil
    s.phase=1; s.deadline=CurTime()+C.Window
    forceHands(p); sync(p,s); refreshTimer(); if BZ.AudioCue then BZ.AudioCue(p,1) end; return true
end
-- Deliberate touch, checked on the server. No scanning of surrounding players.
function D.Transfer(p)
    if BZ.Suppressed and BZ.Suppressed(p) then return false end
    local s=owners[p]; if not s or s.phase~=1 or #s.queue==0 or not valid(p) or CurTime()>=s.deadline then return false end
    local b=bodyOf(p); if not b or protected(p,b) or p:InVehicle() or (s.nextTouch or 0)>CurTime() then return false end
    s.nextTouch=CurTime()+0.3
    local origin=p:GetShootPos()
    if b~=p then
        local i=b:LookupAttachment('eyes'); local a=i and i>0 and b:GetAttachment(i)
        origin=a and a.Pos or b:WorldSpaceCenter()
    end
    local tr=util.TraceLine({start=origin,endpos=origin+p:GetAimVector()*C.TouchRange,filter={p,b},mask=MASK_SHOT})
    local q=BZ.PlayerOfBody(tr.Entity); local qb=bodyOf(q)
    if not qb or q==p or protected(q,qb) then return false end
    -- Preflight every hit; reject targets whose skeleton cannot receive the debt.
    for _,hit in ipairs(s.queue) do if not G.Resolve(qb,hit.geometry) then return false end end
    return begin(p,s,q)
end
concommand.Add('bz_debt_activate',function(p) if IsValid(p) then D.Activate(p) end end)
concommand.Add('bz_debt_transfer',function(p) if IsValid(p) then D.Transfer(p) end end)
concommand.Add('bz_debt_status',function(p)
    if IsValid(p) and not p:IsAdmin() then return end
    local function out(s) if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,s..'\n') else print(s) end end
    local status=R.Status(); out('[BZR] DEBT router: '..status)
    for q,s in pairs(owners) do if IsValid(q) then out(string.format('%s | phase=%d | hits=%d | input damage=%.1f | remaining=%.1f | target=%s',q:Nick(),s.phase,s.hits,s.amount,math.max(0,s.deadline-CurTime()),s.targetName or '-')) end end
end)
