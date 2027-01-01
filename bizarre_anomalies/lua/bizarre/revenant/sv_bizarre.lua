local S,R=BZ.Schultz,BZ.Revenant
local function cancel(module,p)
    if module and module.Suppress then module.Suppress(p) end
end
R.RegisterSuppression('bizarre',function(p)
    cancel(BZ.TimeStop,p)
    cancel(BZ.Paradox,p)
    cancel(BZ.Axis,p)
    cancel(BZ.Diver,p)
    cancel(BZ.Inverse,p)
    cancel(BZ.Hitman,p)
    local s=R.owners[p]
    if s then
        R.EndSight(s); R.Cancel(s); R.Abort(s); R.ClearActors(s); R.ClearBombs(s); S.ClearBullets(s)
        s.useTick,s.useBody,s.tap,s.kick=nil,nil,nil,nil; s.reloadRequest=nil
        if s.special>0 then s.mask=0; R.Align(s) end
        local org=p.organism
        if org and s.org==org and org.analgesia==1 and (org.analgesiaAdd or 0)<=0 then org.analgesia=s.oldPain end
        R.Sync(s)
    end
    local first=S.owners[p]
    if first then
        if first.assist then S.EndAssist(first) end
        first.quick=false; first.observed=nil; first.tap=nil; first.useTick=nil
        first.six=false; first.mask=0
        if IsValid(first.bomb) then first.bomb.PhysicsCollide=first.metal end
        first.bomb=nil; first.contact=nil; first.bombTarget=nil; first.metal=nil
        S.ClearBlood(first); S.ClearBullets(first); S.Sync(first)
    end
    cancel(BZ.Mandom,p); cancel(BZ.Mirror,p); cancel(BZ.Debt,p)
    cancel(BZ.Erasure,p); cancel(BZ.Evade,p); cancel(BZ.Puppet,p)
    if BZ.SuppressHip then BZ.SuppressHip(p) end
    if BZ.WOU and BZ.WOU.owners[p] then
        BZ.WOU.CancelActive(p)
        for _,a in pairs(BZ.WOU.owners[p].pairs) do BZ.WOU.Cancel(a,'final requiem') end
    end
    return true
end,function(p)
    if not S.Live(p) then return end
    local s=R.owners[p]
    if s and not s.death then R.EndSight(s); R.Sync(s) end
    if S.owners[p] then S.Sync(S.owners[p]) end
end)
