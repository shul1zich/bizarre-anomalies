local C,Z=BZ.Config,BZ.ZCity
local carriers,locks,captives,duels,aim,dirty={},{},{},{},{},{}
local ID='BZ.Hip.Active'
local active,serial=false,0
local scanID,scanGeneration=nil,0
local stopIfIdle,bindDirty,stopDirty
local function guarded(label,fn,...)
    local ok,result=pcall(fn,...)
    if not ok then ErrorNoHalt("[BZR] "..label..": "..tostring(result).."\n") end
    return ok,result
end
for _,n in ipairs({'bz_hip_state','bz_duel_round','bz_duel_check','bz_duel_score'}) do util.AddNetworkString(n) end
local function valid(p) return IsValid(p) and p:IsPlayer() and not p.BZPocket and not p.BZPocketLink and p:Alive() end
function BZ.HipBusy(p) return duels[p]~=nil or locks[p]~=nil end
local function puppetBusy(p) return BZ.Puppet and BZ.Puppet.IsBusy and BZ.Puppet.IsBusy(p) end
local function unavailable(p) return BZ.Suppressed and BZ.Suppressed(p) or puppetBusy(p) end
local function eligible(p) return valid(p) and not puppetBusy(p) and not p:InVehicle() and (BZ.Body(p)~=p or p:GetMoveType()==MOVETYPE_WALK) end
local function state(p,mode,target,token)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_hip_state'); net.WriteUInt(mode,2); net.WriteEntity(IsValid(target) and target or NULL); net.WriteUInt(token or 0,32); net.Send(p)
end
local function restoreBones(h)
    local b=h.body
    if IsValid(b) and b:GetModel()==h.model then
        for name,old in pairs(h.bones or {}) do local id=b:LookupBone(name); if id then b:ManipulateBoneScale(id,old) end end
    end
    h.body=nil; h.bones={}; h.occupied=nil
end
local function scale(p,h)
    local b=BZ.Body(p); if not IsValid(b) then return end
    local occupied=h.occupant~=nil
    if h.body==b and h.model==b:GetModel() and h.occupied==occupied then return end
    restoreBones(h); h.body=b; h.model=b:GetModel(); h.occupied=occupied
    local scales={['ValveBiped.Bip01_Pelvis']=C.PelvisScale,['ValveBiped.Bip01_L_Thigh']=C.ThighScale,['ValveBiped.Bip01_R_Thigh']=C.ThighScale}
    if occupied then scales['ValveBiped.Bip01_Spine']=C.BellyScale end
    for name,f in pairs(scales) do local id=b:LookupBone(name); if id then local v=b:GetManipulateBoneScale(id); h.bones[name]=v; b:ManipulateBoneScale(id,Vector(v.x*f.x,v.y*f.y,v.z*f.z)) end end
end
local function unlock(p) if not locks[p] then return end; locks[p]=nil; aim[p]=nil; state(p,0) end
local function clearCarrier(p)
    local h=carriers[p]; if not h then return end
    carriers[p]=nil
    if IsValid(p) then p:SetNWBool("BZ.Anomaly.hip",false); if p:Alive() then BZ.HipNotice(p,false) end end
    guarded("restore bones",restoreBones,h)
    for viewer,target in pairs(locks) do if target==p then unlock(viewer) end end
end
local function paint(p,b)
    if not IsValid(b) then return end
    local d=dirty[p]; if not d then d={}; dirty[p]=d; bindDirty() end
    for ent in pairs(d) do if not IsValid(ent) then d[ent]=nil end end
    if not d[b] then
        local original=b:GetMaterial()
        -- A newly created ragdoll may inherit the player's existing override.
        if b~=p and original==C.DirtyMaterial and d[p] then original=d[p].material end
        d[b]={material=original}
    end
    b:SetMaterial(C.DirtyMaterial)
end
local function cleanPaint(p)
    for b,s in pairs(dirty[p] or {}) do
        if IsValid(b) and b:GetMaterial()==C.DirtyMaterial then b:SetMaterial(s.material) end
    end
    dirty[p]=nil; stopDirty()
