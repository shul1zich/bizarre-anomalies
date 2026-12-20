local S=BZ.Schultz
local marked={}
local sight={}
local visibility='BZ.Schultz.Blood'

-- A half-second PVS supplement only for the recipient and only while a
-- reveal is alive. Send slot + UserID instead of an unresolved net entity.
local function visible(p)
    local targets=sight[p]
    if not targets then return end
    for q,untilTime in pairs(targets) do
        if untilTime<=CurTime() or not S.Live(q) then targets[q]=nil
        else
            local body=BZ.Body(q)
            if not p:TestPVS(body) then AddOriginToPVS(body:WorldSpaceCenter()) end
        end
    end
    if not next(targets) then sight[p]=nil end
    if not next(sight) then hook.Remove('SetupPlayerVisibility',visibility) end
end
local function restore(m)
    for w,h in pairs(m.watch) do
        if IsValid(w) and w[h.key]==h.wrapper then w[h.key]=h.raw end
    end
end
function S.ForgetBlood(q)
    local m=marked[q]
    if m then restore(m); marked[q]=nil end
    for p,targets in pairs(sight) do
        targets[q]=nil
        if not next(targets) then sight[p]=nil end
    end
    if not next(sight) then hook.Remove('SetupPlayerVisibility',visibility) end
end
function S.ClearBlood(s)
    sight[s.p]=nil
    for q,m in pairs(marked) do
        m.owners[s.p]=nil
        if not next(m.owners) and not m.listener then restore(m); marked[q]=nil end
    end
    if not next(sight) then hook.Remove('SetupPlayerVisibility',visibility) end
end
-- One hook per medical instance, shared with the persistent form II
-- listener. The original form still spends its reveal exactly once.
function S.TreatmentListener(q,callback)
    local m=marked[q]
    if not callback then
        if not m then return end
        m.listener=nil
        if not next(m.owners) then restore(m); marked[q]=nil end
        return
    end
    m=m or {owners={},watch=setmetatable({},{__mode='k'})}
    marked[q]=m; m.listener=callback
    S.ObserveMedicine(q,S.Held(q))
end
local function treated(q,m,continuous)
    if marked[q]~=m then return end
    if not m.listener then restore(m); marked[q]=nil end
    if not S.Live(q) then return end
    if m.listener and not continuous then m.listener(q) end
    local untilTime=CurTime()+S.C.bloodTime
    local owners=m.owners
    m.owners={}
    for p,s in pairs(owners) do
        if S.owners[p]==s and S.Live(p) then
            if not next(sight) then hook.Add('SetupPlayerVisibility',visibility,visible) end
            sight[p]=sight[p] or {}
            sight[p][q]=untilTime
            net.Start('bz_schultz_blood')
            net.WriteUInt(q:EntIndex(),8)
            net.WriteUInt(q:UserID(),32)
            net.WriteFloat(untilTime)
            net.Send(p)
        end
    end
end
-- Z-City has no single "healed" hook. Observe only a marked user's
-- individual medicine instances and preserve the original method's result.
function S.ObserveMedicine(q,w)
    local m=marked[q]
    if not m or not IsValid(w) or m.watch[w] then return end
    local class=w:GetClass()
    local bag=class=='weapon_bloodbag'
    if not (bag or w.Category=='ZCity Medicine' or class=='weapon_painkillers_tpik'
        or w.ScrappersSlot=='Medicine' and w.Category~='ZCity Other' and not w.Food and not w.Eat) then return end
    local key=bag and 'Think' or 'Heal'
    local original=w[key]
    if not isfunction(original) then return end
    local h={key=key,raw=rawget(w:GetTable(),key)}
    h.wrapper=function(item,target,...)
        if marked[q]~=m or item:GetOwner()~=q or not S.Live(q) then
            if bag then return original(item) end
            return original(item,target,...)
        end
        local org=q.organism
        local values=item.modeValues
        if bag then
            local blood,amount=org.blood,values and values[1]
            local result=original(item)
            if amount and values[1]<amount and org.blood>blood then
                treated(q,m,h.flowing)
                h.flowing=true
            elseif not amount or amount<=0 or not q:KeyDown(IN_ATTACK) then h.flowing=nil end
            return result
        end
        if target~=q and target~=BZ.Body(q) then return original(item,target,...) end
        -- Store the table reference too. Single-use items can remove
        -- themselves before returning, while injections often return nil.
        local before={}
        for i,v in pairs(values or {}) do if isnumber(v) then before[i]=v end end
        local result=original(item,target,...)
        local used=result==true
        for i,v in pairs(before) do
            if isnumber(values[i]) and values[i]<v then used=true; break end
        end
        if used then treated(q,m) end
        return result
    end
    m.watch[w]=h
    w[key]=h.wrapper
end
function S.UnwatchMedicine(q,w)
    local m=marked[q]
    local h=m and m.watch[w]
    if h then
        if IsValid(w) and w[h.key]==h.wrapper then w[h.key]=h.raw end
        m.watch[w]=nil
    end
end
hook.Add('HomigradDamage',visibility,function(target,d,_,body,harm)
    if not next(S.owners) or not d or d:GetDamage()<=0 or (harm or 0)<=0 then return end
    local q=BZ.PlayerOfBody(body) or BZ.PlayerOfBody(target)
    local attacker=d:GetAttacker()
    local p=BZ.PlayerOfBody(attacker)
    if not p and IsValid(attacker) and S.owners[attacker.owner] and S.owners[attacker.owner].bomb==attacker then
        p=attacker.owner
    end
    local s=S.owners[p]
    if not s or BZ.Suppressed and BZ.Suppressed(p) or q==p or not S.Live(q) or not S.Live(p) then return end
    if BZ.Damage.IsReplaying() or BZ.Mirror.IsRedirecting(q) then return end
    local m=marked[q]
    if not m then
        m={owners={},watch=setmetatable({},{__mode='k'})}
        marked[q]=m
    end
    m.owners[p]=s
    S.ObserveMedicine(q,S.Held(q))
end)
function S.BloodCount(s)
    local n=0
    for _,m in pairs(marked) do if m.owners[s.p]==s then n=n+1 end end
    return n
end
