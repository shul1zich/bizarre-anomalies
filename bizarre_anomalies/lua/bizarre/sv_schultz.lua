local S=BZ.Schultz
local C=S.C
S.owners={}
S.active={}
for _,id in ipairs({'state','turn','cycle','activate','aspect','hawk','blood','assist','six'}) do util.AddNetworkString('bz_schultz_'..id) end
function S.Free(p,t)
    if BZ.Diver and BZ.Diver.active[p] then return false end
    if not S.Live(p) or p:InVehicle() or BZ.Body(p)~=p then return false end
    local W=BZ.WOU
    return not W.Forced(p,t) and not W.Immobile(p,t) and not W.FateLocked(p)
end
-- Keep Free for standing-only operations. WOU.Immobile includes every fake
-- body, even one whose owner still controls both hands.
function S.Control(p,t)
    if not S.Live(p) or p:InVehicle() then return false end
    if BZ.Body(p)==p then return S.Free(p,t) end
    local o=p.organism
    return o.alive and o.canmove~=false and not o.otrub and not o.incapacitated
        and (o.stun or 0)<=t and (o.lightstun or 0)<=t and (p.HandsStun or 0)<=t
        and not p:GetNetVar('handcuffed',false) and not BZ.WOU.Forced(p,t) and not BZ.WOU.FateLocked(p)
end
function S.Held(p)
    local w=p:GetActiveWeapon()
    if not IsValid(w) and BZ.Body(p)~=p and IsValid(p.ActiveWeapon) and p.ActiveWeapon:GetOwner()==p then
        return p.ActiveWeapon
    end
    return w
end
function S.Reject(s,reason)
    s.refusal=reason
    if S.debug then print('[SCHULTZ]',s.p,reason) end
    return false
end
function S.Sync(s,instant,step)
    if not IsValid(s.p) then return end
    if not s.removed then S.Reconcile(s,step) end
    net.Start('bz_schultz_state')
    net.WriteUInt(s.removed and 0 or s.form,3)
    if not s.removed then
        local f=S.Forms[s.form]
        net.WriteUInt(s.choice,3)
        for _,id in ipairs(f.order) do net.WriteFloat(s.cd[id] or 0) end
        net.WriteUInt(s.mask,6)
        net.WriteBool(s.quick==true)
        net.WriteBool(s.six==true)
        net.WriteBool(instant==true)
        net.WriteString(s.notice or '')
        s.notice=nil
        net.WriteBool(IsValid(s.bomb))
        local d=IsValid(s.gun) and s.gun.Drum or {}
        for i=1,6 do net.WriteInt(d[i] or 0,3) end
        s.drum=table.concat(d,',')
    end
    net.Send(s.p)
end
local hints={
    ['B32 unavailable']='schultz.b32',['no native B32 dispatch']='schultz.b32',
    ['no PhysBullet']='schultz.physics',
    ['muzzle unavailable']='schultz.muzzle',
    ['muzzle obstructed']='schultz.obstructed',
    ['line of sight blocked']='schultz.covered',['requested region covered']='schultz.covered',['torso blocked']='schultz.covered',['missing Head1']='schultz.covered',['missing R_Hand']='schultz.covered',
    ['target unarmed']='schultz.unarmed',
    ['muzzle off target']='schultz.aim',
    ['outside draw cone']='schultz.cone',
    ['requires melee approach']='schultz.melee',
    ['QUICK DRAW inactive']='schultz.stance',
    ['empty drum']='schultz.reload',['control unavailable']='schultz.locked',
    ['already charged']='schultz.already',['drawing or reloading']='schultz.loading',
    ['no eligible weapon']='schultz.target',['throw blocked']='schultz.blocked',
    ['WOU refusal']='schultz.misfire',jam='schultz.jam',['bomb active']='schultz.bomb',
    ['full drum']='schultz.drum',conflict='schultz.conflict',
    ['six charged']='schultz.six',ragdoll='schultz.ragLock',
    ['cooldown']='schultz.cd',['hands unavailable']='schultz.hands'
}
function S.RefusalKey(reason)
    return hints[reason] or 'schultz.unavailable'
end
local function denied(s,reason)
    if reason then S.Reject(s,reason) end
    s.notice=S.RefusalKey(s.refusal)
    S.Sync(s)
    return false
end
function S.Use(s,id,t,target)
    if BZ.Suppressed and BZ.Suppressed(s.p) then return false end
    local f=S.Forms[s.form]
    if not f.cooldown[id] or not S.active[id] then return false end
    if id=='quick' and BZ.Body(s.p)~=s.p then return denied(s,'ragdoll') end
    if not S.Control(s.p,t) or not S.Personal(s.p,s.gun) then return denied(s,'control unavailable') end
    S.Reconcile(s)
    s.refusal=nil
    local org=s.p.organism
    if org.rarmamputated and (id~='pipe' or org.larmamputated) and not (id=='quick' and s.quick) then
        return denied(s,'control unavailable')
    end
    if (id=='six' and s.special>0) or (id=='ricochet' and s.six) then return denied(s,'conflict') end
    if s.six and (id=='six' or id=='disarm' or id=='quick' and not s.quick) then return denied(s,'six charged') end
    if (s.cd[id] or 0)>t then return denied(s,'cooldown') end
    if not S.active[id](s,t,target) then return denied(s) end
    if id~='ricochet' and id~='six' and f.cooldown[id]>0 then s.cd[id]=t+f.cooldown[id] end
    S.Sync(s)
    return true
