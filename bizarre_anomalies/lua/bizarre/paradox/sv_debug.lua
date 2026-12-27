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
        if not IsValid(p) then return BZ.Console(admin,'paradox.userid') end
        if op=='give' then
            if not P.HasMesh() then return BZ.Console(admin,'paradox.nav') end
            return say(P.Apply(p))
        end
        if op=='remove' then return say(P.Remove(p)) end
        local s=P.owners[p]
        if not s then return BZ.Console(admin,'paradox.owner') end
        local t=CurTime()
        if op=='status' or op=='nav' then
            say(('UserID=%d mesh=%s suppression=%s LAST CHANCE=%s cd=%.1f blood=%.0f HP=%d invasion=%.1f swap=%.1f'):format(
                p:UserID(),tostring(P.HasMesh()),tostring(BZ.Suppressed(p)),tostring(P.CanSave(s)),
                math.max(0,(P.cooldown[p] or 0)-t),p.organism.blood,p:Health(),math.max(0,s.invasion-t),math.max(0,s.swap-t)))
            say('invasionFallback='..tostring(P.LastHit(s))..' placement='..(s.spaceReason or 'ok'))
            for i,x in pairs(s.slots) do
                local m=x.roam
                if m and m.routes then
                    say(('#%d SHY routes=%d age=%.2f walked=%.0f last=%.0f reason=%s detours=%d goal=%s'):format(
                        i,m.routes,t-m.routeAt,m.travelled,m.previousDistance or 0,m.reason or 'sighting',m.detours or 0,tostring(m.dest)))
                end
                if x.search then say(('#%d free HUNT last=%s'):format(i,tostring(x.search.place))) end
                local panel=x.lane and 'crossing' or x.entry and 'contact' or x.yielding and 'yield'
                    or x.doorOrder and (x.doorOrder.started and 'kick' or 'move') or x.front and 'approach'
                    or x.avoid and (x.retry and 'wait' or 'bypass') or x.door and 'open' or '-'
                say(('#%d door=%s knocks=%d memory=%.1f'):format(i,panel,x.entry and x.entry.beats or 0,
                    m and m.danger and math.max(0,m.danger.untilTime-t) or 0))
                say(('#%d seen=%s mimic=%s grenade=%s diving=%s diveCD=%.1f kickCD=%.1f'):format(i,
                    tostring(x.seen),(P.profiles[x.mode] or '-')..'/'..(x.roam and x.roam.react or '-')..'/'..(x.entry and 'door' or x.laugh and 'laugh' or x.avoid and 'detour' or '-'),x.grenade and x.grenade.class or '-',
                    tostring(x.dive~=nil),math.max(0,(x.diveAt or 0)-t),math.max(0,(x.kickAt or 0)-t)))
                say(('#%d %s %s target=%s path=%s speed=%.1f/%.1f seq=%d cycle=%.2f rate=%.2f fuse=%.2f'):format(
                    i,x.inv and 'IMMORTAL' or math.ceil(x.hp)..' HP',P.orders[x.order] or 'INVASION',
                    tostring(x.target),x.nav or 'idle',x.e.loco:GetVelocity():Length2D(),x.e.loco:GetDesiredSpeed(),
                    x.e:GetSequence(),x.e:GetCycle(),x.e:GetPlaybackRate(),math.max(0,(x.warn or 0)-t)))
            end
            return
        end
        if BZ.Suppressed(p) or P.Protected(p) or BZ.TimeStop.world or BZ.Mandom.TemporalBusy() then return BZ.Console(admin,'paradox.blocked') end
        if op=='last' then return BZ.Console(admin,P.TestSave(s) and 'paradox.save' or 'paradox.off') end
        local arg
        if op=='redirect' then arg=args[3] elseif op=='clone' or op=='invasion' then arg=args[2] end
        local target=user(arg)
        if arg and (not IsValid(target) or target==p or not BZ.Schultz.Live(target) or P.Protected(target)) then return BZ.Console(admin,'paradox.target') end
        if op=='clone' or op=='invasion' then
            local i=P.FreeSlot(s)
            if op=='invasion' and (not target or s.hunter or t<s.invasion) then return BZ.Console(admin,'paradox.invasion') end
            if not i or not P.Spawn(s,i,target,t,op=='invasion') then return BZ.Console(admin,'paradox.slot') end
        else
            local i=tonumber(args[2]) or s.focus
            local x=s.slots[i]
            if not x or not IsValid(x.e) then return BZ.Console(admin,'paradox.choose') end
            if op=='dismiss' then P.Destroy(x,'dismiss'); return say('OK') end
            if x.inv then return BZ.Console(admin,'paradox.only') end
            if op=='frag' or op=='flash' then
                local _,msg=P.GiveGrenade(x,op=='frag' and 1 or 2)
                P.Sync(s,msg)
                return BZ.Console(admin,'pp.'..msg)
            end
            if op=='mimic' then
                local mode=({standard=6,shy=11,curious=12})[string.lower(args[3] or 'standard')]
                if not mode then return say('bz_pp_mimic <UserID> <1|2> <standard|shy|curious>') end
                P.Command(x,mode)
            elseif op=='swap' then
                local plan=P.SwapPlan(s,x)
                if t<s.swap or not plan then return BZ.Console(admin,'paradox.wait') end
                if not P.Exchange(s,x,plan,t,false) then return BZ.Console(admin,'paradox.rise') end
                s.swap=t+P.C.swap.cd
            elseif op=='replace' then
                if not P.Spawn(s,i,nil,t,false,x) then return BZ.Console(admin,'paradox.space') end
            else P.Retarget(x,target) end
            s.focus=i
        end
        P.Sync(s); say('ok')
    end)
end
for _,op in ipairs({'give','remove','clone','invasion','swap','redirect','dismiss','replace','last','status','nav','frag','flash','mimic'}) do command(op) end
