-- Server-only registration; no client-supplied arbitrary weapon classes.
BZ.Admin={weapon={},anomaly={},event={}}
local A=BZ.Admin
local function register(kind,id,title,entry)
    if not A[kind] or not isstring(id) or #id>128 or #id==0 or not isstring(title) then return false end
    entry.title=title; A[kind][id]=entry; return true
end
function BZ.RegisterWeapon(class,title,give,reset)
    return register('weapon',class,title,{give=give,reset=reset})
end
function BZ.RegisterAnomaly(id,title,apply,remove,reset)
    if not isfunction(apply) or not isfunction(remove) then return false end
    return register('anomaly',id,title,{apply=apply,remove=remove,reset=reset})
end
-- Future anomalies should set/reset their own authoritative status on every lifecycle path.
function BZ.SetAnomalyActive(p,id,on)
    if IsValid(p) then p:SetNWBool('BZ.Anomaly.'..id,on==true) end
end
-- One event card, with server-validated settings and an independent stop action.
function BZ.RegisterEvent(id,title,description,options,start,stop)
    if not isfunction(start) or not isfunction(stop) then return false end
    return register('event',id,title,{description=description,options=options,start=start,reset=stop})
end
if BZ.Paradox then BZ.RegisterAnomaly('parallel_paradox','15 — PARALLEL PARADOX',BZ.Paradox.Apply,BZ.Paradox.Remove,BZ.Paradox.Reset) end
if BZ.Axis then BZ.RegisterAnomaly('off_axis','16 — OFF AXIS',BZ.Axis.Apply,BZ.Axis.Remove,BZ.Axis.Reset) end
if BZ.Diver then BZ.RegisterAnomaly('diver_down','17 — DIVER DOWN',BZ.Diver.Apply,BZ.Diver.Remove,BZ.Diver.Reset) end
if BZ.Dimension then BZ.RegisterAnomaly('deadly_gamble','19 — DEADLY GAMBIT',BZ.Dimension.Apply,BZ.Dimension.Remove,BZ.Dimension.Reset) end
if BZ.Hitman then BZ.RegisterAnomaly('hitman','20 — HITMAN',BZ.Hitman.Apply,BZ.Hitman.Remove,BZ.Hitman.Reset) end
if BZ.Inverse then BZ.RegisterAnomaly('inverse','18 — INVERSE',BZ.Inverse.Apply,BZ.Inverse.Remove,BZ.Inverse.Reset) end
if BZ.TimeStop then BZ.RegisterAnomaly('time_stop','14 — TIME STOP',BZ.TimeStop.Apply,BZ.TimeStop.Remove,BZ.TimeStop.Reset) end
if BZ.Revenant then BZ.RegisterAnomaly('schultz_ii','13 — SCHULTZ II · THE REVENANT',BZ.Revenant.Apply,BZ.Revenant.Remove,BZ.Revenant.Reset) end
if BZ.Schultz then BZ.RegisterAnomaly('schultz','12 — SCHULTZ',BZ.Schultz.Apply,BZ.Schultz.Remove,BZ.Schultz.Reset) end
BZ.RegisterWeapon(BZ.ErasureConfig.Class,'10 — TIME ERASURE',BZ.Erasure.Give,BZ.Erasure.Reset)
if BZ.WOU and BZ.WOU.Give then BZ.RegisterWeapon(BZ.WOUConfig.Class,'11 — WONDER OF U',BZ.WOU.Give,BZ.WOU.Reset) end
BZ.RegisterWeapon(BZ.MirrorConfig.Class,'03 — Mirror Damage',BZ.Mirror.Give,BZ.Mirror.Reset)
BZ.RegisterWeapon(BZ.PuppetConfig.Class,'07 — PUPPET MASTER',BZ.Puppet.Give,BZ.Puppet.Reset)
BZ.RegisterAnomaly('hip','01 — THICC ASS',BZ.ApplyHip,BZ.RemoveHip,BZ.ResetHip)
BZ.RegisterAnomaly('voice','02 — Blood Voice',BZ.ApplyVoice,BZ.RemoveVoice,BZ.ResetVoice)
BZ.RegisterAnomaly('mandom','05 — MANDOM',BZ.Mandom.Apply,BZ.Mandom.Remove,BZ.Mandom.Reset)
BZ.RegisterAnomaly('debt','06 — DEBT',BZ.Debt.Apply,BZ.Debt.Remove,BZ.Debt.Reset)
BZ.RegisterAnomaly('rage','08 — BLOOD RAGE',BZ.Rage.Apply,BZ.Rage.Remove,BZ.Rage.Reset)
BZ.RegisterAnomaly('evade','09 — STYLISH EVADE',BZ.Evade.Apply,BZ.Evade.Remove,BZ.Evade.Reset)
BZ.RegisterEvent('door_paradox','Door Paradox','admin.doors',{
    {id='mode',title='admin.scale',choices={{'rare','admin.rare'},{'all','admin.all'}}},
    {id='revenge',title='admin.breaking',choices={{'off','admin.unbreakable'},{'on','admin.breakable'}}}
},function(opts) return BZ.Doors.Start(opts.mode,opts.revenge=='on') end,BZ.Doors.Stop)
BZ.RegisterEvent('cheap_trick','CHEAP TRICK','ct.desc',{},BZ.Trick.Start,BZ.Trick.Stop)
local gear=include('bizarre/sv_admin_gear.lua')
-- Single-player equivalent of the normal admin removal path. Revivals
-- must be disarmed before any death hook can run. Never toggle on a
-- missing weapon or reset a different player's grant.
function BZ.RemovePlayerAnomalies(p)
    local function remove(id,fn,...)
        local ok,err=pcall(fn,...)
        if not ok then ErrorNoHalt('[BZR] remove '..id..' '..tostring(err)..'\n') end
    end
    local done={}
    local function revoke(id)
        local entry=A.anomaly[id]
        if not done[id] and entry and BZ.AnomalyActive(p,id) then
            done[id]=true
            remove(id,entry.remove,p)
        end
    end
    for _,id in ipairs({'mandom','schultz_ii','schultz','parallel_paradox'}) do revoke(id) end
    for id in pairs(A.anomaly) do revoke(id) end
    for class in pairs(A.weapon) do remove(class,gear.Remove,p,class) end