end
for _,id in ipairs({'inventory','appearance','hawk','ricochet','six','six_trace','blood','shots','quickdraw','pipebomb','controls','debug'}) do
    include('bizarre/schultz/sv_'..id..'.lua')
end
local nextScan=0
local function tick()
    local t=CurTime()
    local scan=t>=nextScan
    local reactive=false
    for p,s in pairs(S.owners) do
        if not S.Live(p) then S.Remove(p)
        elseif not (BZ.TimeStop and BZ.TimeStop.Frozen(p)) then
            local org=p.organism
            if org.alive and not (BZ.Suppressed and BZ.Suppressed(p)) then org.analgesia=math.max(org.analgesia or 0,0.3) end
            S.InputTick(s,t)
            if s.assist then S.Track(s,t) end
            S.BombTick(s,t)
            S.ShotTick(s,t)
            S.BulletTick(s,t)
            if scan then S.Inventory(s,t) end
            if s.quick then reactive=true end
        end
    end
    if scan then nextScan=t+C.scan end
    if reactive then
        S.Draws(t)
        if scan then S.Scan(t) end
    end
end
local function cleanup(label,fn,...)
    local ok,err=pcall(fn,...)
    if not ok then print('[SCHULTZ] cleanup '..label..': '..tostring(err)) end
end
function S.Remove(p)
    local s=S.owners[p]
    if not s then return false end
    S.owners[p]=nil
    s.removed=true
    -- Isolate addon cleanup failures: a PlayerDeath hook must never abort
    -- Z-City's remaining death/spectator/physiology handlers.
    s.quick=false; s.observed=nil; s.assist=nil; s.useTick=nil; s.reloadRequest=nil
    cleanup('blood',S.ClearBlood,s)
    cleanup('six',S.EndSix,s.gun,'cleanup')
    cleanup('bullets',S.ClearBullets,s)
    if IsValid(s.bomb) and s.bomb.Exploded then
        -- The native fragment task still owns the entity. An inert dud
        -- can also stay on the map, so detach our per-instance closure.
        cleanup('bomb collision',function() s.bomb.PhysicsCollide=s.metal end)
    elseif IsValid(s.bomb) then
        cleanup('bomb sound',function() if s.bomb.snd then s.bomb:StopLoopingSound(s.bomb.snd) end end)
        cleanup('bomb',function() if IsValid(s.bomb) then s.bomb:Remove() end end)
    end
    cleanup('gun',S.CleanGun,s)
    cleanup('appearance',S.Undress,s)
    if IsValid(p) then
        cleanup('status',BZ.SetAnomalyActive,p,'schultz',false)
        cleanup('client',S.Sync,s)
    end
    if not next(S.owners) then
        cleanup('chambers',S.GuardChambers,false)
        hook.Remove('Tick','BZ.Schultz')
        nextScan=0
    end
    return true
end
function S.Reset()
    S.ResetSix()
    for p in pairs(S.owners) do S.Remove(p) end
end
function S.Apply(p)
    if BZ.Paradox and BZ.Paradox.owners[p] then return false end
    if S.owners[p] or BZ.Revenant and BZ.Revenant.owners[p] or not S.Live(p) or not weapons.GetStored(C.base) then return false end
    local s={p=p,form=1,choice=1,cd={},bullets={},special=0,mask=0,ricochets=0,
        reasons={},bounces=0,blind=0,quick=false}
    S.owners[p]=s
    if not S.Issue(s,{1,1,1,1,1,1}) then S.Remove(p); return false end
    S.GuardChambers(true)
    S.Restrict(s)
    S.Dress(s)
    hook.Add('Tick','BZ.Schultz',tick)
    BZ.SetAnomalyActive(p,'schultz',true)
    S.Sync(s)
    return true
end
local function gone(p)
    cleanup('forget blood',S.ForgetBlood,p)
    S.Remove(p)
    for _,s in pairs(S.owners) do
        if s.observed then s.observed[p]=nil end
        if s.assist and s.assist.target==p then cleanup('end assist',S.EndAssist,s) end
        if s.threat==p then s.threat=nil end
        if s.bombTarget==p then s.bombTarget=nil end
    end
end
hook.Add('PlayerDeath','BZ.Schultz',gone)
hook.Add('PlayerSilentDeath','BZ.Schultz',gone)
-- Do not keep a stale FORM I grant if a native respawn follows an interrupted death.
hook.Add('PlayerSpawn','BZ.Schultz',function(p)
    -- hg.FakeUp calls Spawn synchronously to restore the *same* life.
    -- Do not rely on hook order relative to Z-City's own spawn vetoes.
    if not OverrideSpawn and S.owners[p] then gone(p) end
end)
hook.Add('PlayerDisconnected','BZ.Schultz',gone)
for _,id in ipairs({'PreCleanupMap','PostCleanupMap','ShutDown','ZB_EndRound','ZB_PreRoundStart','OnReloaded'}) do
    hook.Add(id,'BZ.Schultz',S.Reset)
end
