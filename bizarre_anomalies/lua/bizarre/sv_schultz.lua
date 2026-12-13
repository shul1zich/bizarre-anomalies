local S=BZ.Schultz
local C=S.C
S.owners={}
S.observed={}
S.active={}
for _,id in ipairs({'state','turn','cycle','activate'}) do util.AddNetworkString('bz_schultz_'..id) end
function S.Free(p,t)
    if not S.Live(p) or p:InVehicle() or BZ.Body(p)~=p then return false end
    local W=BZ.WOU
    return not W.Forced(p,t) and not W.Immobile(p,t) and not W.FateLocked(p)
end
function S.Reject(s,reason)
    s.refusal=reason
    if S.debug then print('[SCHULTZ]',s.p,reason) end
    return false
end
function S.Sync(s)
    if not IsValid(s.p) then return end
    net.Start('bz_schultz_state')
    net.WriteUInt(s.removed and 0 or s.form,3)
    if not s.removed then
        local f=S.Forms[s.form]
        net.WriteUInt(s.choice,3)
        for _,id in ipairs(f.order) do net.WriteFloat(s.cd[id] or 0) end
        net.WriteUInt(s.special,3)
        net.WriteBool(s.waiting==true)
        net.WriteBool(IsValid(s.bomb))
        local d=IsValid(s.gun) and s.gun.Drum or {}
        for i=1,6 do net.WriteInt(d[i] or 0,3) end
        s.drum=table.concat(d,',')
    end
    net.Send(s.p)
end
function S.Activity(s,t) s.idleAt=t+C.idle end
function S.Use(s,id,t,target)
    local f=S.Forms[s.form]
    if not f.cooldown[id] or not S.active[id] then return false end
    if not S.Free(s.p,t) or not S.Personal(s.p,s.gun) then return S.Reject(s,'control unavailable') end
    if (s.cd[id] or 0)>t then return S.Reject(s,'cooldown') end
    if not S.active[id](s,t,target) then return false end
    s.cd[id]=t+f.cooldown[id]
    S.Sync(s)
    return true
end
for _,id in ipairs({'inventory','appearance','ricochet','shots','quickdraw','pipebomb','controls','debug'}) do
    include('bizarre/schultz/sv_'..id..'.lua')
end
local nextScan=0
local function tick()
    local t=CurTime()
    local scan=t>=nextScan
    for p,s in pairs(S.owners) do
        if not S.Live(p) then S.Remove(p)
        else
            S.InputTick(s,t)
            S.BombTick(s,t)
            S.ShotTick(s,t)
            S.BulletTick(s,t)
            if scan then S.Inventory(s,t) end
        end
    end
    if next(S.owners) then S.Draws(t) end
    if scan and next(S.owners) then nextScan=t+C.scan; S.Scan(t) end
end
function S.Remove(p)
    local s=S.owners[p]
    if not s then return false end
    S.owners[p]=nil
    s.removed=true
    S.ClearBullets(s)
    if IsValid(s.bomb) then
        if s.bomb.snd then s.bomb:StopLoopingSound(s.bomb.snd) end
        s.bomb:Remove()
    end
    S.CleanGun(s)
    S.Undress(s)
    if IsValid(p) then BZ.SetAnomalyActive(p,'schultz',false); S.Sync(s) end
    if not next(S.owners) then
        S.observed={}
        S.GuardChambers(false)
        hook.Remove('Tick','BZ.Schultz')
        nextScan=0
    end
    return true
end
function S.Reset()
    for p in pairs(S.owners) do S.Remove(p) end
end
function S.Apply(p)
    if S.owners[p] or not S.Live(p) or not weapons.GetStored(C.base) then return false end
    local s={p=p,form=1,choice=1,cd={},aim={},close={},bullets={},special=0,ricochets=0,
        reasons={},bounces=0,blind=0,queue={}}
    if not next(S.owners) then
        for _,q in ipairs(player.GetAll()) do S.observed[q]=q:GetActiveWeapon() end
    end
    S.owners[p]=s
    if not S.Issue(s,6) then S.Remove(p); return false end
    S.GuardChambers(true)
    S.Restrict(s)
    S.Dress(s)
    hook.Add('Tick','BZ.Schultz',tick)
    BZ.SetAnomalyActive(p,'schultz',true)
    S.Sync(s)
    return true
end
local function gone(p)
    S.Remove(p)
    S.observed[p]=nil
    for _,s in pairs(S.owners) do
        s.aim[p]=nil; s.close[p]=nil
        if s.threat==p then s.threat=nil end
        if s.bombTarget==p then s.bombTarget=nil end
    end
end
hook.Add('PlayerDeath','BZ.Schultz',gone)
hook.Add('PlayerSilentDeath','BZ.Schultz',gone)
hook.Add('PlayerDisconnected','BZ.Schultz',gone)
for _,id in ipairs({'PreCleanupMap','PostCleanupMap','ShutDown','ZB_EndRound','ZB_PreRoundStart','OnReloaded'}) do
    hook.Add(id,'BZ.Schultz',S.Reset)
end
