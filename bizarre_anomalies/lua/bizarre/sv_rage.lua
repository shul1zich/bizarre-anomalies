-- BLOOD RAGE. Staged awakening, scoped survival, native bleeding and recovery.
local R,C=BZ.Rage,BZ.RageConfig
local ID='BZ.Rage'; local owners={}; local frames={}; local hints={}
local mainNative,mainWrapper,modules; local fakeNative,fakeWrapper; local installed={}; local kickNative,kickWrapper
local handsByPlayer={}; local running=false
local peakDoorOwners={}; local doorHook=false
local nativeActions={}; local hitScope={}; local inputAdapters={}
if resource then
    resource.AddFile('materials/bizarre_anomalies/rage/vignette.png')
    resource.AddFile('sound/bizarre_anomalies/rage/peak.wav'); resource.AddFile('sound/bizarre_anomalies/rage/crash.wav')
end
util.AddNetworkString('bz_rage_owner'); util.AddNetworkString('bz_rage_sacrifice'); util.AddNetworkString('bz_rage_hunter')
local function valid(p)
    return IsValid(p) and p:IsPlayer() and p:Alive() and type(p.organism)=='table' and p.organism.owner==p
        and type(p.organism.blood)=='number'
end
local function busy(p)
    return (BZ.Mandom and BZ.Mandom.IsProtected(p)) or (BZ.Puppet and BZ.Puppet.IsBusy(p))
end
function R.ServerLevel(p)
    local s=owners[p]; return s and valid(p) and not busy(p) and s.level or 0
end
local function notify(p,on)
    if not IsValid(p) then return end
    p:SetNWBool('BZ.Anomaly.rage',on)
    if not p:IsBot() then net.Start('bz_rage_owner'); net.WriteBool(on); net.Send(p) end
end
local function setChanged(p,cache,method,k,v)
    if cache[k]~=v then cache[k]=v; p[method](p,'BZ.Rage.'..k,v) end
end
local function rushDoor(p,mv)
    if not peakDoorOwners[p] or (BZ.WOU and BZ.WOU.FateLocked and BZ.WOU.FateLocked(p)) then return end
    local s=owners[p]
    if not s or s.phase~=2 or s.level<1 or CurTime()>=s.deadline or not valid(p) or busy(p)
        or BZ.Body(p)~=p or not p:IsOnGround() or p:InVehicle()
        or not p:KeyDown(IN_SPEED) or p:KeyDown(IN_DUCK)
        or (BZ.Erasure and BZ.Erasure.IsActive(p))
        or (BZ.Debt and BZ.Debt.IsLocked(p))
        or (BZ.Evade and BZ.Evade.IsCaptured and BZ.Evade.IsCaptured(p)) then return end
    if not hgIsDoor or not hgBlastThatDoor then return end
    local v=mv:GetVelocity()
    local speed=math.sqrt(v.x*v.x+v.y*v.y)
    if speed<math.max(100,p:GetWalkSpeed()*1.25) then return end
    local dir=Vector(v.x/speed,v.y/speed,0)
    local mins,maxs=p:GetHull()
    mins=Vector(mins.x,mins.y,mins.z+3)
    local origin=mv:GetOrigin()
    local tr=util.TraceHull({start=origin,endpos=origin+dir*math.Clamp(speed*engine.TickInterval()+12,16,34),
        mins=mins,maxs=maxs,mask=MASK_PLAYERSOLID,filter=p})
    local e=tr.Entity
    if not tr.Hit or not IsValid(e) or not hgIsDoor(e) or e:GetNoDraw() then return end
    if (s.doorAt or 0)>CurTime() then return end
    local model=e:GetModel()
    if type(model)~='string' or model:sub(1,1)=='*' or not util.IsValidProp(model)
        or hook.Run('hg_CanDestroyDoor',e,p) == false then return end
    s.doorAt=CurTime()+0.18
    hgBlastThatDoor(e,dir*1000+Vector(0,0,85))
end
local function updateDoorHook(p,s)
    if s.phase==2 and (s.level or 0)>=1 then peakDoorOwners[p]=true else peakDoorOwners[p]=nil end
    if next(peakDoorOwners) and not doorHook then
        doorHook=true; hook.Add('SetupMove',ID..'.DoorRush',rushDoor)
    elseif not next(peakDoorOwners) and doorHook then
        doorHook=false; hook.Remove('SetupMove',ID..'.DoorRush')
    end
end
local function sync(p,s)
    updateDoorHook(p,s)
    if not IsValid(p) then return end
    local cache=s.netCache or {}; s.netCache=cache
    setChanged(p,cache,'SetNWInt','Phase',s.phase or 0)
    setChanged(p,cache,'SetNWFloat','Level',s.level or 0)
    setChanged(p,cache,'SetNWFloat','End',s.deadline or 0)
    setChanged(p,cache,'SetNWFloat','FadeFrom',s.fadeFrom or 0)
    setChanged(p,cache,'SetNWFloat','FadeDuration',s.fadeDuration or C.Fade)
    setChanged(p,cache,'SetNWFloat','Blood',math.floor((s.blood or 0)*10+0.5)/10)
    setChanged(p,cache,'SetNWFloat','SacrificeAt',s.nextSacrifice or 0)
    setChanged(p,cache,'SetNWBool','Guard',s.guard==true)