end
-- Reset each module independently: a failure in one must not block others.
function BZ.ResetAllAnomalies()
    local success=true
    if BZ.Dimension then BZ.Dimension.Cleanup('reset') end
    for id,entry in pairs(A.anomaly) do
        local ok,err=pcall(function()
            if isfunction(entry.reset) then entry.reset()
            else
                for _,p in ipairs(player.GetAll()) do
                    if BZ.AnomalyActive(p,id) then entry.remove(p) end
                end
            end
        end)
        if not ok then success=false; ErrorNoHalt('[BZR] reset '..id..': '..tostring(err)..'\n') end
    end
    for id,entry in pairs(A.weapon) do
        if isfunction(entry.reset) then
            local ok,err=pcall(entry.reset)
            if not ok then success=false; ErrorNoHalt('[BZR] reset weapon '..id..': '..tostring(err)..'\n') end
        end
    end
    local gearOK,gearError=pcall(gear.Reset)
    if not gearOK then success=false; ErrorNoHalt('[BZR] reset inventory '..tostring(gearError)..'\n') end
    for id,entry in pairs(A.event) do
        if isfunction(entry.reset) then
            local ok,err=pcall(entry.reset)
            if not ok then success=false; ErrorNoHalt('[BZR] reset event '..id..': '..tostring(err)..'\n') end
        end
    end
    return success
