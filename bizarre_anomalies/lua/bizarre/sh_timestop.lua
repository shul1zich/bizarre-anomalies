-- One world clock. Owner progress is never derived from client time.
if BZ.TimeStop and BZ.TimeStop.Reset then BZ.TimeStop.Reset() end
local T={}; BZ.TimeStop=T
T.C={
    preparation=.8, interrupt=16, penalty=10,
    duration={2,3,4,5,6}, cooldown={45,50,55,60,65},
    thresholds={0,45,105,185,285}, maxPerHit=45,
    cues={wind='wind',stop='arrest',warning='escapement',resume='release',level='ascend',fail='slip'}
}
T.locales={
    ru={ready='ГОТОВО',wind='ПОДГОТОВКА',broken='ПРЕРВАНО',cool='ОТКАТ',stop='ПАУЗА',lock='ЗАМЕР',key='ВРЕМЯ'},
    en={ready='READY',wind='WINDING',broken='BROKEN',cool='COOLDOWN',stop='STOPPED',lock='FROZEN',key='TIME'}
}
function T.Level(score)
    for i=#T.C.thresholds,1,-1 do if score>=T.C.thresholds[i] then return i end end
    return 1
end
function T.Progress(score)
    local i=T.Level(score)
    local lo,hi=T.C.thresholds[i],T.C.thresholds[i+1]
    return hi and math.Clamp((score-lo)/(hi-lo),0,1) or 1
end
function T.Safe(fn,...)
    local ok,err=pcall(fn,...)
    if not ok then ErrorNoHalt('[TIME STOP] '..tostring(err)..'\n') end
    return ok
end
-- hg.PhysBullet calls this before lifetime, gravity, trace and impact on BOTH realms.
-- Do not remove/recreate the bullet (WFA and SCHULTZ install per-instance callbacks).
local bulletHook='HG.Plugin.List[PhysBullet].Hooks[BulletThink]'
function T.HoldBullets(q)
    q.bullets={}
    local function hold(b)
        if not q.bullets[b] then
            q.bullets[b]=math.max(q.start,b.CreationTime or q.start)
            if SERVER and b.Pos and b.Vel then T.Tracer(q,b.Pos,b.Vel,b.Shooter) end
        end
        return false
    end
    hook.Add(bulletHook,'BZ.TS',hold,HOOK_HIGH or -1)
    if hg and hg.PhysBullet then
        for _,b in pairs(hg.PhysBullet.BulletsTable or {}) do hold(b) end
    end
end
function T.ReleaseBullets(q,now)
    hook.Remove(bulletHook,'BZ.TS')
    for b,since in pairs(q.bullets or {}) do
        if not b.Removed then
            local dt=math.max(now-since,0)
            if b.CreationTime then b.CreationTime=b.CreationTime+dt end
            if b.LastUpdateTime then b.LastUpdateTime=b.LastUpdateTime+dt end
            if SERVER then
                for _,mod in ipairs({BZ.Schultz,BZ.Revenant}) do
                    local s=mod.owners[b.Shooter]
                    if s and s.bullets and s.bullets[b] then s.bullets[b]=s.bullets[b]+dt end
                end
            end
        end
    end
end
function T.Pin(phys,store)
    if not IsValid(phys) or not phys:IsMotionEnabled() or store[phys] then return end
    store[phys]={v=phys:GetVelocity(),a=phys:GetAngleVelocity(),sleep=phys:IsAsleep()}
    phys:EnableMotion(false)
end
function T.Unpin(phys,s)
    if not IsValid(phys) then return end
    phys:EnableMotion(true)
    phys:SetVelocity(s.v)
    phys:AddAngleVelocity(s.a-phys:GetAngleVelocity())
    if s.sleep then phys:Sleep() else phys:Wake() end
end
-- Per-instance overrides only. Restore inherited methods by removing the shadow,
-- and never overwrite a later replacement installed by another addon.
local function hold() end
local function block() return false end
function T.HoldWeapon(q,w)
    if not IsValid(w) or q.weapons[w] then return end
    local s={since=CurTime(),owner=w:GetOwner(),methods={}}
    q.weapons[w]=s
    for _,k in ipairs({'Step','Think','ThinkAdd','Step_Reload','Heal','PrimaryAttack','SecondaryAttack','Reload'}) do
        if isfunction(w[k]) then
            local f=k=='Heal' and block or hold
            s.methods[k]={prior=rawget(w:GetTable(),k),guard=f}
            w[k]=f
        end
    end
    s.timers={}
    local function pause(name)
        if timer.Exists(name) and timer.TimeLeft(name)>0 then
            timer.Pause(name)
            s.timers[name]=true
        end
    end
    pause('AnimCallback'..w:EntIndex())
    for _,name in pairs(w.VM_TimerEvents or {}) do pause(name) end
    -- weapon_tpik_base checks this deadline in a separate Think hook.
    if isnumber(w.CallbackTime) and w.callback then
        s.callback=w.CallbackTime
        w.CallbackTime=math.huge
    end
    if w.ishgweapon and istable(rawget(w:GetTable(),'Primary')) then
        s.nextFire=w.Primary.NextFire
        s.nextShot=w.Primary.Next
    end
    s.primary=w:GetNextPrimaryFire()
    s.secondary=w:GetNextSecondaryFire()
    s.fields={}
    for _,k in ipairs({'reload','LastReload','ReloadNext','SpoonTime','deploy','holster','inspect','NextShot','ReloadStartTime','animtime'}) do
        if isnumber(w[k]) and w[k]>0 then s.fields[k]=w[k] end
    end
end
function T.ReleaseWeapon(w,s)
    for name in pairs(s.timers or {}) do
        if timer.Exists(name) and timer.TimeLeft(name)<=0 then
            if IsValid(w) and w:GetOwner()==s.owner then timer.UnPause(name) else timer.Remove(name) end
        end
    end
    if not IsValid(w) then return end
    for k,item in pairs(s.methods) do
        if w[k]==item.guard then w[k]=item.prior end
    end
    local dt=CurTime()-s.since
    if CLIENT and s.fields and s.fields.animtime and w.animtime==s.shifted then w.animtime=s.fields.animtime end
    if s.callback and w.CallbackTime==math.huge then
        w.CallbackTime=s.callback+dt
        if w:GetOwner()~=s.owner then hook.Remove('Think','AnimCallback'..w:EntIndex()) end
    end
    if w:GetOwner()~=s.owner then return end
    for k,v in pairs(s.fields or {}) do if w[k]==v then w[k]=v+dt end end
    if istable(w.Primary) then
        if isnumber(s.nextFire) and s.nextFire>s.since and w.Primary.NextFire==s.nextFire then w.Primary.NextFire=s.nextFire+dt end
        if isnumber(s.nextShot) and s.nextShot>s.since and w.Primary.Next==s.nextShot then w.Primary.Next=s.nextShot+dt end
    end
    if s.primary and s.primary>s.since and w:GetNextPrimaryFire()==s.primary then w:SetNextPrimaryFire(s.primary+dt) end
    if s.secondary and s.secondary>s.since and w:GetNextSecondaryFire()==s.secondary then w:SetNextSecondaryFire(s.secondary+dt) end
end
function T.LockCommand(cmd,view)
    cmd:ClearButtons(); cmd:ClearMovement(); cmd:SetImpulse(0)
    if cmd.SetMouseX then cmd:SetMouseX(0); cmd:SetMouseY(0) end
    if view then cmd:SetViewAngles(view) end
end
