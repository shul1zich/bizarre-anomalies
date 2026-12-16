-- Blood Voice: server owns all effects; a client reports only its own microphone level.
local V=BZ.VoiceConfig
local ID='BZ.Voice'
local owners, active={},{}
local running=false
local serial=0
for _,n in ipairs({'bz_voice_state','bz_voice_level'}) do util.AddNetworkString(n) end
local function validPlayer(p)
    return IsValid(p) and p:IsPlayer() and p:Alive() and type(p.organism)=='table'
        and isnumber(p.organism.blood)
end
local function canSpeak(p)
    if BZ.Suppressed and BZ.Suppressed(p) then return false end
    if not validPlayer(p) then return false end
    local o=p.organism
    return not o.otrub and not o.holdingbreath and type(o.o2)=='table'
        and (o.o2[1] or 0)>=15 and (o.brain or 0)<=0.05
        and p.PlayerClassName~='Gordon' and p.PlayerClassName~='headcrabzombie'
end
local function protected(p)
    return type(p.armors)=='table' and p.armors.ears=='headphones1'
end
local function position(p)
    local body=BZ.Body(p)
    if not IsValid(body) then return nil end
    return body:WorldSpaceCenter(),body
end
local function rateAt(distance,radius)
    if distance>=radius then return 0 end
    local near=math.min(V.NearDistance,radius*0.1)
    local t=math.Clamp((distance-near)/(radius-near),0,1)
    return V.BloodAmount*((1-t)/V.NearSeconds+t/V.EdgeSeconds)
end
local function naturalRegen(o)
    if not V.CompensateRegen then return 0 end
    local satiety=math.Clamp(tonumber(o.satiety) or 0,0,100)
    -- Z-CITY sv_metabolism.lua also restores blood if satiety is positive.
    local regen=satiety/10
    if not isnumber(o.internalBleed) or not isnumber(o.bleed)
        or not isnumber(o.pulse) or not isnumber(o.adrenaline) then return regen end
    if o.internalBleed>=0.5 or o.bleed>=0.05 or o.pulse<=5 then return regen end
    return regen+math.max(0,5*(math.min(o.adrenaline,2)*1.5+1)*(satiety/100+1)*o.pulse/70)
end
local function stateMessage(p,s)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_voice_state'); net.WriteUInt(s and s.serial or 0,32); net.Send(p)
end
local function stopIfSilent()
    if next(active) or not running then return end
    running=false; timer.Remove(ID..'.Drain')
end
local function serverVoice(p,s,now)
    if p:IsSpeaking() then s.serverHeard=now; return true end
    -- With only bots present there may be no real receiving client. The owner
    -- can still test its mic; server ownership and range checks remain mandatory.
    if #player.GetHumans()<=1 then return true end
    return now-(s.serverHeard or -100)<V.SpeechHold
end
local function eligible(p,q,body,origin,radius)
    if BZ.Mandom and (BZ.Mandom.IsProtected(p) or BZ.Mandom.IsProtected(q)) then return nil end
    if q==p or not validPlayer(q) or q.organism.otrub or protected(q) then return nil end
    local pos=position(q)
    if not pos then return nil end
    local d2=pos:DistToSqr(origin)
    if d2>=radius*radius then return nil end
    -- Bots have no receiving client; do not require a client PVS for them.
    if not q:IsBot() and not q:TestPVS(body) then return nil end
    return d2
