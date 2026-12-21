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
        if op=='give' then
            if not P.HasMesh() then return say('Нет NavMesh. PARALLEL PARADOX недоступен.') end
            return say(P.Apply(p))
        end
        if op=='remove' then return say(P.Remove(p)) end
        local s=P.owners[p]
        if not s then return say('no PARALLEL PARADOX') end
        local t=CurTime()
        if op=='status' or op=='nav' then
            say(('UserID=%d mesh=%s suppression=%s LAST CHANCE=%s cd=%.1f blood=%.0f HP=%d invasion=%.1f swap=%.1f'):format(
                p:UserID(),tostring(P.HasMesh()),tostring(BZ.Suppressed(p)),tostring(P.CanSave(s)),
                math.max(0,(P.cooldown[p] or 0)-t),p.organism.blood,p:Health(),math.max(0,s.invasion-t),math.max(0,s.swap-t)))
            for i,x in pairs(s.slots) do
                say(('#%d %s %s target=%s path=%s speed=%.1f/%.1f seq=%d cycle=%.2f rate=%.2f fuse=%.2f'):format(
                    i,x.inv and 'IMMORTAL' or math.ceil(x.hp)..' HP',P.orders[x.order] or 'INVASION',
                    tostring(x.target),x.nav or 'idle',x.e.loco:GetVelocity():Length2D(),x.e.loco:GetDesiredSpeed(),
                    x.e:GetSequence(),x.e:GetCycle(),x.e:GetPlaybackRate(),math.max(0,(x.warn or 0)-t)))
            end
            return
        end
        if BZ.Suppressed(p) or P.Protected(p) or BZ.TimeStop.world or BZ.Mandom.TemporalBusy() then return say('blocked') end
        if op=='last' then return say(P.TestSave(s) and 'rescue consumed, blood charged (no native damage)' or 'not available') end
        local arg
        if op=='redirect' then arg=args[3] elseif op=='clone' or op=='invasion' then arg=args[2] end
        local target=user(arg)
        if arg and (not IsValid(target) or target==p or not BZ.Schultz.Live(target) or P.Protected(target)) then return say('invalid target') end
        if op=='clone' or op=='invasion' then
            local i=P.FreeSlot(s)
            if op=='invasion' and (not target or s.hunter or t<s.invasion) then return say('target required, active or cooldown') end
            if not i or not P.Spawn(s,i,target,t,op=='invasion') then return say('no slot or clearance') end
        else
            local i=tonumber(args[2]) or s.focus
            local x=s.slots[i]
            if not x or not IsValid(x.e) then return say('slot 1 or 2 required') end
            if op=='dismiss' then P.Destroy(x,'dismiss'); return say('OK') end
            if x.inv then return say('INVASION can only be dismissed') end
            if op=='swap' then
                local plan=P.SwapPlan(s,x)
                if t<s.swap or not plan then return say('cooldown or unsafe swap') end
                if not P.Exchange(s,x,plan,t,false) then return say('getup failed') end
                s.swap=t+P.C.swap.cd
            elseif op=='replace' then
                if not P.Spawn(s,i,nil,t,false,x) then return say('no clearance') end
            else P.Retarget(x,target) end
            s.focus=i
        end
        P.Sync(s); say('ok')
    end)
end
for _,op in ipairs({'give','remove','clone','invasion','swap','redirect','dismiss','replace','last','status','nav'}) do command(op) end
