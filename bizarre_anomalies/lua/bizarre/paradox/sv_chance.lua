-- Only arm this adapter at the end of BZR's damage chain. Erased, deferred,
-- protected or redirected hits must reach their final recipient first.
local P,C=BZ.Paradox,BZ.Paradox.C
local active={}
P.spent={}
function P.CanSave(s)
    return C.secondChance and not P.spent[s.p] and not BZ.Suppressed(s.p)
        and not P.Protected(s.p) and not s.clearing and (s.slots[1] or s.slots[2])~=nil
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
local function sacrifice(ctx)
    local s=ctx.s
    local p=s.p
    if not P.CanSave(s) or not BZ.Schultz.Live(p) or p.organism~=ctx.org or P.owners[p]~=s then return false end
    local t=CurTime()
    for i=1,2 do
        local x=s.slots[i]
        if x and x.ends>t then
            local plan=P.SwapPlan(s,x,true)
            if plan then
                P.spent[p]=true
                ctx.saved=true
                ctx.undo()
                ctx.d:SetDamage(0); ctx.d:SetDamageForce(vector_origin)
                P.Exchange(s,x,plan,t,true)
                P.Destroy(x,'sacrifice')
                p.fullsend=true
                return true
            end
        end
    end
    return false
end

-- The Z-City handler normally returns true and delegates life/death to organs.
-- sv_lungs.lua marks death at brain >= .7, with a .5 cap for Berserk.
-- HomigradDamage fires after the organs are hit, before synchronous Org Think Call.
function P.Confirm(p,d)
    local ctx=active[p]
    if not ctx or ctx.d~=d or ctx.saved or ctx.org~=p.organism then return end
    if ctx.brain<.7 and (ctx.org.brain or 0)>=.7 and not p:IsBerserk() then sacrifice(ctx) end
end
function P.Intercept(native,e,d)
    local p=BZ.PlayerOfBody(e)
    local s=P.owners[p]
    if not s or e~=BZ.Body(p) or active[p] or not P.CanSave(s) or d:GetDamage()<=0
        or not BZ.Schultz.Live(p) or not p.organism.alive or p.organism.godmode or p:HasGodMode() then
        return native(e,d)
    end
    local o=p.organism
    local ctx={s=s,org=o,d=d,brain=o.brain or 0,undo=beforeHit(o)}
    active[p]=ctx
    local ok,result=pcall(native,e,d)
    active[p]=nil
    if not ok then error(result,0) end
    if ctx.saved then
        if p.organism==o and p:Alive() then ctx.undo(); p.fullsend=true end
        return true
    end
    -- Only a hit actually passed to engine HP can be lethal by HP.
    if not result and e==p and p:Alive() and d:GetDamage()>=p:Health() and p:Health()>0 and sacrifice(ctx) then return true end
    return result
end

-- Deliberately consume the live rescue without wounding the player. Does not
-- test the native lethality callback; that requires a real hit on the server.
function P.TestSave(s)
    if not P.CanSave(s) then return false end
    local org=s.p.organism
    return sacrifice({s=s,org=org,d=DamageInfo(),undo=beforeHit(org)})
end
