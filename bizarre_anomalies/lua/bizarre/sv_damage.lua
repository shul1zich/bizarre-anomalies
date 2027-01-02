-- One owner of the native damage hook; independent consumers register while needed.
local D={}; BZ.Damage=D
local NativeID='homigrad-damage'; local ID='BZ.Damage.Router'
local handlers={}; local native,wrapper,observed; local rebinds=0; local waiting=false; local replay=0
-- Two powers can wrap the same HG module. Splice a released layer out
-- of the chain even when the owners leave in the opposite order.
local layers={}
function D.Layer(module,fn)
    local node={next=module[2],call=fn}
    local function run(...)
        if node.call then return node.call(node.next,...) end
        return node.next(...)
    end
    layers[run]=node
    module[2]=run
    return function()
        if module[2]==run then module[2]=node.next end
        for _,other in pairs(layers) do
            if other.next==run then other.next=node.next end
        end
        layers[run]=nil
        node.call=nil
    end
end
local function currentHook()
    local hooks=hook.GetTable().EntityTakeDamage
    return hooks and hooks[NativeID]
end
-- Some hook libraries expose a proxy closure instead of the exact callback.
-- Recognize our own callback through bounded function upvalue traversal.
local function sameHook(fn,wanted,depth,seen,budget)
    if fn==wanted and isfunction(wanted) then return true end
    if not isfunction(fn) or not isfunction(wanted) or not debug or not debug.getupvalue or (depth or 0)>=4 then return false end
    budget=budget or {n=48}; if budget.n<=0 then return false end; budget.n=budget.n-1
    seen=seen or {}; if seen[fn] then return false end; seen[fn]=true
    for i=1,16 do
        local ok,k,v=pcall(debug.getupvalue,fn,i); if not ok or not k then break end
        if isfunction(v) and sameHook(v,wanted,(depth or 0)+1,seen,budget) then return true end
    end
    return false
end

-- Compound V wraps the same slot every three seconds. If it loads first,
-- its next wrap encloses our callback AND its old callback. Recognize only
-- its named closure. Do not patch the addon or unregister its outer hook.
local function singlePass(fn)
    if not THEBOYS or THEBOYS.WrappedDmg~=fn or not debug or not debug.getupvalue then return fn end
    for i=1,8 do
        local ok,k,raw=pcall(debug.getupvalue,fn,i)
        if not ok or not k then break end
        if k=='orig' and isfunction(raw) then
            return function(e,d)
                local outer=THEBOYS and THEBOYS.WrappedDmg
                if outer and outer~=fn and currentHook()==outer then return raw(e,d) end
                return fn(e,d)
            end
        end
    end
    return fn
end
local function ensure()
    local original=currentHook()
    if wrapper and sameHook(original,wrapper) then observed=original; waiting=false; return true end
    if not isfunction(original) then waiting=true; return false end
    if wrapper and original==native then hook.Add('EntityTakeDamage',NativeID,wrapper); observed=currentHook(); waiting=false; return true end
    local previous=original
    original=singlePass(previous)
    local function anatomy(e,d)
        local fn=handlers.axis
        if fn then return fn(original,e,d) end
        return original(e,d)
    end
    local function trauma(e,d)
        local fn=handlers.paradox
        if fn then return fn(anatomy,e,d) end
        return anatomy(e,d)
    end
    local function rage(e,d)
        local fn=handlers.rage
        if fn then return fn(trauma,e,d) end
        return trauma(e,d)
    end
    -- Resolve redirection and deferral first. A debt is evaluated only
    -- on delivery, immediately before resistance and native physiology.
    local function inverse(e,d)
        local fn=handlers.inverse
        if fn then return fn(rage,e,d) end
        return rage(e,d)
    end
    local function debt(e,d)
        local fn=handlers.debt
        if fn then return fn(inverse,e,d) end
        return inverse(e,d)
    end
    local function mirror(e,d)
        -- Check the original contact once, before reflection or deferral.
        local contact=handlers.hitman and handlers.hitman(e,d)
        if contact then
            -- Only a qualifying knife strike allocates this continuation.
            -- MIRROR or DEBT may consume the hit without injuring this body.
            local function delivered(body,info)
                if contact and body==e and info==d and info:GetDamage()>0 then
                    local apply=contact
                    contact=nil
                    apply()
                end
                return inverse(body,info)
            end
            local function pending(body,info)
                if handlers.debt then return handlers.debt(delivered,body,info) end
                return delivered(body,info)
            end
            if handlers.mirror then return handlers.mirror(pending,e,d) end
            return pending(e,d)
        end
        local fn=handlers.mirror
        if fn then return fn(debt,e,d) end
        return debt(e,d)
    end
    local mine
    mine=function(ent,dmg)
        if wrapper~=mine or not next(handlers) then return original(ent,dmg) end
        if handlers.dimension then
            local blocked,duel=handlers.dimension(ent,dmg)
            if blocked then return true end
            if duel then
                -- Run HG once, but never let a temporary body's health
                -- fall through to a second Source death / score event.
                original(ent,dmg)
                return true
            end
            if ent.BZPocket then return original(ent,dmg) end
        end
        if handlers.timestop and handlers.timestop(ent,dmg) then return true end
        if BZ.Revenant and next(BZ.Revenant.owners) and BZ.Revenant.OwnBlast(ent,dmg) then return true end
        if BZ.SuppressionActive and BZ.Suppressed(BZ.PlayerOfBody(ent)) then return original(ent,dmg) end
        if BZ.Mandom and BZ.Mandom.IsProtected(ent) then return true end
        if replay>0 then return inverse(ent,dmg) end
        -- Optional lock for already scheduled melee only. Replayed damage has
        -- already branched above; ordinary hits keep the original router order.
        if handlers.wou and handlers.wou(ent,dmg) then return true end
        -- An already scheduled unarmed hit must not bypass the DEBT lock.
        if BZ.Debt and BZ.Debt.IsLocked and BZ.Debt.IsLocked(dmg:GetAttacker()) then
            local inf=dmg:GetInflictor()
            if IsValid(inf) and (inf:GetClass()=='weapon_hands_sh' or inf:GetClass()=='weapon_hg_coolhands')
                and dmg:IsDamageType(DMG_CLUB+DMG_SLASH) then
                dmg:SetDamage(0); dmg:SetDamageForce(vector_origin); return true
            end
        end
        local function evade(e,d)
            local fn=handlers.evade
            if fn then return fn(mirror,e,d) end
            return mirror(e,d)
        end
        local fn=handlers.erasure
        if fn then return fn(evade,ent,dmg) end
        return evade(ent,dmg)
    end
    if wrapper then rebinds=rebinds+1 end
    native,wrapper=previous,mine; waiting=false
    hook.Add('EntityTakeDamage',NativeID,mine)
    observed=currentHook()
    return true
