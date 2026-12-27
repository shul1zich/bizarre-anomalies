-- Only arm this adapter at the end of BZR's damage chain. Erased, deferred,
-- protected or redirected hits must reach their final recipient first.
local P,C=BZ.Paradox,BZ.Paradox.C
local active={}
P.cooldown={}
function P.CanSave(s)
    if s.saving or s.clearing or s.removed or CurTime()<(P.cooldown[s.p] or 0)
        or BZ.Suppressed(s.p) or P.Protected(s.p) then return false end
    for i=1,2 do
        local x=s.slots[i]
        if P.Ordinary(x) and x.s==s then return true end
    end
    return false
end

-- Keep references to existing wound/organ tables. Copying an entire player
-- would duplicate entity references and break Z-City's organism registry.
local function beforeHit(o)
    local journal,seen={},{}
    local function remember(tbl,depth)
        if seen[tbl] or depth>5 then return end
        seen[tbl]=true
        local old={}
        journal[#journal+1]={tbl,old}
        for k,v in pairs(tbl) do
            old[k]=v
            if type(v)=='table' and not getmetatable(v) and not IsValid(v) then remember(v,depth+1) end
        end
    end
    remember(o,1)
    return function()
        for _,entry in ipairs(journal) do
            local tbl,old=entry[1],entry[2]
            for k in pairs(tbl) do if old[k]==nil then tbl[k]=nil end end
            for k,v in pairs(old) do tbl[k]=v end
        end
    end
end
-- Roll back only the intercepted hit, then settle the cost from a fixed
-- pre-hit balance. Z-City may still write to the organism after HomigradDamage.
local function settle(ctx)
    local p=ctx.s.p
    ctx.undo()
    ctx.org.blood=math.max(0,ctx.blood-C.lastChance.blood)
    p:SetHealth(p:GetMaxHealth())
    local o=ctx.org
    o.health=p:Health()
    o.sendPlyTime=0
    p.fullsend=true
    if ctx.wake then
        o.otrub,o.needotrub,o.fake,o.needfake=false,false,false,false
        o.consciousness,o.uncon_timer=1,0
        o.stun,o.lightstun,o.pain,o.avgpain,o.painadd,o.shock=0,0,0,0,0,0
        o.canmove,o.canmovehead=true,true
        p.HandsStun=0
        if ctx.unconscious then hook.Run('HG_OnWakeOtrub',p) end
    end
    if hg and hg.send_organism then hg.send_organism(o,p) end
end
local function sacrifice(ctx)
    local s=ctx.s
    local p=s.p
    if not P.CanSave(s) or not BZ.Schultz.Live(p) or p.organism~=ctx.org or P.owners[p]~=s then return false end
    local t=CurTime()
    local rejected={}
    for _,x in ipairs(P.Candidates(s,true,ctx.aimed)) do
        local plan=P.SwapPlan(s,x,true)
        if plan then
            -- A technical Spawn may re-enter hooks. Reserve this transaction
            -- around the native get-up and charge only a completed move.
            s.saving=true
            local ok,moved=pcall(P.Exchange,s,x,plan,t,true)
            s.saving=nil
            if not ok then error(moved,0) end
            if moved then
                ctx.saved=true
                ctx.wake=plan.rise~=nil
                P.cooldown[p]=t+C.lastChance.cooldown
                s.rescuedAt=t
                s.action=nil; s.tap=nil
                if ctx.d then ctx.d:SetDamage(0); ctx.d:SetDamageForce(vector_origin) end
                if active[p]==ctx then ctx.undo() else settle(ctx) end
                P.Destroy(x,'sacrifice')
                return true
            end
        end
        rejected[#rejected+1]=s.spaceReason or 'getup failed'
    end
    s.spaceReason=table.concat(rejected,' / ')
    return false
end

function P.Rescue(s)
    local p=s.p
    if s.choice~=3 or BZ.Body(p)==p or not P.CanSave(s) or active[p] then return false end
    local org=p.organism
    if not org.alive or not isnumber(org.blood) then return false end
    local aimed
    if not org.otrub and org.canmovehead~=false then
        aimed=P.Select(s.slots,BZ.Schultz.Eyes(p),p:EyeAngles():Forward())
    end
    if sacrifice({s=s,org=org,blood=org.blood,undo=beforeHit(org),aimed=aimed,unconscious=org.otrub}) then return true end
    return false,'space'
end

-- The Z-City handler normally returns true and delegates life/death to organs.
-- sv_lungs.lua marks death at brain >= .7, with a .5 cap for Berserk.
-- HomigradDamage fires after the organs are hit, before synchronous Org Think Call.
function P.Confirm(p,d,group,body,harm)
    if harm and harm>0 and d and d:GetDamage()>0 and d:IsBulletDamage() then
        local attacker=BZ.PlayerOfBody(d:GetAttacker())
        local owner=P.owners[attacker]
        local source=d:GetInflictor()
        if IsValid(source) and source.ishggrenade then owner=nil end
        local victim=BZ.PlayerOfBody(body) or BZ.PlayerOfBody(p)
        if owner and victim~=attacker and BZ.Schultz.Live(victim) and not BZ.Suppressed(attacker)
            and not BZ.Damage.IsReplaying() and not BZ.Mirror.IsRedirecting(victim) then
            owner.hits=owner.hits or {}
            owner.ordinal=(owner.ordinal or 0)+1
            owner.hits[victim]=owner.ordinal
        end
    end
    local ctx=active[p]
    if not ctx or ctx.d~=d or ctx.saved or ctx.org~=p.organism then return end
    ctx.head=group~=nil and group==HITGROUP_HEAD
    if ctx.head and ctx.brain<.7 and (ctx.org.brain or 0)>=.7 and not p:IsBerserk() then sacrifice(ctx) end
end
function P.Intercept(native,e,d)
    -- NextBot does not reliably call the Lua OnTakeDamage of base_anim.
    -- Route these entities once, after time/other protections, before Source
    -- subtracts HP, pushes them with blast force or spawns an NPC corpse.
    if e.BZParallel then
        P.Hurt(e.BZParallel,d)
        d:SetDamage(0); d:SetDamageForce(vector_origin)
        return true
    end
    local p=BZ.PlayerOfBody(e)
    local s=P.owners[p]
    if not s or s.choice~=3 or e~=p or BZ.Body(p)~=p or active[p] or not P.CanSave(s) or d:GetDamage()<=0
        or not BZ.Schultz.Live(p) or not p.organism.alive or not isnumber(p.organism.blood) or p.organism.godmode or p:HasGodMode() then
        return native(e,d)
    end
    local o=p.organism
    local ctx={s=s,org=o,blood=o.blood,d=d,brain=o.brain or 0,undo=beforeHit(o)}
    active[p]=ctx
    local ok,result=pcall(native,e,d)
    active[p]=nil
    if ctx.saved and IsValid(p) and p.organism==o and p:Alive() then settle(ctx) end
    if not ok then error(result,0) end
    if ctx.saved then return true end
    -- Only a hit actually passed to engine HP can be lethal by HP.
    if not result and ctx.head and p:Alive() and d:GetDamage()>=p:Health() and p:Health()>0 and sacrifice(ctx) then return true end
    return result
end

-- Deliberately consume the live rescue without wounding the player. Does not
-- test the native lethality callback; that requires a real hit on the server.
function P.TestSave(s)
    if not P.CanSave(s) then return false end
    local org=s.p.organism
    return sacrifice({s=s,org=org,blood=org.blood,d=DamageInfo(),undo=beforeHit(org)})
end
