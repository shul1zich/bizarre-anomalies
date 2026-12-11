-- TEMPORARY QA COMMAND. Delete this file to remove the command from a release.
-- bz_evade_test [userid|exact nickname] [on|off]; without target use crosshair.
-- Server console requires a target. Restricted to the usual BZR admin role.
concommand.Add('bz_evade_test',function(admin,_,args)
    if IsValid(admin) and (not admin:IsPlayer() or not admin:IsAdmin()) then return end
    local function say(msg)
        if IsValid(admin) then admin:ChatPrint('[BZR STYLE TEST] '..msg) else print('[BZR STYLE TEST] '..msg) end
    end
    local E=BZ and BZ.Evade
    if not E or not E.SetTest then say('STYLE not loaded'); return end
    local target,mode; local arg=args[1]
    if arg=='on' or arg=='off' then mode=arg; arg=nil else mode=args[2] end
    if mode and mode~='on' and mode~='off' then say('Usage: bz_evade_test [userid|name] [on|off]'); return end
    if arg then
        for _,p in ipairs(player.GetAll()) do
            if tostring(p:UserID())==arg then target=p; break end
        end
        if not IsValid(target) then
            for _,p in ipairs(player.GetAll()) do
                if string.lower(p:Nick())==string.lower(arg) then
                    if IsValid(target) then say('Ambiguous nickname; use userid (status)'); return end
                    target=p
                end
            end
        end
    elseif IsValid(admin) then target=BZ.PlayerOfBody(admin:GetEyeTrace().Entity) end
    if not IsValid(target) or not target:IsPlayer() or not target:Alive() then say('Select a living player/bot, or specify userid (status)'); return end
    local on=mode=='on' or (mode~='off' and not E.IsTest(target))
    if E.IsTest(target)==on and not on then say(target:Nick()..': already OFF'); return end
    if not E.SetTest(target,on) then say('Unable to change test mode (target busy or incompatible state)'); return end
    say(target:Nick()..': '..(on and 'ON — always armed, no cooldown' or 'OFF'))
end)
