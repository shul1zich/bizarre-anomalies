local P=BZ.Paradox
local function user(arg)
    local id=tonumber(arg)
    return id and Player(id)
end
local function command(op)
    concommand.Add('bz_pp_'..op,function(admin,_,args)
        if IsValid(admin) and not admin:IsAdmin() then return end
        local function say(text)
            local msg='[PP] '..tostring(text)
            if IsValid(admin) then admin:PrintMessage(HUD_PRINTCONSOLE,msg) else print(msg) end
        end
        local p=user(args[1])
        if not IsValid(p) then return say('UserID required') end
        if op=='give' then return say(P.Apply(p)) end
        if op=='remove' then return say(P.Remove(p)) end
        local s=P.owners[p]
        if not s then return say('no PARALLEL PARADOX') end
        local t=CurTime()
        if op=='status' or op=='nav' then
            say(('UserID=%d slot=%d suppression=%s chance=%s spent=%s charge=%.1f/%.1f invasion=%.1f swap=%.1f'):format(
                p:UserID(),s.choice,tostring(BZ.Suppressed(p)),tostring(P.CanSave(s)),tostring(P.spent[p]==true),
                math.max(0,s.charges[1]-t),math.max(0,s.charges[2]-t),math.max(0,s.invasion-t),math.max(0,s.swap-t)))
            say(('mesh=%s nodes left=%d sweeps left=%d'):format(tostring(navmesh.IsLoaded()),P.nodes or 0,P.traces or 0))
            for i,x in pairs(s.slots) do
                say(('#%d hp=%.1f remaining=%.1f order=%s target=%s path=%s waypoints=%d speed=%.1f fuse=%.2f'):format(
                    i,x.hp,x.ends-t,P.orders[x.order] or 'INVASION',tostring(x.target),x.nav or 'idle',x.route and #x.route or 0,x.speed,math.max(0,(x.warn or 0)-t)))
            end
            return
        end
        if BZ.Suppressed(p) or P.Protected(p) or BZ.TimeStop.world or BZ.Mandom.TemporalBusy() then return say('blocked') end
        if op=='second' then return say(P.TestSave(s) and 'rescue consumed (no native damage)' or 'not available') end
        local arg
        if op=='redirect' then arg=args[3] elseif op~='swap' then arg=args[2] end
        local target=user(arg)
        if arg and (not IsValid(target) or target==p or P.Protected(target)) then return say('invalid target') end
        if op=='clone' or op=='invasion' then
            local i=P.Charge(s,t)
            if op=='invasion' then
                if not target or s.slots[3] or t<s.invasion then return say('target required or cooldown') end
                i=3
            end
            if not i or not P.Spawn(s,i,target,t) then return say('no slot or clearance') end
            if i==3 then s.invasion=t+P.C.invasion.cd else s.charges[i]=t+P.C.double.cd; s.focus=i end
        else
            local i=tonumber(args[2]) or s.focus
            local x=s.slots[i]
            if not x or i==3 or not IsValid(x.e) then return say('own slot 1 or 2 required') end
            if op=='swap' then
                local plan=P.SwapPlan(s,x)
                if t<s.swap or not plan then return say('cooldown or unsafe swap') end
                if not P.Exchange(s,x,plan,t,false) then return say('getup failed') end
                s.swap=t+P.C.swap.cd
            else P.Retarget(x,target) end
            s.focus=i
        end
        P.Sync(s); say('ok')
    end)
end
for _,op in ipairs({'give','remove','clone','invasion','swap','redirect','second','status','nav'}) do command(op) end