end
local function critical(o)
    return o.headamputated or (o.brain or 0)>=0.3 or (o.heart or 0)>=0.95 or o.heartstop
        or (o.skull or 0)>=0.6 or o.alive==false
end
local function raging(s,o)
    return s and s.level>0 and s.phase>=1 and s.phase<=3 and not o.headamputated and o.blood>C.EmptyBlood
end
local function stable(s,o) return raging(s,o) and s.level>=C.StableAt end
local function restoreFrame(o,f)
    if not f or f.closed then return end
    f.closed=true
    if f.virtual then o.blood=math.Clamp(f.real+(o.blood-f.virtual),0,5000) end
    if f.shockOriginal then o.shock=math.max(0,f.shockOriginal+(o.shock-f.shockVirtual)); f.shockOriginal=nil end
end
local function settle(p,s)
    local o=p.organism
    -- Restore natural pain without undoing native medications, wounds or healing.
    o.pain=(o.avgpain or 0)*math.max(1-(o.adrenaline or 0)/4,0.75)*math.max(1-(o.analgesia or 0),0)
    if o.blood<=C.FatalBlood and p:Alive() then p:Kill(); return end
    p.fullsend=true
end
-- Native bandages edit the wound lists directly. Do not mistake one quiet
-- arterial pulse or native blood recovery for a completed treatment.
local function bleeding(o)
    if (o.internalBleed or 0)>0.01 or (o.heart or 0)>=1 then return true end
    for _,list in ipairs({o.wounds or {},o.arterialwounds or {}}) do
        for _,w in pairs(list) do if type(w[1])=='number' and w[1]>0 then return true end end
    end
    return false
end
-- Low rage can still suffer pain, shock, fractures and knockdowns.
local function support(s,o,now)
    return stable(s,o) and R.SupportFor(s.level) or 0
end
function R.ServerSupport(p)
    local s=owners[p]
    if not s or not valid(p) or busy(p) then return 0 end
    return support(s,p.organism,CurTime())
end
local function sendHunter(p,s)
    local target=s.phase==2 and s.attacker or nil
    if not IsValid(target) or not target:Alive() then target=nil end
    if s.markSent==target then return end
    s.markSent=target
    if not p:IsBot() then net.Start('bz_rage_hunter'); net.WriteEntity(target or NULL); net.Send(p) end
end
local woundLists={'wounds','arterialwounds'}
local function woundSnapshot(o,s)
    local before={}; local ledger=s.enemyWounds or {}; s.enemyWounds=ledger
    for _,name in ipairs(woundLists) do
        for _,w in pairs(o[name] or {}) do
            if type(w[1])=='number' and w[1]>0 then
                before[w]=w[1]
                local a=ledger[w]
                if a then
                    if w[1]<a.last then a.amount=a.amount*w[1]/math.max(a.last,0.001) end
                    a.last=w[1]
                end
            end
        end
    end
    for w in pairs(ledger) do if not before[w] then ledger[w]=nil end end
    return before
end
local function recordEnemyWounds(o,s,before)
    local ledger=s.enemyWounds
    if not ledger or s.awakened or s.phase>2 then return end
    for _,name in ipairs(woundLists) do
        for _,w in pairs(o[name] or {}) do
            if type(w[1])=='number' then
                local delta=w[1]-(before[w] or 0)
                if delta>0 then
                    local a=ledger[w] or {amount=0}; ledger[w]=a
                    a.amount=a.amount+delta; a.last=w[1]
                end
            end
        end
    end
end
local function healEnemyWounds(p,o,s)
    if not s.enemyWounds then return end
    woundSnapshot(o,s)
    for _,name in ipairs(woundLists) do
        local changed=false
        for _,w in pairs(o[name] or {}) do
            local a=s.enemyWounds[w]
            if a and a.amount>0 then
                w[1]=math.max(0,w[1]-math.min(w[1],a.amount)*C.AwakeHeal); changed=true
            end
        end
        if changed and p.SetNetVar then p:SetNetVar(name,o[name]) end
    end
    s.enemyWounds=nil
end
local function advance(p,s,now)
    local o=p.organism; local oldPhase=s.phase
    local outcome=R.Advance(s,o.blood,now,bleeding(o))
    if oldPhase==4 and s.phase==0 and BZ.AudioCue then BZ.AudioCue(p,0) end
    s.guard=false
    if outcome=='empty' then o.blood=0; s.blood=0; sync(p,s); if p:Alive() then p:Kill() end; return end
    -- One awakening per cycle: structural support and partial relief of wounds inflicted by other players.
    -- Never restore blood or a missing limb.
    local ready=stable(s,o)
    if ready and not s.awakened and not s.woundTrackDepth then
        for _,k in ipairs({'larm','rarm','lleg','rleg','chest','pelvis','spine1','spine2','spine3','jaw','skull','brain'}) do
            if not o[k..'amputated'] then
                if type(o[k])=='number' then o[k]=0 end
                if o[k..'dislocation']~=nil then o[k..'dislocation']=false end
            end
        end
        -- End a native brain-injury fencing state through its own expiry path.
        o.posturing=false
        if o.fencingEnd then o.fencingEnd=now end
        if IsValid(p.FakeRagdoll) and p.FakeRagdoll.fencingEnd then p.FakeRagdoll.fencingEnd=now end
        healEnemyWounds(p,o,s)
        s.awakened=true
        s.riseAt=now+C.RiseDelay
        p.fullsend=true
    end
    if s.phase==2 and oldPhase~=2 then s.riseAt=now+C.PeakRiseDelay end
    if not ready then s.riseAt=nil end
    if s.phase==4 or s.phase==0 and oldPhase~=0 then s.awakened=false; s.enemyWounds=nil end
    if s.phase==4 or (s.phase==0 and oldPhase~=0) or (oldPhase==0 and s.attackAt and now-s.attackAt>C.Quiet) then
        s.attacker=nil; s.attackAt=nil
    end
    if s.phase<=3 then o.disorientation=0 end
    sync(p,s); sendHunter(p,s)
    if outcome=='settle' then settle(p,s) end