end
-- Z-CITY explicitly skips its custom renderer for material "NULL".
local function hide(s,b)
    if not IsValid(b) or s.hidden[b] then return end
    local old={material=b:GetMaterial(),noDraw=b:GetNoDraw(),renderMode=b:GetRenderMode(),notSolid=bit.band(b:GetSolidFlags(),FSOLID_NOT_SOLID)~=0,collision=b:GetCollisionGroup(),phys={}}
    s.hidden[b]=old
    b:SetMaterial('NULL'); b:SetRenderMode(RENDERMODE_NONE); b:SetNotSolid(true); b:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    if b:IsRagdoll() then for i=0,b:GetPhysicsObjectCount()-1 do local ph=b:GetPhysicsObjectNum(i); if IsValid(ph) then old.phys[i]=ph:IsMotionEnabled(); ph:EnableMotion(false) end end end
end
local function unhide(s)
    for b,old in pairs(s.hidden) do if IsValid(b) then
        guarded('restore visibility',function()
            if b:GetMaterial()=='NULL' then b:SetMaterial(old.material) end
            if b:GetRenderMode()==RENDERMODE_NONE then b:SetRenderMode(old.renderMode) end
        end)
        guarded('restore collision',function()
            b:SetNotSolid(old.notSolid); b:SetCollisionGroup(old.collision)
        end)
        for i,motion in pairs(old.phys) do guarded('restore physics',function() local ph=b:GetPhysicsObjectNum(i); if IsValid(ph) then ph:EnableMotion(motion); if motion then ph:Wake() end end end) end
    end end
