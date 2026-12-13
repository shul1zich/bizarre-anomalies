local S=BZ.Schultz
local C=S.C
S.owners={}
S.corpses={}
S.observed={}
S.debug=false
for _,name in ipairs({'state','use','brass','turn','ghost'}) do util.AddNetworkString('bz_schultz_'..name) end
for id in pairs(C.sounds) do
    local path='schultz/'..id..'.wav'
    if file.Exists('sound/'..path,'GAME') then
        resource.AddFile('sound/'..path)
        C.sounds[id]=path
    end
end

function S.Sound(p,id)
    if IsValid(p) then p:EmitSound(C.sounds[id],68,100,.72) end
end

-- Only this client receives the stage, deadlines and coarse compass sectors.
function S.Sync(s,cue)
    if not IsValid(s.p) then return end
    net.Start('bz_schultz_state')
    net.WriteUInt(s.removed and 0 or s.stage,3)
    net.WriteString(cue or '')
    if not s.removed then
        for _,id in ipairs(C.order) do net.WriteFloat(s.cd[id] or 0) end
        net.WriteFloat(s.final or 0)
        net.WriteBool(s.disarm==true)
        net.WriteBool(IsValid(s.bomb))
        net.WriteUInt(s.sectors or 0,8)
        net.WriteFloat(s.volley and s.volley.deadline or 0)
        net.WriteUInt(s.volley and #s.volley.goals or 0,3)
        net.WriteUInt(s.volley and s.volley.count or 0,3)
    end
    net.Send(s.p)
end
function S.Used(s,id,t)
    s.cd[id]=t+C.cooldown[id]
    S.Sync(s,id)
end
function S.Free(p,t)
    return S.Live(p) and BZ.Body(p)==p and not p:InVehicle() and not p.organism.otrub
        and not BZ.WOU.Forced(p,t) and not BZ.WOU.FateLocked(p)
end
function S.Available(s,t)
    return not s.pending and not s.final and not s.volley and (s.busy or 0)<=t and S.Free(s.p,t)
end
function S.Log(s,msg)
    if S.debug then print('[SCHULTZ '..tostring(s.p)..'] '..msg) end
end
for _,module in ipairs({'inventory','shots','reactions','actives','lives','debug'}) do
    include('bizarre/schultz/sv_'..module..'.lua')
end
local nextScan=0
local function idle()
    if next(S.owners) then return end
    S.observed={}
    BZ.Damage.Release('schultz')
    S.Detach()
    if not next(S.corpses) then hook.Remove('Tick','BZ.Schultz') end
end
function S.Remove(p,finished)
    local s=S.owners[p]
    if not s then return false end
    S.owners[p]=nil
    S.Cancel(s)
    S.CleanGun(s,s.rag)
    if S.Live(p) and hg.RenewInv and not s.pending then hg.RenewInv(p) end
    if IsValid(s.bomb) then
        if finished==true then s.bomb:RemoveCallback('PhysicsCollide',s.callback)
        else s.bomb:Remove() end
    end
    if finished~=true then
        for rag,j in pairs(S.corpses) do if j.p==p then S.corpses[rag]=nil end end
    end
    s.removed=true
    if IsValid(p) then
        BZ.SetAnomalyActive(p,'schultz',false)
        S.Sync(s,finished==true and 'death' or nil)
    end
    idle()
    return true
end
function S.Reset()
    S.corpses={}
    for p in pairs(S.owners) do S.Remove(p) end
    nextScan=0
    idle()
end
local function tick()
    local t=CurTime()
    local scan=t>=nextScan
    for p,s in pairs(S.owners) do
        if not IsValid(p) then S.Remove(p)
        else
            S.LifeTick(s,t)
            if S.owners[p]==s then
                S.ActivesTick(s,t)
                if scan and not s.pending and p:Alive() then
                    S.Inventory(s)
                    S.Compass(s,t)
                end
            end
        end
    end
    if scan and next(S.owners) then
        nextScan=t+C.scan
        S.Scan(t)
    end
    S.TriggerTick(t)
    if not next(S.owners) then idle() end
end
function S.Apply(p)
    if S.owners[p] or not S.Live(p) or not weapons.GetStored('weapon_revolver2')
        or not hg.organism.module.pulse or not BZ.Damage.Acquire('schultz',S.Damage) then return false end
    local s={p=p,stage=1,cd={},marks={},aim={},team=p:Team(),triggers=0}
    if not next(S.owners) then
        for _,q in ipairs(player.GetAll()) do S.observed[q]=q:GetActiveWeapon() end
    end
    S.owners[p]=s
    if not S.Issue(s,6) then S.Remove(p); return false end
    p:SelectWeapon(C.hands)
    S.Attach()
    hook.Add('Tick','BZ.Schultz',tick)
    BZ.SetAnomalyActive(p,'schultz',true)
    S.Sync(s,'grant')
    return true
end
hook.Add('PlayerDisconnected','BZ.Schultz',function(p)
    S.Remove(p)
    S.observed[p]=nil
    for _,s in pairs(S.owners) do s.marks[p]=nil; s.aim[p]=nil end
    for rag,j in pairs(S.corpses) do if j.p==p or j.target==p then S.corpses[rag]=nil end end
end)
for _,id in ipairs({'PreCleanupMap','PostCleanupMap','ShutDown','ZB_EndRound','ZB_PreRoundStart','OnReloaded'}) do
    hook.Add(id,'BZ.Schultz',S.Reset)
end