end
-- Keep perfusion independent of rage strength until settlement, but never
-- support a fully depleted blood pool (native external wounds floor at 1).
local function bloodFloor(r) return C.PerfusionFloor end
-- Prevent newly applied injuries at the native damage boundary, not by
-- healing existing damage every tick. Preserve all wound lists, blood,
-- arterial flags, internal bleeding and missing limbs.
local bones={'larm','rarm','lleg','rleg','chest','pelvis','spine1','spine2','spine3','jaw','skull','brain'}
local organs={'heart','liver','stomach','intestines','trachea'}
local function eligibleInjury(o)
    local p=o and o.owner; local s=owners[p]
    return s and valid(p) and p.organism==o and not busy(p) and stable(s,o)
        and o.blood>C.EmptyBlood and not o.headamputated and not o.godmode
end
local function snapshot(o)
    local a={}
    for _,k in ipairs(bones) do a[k]=o[k]; a[k..'dislocation']=o[k..'dislocation'] end
    for _,k in ipairs(organs) do a[k]=o[k] end
    for _,k in ipairs({'lungsL','lungsR'}) do local v=o[k]; if type(v)=='table' then a[k]={v[1],v[2]} end end
    return a
end
local function preventNew(o,a)
    for _,k in ipairs(bones) do
        if not o[k..'amputated'] then
            if type(a[k])=='number' and type(o[k])=='number' and o[k]>a[k] then o[k]=a[k] end
            local dis=k..'dislocation'; if o[dis] and not a[dis] then o[dis]=false end
        end
    end
    for _,k in ipairs(organs) do
        if type(a[k])=='number' and type(o[k])=='number' and o[k]>a[k] then o[k]=a[k] end
    end
    for _,k in ipairs({'lungsL','lungsR'}) do local v,old=o[k],a[k]; if old and type(v)=='table' then
        for i=1,2 do if type(old[i])=='number' and type(v[i])=='number' and v[i]>old[i] then v[i]=old[i] end end
    end end
end
local function clearShock(o,supp)
    o.shock=0; o.disorientation=0; o.immobilization=0
    o.pain=(o.avgpain or 0)*math.max(1-(o.adrenaline or 0)/4,0.75)*math.max(1-(o.analgesia or 0),0)*(1-(supp or 1))
end
local function installInputs()
    local inputs=hg.organism.input_list
    if type(inputs)~='table' then return end
    local map={jaw=true,skull=true,brain=true,chest=true,pelvis=true,spine1=true,spine2=true,spine3=true,
        heart=true,liver=true,stomach=true,intestines=true,trachea=true,lungsL=true,lungsR=true}
    for _,limb in ipairs({'larm','rarm','lleg','rleg'}) do map[limb..'up']=true; map[limb..'down']=true end
    for name in pairs(map) do
        local old=inputs[name]
        if type(old)=='function' then
            local wrapper=function(o,...)
                if not eligibleInjury(o) then return old(o,...) end
                local a=hitScope[o.owner] or snapshot(o)
                -- Keep native penetration/armor return values and wound-producing side effects.
                local ok,x,y,z=pcall(old,o,...)
                preventNew(o,a); clearShock(o,support(owners[o.owner],o,CurTime()))
                if not ok then error(x,0) end
                return x,y,z
            end
            inputAdapters[name]={tab=inputs,old=old,wrapper=wrapper}; inputs[name]=wrapper
        end
    end
end
local function uninstallInputs()
    for k,a in pairs(inputAdapters) do if a.tab[k]==a.wrapper then a.tab[k]=a.old end; inputAdapters[k]=nil end
end
local function maintainVital(o,f)
    if not f or not f.rage or f.empty or f.real<=C.EmptyBlood then return end
    -- The blood reserve, not pain tolerance, gates survival once rage starts.
    o.alive=true; o.heartstop=false; o.heartstoptime=nil
    o.pulse=math.max(o.pulse or 0,60)
    if not f.stable then return end
    if o.o2 and type(o.o2[1])=='number' then o.o2[1]=math.max(o.o2[1],o.o2.range or 20) end
    o.needotrub=false; o.otrub=false
    clearShock(o,f.supp)
    o.stun=math.min(o.stun or 0,CurTime()-0.01); o.lightstun=math.min(o.lightstun or 0,CurTime()-0.01)
    o.consciousness=math.max(o.consciousness or 0,0.8)
    if not o.llegamputated and not o.rlegamputated then o.needfake=false; o.fake=false end