end
local function scream(p,s,now,test)
    if now<(s.cooldown or 0) or not canSpeak(p) or not hg or not isfunction(hg.ExplodeHead) then return end
    local origin,body=position(p)
    if not origin then return end
    local radius=math.min(V.ScreamRange,p.ChatWhisper and V.WhisperRange or V.Range)
    local targets={}
    for _,q in ipairs(player.GetAll()) do
        if (not test or q:IsBot()) and not q.noHead and eligible(p,q,body,origin,radius) then
            targets[#targets+1]=q
        end
    end
    -- Cooldown begins even if the scream misses; a single continuous scream
    -- cannot retrigger without dropping below the threshold first.
    s.cooldown=now+V.ScreamCooldown
    for _,q in ipairs(targets) do
        if validPlayer(q) and not protected(q) then
            -- The Z-CITY admin tool calls this on the player, not FakeRagdoll.
            -- Its native death handling creates/uses RagdollDeath and gibs it.
            local ok,err=pcall(hg.ExplodeHead,q)
            if not ok then ErrorNoHalt('[BZR] Blood Voice: '..tostring(err)..'\n') end
        end
    end
end
local function tick()
    local now=CurTime()
    local losses={}
    local targets
    for p,s in pairs(active) do
        if owners[p]~=s or not validPlayer(p) then active[p]=nil
        else
            local last=s.lastTick or now
            s.lastTick=now
            local test=s.testUntil and last<s.testUntil
            local untilTime=test and s.testUntil or (s.speechUntil or 0)
            local fromTime=test and s.testFrom or (s.speechFrom or now)
            local dt=math.Clamp(math.min(now,untilTime)-math.max(last,fromTime),0,V.Interval*2)
            if dt>0 and canSpeak(p) and (test or serverVoice(p,s,now)) then
                local origin,body=position(p)
                if origin then
                    local radius=p.ChatWhisper and V.WhisperRange or V.Range
                    targets=targets or player.GetAll()
                    for _,q in ipairs(targets) do
                        if not test or q:IsBot() then
                            local d2=eligible(p,q,body,origin,radius)
                            if d2 then
                                local amount=(rateAt(math.sqrt(d2),radius)+naturalRegen(q.organism))*dt
                                losses[q]=math.max(losses[q] or 0,amount)
                            end
                        end
                    end
                end
                if test and s.testLevel>=V.ScreamThreshold and not s.testFired and now-s.testFrom>=V.ScreamHold then
                    s.testFired=true; scream(p,s,now,true)
                end
            end
            if s.testUntil and now>=s.testUntil then s.testUntil=nil; s.testFrom=nil end
            if not s.testUntil and now>=(s.speechUntil or 0) then active[p]=nil; s.lastTick=nil end
        end
    end
    for q,amount in pairs(losses) do
        if validPlayer(q) and not protected(q) then q.organism.blood=math.max(0,q.organism.blood-amount) end
    end
    stopIfSilent()
end
local function wake(p,s,now)
    if not active[p] then active[p]=s; s.lastTick=now end
    if running then return end
    running=true; timer.Create(ID..'.Drain',V.Interval,0,tick)
end
net.Receive('bz_voice_level',function(len,p)
    if len~=48 then return end
    local s=owners[p]
    if not s or not validPlayer(p) or p:IsBot() then return end
    local token,peak,low=net.ReadUInt(32),net.ReadUInt(8)/255,net.ReadUInt(8)/255
    if token~=s.serial or low>peak then return end
    local now=CurTime()
    if now-(s.lastPacket or -100)<V.ReportInterval*0.45 then return end
    local gap=now-(s.lastPacket or -100)
    s.lastPacket=now; s.level=peak
    if not canSpeak(p) or not serverVoice(p,s,now) then
        s.highSince=nil; s.highFired=false; return
    end
    if peak>=V.SpeechThreshold then
        if now>=(s.speechUntil or 0) then s.speechFrom=now end
        s.speechUntil=now+V.SpeechHold
        wake(p,s,now)
    end
    if low<V.ScreamThreshold or gap>V.ReportInterval*2.5 then
        s.highSince=nil; s.highFired=false
    end
    if low>=V.ScreamThreshold then
        s.highSince=s.highSince or now
        if not s.highFired and now-s.highSince>=V.ScreamHold-0.001 then
            s.highFired=true; scream(p,s,now,false)
        end
    end
end)
local events={'PlayerDeath','PlayerDisconnected','PlayerSpawn','PreCleanupMap','PostCleanupMap'}
local function stopIfIdle()
    if next(owners) then return end
    for _,event in ipairs(events) do hook.Remove(event,ID) end
    stopIfSilent()
end
local function remove(p)
    if not owners[p] then return false end
    owners[p]=nil; active[p]=nil
    BZ.SetAnomalyActive(p,'voice',false); stateMessage(p,nil)
    stopIfSilent(); stopIfIdle(); return true
end
function BZ.ResetVoice()
    for p in pairs(owners) do remove(p) end
    stopIfIdle()
end
local function start()
    hook.Add('PlayerDeath',ID,function(p) remove(p) end)
    hook.Add('PlayerDisconnected',ID,function(p) remove(p) end)
    hook.Add('PlayerSpawn',ID,function(p) if not OverrideSpawn then remove(p) end end)
    hook.Add('PreCleanupMap',ID,BZ.ResetVoice)
    hook.Add('PostCleanupMap',ID,BZ.ResetVoice)
end
function BZ.ApplyVoice(p)
    if not validPlayer(p) or owners[p] or not hg or not hg.organism then return false end
    local idle=next(owners)==nil
    serial=serial%4294967295+1
    local s={serial=serial}
    owners[p]=s; BZ.SetAnomalyActive(p,'voice',true)
    if idle then start() end
    stateMessage(p,s)
    return true
end
BZ.RemoveVoice=remove
-- Admin-only diagnostics. The artificial stimulus affects only bots and cannot
-- grant abilities; the same native range, headphones and organism checks apply.
local function console(p,msg) p:PrintMessage(HUD_PRINTCONSOLE,'[BZR Voice] '..msg..'\n') end
concommand.Add('bz_voice_status',function(p)
    if not IsValid(p) or not p:IsAdmin() then return end
    local s=owners[p]; local now=CurTime()
    console(p,string.format('owner=%s engineSpeaking=%s canSpeak=%s level=%.3f packetAge=%.2f active=%s cooldown=%.1fs whisper=%s',
        tostring(s~=nil),tostring(p:IsSpeaking()),tostring(canSpeak(p)),s and s.level or 0,
        s and s.lastPacket and now-s.lastPacket or -1,tostring(active[p]~=nil),
        math.max(0,(s and s.cooldown or 0)-now),tostring(p.ChatWhisper==true)))
    local origin=position(p)
    if not origin then return end
    for _,q in ipairs(player.GetAll()) do
        if q~=p and validPlayer(q) then
            local pos=position(q)
            if pos then console(p,string.format('%s%s: %.1f ml, %.0f units, headphones=%s, unconscious=%s',q:Nick(),q:IsBot() and ' [BOT]' or '',q.organism.blood,math.sqrt(pos:DistToSqr(origin)),tostring(protected(q)),tostring(q.organism.otrub==true))) end
        end
    end
end)
concommand.Add('bz_voice_test',function(p,_,args)
    if not IsValid(p) or not p:IsAdmin() then return end
    local s=owners[p]
    if not s or not canSpeak(p) then console(p,'Apply Blood Voice to yourself first; owner must be able to speak.'); return end
    local now=CurTime()
    if s.testUntil and s.testUntil>now then console(p,'Test already running.'); return end
    local duration=math.Clamp(tonumber(args[1]) or 6,1,30)
    local level=math.Clamp(tonumber(args[2]) or 0.2,V.SpeechThreshold,1)
    s.testFrom=now; s.testUntil=now+duration; s.testLevel=level; s.testFired=false
    wake(p,s,now)
    console(p,string.format('Bot-only test: %.1fs, level %.2f. Run bz_voice_status before/after.',duration,level))
end)