end
concommand.Add('bz_reset',function(p)
    if IsValid(p) and not p:IsAdmin() then return end
    BZ.ResetAllAnomalies()
end)
for _,n in ipairs({'bz_admin_open','bz_admin_action','bz_admin_reply'}) do util.AddNetworkString(n) end
local function allowed(p) return IsValid(p) and p:IsPlayer() and p:IsAdmin() end
local function open(p)
    if not allowed(p) then if IsValid(p) then BZ.Notify(p,'admin.denied') end; return end
    if (p.BZRNextMenu or 0)>CurTime() then return end; p.BZRNextMenu=CurTime()+0.5
    -- Reconcile once on opening, including loadouts supplied by other addons.
    for _,target in ipairs(player.GetAll()) do gear.Refresh(target) end
    net.Start('bz_admin_open')
    for _,kind in ipairs({'weapon','anomaly','event'}) do
        local entries={}; for id,a in pairs(A[kind]) do entries[#entries+1]={id,a.title} end
        table.sort(entries,function(a,b) return a[1]<b[1] end)
        net.WriteUInt(math.min(#entries,255),8)
        for i=1,math.min(#entries,255) do
            local id=entries[i][1]; net.WriteString(id); net.WriteString(entries[i][2])
            if kind=='anomaly' and id=='parallel_paradox' then net.WriteBool(BZ.Paradox.HasMesh()) end
            if kind=='event' then
                local e=A.event[id]; net.WriteString(e.description or '')
                net.WriteUInt(#e.options,8)
                for _,o in ipairs(e.options) do
                    net.WriteString(o.id); net.WriteString(o.title); net.WriteUInt(#o.choices,8)
                    for _,c in ipairs(o.choices) do net.WriteString(c[1]); net.WriteString(c[2]) end
                end
            end
        end
    end
    net.Send(p)
end
hook.Add('PlayerSay','BZ.Admin.Chat',function(p,msg) if string.Trim(string.lower(msg))=='!bzr' then open(p); return '' end end)
hook.Add('HG_PlayerSay','BZ.Admin.ZChat',function(p,tbl,msg) if string.Trim(string.lower(msg or ''))=='!bzr' then tbl[1]=''; open(p) end end)
concommand.Add('bzr',function(p) open(p) end)
local function reply(p,msg,success,n,total)
    net.Start('bz_admin_reply')
    net.WriteString(msg)
    net.WriteBool(success==true)
    if msg=='doors.started' then net.WriteUInt(n,16); net.WriteUInt(total,16) end
    net.Send(p)
end
net.Receive('bz_admin_action',function(_,p)
    if not allowed(p) or (p.BZRNextAction or 0)>CurTime() then return end; p.BZRNextAction=CurTime()+0.35
    local kind,id,target=net.ReadUInt(2),net.ReadString(),net.ReadEntity()
    if #id>128 then return end
    if kind==3 then local success=BZ.ResetAllAnomalies(); reply(p,success and 'admin.cleared' or 'admin.partial',success); return end
    if kind~=2 then
        if not IsValid(target) or not target:IsPlayer() then reply(p,'admin.living'); return end
        local removing=kind==1 and BZ.AnomalyActive(target,id)
        -- A challenge can be revoked while the owner's real body is parked.
        -- Never grant a new SWEP or change other powers on a temporary body.
        local blocked=target.BZPocket and not (removing and id=='deadly_gamble')
        if blocked or (not target:Alive() and not (removing and (id=='mandom' or id=='schultz_ii'))) then
            reply(p,'admin.living'); return
        end
    end
    local ok,result,msg,n,total
    if kind==0 then
        if not A.weapon[id] then reply(p,'admin.badWeapon'); return end
        ok,result,msg=pcall(gear.Toggle,target,id,p)
        if ok and msg=='admin.loading' then reply(p,msg); return end
    elseif kind==1 then
        local entry=A.anomaly[id]; if not entry then reply(p,'admin.unknown'); return end
        local on=BZ.AnomalyActive(target,id)
        if not on and id=='parallel_paradox' and not BZ.Paradox.HasMesh() then
            return reply(p,'admin.mesh')
        end
        ok,result=pcall(on and entry.remove or entry.apply,target,p)
        msg=on and 'admin.removed' or 'admin.applied'
    elseif kind==2 then
        local entry=A.event[id]; if not entry then reply(p,'admin.missingEvent'); return end
        local stop=net.ReadBool()
        if stop then ok,result,msg=pcall(entry.reset)
        else
            local opts={}
            if net.ReadUInt(8)~=#entry.options then reply(p,'admin.options'); return end
            for _,o in ipairs(entry.options) do
                local choice=net.ReadString(); local valid=false
                for _,c in ipairs(o.choices) do if c[1]==choice then valid=true; break end end
                if not valid then reply(p,'admin.option'); return end
                opts[o.id]=choice
            end
            ok,result,msg,n,total=pcall(entry.start,opts,p)
        end
        msg=isstring(msg) and msg or (ok and result and 'admin.done' or nil)
    else return end
    if not ok then ErrorNoHalt('[BZR] admin action: '..tostring(result)..'\n') end
    local success=ok and result~=false and result~=nil
    reply(p,(success or (kind==2 and ok and isstring(msg))) and msg or 'admin.failed',success,n,total)
end)