end
-- Scope temporary circulatory reserve to the native organism tick. The blood
-- module itself runs on actual blood; its ordinary loss and clotting stay real.
local function installModules()
    modules=hg and hg.organism and hg.organism.module
    if not modules or not modules.blood or not modules.pain or not modules.pulse or not modules.lungs or not modules.stamina then return false end
    for _,k in ipairs({'blood','pain','pulse','lungs','stamina'}) do if type(modules[k][2])~='function' then return false end end
    local function install(k,fn)
        local tab=modules[k]; local old=tab[2]; local wrapper=function(p,o,t) return fn(old,p,o,t) end
        installed[k]={tab=tab,old=old,wrapper=wrapper}; tab[2]=wrapper
    end
    install('stamina',function(old,p,o,t)
        local f=frames[o]
        if not f or f.closed or not f.stable then return old(p,o,t) end
        local st=o.stamina
        if st and type(st[1])=='number' then st[1]=math.max(st[1],(st.max or 180)*0.95) end
        old(p,o,t)
        if st and type(st[1])=='number' then st[1]=math.max(st[1],(st.max or 180)*0.95) end
    end)
    install('blood',function(old,p,o,t)
        local f=frames[o]; if not f or f.closed or not f.virtual then return old(p,o,t) end
        local oldCon,oldNeed=o.consciousness,o.needotrub
        -- Account for changes by earlier native modules, then run real bleeding.
        o.blood=math.Clamp(f.real+(o.blood-f.virtual),0,5000); f.virtual=nil
        old(p,o,t)
        f.real=math.Clamp(o.blood,0,5000)
        if f.real<=C.EmptyBlood then
            f.real=0; f.empty=true; o.blood=0; o.alive=false; f.closed=true; return
        end
        if critical(o) and not f.rage then f.closed=true; return end
        -- sv_blood's needotrub/consciousness conditions here are blood-pressure
        -- effects; keep flags set earlier by lungs/other causes and cold penalty.
        if f.stable then
            o.needotrub=oldNeed
            o.consciousness=math.min(oldCon,math.Clamp(((o.temperature<30 and o.temperature-30 or 0)*0.25+1),0.25,1))
        end
        f.virtual=f.stable and math.max(f.real,bloodFloor(f.r)) or f.real; o.blood=f.virtual
    end)
    install('pain',function(old,p,o,t)
        local f=frames[o]; if not f or f.closed or not f.stable then return old(p,o,t) end
        local supp=f.supp
        -- Keep the underlying pain, including queued pain, but do not feed
        -- last tick's pain back into native shock logic during the rage.
        local basePain=(o.avgpain or 0)*math.max(1-(o.adrenaline or 0)/4,0.75)*math.max(1-(o.analgesia or 0),0)
        o.pain=basePain*(1-supp)
        f.shockOriginal=o.shock; f.shockVirtual=o.shock*(1-supp); o.shock=f.shockVirtual
        old(p,o,t)
        o.shock=math.max(0,f.shockOriginal+(o.shock-f.shockVirtual)); f.shockOriginal=nil
        o.pain=o.pain*(1-supp)
        clearShock(o,f.supp)
    end)
    install('lungs',function(old,p,o,t)
        local f=frames[o]; old(p,o,t)
        if f and not f.closed then
            if f.rage then maintainVital(o,f) elseif critical(o) then restoreFrame(o,f) end
        end
    end)
    install('pulse',function(old,p,o,t)
        local f=frames[o]
        if f and not f.closed and (f.rage or not critical(o)) then
            -- Temporary circulation support; actual blood and structural injuries remain real.
            if f.virtual and f.real<f.virtual and (o.o2[1] or 0)>12 and (o.trachea or 0)<0.5 and (o.heart or 0)<0.6 then
                o.pulse=math.max(o.pulse,60)
            end
        end
        old(p,o,t)
        if f and not f.closed and f.rage then maintainVital(o,f) end
        if f and not f.closed and (f.rage or not critical(o)) then
            o.heartbeat=math.max(o.heartbeat,70+100*f.r)
        elseif f and not f.closed then restoreFrame(o,f) end
    end)
    return true
end
local function uninstallModules()
    for k,a in pairs(installed) do if a.tab[2]==a.wrapper then a.tab[2]=a.old end; installed[k]=nil end
    modules=nil