end
local function safeExit(p,host,s)
    local point=IsValid(host) and BZ.Hip(host) or s.pos
    local filter={p}; for _,ent in pairs({BZ.Body(p),host,BZ.Body(host)}) do if IsValid(ent) then filter[#filter+1]=ent end end
    for _,v in ipairs({Vector(85,0,20),Vector(-85,0,20),Vector(0,85,20),Vector(0,-85,20),Vector(0,0,85)}) do
        local pos=point+v
        local tr=util.TraceHull({start=pos,endpos=pos,mins=Vector(-24,-24,-20),maxs=Vector(24,24,36),mask=MASK_PLAYERSOLID,filter=filter})
        if util.IsInWorld(pos) and not tr.Hit and not tr.StartSolid then return pos end
    end
    return s.pos
end
local function moveRag(rag,pos)
    local d=pos-rag:WorldSpaceCenter()
    local parts={}
    for i=0,rag:GetPhysicsObjectCount()-1 do local ph=rag:GetPhysicsObjectNum(i); if IsValid(ph) then parts[#parts+1]={ph,ph:GetPos()+d} end end
    for _,part in ipairs(parts) do part[1]:SetPos(part[2]); part[1]:SetVelocity(vector_origin); part[1]:Wake() end
end
local function finish(s,outcome,keepGrant)
    if not s or s.done then return end; s.done=true
    local p,host=s.p,s.host
    captives[p]=nil; duels[p]=nil; duels[host]=nil
    if keepGrant and carriers[host] then
        carriers[host].occupant=nil
        scale(host,carriers[host])
    else clearCarrier(host) end
    if outcome and valid(host) then guarded("end sound",BZ.HipSound,host,"extreme") else guarded("stop groan",BZ.StopHipGroan,host) end
    state(p,0); state(host,0)
    guarded("unhide",unhide,s)
    if IsValid(p) then
        p:SetNWBool('BZ.Hidden',false)
        guarded('release captive',function()
        if valid(p) then
            local pos=safeExit(p,host,s)
            local rag=BZ.Body(p)
            if rag==p then p:SetMoveType(s.moveType); p:SetPos(pos); p:SetLocalVelocity(vector_origin); if outcome then rag=Z.Fake(p) end end
            if IsValid(rag) and rag~=p then moveRag(rag,pos); p:SetPos(pos); if outcome and p.organism then p.organism.stun=math.max(p.organism.stun or 0,CurTime()+3) end end
            if not outcome and dirty[p] then
                paint(p,p); if IsValid(rag) and rag~=p then paint(p,rag) end
            end
            if outcome then
                paint(p,p); if IsValid(rag) and rag~=p then paint(p,rag) end
                guarded("exit blood",Z.ExitBlood,p)
                if outcome=='host' then guarded('captive amputation',Z.Amputate,p,{'lleg','rleg','larm','rarm'}) end
            end
        end
        end)
    end
    if stopIfIdle then stopIfIdle() end
    if valid(host) and outcome then
        if outcome=='captive' then
            local ok,n=guarded('host amputation',Z.Amputate,host,{'lleg','rleg'}); guarded('host pain',Z.Pain,host,p)
            if not ok or type(n)~='number' or n<2 then BZ.Notify(host,'hip.amputation') end
        end
    end
    if valid(p) and outcome then BZ.Notify(p,outcome=='captive' and 'hip.won' or 'hip.lost') end
    if not outcome then
        if valid(p) then BZ.Notify(p,'hip.cancelled') end
        if valid(host) then BZ.Notify(host,'hip.cancelled') end
    end
end
local function sendScore(s)
    for _,p in ipairs({s.p,s.host}) do if valid(p) and not p:IsBot() then
        local other=p==s.p and s.host or s.p
        local a,b=s.results[p],s.results[other]
        net.Start('bz_duel_score'); net.WriteUInt(s.token,32); net.WriteUInt(s.round,16)
        net.WriteUInt(s.wins[p] or 0,16); net.WriteUInt(s.wins[other] or 0,16)
        net.WriteUInt(s.roundWinner==p and 1 or s.roundWinner and 2 or 0,2)
        net.WriteUInt(a.hits,5); net.WriteUInt(a.points,7)
        net.WriteUInt(b.hits,5); net.WriteUInt(b.points,7)
        net.Send(p)
    end end
end
local function roundStart(s)
    s.round=s.round+1; s.results={}; s.zones={}; s.progress={}; s.speed=BZ.RoundSpeed(s.round); s.nextRound=nil
    for i=1,C.ChecksPerRound do s.zones[i]=math.random(C.ZoneMinTravel,C.ZoneMaxTravel) end
    s.roundStart=CurTime(); s.roundReal=RealTime(); s.deadline=s.roundStart+C.RoundTimeout
    for _,p in ipairs({s.p,s.host}) do if valid(p) then
        s.progress[p]={index=1,hits=0,points=0,total=0}
        if p:IsBot() then s.progress[p].nextAt=s.roundReal else
            net.Start('bz_duel_round'); net.WriteUInt(s.token,32); net.WriteUInt(s.round,16); net.WriteFloat(s.speed); net.WriteUInt(#s.zones,5)
            for _,d in ipairs(s.zones) do net.WriteUInt(d,9) end
            net.Send(p)
        end
    end end
end
local function closeRound(s)
    if s.nextRound or s.done then return end
    local a,b=s.results[s.p],s.results[s.host]
    if not a or not b then return end
    local result=BZ.DuelRoundResult(a,b)
    s.roundWinner=result==1 and s.p or result==2 and s.host or nil
    if s.roundWinner then s.wins[s.roundWinner]=s.wins[s.roundWinner]+1 end
    s.nextRound=CurTime()+C.RoundPause
    guarded('round sound',BZ.HipSound,s.host,'potnyi')
    sendScore(s)
end
local function acceptCheck(s,p,index,t)
    local prog=s.progress and s.progress[p]
    if not prog or s.done or s.nextRound or s.results[p] or index~=prog.index or not s.zones[index] then return false end
    if t~=t or t < -1 or t>10 or (t<0 and t~=-1) then return false end
    local distance=s.zones[index]; local maxTime=(distance+C.HitArc/2)/(360*s.speed)
    if t>maxTime+0.05 then return false end
    local duration=t<0 and maxTime or t
    if RealTime()-s.roundReal+0.25<prog.total+duration then return false end
    local hit,points=BZ.ScoreCheck(t,distance,s.speed)
    prog.total=prog.total+duration; prog.hits=prog.hits+hit; prog.points=prog.points+points; prog.index=index+1
    if prog.index>#s.zones then
        s.results[p]={hits=prog.hits,points=prog.points}
        if s.results[s.p] and s.results[s.host] then closeRound(s) end
    end
    return true
end
net.Receive('bz_duel_check',function(_,p)
    local s=duels[p]; if not s or s.done or s.round==0 or s.nextRound or s.results[p] or CurTime()>s.deadline or p:IsBot() then return end
    local token,round,index,t=net.ReadUInt(32),net.ReadUInt(16),net.ReadUInt(5),net.ReadFloat()
    if token~=s.token or round~=s.round then return end
    acceptCheck(s,p,index,t)
end)
local function updateBots(s)
    local now=RealTime()
    for _,p in ipairs({s.p,s.host}) do
        if s.nextRound or s.done then return end
        local prog=s.progress and s.progress[p]
        if valid(p) and p:IsBot() and prog and not s.results[p] then
            local distance=s.zones[prog.index]
            if not prog.botTime then
                local t=-1
                if math.Rand(0,1)<C.BotHitChance then
                    t=(distance+math.Rand(-C.HitArc*0.49,C.HitArc*0.49))/(360*s.speed)
                end
                prog.botTime=t; prog.nextAt=now+(t<0 and (distance+C.HitArc/2)/(360*s.speed) or t)
            elseif now>=prog.nextAt then
                if acceptCheck(s,p,prog.index,prog.botTime) then prog.botTime=nil end
            end
        end
    end
end
local function capture(p,host)
    local h=carriers[host]; if not h or h.occupant or not eligible(p) or duels[p] or not valid(host) or unavailable(host) or not Z.Ready(p) then return end
    unlock(p); serial=(serial+1)%4294967296
    local s={p=p,host=host,token=serial,pos=p:GetPos(),moveType=p:GetMoveType(),hidden={},round=0,wins={[p]=0,[host]=0},start=CurTime(),nextRound=CurTime()+C.InitialDelay}
    captives[p]=s; duels[p]=s; duels[host]=s; h.occupant=p
    for viewer,target in pairs(locks) do if target==host then unlock(viewer) end end
    local ok=guarded('capture',function()
        local rag=Z.Fake(p)
        hide(s,p); if IsValid(rag) then hide(s,rag) else p:SetMoveType(MOVETYPE_NONE) end
        p:SetNWBool('BZ.Hidden',true); p:SetLocalVelocity(vector_origin); scale(host,h)
        state(p,2,host,s.token); state(host,3,p,s.token)
        guarded("capture sound",BZ.HipSound,host,"cartoon")
    end)
    if not ok then finish(s,nil) end
end
local function visible(p,host,point,locked)
    local body=BZ.Body(p); local hb=BZ.Body(host); if not IsValid(body) or not IsValid(hb) then return false end
    local eyes=p:EyePos(); if body~=p then local b=body:LookupBone('ValveBiped.Bip01_Head1'); if b then eyes=body:GetBonePosition(b) end end
    local offset=point-eyes; if offset:LengthSqr()>C.Range*C.Range then return false end
    if not locked or body==p then
        if hb==host then local f=host:GetAngles():Forward(); f.z=0; f:Normalize(); if (eyes-point):Dot(f)>12 then return false end end
        local a=p:EyeAngles(); local depth=offset:Dot(a:Forward()); if depth<=0 then return false end
        local t=math.tan(math.rad(math.Clamp(p:GetFOV(),40,120)*0.5)); if math.abs(offset:Dot(a:Right()))>depth*t+20 or math.abs(offset:Dot(a:Up()))>depth*t*0.75+20 then return false end
    end
    local tr=util.TraceLine({start=eyes,endpos=point,mask=MASK_VISIBLE,filter={p,body,host,hb}}); return not tr.Hit
end
local function magnet(p,host)
    local rag=BZ.Body(p); if rag==p or not IsValid(rag) then return end
    local delta=BZ.Hip(host)-rag:WorldSpaceCenter(); local desired=delta:GetNormalized()*math.min(C.MagnetSpeed,delta:Length()*8)
    for i=0,rag:GetPhysicsObjectCount()-1 do local ph=rag:GetPhysicsObjectNum(i); if IsValid(ph) and ph:IsMotionEnabled() then
        local change=desired-ph:GetVelocity(); local limit=C.MagnetAcceleration*C.ScanInterval
        if change:Length()>limit then change=change:GetNormalized()*limit end
        ph:AddVelocity(change); ph:Wake()
    end end
end
local events={'StartCommand','SetupMove','EntityTakeDamage','PlayerDeath','PlayerSpawn','PlayerDisconnected','PreCleanupMap','PostCleanupMap','PlayerNoClip','CanPlayerEnterVehicle','CanControlFake','Should Fake Up','Fake'}
stopIfIdle=function()
    if next(carriers) or next(captives) or next(locks) then return end
    if scanID then timer.Remove(scanID); scanID=nil end; for _,ev in ipairs(events) do hook.Remove(ev,ID) end; active=false
end
local function cleanup(p)
    if duels[p] then finish(duels[p],nil) end
    clearCarrier(p); unlock(p); stopIfIdle()
end
local function scan()
    local now=CurTime()
    for p,h in pairs(carriers) do
        -- A detached carrier is still alive in the original world.
        if not (IsValid(p) and p:Alive() and p.BZPocketLink) then
            if not valid(p) or not guarded("update scale",scale,p,h) then cleanup(p) end
        end
    end
    for p,s in pairs(captives) do
        if not valid(p) or not valid(s.host) or not carriers[s.host] then finish(s,nil)
        elseif now-s.start>C.MaxCaptivity then finish(s,nil)
        else
            hide(s,p); local b=BZ.Body(p); if b~=p then hide(s,b) end
            -- Reassert in case Z-CITY toggles visibility; do not move captive onto host.
            for ent in pairs(s.hidden) do if IsValid(ent) then if ent:GetMaterial()~='NULL' then ent:SetMaterial('NULL') end; if ent:GetRenderMode()~=RENDERMODE_NONE then ent:SetRenderMode(RENDERMODE_NONE) end; for i in pairs(s.hidden[ent].phys) do local ph=ent:GetPhysicsObjectNum(i); if IsValid(ph) and ph:IsMotionEnabled() then ph:EnableMotion(false) end end end end
            if not s.nextRound and s.round>0 then updateBots(s) end
            if s.nextRound and now>=s.nextRound then
                -- Drawn rounds do not consume one of the three decisive rounds.
                if s.wins[p]+s.wins[s.host]>=C.Rounds then
                    finish(s,s.wins[p]>s.wins[s.host] and 'captive' or 'host')
                else roundStart(s) end
            elseif not s.nextRound and now>=s.deadline then
                if not s.results[s.p] or not s.results[s.host] then finish(s,nil) else closeRound(s) end
            end
        end
    end
    for p,host in pairs(locks) do
        local h=carriers[host]
        if not eligible(p) or not h or h.occupant or unavailable(host) or not visible(p,host,BZ.Hip(host),true) then unlock(p) end
    end
    local available=false; for host,h in pairs(carriers) do if not h.occupant and not unavailable(host) then available=true; break end end
    if available then for _,p in ipairs(player.GetAll()) do
        if eligible(p) and Z.Ready(p) and not duels[p] and not locks[p] and not carriers[p] then
            local best,dist=nil,C.Range*C.Range
            for host,h in pairs(carriers) do if host~=p and not h.occupant and not unavailable(host) then local point=BZ.Hip(host); local d=BZ.Body(p):WorldSpaceCenter():DistToSqr(point); if d<dist and visible(p,host,point,false) then best,dist=host,d end end end
            if best then locks[p]=best; state(p,1,best) end
        end
    end end
    for p,host in pairs(locks) do if BZ.Body(p):WorldSpaceCenter():DistToSqr(BZ.Hip(host))<=C.TouchDistance^2 then capture(p,host) elseif not guarded("magnet",magnet,p,host) then unlock(p) end end
    stopIfIdle()
end
local function start()
    if active then return end; active=true
    scanGeneration=scanGeneration+1; scanID=ID.."."..scanGeneration
    local generation=scanGeneration
    timer.Create(scanID,C.ScanInterval,0,function()
        if active and generation==scanGeneration then scan() end
    end)
    hook.Add('StartCommand',ID,function(p,cmd) if duels[p] then BZ.BlockCommand(cmd) elseif locks[p] then aim[p]=BZ.Drive(p,cmd,locks[p],aim[p]) end end)
    hook.Add('SetupMove',ID,function(p,mv,cmd) if duels[p] then mv:SetVelocity(vector_origin); mv:SetForwardSpeed(0); mv:SetSideSpeed(0); mv:SetUpSpeed(0) elseif locks[p] and BZ.Body(p)==p then mv:SetMaxClientSpeed(C.WalkSpeed); mv:SetMaxSpeed(C.WalkSpeed); mv:SetForwardSpeed(C.WalkSpeed); mv:SetSideSpeed(0); mv:SetMoveAngles(cmd:GetViewAngles()) end end)
    hook.Add('CanControlFake',ID,function(p) if duels[p] or locks[p] then return false end end)
    hook.Add('Should Fake Up',ID,function(p) if duels[p] or locks[p] then return false end end)
    hook.Add('EntityTakeDamage',ID,function(ent) if captives[ent] then return true end; local p=ent:IsRagdoll() and ent:GetNWEntity('ply'); if IsValid(p) and captives[p] then return true end end)
    hook.Add('PlayerNoClip',ID,function(p,desired) if desired and (duels[p] or locks[p]) then return false end end)
    hook.Add('CanPlayerEnterVehicle',ID,function(p) if duels[p] or locks[p] then return false end end)
    hook.Add('Fake',ID,function(p,rag)
        if BZ.Dimension and BZ.Dimension.actors and BZ.Dimension.actors[p] then return end
        if carriers[p] then scale(p,carriers[p]) end
        if captives[p] then hide(captives[p],rag) end
    end)
    for _,ev in ipairs({'PlayerDeath','PlayerDisconnected'}) do hook.Add(ev,ID,cleanup) end
    hook.Add('PlayerSpawn',ID,function(p) if not OverrideSpawn then cleanup(p) end end)
    hook.Add('PreCleanupMap',ID,function() BZ.ResetHip() end)
    hook.Add('PostCleanupMap',ID,function() BZ.ResetHip() end)
end
-- Event-only hooks retain the cosmetic outcome until respawn, with no polling.
local dirtyEvents={'Fake','PlayerSpawn','Fake Up','PostCleanupMap','PlayerDisconnected'}
local dirtyBound=false
stopDirty=function()
    if not dirtyBound or next(dirty) then return end
    dirtyBound=false; for _,ev in ipairs(dirtyEvents) do hook.Remove(ev,'BZ.Hip.Dirty') end
end
bindDirty=function()
    if dirtyBound then return end; dirtyBound=true
hook.Add('Fake','BZ.Hip.Dirty',function(p,rag) if dirty[p] and not captives[p] then paint(p,rag) end end)
hook.Add('PlayerSpawn','BZ.Hip.Dirty',function(p) if not OverrideSpawn then cleanPaint(p) end end)
-- Fake Up runs before the technical Spawn; reapply once after the transition.
hook.Add('Fake Up','BZ.Hip.Dirty',function(p)
    local d=dirty[p]; if not d then return end
    timer.Simple(0,function()
        if IsValid(p) and p:Alive() and dirty[p]==d and not captives[p] then paint(p,p) end
    end)
end)
hook.Add('PostCleanupMap','BZ.Hip.Dirty',function() for p in pairs(dirty) do cleanPaint(p) end end)
hook.Add('PlayerDisconnected','BZ.Hip.Dirty',cleanPaint)
end
function BZ.ApplyHip(p)
    if not eligible(p) or carriers[p] or duels[p] or not Z.Ready(p) then return false end
    unlock(p); local h={bones={}}; carriers[p]=h; p:SetNWBool("BZ.Anomaly.hip",true)
    local ok=guarded("apply scale",scale,p,h); if not ok then clearCarrier(p); return false end
    start()
    guarded('apply sound',BZ.HipSound,p,'rebiata'); BZ.HipNotice(p,true); return true
end
function BZ.SuppressHip(p)
    if not carriers[p] then return end
    if duels[p] and duels[p].host==p then finish(duels[p],nil,true) end
    for q,host in pairs(locks) do if host==p then unlock(q) end end
end
function BZ.RemoveHip(p) if not carriers[p] then return false end; cleanup(p); return true end
function BZ.ResetHip()
    BZ.ResetHipSounds()
    local pending={}; for _,s in pairs(captives) do pending[#pending+1]=s end
    for _,s in ipairs(pending) do finish(s,nil) end
    for p in pairs(carriers) do clearCarrier(p) end
    for p in pairs(locks) do unlock(p) end
    for p in pairs(dirty) do cleanPaint(p) end
    stopIfIdle()
end