end
function D.Acquire(id,fn)
    if not ensure() then return false end
    handlers[id]=fn
    if not timer.Exists(ID) then timer.Create(ID,0.5,0,ensure) end
    return true
end
function D.Release(id)
    handlers[id]=nil
    if next(handlers) then return end
    timer.Remove(ID)
    local top=currentHook()
    if wrapper and sameHook(top,wrapper) and isfunction(native) then
        -- Keep a dormant pass-through when the external callback owns
        -- this slot. A later Acquire can reuse it without growing the chain.
        if THEBOYS and top==THEBOYS.WrappedDmg then return end
        hook.Add('EntityTakeDamage',NativeID,native)
    end
    native,wrapper,observed=nil,nil,nil; waiting=false
end
function D.Ready() return ensure() end
-- Fast path for active input: never traverse ULib's closure graph unless the
-- actual native hook reference changed. The existing timer remains a fallback.
function D.Verify()
    if wrapper and not waiting and isfunction(observed) and currentHook()==observed then return true end
    if next(handlers) then return ensure() end
    return false
end
function D.IsReplaying() return replay>0 end
function D.Status() return waiting and 'waiting' or (wrapper and sameHook(currentHook(),wrapper)) and 'active' or 'rebind pending',rebinds end
-- Run an already owed hit once; no new Mirror/DEBT recursion. Always unwind guard.
function D.Replay(body,dmg)
    if not ensure() then return false,'native handler unavailable' end
    replay=replay+1
    local ok,err=pcall(function()
        if body:IsPlayer() and body:InVehicle() then
            local function apply(e,d)
                local fn=handlers.rage
                if fn then return fn(native,e,d) end
                return native(e,d)
            end
            if handlers.inverse then handlers.inverse(apply,body,dmg) else apply(body,dmg) end
        else body:TakeDamageInfo(dmg) end
    end)
    replay=replay-1
    return ok,err
end

-- HG kicks / blasts can invoke these independently of TakeDamageInfo.
-- A single shared wrapper prevents stacking and stale closures if RAGE
-- and INVERSE are removed in the opposite order to their installation.
local reactions,installed={},{}
local function installReaction(name,old)
    local function dispatch(ent,...)
        for _,test in pairs(reactions) do
            if test(name,ent) then return end
        end
        return old(ent,...)
    end
    installed[name]={wrapper=dispatch,old=old}
    hg[name]=dispatch
end
function D.Reactions(id,fn)
    reactions[id]=fn
    if not next(reactions) then
        for name,item in pairs(installed) do
            if hg[name]==item.wrapper then hg[name]=item.old; installed[name]=nil end
        end
    elseif fn then
        for _,name in ipairs({'Fake','StunPlayer','LightStunPlayer'}) do
            if not installed[name] and type(hg[name])=='function' then installReaction(name,hg[name]) end
        end
    end
end