end
local function bindMain()
    local old=(hook.GetTable()['Org Think'] or {}).Main
    if R.SameHook(old,mainWrapper) then return true end
    if type(old)~='function' then return false end
    local wrapper
    wrapper=function(p,o,t)
        if mainWrapper~=wrapper or frames[o] then return old(p,o,t) end
        local s=owners[p]
        if not s or not valid(p) or p.organism~=o then return old(p,o,t) end
        if busy(p) then s.blood=o.blood; return old(p,o,t) end
        if hitScope[p] and stable(s,o) then preventNew(o,hitScope[p]); clearShock(o,support(s,o,CurTime())) end
        advance(p,s,CurTime()); if not valid(p) or owners[p]~=s then return end
        local r=s.level; local supp=support(s,o,CurTime())
        if not raging(s,o) then
            local result=old(p,o,t)
            if valid(p) and owners[p]==s then advance(p,s,CurTime()) end
            return result
        end
        local sent=o.sendPlyTime
        local f={r=r,supp=supp,stable=supp>0,rage=true,real=o.blood,virtual=supp>0 and math.max(o.blood,bloodFloor(r)) or o.blood}; frames[o]=f
        o.blood=f.virtual
        if f.rage then maintainVital(o,f) end
        local ok,result=pcall(old,p,o,t)
        if f.rage and not f.empty then maintainVital(o,f) end
        restoreFrame(o,f); frames[o]=nil
        if f.empty then o.blood=0; if p:Alive() then p:Kill() end end
        if valid(p) and p.organism==o and owners[p]==s then
            advance(p,s,CurTime())
            -- Main may have published a scoped reserve. Correct native replication
            -- immediately on ticks that actually sent it; custom HUD always uses real blood.
            if valid(p) and o.sendPlyTime~=sent and f.virtual and f.real<f.virtual then
                p.fullsend=true
                if hg.send_bareinfo then hg.send_bareinfo(o) end
                if hg.send_organism then hg.send_organism(o,p) end
            end
        end
        if not ok then ErrorNoHalt('[BZR RAGE organism] '..tostring(result)..'\n'); R.Remove(p); return end
        return result
    end
    mainNative,mainWrapper=old,wrapper; hook.Add('Org Think','Main',wrapper); return true
end
local function unbindMain()
    local old=(hook.GetTable()['Org Think'] or {}).Main
    if R.SameHook(old,mainWrapper) and mainNative then hook.Add('Org Think','Main',mainNative) end
    mainNative,mainWrapper=nil,nil
end
local function bindFakeUp()
    local old=(hook.GetTable()['Should Fake Up'] or {}).organism
    if R.SameHook(old,fakeWrapper) then return true end
    if type(old)~='function' then return false end
    local wrapper
    wrapper=function(p,...)
        local r=R.ServerSupport(p); if fakeWrapper~=wrapper or r<=0 then return old(p,...) end
        local o=p.organism; local blood=o.blood; o.blood=math.max(blood,bloodFloor(r))
        local ok,result=pcall(old,p,...); o.blood=blood
        if not ok then ErrorNoHalt('[BZR RAGE stand] '..tostring(result)..'\n'); return false end
        return result
    end
    fakeNative,fakeWrapper=old,wrapper; hook.Add('Should Fake Up','organism',wrapper); return true
end
local function unbindFakeUp()
    if R.SameHook((hook.GetTable()['Should Fake Up'] or {}).organism,fakeWrapper) and fakeNative then hook.Add('Should Fake Up','organism',fakeNative) end
    fakeNative,fakeWrapper=nil,nil
end
-- Head hits are an alternate native-game damage path, not a body damage multiplier.
local function headCost(p,s)
    local o=p.organism; local f=frames[o]
    if f and not f.closed and f.virtual then
        f.real=math.max(0,f.real+(o.blood-f.virtual)-C.HeadBlood)
        if f.real<=C.EmptyBlood then
            f.empty=true; f.closed=true; o.blood=0; o.alive=false
            if p:Alive() then p:Kill() end
        else
            f.virtual=f.stable and math.max(f.real,C.PerfusionFloor) or f.real; o.blood=f.virtual
        end
        return
    end
    o.blood=math.max(0,o.blood-C.HeadBlood)
    advance(p,s,CurTime())
    if valid(p) and owners[p]==s then
        if stable(s,o) then clearShock(o,support(s,o,CurTime()))
        else
            o.painadd=math.min(150,(o.painadd or 0)+25)
            if type(hg.LightStunPlayer)=='function' then hg.LightStunPlayer(p,0.45) end
        end
        p.fullsend=true
        if hg.send_bareinfo then hg.send_bareinfo(o) end
        if hg.send_organism then hg.send_organism(o,p) end
    end
end
local function intercept(original,e,dmg)
    local p=BZ.PlayerOfBody(e); local s=owners[p]
    if not s or not valid(p) or busy(p) or dmg:GetDamage()<=0 then return original(e,dmg) end
    local o=p.organism; local inf=dmg:GetInflictor()
    local world=IsValid(inf) and inf:GetClass()=='trigger_hurt'
    local hint=hints[p]; hints[p]=nil
    local g=hint and hint.tick==engine.TickCount() and hint.pos:DistToSqr(dmg:GetDamagePosition())<=4 and e==p and hint.group or nil
    local eligible=s.phase<=3 and o.blood>C.EmptyBlood and not o.headamputated and not o.godmode
    local attacker
    if eligible and not world then
        attacker=BZ.PlayerOfBody(dmg:GetAttacker())
        if IsValid(attacker) and attacker~=p and attacker:Alive() then s.attacker=attacker; s.attackAt=CurTime() end
    end
    if eligible and not world and dmg:IsDamageType(DMG_BULLET+DMG_BUCKSHOT+DMG_CLUB+DMG_SLASH) then
        local isHead=g==HITGROUP_HEAD
        if not g then
            local ok,geometry=pcall(BZ.DamageGeometry.Capture,e,dmg,g)
            isHead=ok and geometry and (geometry.group==HITGROUP_HEAD or string.find(string.lower(geometry.name or ''),'head',1,true))
        end
        if isHead then
            PenetrationGlobal=nil; MaxPenLenGlobal=nil
            dmg:SetDamage(0); dmg:SetDamageForce(vector_origin); headCost(p,s); return true
        end
    end
    -- Peak-only resistance. Do not scale the native bleeding tick or head cost.
    if eligible and not world and s.phase==2 and s.level>=1 and CurTime()<s.deadline then
        dmg:ScaleDamage(1-C.Resistance)
    end
    local analgesia=o.analgesia
    if not eligible or world or not stable(s,o) or type(analgesia)~='number' then
        local track=eligible and not world and not s.awakened and s.phase<=1 and not s.woundTrackDepth and IsValid(attacker) and attacker~=p
        local before=track and woundSnapshot(o,s)
        local result
        if before then
            -- Native damage calls Org Think synchronously. That can cross the
            -- awakening threshold before AddWound/this call has finished.
            -- Defer the one-time healing until the wound delta is recorded.
            s.woundTrackDepth=1
            local ok,value=pcall(original,e,dmg)
            s.woundTrackDepth=nil
            if not ok then error(value,0) end
            result=value
        else result=original(e,dmg) end
        if eligible and not world and valid(p) and owners[p]==s then
            if before and p.organism==o then recordEnemyWounds(o,s,before) end
            advance(p,s,CurTime())
        end
        return result
    end
    o.analgesia=math.max(analgesia,12)
    local previous=hitScope[p]; local injuries=previous or snapshot(o); hitScope[p]=injuries
    local ok,result=pcall(original,e,dmg)
    hitScope[p]=previous; o.analgesia=analgesia
    if valid(p) and p.organism==o and owners[p]==s then preventNew(o,injuries); clearShock(o,support(s,o,CurTime())) end
    if not ok then ErrorNoHalt('[BZR RAGE hit] '..tostring(result)..'\n'); return end
    if valid(p) and p.organism==o and owners[p]==s then
        advance(p,s,CurTime())
    end
    return result
end
-- Native direct head/neck kills and physiology-driven ragdoll calls bypass
-- EntityTakeDamage in Z-City. Limit the adapters to actual active owners.
local function installActions()
    for _,key in ipairs({'ExplodeHead','BreakNeck','Fake','StunPlayer','LightStunPlayer'}) do
        local old=hg[key]
        if type(old)=='function' then
            local name=key
            local wrapper=function(ent,...)
                local p=BZ.PlayerOfBody(ent); local s=owners[p]
                if s and valid(p) and not busy(p) then
                    local o=p.organism
                    if name=='ExplodeHead' or name=='BreakNeck' then
                        if raging(s,o) or hitScope[p] then headCost(p,s); return end
                    elseif stable(s,o) and not o.llegamputated and not o.rlegamputated then
                        if name=='StunPlayer' or name=='LightStunPlayer' then return end
                        if name=='Fake' and (frames[o] or hitScope[p]) then return end
                    end
                end
                return old(ent,...)
            end
            nativeActions[name]={old=old,wrapper=wrapper}; hg[name]=wrapper
        end
    end
end
local function uninstallActions()
    for key,a in pairs(nativeActions) do if hg[key]==a.wrapper then hg[key]=a.old end; nativeActions[key]=nil end
end
local function updateHands(p,s)
    local a=handsByPlayer[p] or {}; handsByPlayer[p]=a
    for _,class in ipairs({'weapon_hands_sh','weapon_hg_coolhands'}) do
        local w=p:GetWeapon(class); local old=a[class]
        if old~=w then if old then R.UnwrapHands(old) end; a[class]=nil end
        if s.level>0 and IsValid(w) then R.WrapHands(w); a[class]=w
        elseif a[class] then R.UnwrapHands(a[class]); a[class]=nil end
    end
end
local function unwrapPlayer(p)
    for _,w in pairs(handsByPlayer[p] or {}) do R.UnwrapHands(w) end; handsByPlayer[p]=nil
end
local function installKick()
    local meta=FindMetaTable('Player'); local old=meta and meta.LegAttack
    if type(old)~='function' then return false end
    kickNative=old
    kickWrapper=function(p,...)
        if BZ.Debt and BZ.Debt.IsLocked(p) then return end
        local r=R.ServerLevel(p)
        if r<=0 then return old(p,...) end
        local o=p.organism
        if o.rlegamputated or (o.rleg or 0)>=1 or o.rlegdislocation then return end
        local save=o.legstrength; local _,_,_,strength=R.Stats(r); o.legstrength=(save or 1)*strength
        -- Keep the original callback, including native door reactions and checks.
        -- At high rage only, prime a genuinely hit, detachable door for a one-kick break.
        local play=p.PlayCustomAnims
        local raw=p:GetTable().PlayCustomAnims
        if r>=C.DoorKickAt and type(play)=='function' then
            p.PlayCustomAnims=function(self,anim,autoStop,speed,look,adjust,callbacks)
                local hit=callbacks and callbacks[0.33]
                if type(hit)=='function' then
                    callbacks[0.33]=function(q)
                        if R.ServerLevel(q)<C.DoorKickAt or (BZ.Debt and BZ.Debt.IsLocked(q)) or BZ.Body(q)~=q or not q:IsOnGround() then
                            if not (BZ.Debt and BZ.Debt.IsLocked(q)) then return hit(q) end
                            return
                        end
                        local duck=q:KeyDown(IN_DUCK) or q:Crouching(); local ang=q:EyeAngles()
                        ang[1]=duck and 0 or math.max(ang[1],10)
                        local start=duck and (q:GetPos()+q:OBBCenter()+q:GetUp()*(-5)) or q:EyePos()
                        local rad=Vector(5,5,5)
                        local tr=util.TraceHull({start=start,endpos=start+ang:Forward()*82,filter={hg.GetCurrentCharacter(q),q},mins=-rad,maxs=rad})
                        local e=tr.Entity
                        if IsValid(e) and hgIsDoor and hgIsDoor(e) and not e:GetNoDraw() and hook.Run('hg_CanDestroyDoor',e,q)~=false then
                            local model=e:GetModel()
                            if type(model)=='string' and model:sub(1,1)~='*' and util.IsValidProp(model) then e.HP=math.min(e.HP or 200,1) end
                        end
                        return hit(q)
                    end
                end
                return play(self,anim,autoStop,speed,look,adjust,callbacks)
            end
        end
        local ok,result=pcall(old,p,...); o.legstrength=save
        if r>=C.DoorKickAt and type(play)=='function' then p.PlayCustomAnims=raw end
        if not ok then ErrorNoHalt('[BZR RAGE kick] '..tostring(result)..'\n'); return end
        return result
    end
    meta.LegAttack=kickWrapper; return true
end
local function uninstallKick()
    local meta=FindMetaTable('Player'); if meta and meta.LegAttack==kickWrapper then meta.LegAttack=kickNative end
    kickNative,kickWrapper=nil,nil
end
local function tryRise(p,s,now)
    local o=p.organism
    if not stable(s,o) or busy(p) or p:InVehicle() or o.llegamputated or o.rlegamputated or not IsValid(p.FakeRagdoll) then
        s.riseAt=nil; return
    end
    if not s.riseAt then s.riseAt=now+(s.phase==2 and C.PeakRiseDelay or C.RiseDelay); return end
    if now<s.riseAt then return end
    -- Native animated rise (same path as manual fake toggle), not instant.
    -- Respect the native safe position, restraint, taser and velocity checks.
    s.riseAt=now+0.35
    if type(hg.FakeUp)=='function' then
        local ok,err=pcall(hg.FakeUp,p,false,false)
        if not ok then
            s.riseAt=now+1
            if not s.riseError then s.riseError=true; ErrorNoHalt('[BZR RAGE rise] '..tostring(err)..'\n') end
        end
    end
end
-- Native PlayerDeath may report the victim/world for a physiological Kill().
-- In that specific case use Z-City's own recent physics attacker attribution.
local function rewardKill(victim,_,attacker)
    local p=BZ.PlayerOfBody(attacker)
    if (not IsValid(p) or p==victim) and IsValid(victim) and victim.organism and victim.organism.alive==false then
        local body=BZ.Body(victim)
        local recent=IsValid(body) and body.GetPhysicsAttacker and body:GetPhysicsAttacker(15)
        if not IsValid(recent) and victim.GetPhysicsAttacker then recent=victim:GetPhysicsAttacker(15) end
        p=BZ.PlayerOfBody(recent)
    end
    if not IsValid(p) or p==victim or not valid(p) or busy(p) then return end
    local s=owners[p]; local now=CurTime()
    if not s or s.phase~=2 or s.level<1 or now>=s.deadline then return end
    local o=p.organism; local f=frames[o]
    if f and not f.closed and f.virtual then
        local real=math.Clamp(f.real+(o.blood-f.virtual),0,C.MaxBlood)
        if real<=C.EmptyBlood then return end
        f.real=math.min(C.MaxBlood,real+C.KillBlood)
        f.virtual=f.stable and math.max(f.real,C.PerfusionFloor) or f.real
        o.blood=f.virtual; s.blood=f.real
    else
        if o.blood<=C.EmptyBlood then return end
        o.blood=math.min(C.MaxBlood,o.blood+C.KillBlood); s.blood=o.blood
    end
    s.deadline=s.deadline+C.KillTime
    sync(p,s); p.fullsend=true
    if not f or f.closed then
        if hg.send_bareinfo then hg.send_bareinfo(o) end
        if hg.send_organism then hg.send_organism(o,p) end
    end
end
local function stop()
    if next(owners) then return end
    running=false; timer.Remove(ID)
    for _,h in ipairs({'ScalePlayerDamage','PlayerDeath','PlayerDisconnected','PlayerSpawn','Player Spawn','PreCleanupMap','PostCleanupMap','PlayerCanPickupWeapon'}) do hook.Remove(h,ID) end
    if BZ.Schultz and BZ.Schultz.Detach then BZ.Schultz.Detach() end
    BZ.Damage.Release('rage'); uninstallActions(); uninstallInputs(); R.RemoveMovement(); unbindMain(); unbindFakeUp(); uninstallModules(); uninstallKick()
    if BZ.Schultz and BZ.Schultz.Attach then BZ.Schultz.Attach() end
end
function R.Remove(p,dead)
    local s=owners[p]; if not s then return false end
    owners[p]=nil; updateDoorHook(p,{}); hints[p]=nil; hitScope[p]=nil; unwrapPlayer(p)
    if IsValid(p) then
        local o=p.organism; if o and frames[o] then restoreFrame(o,frames[o]) end
        if dead~=true and valid(p) and (s.level>0 or s.guard) then settle(p,s) end
        sync(p,{}); notify(p,false)
        if p:HasWeapon(C.Class) then p:StripWeapon(C.Class) end
    end
    stop(); return true
end
function R.Reset()
    local list={}; for p in pairs(owners) do list[#list+1]=p end
    for _,p in ipairs(list) do R.Remove(p) end; stop(); return true
end
local function start()
    if running then return true end
    -- Keep SCHULTZ outermost so either module can restore the native adapters first.
    if BZ.Schultz and BZ.Schultz.Detach then BZ.Schultz.Detach() end
    if not installModules() or not bindMain() or not bindFakeUp() or not R.InstallMovement() or not BZ.Damage.Acquire('rage',intercept) or not installKick() then stop(); return false end
    installActions(); installInputs(); running=true
    if BZ.Schultz and BZ.Schultz.Attach then BZ.Schultz.Attach() end
    hook.Add('ScalePlayerDamage',ID,function(p,g,dmg)
        if owners[p] and g~=HITGROUP_GENERIC then hints[p]={group=g,pos=dmg:GetDamagePosition(),tick=engine.TickCount()} end
    end)
    hook.Add('PlayerDeath',ID,function(p,inflictor,attacker) rewardKill(p,inflictor,attacker); R.Remove(p,true) end)
    hook.Add('PlayerDisconnected',ID,function(p) R.Remove(p,true) end)
    local function spawned(p) if not OverrideSpawn then R.Remove(p,true) end end
    hook.Add('PlayerSpawn',ID,spawned); hook.Add('Player Spawn',ID,spawned)
    hook.Add('PreCleanupMap',ID,function() R.Reset() end); hook.Add('PostCleanupMap',ID,function() R.Reset() end)
    hook.Add('PlayerCanPickupWeapon',ID,function(p,w) if IsValid(w) and w:GetClass()==C.Class and not owners[p] then return false end end)
    timer.Create(ID,0.2,0,function()
        if not bindMain() or not bindFakeUp() or not R.InstallMovement() then R.Reset(); return end
        for p,s in pairs(owners) do
            if not valid(p) then R.Remove(p,true)
            else updateHands(p,s); tryRise(p,s,CurTime()) end
        end
    end)
    return true
end
function R.IsGranted(p) return owners[p]~=nil end
function R.Apply(p)
    if not valid(p) or owners[p] or not start() then return false end
    local s=R.New(p.organism.blood,CurTime()); owners[p]=s
    -- Old versions granted an unnecessary SWEP. The O key is independent.
    if p:HasWeapon(C.Class) then p:StripWeapon(C.Class) end
    sync(p,s); notify(p,true); return true
end
function R.Sacrifice(p)
    if BZ.Erasure and BZ.Erasure.IsActive(p) then return false end
    if BZ.Evade and BZ.Evade.IsCaptured and BZ.Evade.IsCaptured(p) then return false end
    local s=owners[p]
    if not s or not valid(p) or BZ.Body(p)~=p or p:InVehicle() or busy(p) or (BZ.Debt and BZ.Debt.IsLocked(p)) then return false end
    if s.phase>=2 or (s.nextSacrifice or 0)>CurTime() then return false end
    local o=p.organism; if o.blood<=1 or critical(o) then return false end
    s.nextSacrifice=CurTime()+C.SacrificeCooldown
    -- In-game visual wound on a random available model region, no direct
    -- blood subtraction and no arterial/organ damage path.
    local regions={'L_Forearm','R_Forearm','L_Calf','R_Calf','Spine2'}
    local candidates={}
    for _,region in ipairs(regions) do
        local bone='ValveBiped.Bip01_'..region
        local missing=(region=='L_Forearm' and o.larmamputated) or (region=='R_Forearm' and o.rarmamputated)
            or (region=='L_Calf' and o.llegamputated) or (region=='R_Calf' and o.rlegamputated)
        if not missing and p:LookupBone(bone) then candidates[#candidates+1]=bone end
    end
    if #candidates==0 or type(hg.organism.AddWoundManual)~='function' or type(o.wounds)~='table' then
        s.nextSacrifice=0; return false
    end
    hg.organism.AddWoundManual(p,C.WoundStrength,vector_origin,angle_zero,candidates[math.random(#candidates)],CurTime())
    o.painadd=math.min(150,(o.painadd or 0)+12)
    if BZ.ZCity then BZ.ZCity.ExitBlood(p) end
    p:EmitSound('physics/body/body_medium_impact_soft2.wav',55,90)
    advance(p,s,CurTime()); if valid(p) and owners[p]==s then updateHands(p,s) end
    return true
end
net.Receive('bz_rage_sacrifice',function(_,p)
    local s=owners[p]; if not s or (s.nextRequest or 0)>CurTime() then return end
    s.nextRequest=CurTime()+0.15; R.Sacrifice(p)
end)
concommand.Add('bz_rage_sacrifice',function(p) if IsValid(p) then R.Sacrifice(p) end end)
concommand.Add('bz_rage_status',function(p)
    if IsValid(p) and not p:IsAdmin() then return end
    local function out(s) if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,s..'\n') else print(s) end end
    for q,s in pairs(owners) do if valid(q) then out(string.format('%s | phase=%d | rage=%.1f%% | blood=%.1f | lost=%.1f',q:Nick(),s.phase,s.level*100,q.organism.blood,s.loss)) end end
end)
