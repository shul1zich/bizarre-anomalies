-- MANDOM: local history, a single transactional rewind, and no active hooks when unassigned.
local C,S=BZ.MandomConfig,BZ.MandomState
local M={}; BZ.Mandom=M
local ID='BZ.Mandom'; local owners,tracks,epochs={},{},{}; local session
local recordStart=0; local hooks={}; local born={}; local corpseAmmo={};
local lastBody,heldInfo,throwCandidates,replacements,throwWrappers={},{},{},{},{}; local throwUse
local rejects=setmetatable({},{__mode='k'}); local outcomes=setmetatable({},{__mode='k'}); local MAX=math.ceil(C.History/C.RecordStep)+4
for _,n in ipairs({'bz_mandom_owner','bz_mandom_fx','bz_mandom_weapon','bz_mandom_camera','bz_mandom_sound','bz_mandom_fx_end','bz_mandom_request'}) do util.AddNetworkString(n) end
local audio={'bizarre_anomalies/mandom/ringo.wav','bizarre_anomalies/mandom/yokoso.wav'}
if resource then for _,path in ipairs(audio) do resource.AddFile('sound/'..path); util.PrecacheSound(path) end end
local function localSound(recipients,grant)
    net.Start('bz_mandom_sound'); net.WriteBool(grant); net.Send(recipients)
end
local function valid(e) return IsValid(e) end
function M.IsProtected(e) return session~=nil and session.protected[e]==true end
local function guard(label,f,...)
    local ok,res=pcall(f,...); if not ok then ErrorNoHalt('[BZR MANDOM] '..label..': '..tostring(res)..'\n') end; return ok,res
end
local function add(event,fn) hooks[event]=true; hook.Add(event,ID,fn) end
local function notify(p,on)
    if not valid(p) then return end
    p:SetNWBool('BZ.Anomaly.mandom',on)
    net.Start('bz_mandom_owner'); net.WriteBool(on); net.Send(p)
end
local function position(p,o)
    local b=S.Body(p); if valid(b) then o.center=b:WorldSpaceCenter() end
    return o.center
end
-- A throwable replaces a SWEP rather than just dropping it. Track actual identity
-- through the native creation/removal path, never guess from a class alone.
local function resolve(e)
    if e==nil then return nil end
    local seen={}
    for i=1,16 do
        if seen[e] then return nil end; seen[e]=true
        local link=replacements[e]; if not link then return valid(e) and e or nil end
        e=link.e
    end
end
local function trackReplacement(old,new)
    if old~=new and valid(new) then replacements[old]={e=new,t=CurTime()} end
end
local function watchThrowable(e)
    if not valid(e) then return end
    if throwWrappers[e] then throwWrappers[e].last=CurTime(); return end
    if not isfunction(e.Use) then return end
    local original=e.Use; local fn
    fn=function(ent,...)
        if not next(owners) then return original(ent,...) end
        local previous=throwUse; local ctx={e=ent,class=ent.wep}; throwUse=ctx
        local ok,result=pcall(original,ent,...); throwUse=previous
        if ok and valid(ctx.new) then trackReplacement(ent,ctx.new) end
        if not ok then error(result) end
        return result
    end
    throwWrappers[e]={old=original,fn=fn,last=CurTime()}; e.Use=fn
end
local function near(pos,centers,r)
    if not pos then return false end
    for _,v in ipairs(centers) do if pos:DistToSqr(v)<=r*r then return true end end
    return false
end
local function push(e,s,kind)
    local tr=tracks[e]
    if not tr then tr={kind=kind,frames={},head=0,count=0,first=s.t}; tracks[e]=tr end
    tr.head=tr.head%MAX+1; tr.frames[tr.head]=s; tr.count=math.min(tr.count+1,MAX); tr.last=s
end
local function frame(tr,t)
    if not tr then return end
    for i=0,tr.count-1 do
        local s=tr.frames[(tr.head-i-1)%MAX+1]
        if s and s.t<=t+0.001 then return s end
    end
end
local function targetFrame(tr,t)
    local s=frame(tr,t)
    if s and t-s.t<=0.65 then return s end
    -- Timer jitter near the very first snapshot: allow at most one sample interval.
    if tr and tr.kind=='player' then
        local first=tr.frames[(tr.head-tr.count)%MAX+1]
        if first and first.t>=t and first.t-t<=C.RecordStep+0.03 then return first end
    end
end
local function record()
    if session then return end
    local now=CurTime(); local centers={}; local bodies={}; local all=player.GetAll()
    for p,o in pairs(owners) do
        if valid(p) then local pos=position(p,o); if pos then centers[#centers+1]=pos end
            if not p:Alive() and not o.death then o.death=now; p:SetNWFloat('BZ.Mandom.Death',now) end
            local past=targetFrame(tracks[p],now-C.Seconds)
            local ready=now>=math.max(recordStart,o.given)+C.Seconds and past and past.alive and not past.blocked and not past.vehicle and past.epoch==(epochs[p] or 0)
            p:SetNWBool('BZ.Mandom.Ready',ready==true)
            if o.audioCooldown and now>=o.cooldown then
                o.audioCooldown=nil; if BZ.AudioCue then BZ.AudioCue(p,0) end
            end
        end
    end
    for _,p in ipairs(all) do
        local b=S.Body(p); if valid(b) and b~=p then bodies[b]=true; if not p:Alive() and b.inventory and not corpseAmmo[b] then corpseAmmo[b]=S.Copy(b.inventory.Ammo or {}) end end
        if valid(p.RagdollDeath) then bodies[p.RagdollDeath]=true end
        if valid(p.FakeRagdollOld) then bodies[p.FakeRagdollOld]=true end
        if valid(p.OldRagdoll) then bodies[p.OldRagdoll]=true end
    end
    local n=0
    -- Owners always get a slot, even on a crowded server.
    local ordered={}
    for p in pairs(owners) do if valid(p) then ordered[#ordered+1]=p end end
    for _,p in ipairs(all) do if not owners[p] and not p.BZPocket then ordered[#ordered+1]=p end end
    for _,p in ipairs(ordered) do
        local b=S.Body(p); local pos=valid(b) and b:WorldSpaceCenter() or lastBody[p]
        if valid(b) then lastBody[p]=pos end
        if not p.BZPocketLink and (owners[p] or (n<C.MaxPlayers and near(pos,centers,C.Radius+C.Margin))) then
            local ok,s=guard('player snapshot',S.Player,p,now,epochs[p] or 0)
            if ok and s then
                push(p,s,'player'); n=n+1
                for w,ws in pairs(s.weapons or {}) do heldInfo[w]={owner=p,class=ws.class,t=now} end
            end
        end
    end
    local candidates={}; local visited={}
    for _,center in ipairs(centers) do
        for _,e in ipairs(ents.FindInSphere(center,C.Radius+C.Margin)) do
            if not visited[e] and not bodies[e] and not e.BZPocket then
                visited[e]=true; local kind=S.Kind(e)
                if kind then candidates[#candidates+1]={e=e,kind=kind,d=e:WorldSpaceCenter():DistToSqr(center)} end
            end
        end
    end
    -- Out-of-range histories expire without further snapshots. Do not retain
    -- mobile entities indefinitely by refreshing their last-sample timestamp.
    table.sort(candidates,function(a,b)
        local ag=(a.kind=='grenade' or a.kind=='throwable') and 0 or a.kind=='rag' and 1 or 2
        local bg=(b.kind=='grenade' or b.kind=='throwable') and 0 or b.kind=='rag' and 1 or 2
        if ag~=bg then return ag<bg end; return a.d<b.d
    end)
    for i=1,math.min(#candidates,C.MaxObjects) do
        local a=candidates[i]; local ok,s=guard('object snapshot',S.Object,a.e,now,a.kind)
        if ok and s then s.spawned=born[a.e]; push(a.e,s,a.kind); if a.kind=='throwable' then watchThrowable(a.e) end end
    end
    local retained={}
    for e,tr in pairs(tracks) do
        if now-tr.last.t>C.History then tracks[e]=nil
        elseif tr.kind~='player' then retained[#retained+1]={e=e,t=tr.last.t} end
    end
    if #retained>C.MaxObjects*2 then
        table.sort(retained,function(a,b) return a.t>b.t end)
        for i=C.MaxObjects*2+1,#retained do tracks[retained[i].e]=nil end
    end
    for e,t in pairs(born) do if now-t>C.History then born[e]=nil end end
    for e,t in pairs(throwCandidates) do if not valid(e) or now-t>0.6 then throwCandidates[e]=nil end end
    for e,v in pairs(heldInfo) do if now-v.t>C.History then heldInfo[e]=nil end end
    for e,v in pairs(replacements) do if now-v.t>C.History+1 then replacements[e]=nil end end
    for e,v in pairs(throwWrappers) do
        if not valid(e) then throwWrappers[e]=nil
        elseif now-v.last>C.History+1 then if e.Use==v.fn then e.Use=v.old end; throwWrappers[e]=nil end
    end
end
local function release(a,rollback)
    local e=a.visual
    if valid(e) then
        if a.oldThink then e.Think=a.oldThink; e:NextThink(CurTime()) end
        if e:IsWeapon() and valid(e:GetOwner()) then
        elseif rollback and a.live and not a.cancelled then guard('rollback pose',S.Pose,e,a.live,false)
        elseif not rollback and a.live and not a.done and not a.cancelled then guard('release physics',S.Pose,e,a.live,false) end
    end
    local p=a.kind=='player' and a.e
    if a.org and a.org.godmode==true then a.org.godmode=a.orgGod end
    if valid(p) then
        if p:Alive() and not a.cancelled then
            if (rollback or not a.done) and valid(a.visual) and a.visual:IsRagdoll() and a.live and a.live.camPos then p:SetPos(a.live.camPos) end
            p:Freeze(a.frozen==true)
        end
        if a.god==false then p:GodDisable() end
    end
end
local function endSession(rollback)
    local q=session; if not q then return end
    session=nil; timer.Remove(ID..'.Play')
    for _,a in ipairs(q.entries) do guard('release',release,a,rollback) end
    if q.recipients and #q.recipients>0 then
        local recipients={}; for _,p in ipairs(q.recipients) do if valid(p) then recipients[#recipients+1]=p end end
        if #recipients>0 then net.Start('bz_mandom_fx_end'); net.Send(recipients) end
    end
    if not rollback then tracks={}; born={}; recordStart=CurTime() end
    for p in pairs(owners) do if valid(p) then p:SetNWBool('BZ.Mandom.Ready',false) end end
end
local function stop()
    if session then endSession(true) end
    timer.Remove(ID..'.Record'); for h in pairs(hooks) do hook.Remove(h,ID) end
    for e,v in pairs(throwWrappers) do if valid(e) and e.Use==v.fn then e.Use=v.old end end
    hooks={}; tracks={}; epochs={}; born={}; corpseAmmo={}; recordStart=0
    lastBody={}; heldInfo={}; throwCandidates={}; replacements={}; throwWrappers={}; throwUse=nil
end
local function remove(p)
    if not owners[p] then return false end
    owners[p]=nil; notify(p,false)
    if valid(p) then p:SetNWBool('BZ.Mandom.Ready',false); p:SetNWFloat('BZ.Mandom.Cooldown',0) end
    if session and session.owner==p then endSession(true) end
    if not next(owners) then stop() end
    return true
end
function M.Reset()
    local list={}; for p in pairs(owners) do list[#list+1]=p end
    for _,p in ipairs(list) do remove(p) end; stop(); return true
end
local function death(p)
    local b=S.Body(p); if valid(b) then lastBody[p]=b:WorldSpaceCenter() elseif not lastBody[p] then lastBody[p]=p:GetPos() end
    local o=owners[p]; if not o then return end
    o.death=o.death or CurTime(); local b=S.Body(p); o.center=valid(b) and b:WorldSpaceCenter() or o.center or p:GetPos()
    p:SetNWFloat('BZ.Mandom.Death',o.death)
end
local function spawned(p)
    if OverrideSpawn or (session and session.restoring and session.restoring[p]) then return end
    if session and session.players[p] then local a=session.players[p]; a.cancelled=true; session.players[p]=nil; session.protected[p]=nil end
    epochs[p]=(epochs[p] or 0)+1; tracks[p]=nil
    if owners[p] then remove(p) end
end
local function start()
    recordStart=CurTime()
    add('PlayerSpawn',spawned); add('Player Spawn',spawned)
    add('PlayerDeath',death); add('PostPlayerDeath',death)
    add('EntityRemoved',function(e)
        born[e]=nil; corpseAmmo[e]=nil
        local info=heldInfo[e]
        if info and CurTime()-info.t<=C.History then
            local found
            for obj,t in pairs(throwCandidates) do
                if valid(obj) and CurTime()-t<=0.6 and obj.wep==info.class and obj.owner==info.owner and not IsValid(obj.bombowner) then
                    if found then found=nil; break end; found=obj
                end
            end
            if found then trackReplacement(e,found); watchThrowable(found); throwCandidates[found]=nil end
        end
    end)
    add('OnEntityCreated',function(e)
        born[e]=CurTime()
        if e:GetClass()=='ent_throwable' then throwCandidates[e]=CurTime() end
        if throwUse and e:GetClass()==throwUse.class then throwUse.new=e end
    end)
    add('ItemsTransfered',function(p,r) if valid(r) and r.inventory then corpseAmmo[r]=S.Copy(r.inventory.Ammo or {}) end end)
    add('PlayerDisconnected',function(p) remove(p); tracks[p]=nil; epochs[p]=nil; lastBody[p]=nil end)
    add('PreCleanupMap',function() M.Reset() end)
    add('PlayerDeathThink',function(p) if session and session.players[p] and not session.restoring[p] then return false end end)
    add('StartCommand',function(p,cmd) if session and session.players[p] then local a=session.players[p]; cmd:ClearButtons(); cmd:ClearMovement(); if a.playEye then cmd:SetViewAngles(a.playEye) end end end)
    add('EntityTakeDamage',function(e) if session and session.protected[e] then return true end end)
    add('PlayerUse',function(p,e) if session and (session.players[p] or session.protected[e]) then return false end end)
    add('CanControlFake',function(p) if session and session.players[p] then return false end end)
    add('Should Fake Up',function(p) if session and session.players[p] and not session.restoring[p] then return false end end)
    add('PlayerCanPickupWeapon',function(p,w) if session and not session.restoring[p] and (session.players[p] or session.protected[w]) then return false end end)
    timer.Create(ID..'.Record',C.RecordStep,0,function() guard('record',record) end)
end
function M.Has(p) return owners[p]~=nil end
function M.Apply(p)
    if BZ.TimeStop and BZ.TimeStop.owners and BZ.TimeStop.owners[p] then return false end
    if not valid(p) or not p:Alive() or owners[p] or not p.organism or not hg or not hg.FakeUp then return false end
    local empty=not next(owners); owners[p]={given=CurTime(),cooldown=0,center=S.Pos(S.Body(p))}
    if empty then start() end
    p:SetNWFloat('BZ.Mandom.Cooldown',0); p:SetNWFloat('BZ.Mandom.Death',0); p:SetNWBool('BZ.Mandom.Ready',false); notify(p,true)
    if not p.IsBot or not p:IsBot() then localSound(p,true) end
    guard('first record',record); return true
end
M.Remove=remove
local function restoreReload(w,s,allowGrenade)
    if not valid(w) then return end
    local reload,last,duration,mul=S.RestoreWeapon(w,s,allowGrenade)
    if not s.hg then return end
    -- Reliable one-shot client prediction reset; no global weapon Think or per-shot messages.
    net.Start('bz_mandom_weapon'); net.WriteUInt(w:EntIndex(),16); net.WriteString(s.class); net.WriteEntity(w:GetOwner())
    net.WriteInt(w:Clip1(),16); net.WriteInt(w:Clip2(),16)
    net.WriteUInt(w.drawBullet==nil and 0 or w.drawBullet and 2 or 1,2)
    net.WriteFloat(w.Primary.Next or 0); net.WriteFloat(w.Primary.NextFire or 0); net.WriteBool(w.Primary.Automatic==true)
    net.WriteFloat(w:GetNextPrimaryFire()); net.WriteFloat(w:GetNextSecondaryFire())
    net.WriteFloat(w.GetDeploy and w:GetDeploy() or 0); net.WriteFloat(w.GetHolster and w:GetHolster() or 0)
    net.WriteBool(isnumber(reload) and reload>CurTime()); net.WriteFloat(last or 0); net.WriteFloat(duration or 0); net.WriteFloat(mul or 1)
    net.WriteFloat(w.ReloadNext or 0); net.WriteFloat(w.LastShootTime and w:LastShootTime() or 0); net.Broadcast()
end
local function clearCorpseItem(corpse,w)
    if not valid(corpse) then return end
    local inv=corpse.inventory
    if inv and inv.Weapons and inv.Weapons[w:GetClass()]==w then inv.Weapons[w:GetClass()]=nil; corpse:SetNetVar('Inventory',inv) end
end
local function detachWeapon(w,q)
    local owner,parent=w:GetOwner(),w:GetParent()
    if valid(parent) and not (parent:IsPlayer() or parent:IsRagdoll()) then return false end
    if valid(parent) then clearCorpseItem(parent,w) end
    if valid(owner) and owner:IsPlayer() then owner:DropWeapon(w); if w:GetOwner()==owner then return false end end
    -- Only remove a native body tether, not arbitrary construction constraints.
    if constraint.FindConstraint then
        local weld=constraint.FindConstraint(w,'Weld')
        if weld then
            local other=weld.Ent1==w and weld.Ent2 or weld.Ent1
            if valid(other) and (other:IsPlayer() or other:IsRagdoll()) then if valid(weld.Constraint) then weld.Constraint:Remove() else return false end end
        end
        local rope=constraint.FindConstraint(w,'Rope')
        if rope then
            local other=rope.Ent1==w and rope.Ent2 or rope.Ent1
            if valid(other) and (other:IsPlayer() or other:IsRagdoll()) then if valid(rope.Constraint) then rope.Constraint:Remove() else return false end; w.sling=nil; if other.rope_attach==w then other.rope_attach=nil end end
        end
    end
    if heldents and heldents[w:EntIndex()] and hg.SetCarryEnt2 then
        local holder=heldents[w:EntIndex()][2]; if valid(holder) then hg.SetCarryEnt2(holder,NULL) end
    end
    if w.RemoveFake then w:RemoveFake() end
    w:SetParent(NULL); w:SetOwner(NULL); w:SetNoDraw(false); w:DrawShadow(true); w:RemoveSolidFlags(FSOLID_NOT_SOLID)
    w.IsSpawned=false; w.init=false; return true
end
local function bringWeapon(p,key,s,q,corpse)
    local w=resolve(key)
    if not valid(w) then return nil end
    if w:GetClass()=='ent_throwable' and w.wep==s.class and not valid(w.bombowner) and not constraint.HasConstraints(w) then
        -- Confirmed original weapon -> thrown object. Convert back without a duplicate.
        if p:HasWeapon(s.class) then local other=p:GetWeapon(s.class); if valid(other) then p:DropWeapon(other) end end
        local made=p:Give(s.class,true)
        if not valid(made) or made:GetOwner()~=p then return nil end
        trackReplacement(w,made); w:Remove(); w=made
    end
    if not valid(w) or not w:IsWeapon() or w:GetClass()~=s.class then return nil end
    if w:GetOwner()==p then return w end
    if p:HasWeapon(s.class) then
        local other=p:GetWeapon(s.class); if valid(other) and other~=w then p:DropWeapon(other) end
        if p:HasWeapon(s.class) then return nil end
    end
    clearCorpseItem(corpse,w)
    if not detachWeapon(w,q) then return nil end
    w:SetPos(p:GetPos()); w.DontEquipInstantly=true
    local prev=p.force_pickup; p.force_pickup=true; local ok=guard('pickup weapon',p.PickupWeapon,p,w); p.force_pickup=prev
    if ok and valid(w) and w:GetOwner()==p then return w end
end
local function resurrect(p,s,corpse)
    -- Z-CITY's own technical spawn path avoids a fresh round loadout / appearance.
    local prev=OverrideSpawn; OverrideSpawn=true
    local ok,err=pcall(function()
        p:UnSpectate(); if p:Team()~=s.team then p:SetTeam(s.team) end; if hg.OverrideSpawn then hg.OverrideSpawn(p) end; p:Spawn()
    end)
    OverrideSpawn=prev; if not ok then error(err) end
    if not p:Alive() then ErrorNoHalt('[BZR MANDOM] technical Spawn did not revive '..p:Nick()..'\n'); return false end
    if hg.ragdollFake then hg.ragdollFake[p]=nil end
    if util.NetworkStringToID('Player Ragdoll')~=0 then net.Start('Player Ragdoll'); net.WriteEntity(p); net.WriteEntity(NULL); net.Broadcast() end
    p:SetNWEntity('RagdollDeath',NULL); p:SetNWEntity('FakeRagdoll',NULL); p.RagdollDeath=nil; p.FakeRagdoll=nil
    p:SetNWEntity('spect',NULL); if p.SetViewEntity then p:SetViewEntity(p) end
    p.gottarespawn=nil; p.fakecd=0; p.ragdoll_index=0; p.FakeRagdollOld=nil; p.OldRagdoll=nil; p:SetNWEntity('FakeRagdollOld',NULL); p.viewmode=3; p.chosenSpectEntity=nil; p:SetMoveType(MOVETYPE_WALK)
    p:SetRenderMode(RENDERMODE_NORMAL); p:SetNoDraw(false); p:DrawWorldModel(true); p:DrawShadow(true); p:SetCollisionGroup(COLLISION_GROUP_PLAYER)
    p:SetHull(Vector(-16,-16,0),Vector(16,16,72)); p:SetHullDuck(Vector(-16,-16,0),Vector(16,16,36))
    p:SetViewOffset(Vector(0,0,64)); p:SetViewOffsetDucked(Vector(0,0,28))
    if p:Team()~=s.team then p:SetTeam(s.team) end
    if s.appearance then p.CurAppearance=S.Copy(s.appearance) end
    if hg.organism and hg.organism.list and p.organism then hg.organism.list[p]=p.organism end
    if p.ScreenFade then p:ScreenFade(SCREENFADE and SCREENFADE.PURGE or 16,Color(0,0,0,0),0,0) end
    if not p:IsBot() then p:ConCommand('soundfade 0 0') end
    p:SetModel(s.model); p:SetSkin(s.skin); for i,v in pairs(s.groups) do p:SetBodygroup(i,v) end
    if not p:HasWeapon('weapon_hands_sh') and weapons.GetStored('weapon_hands_sh') then p:Give('weapon_hands_sh',true) end
    return true
end
local function restorePlayer(a,q)
    local p,s=a.e,a.target; if a.cancelled or not valid(p) or not s.alive or (epochs[p] or 0)~=s.epoch then return end
    q.restoring[p]=true
    local corpse=not p:Alive() and S.Body(p) or nil
    local corpseInv=valid(corpse) and corpse.inventory or nil
    local wasDead=not p:Alive()
    if wasDead and not resurrect(p,s,corpse) then q.restoring[p]=nil; return end
    if p:InVehicle() then p:ExitVehicle() end
    -- Remove a damaged fake body and rebuild when limbs have changed. This preserves native ragdoll setup.
    local b=BZ.Body(p); local rebuild=false
    if valid(b) and b~=p then
        for _,k in ipairs({'llegamputated','rlegamputated','larmamputated','rarmamputated','headamputated'}) do
            if p.organism[k]~=s.org[k] then rebuild=true end
        end
        if not s.rag or rebuild then
            -- Native FakeUp may perform a technical Spawn. Never continue as if
            -- standing when the native transition failed.
            local ok=guard('native fake up',hg.FakeUp,p,true,true)
            if not ok or BZ.Body(p)~=p then q.restoring[p]=nil; return end
        end
    end
    S.RestoreOrg(p,s); if wasDead then p:Freeze(false); a.frozen=false end; p:SetHealth(math.max(1,s.hp)); p:SetArmor(s.armor)
    p:SetPos(s.pos); p:SetEyeAngles(s.eye)
    if s.rag then
        b=BZ.Body(p); if b==p then guard('native fake',hg.Fake,p,nil,true,true); b=BZ.Body(p) end
        if valid(b) and b~=p then S.Pose(b,s,false); b.organism=p.organism; if s.camPos then p:SetPos(s.camPos) end end
    else
        p:SetHull(s.hullMin,s.hullMax); p:SetHullDuck(s.duckMin,s.duckMax); p:SetViewOffset(s.view); p:SetViewOffsetDucked(s.duckView)
        p:SetVelocity(s.vel-p:GetVelocity())
    end
    if BZ.Axis then BZ.Axis.Rewind(p,s) end
    -- Ammo restoration is conservative for looted corpses / boundary transfers.
    local safeAmmo=not a.external
    if corpseInv and corpseInv.Ammo then
        for id,v in pairs(corpseAmmo[corpse] or {}) do if (corpseInv.Ammo[id] or 0)<v then safeAmmo=false end end
    elseif valid(corpse) then safeAmmo=false end
    local wanted={}
    for key in pairs(s.weapons) do local w=resolve(key); if valid(w) then wanted[w]=true end end
    for _,w in ipairs(p:GetWeapons()) do
        if not wanted[w] and w:GetClass()~='weapon_hands_sh' and not string.StartWith(w:GetClass(),'weapon_bz_') then
            -- Newly acquired items are dropped, not destroyed. Ability SWEPs stay independent.
            p:DropWeapon(w)
        end
    end
    local restored={}
    for key,ws in pairs(s.weapons) do
        local w=bringWeapon(p,key,ws,q,corpse)
        if valid(w) then
            local refund=not ws.grenade or (not a.grenadeUnsafe and (a.thrown[ws.grenade] or 0)>=math.max(0,(ws.fields.count or 0)-(w.count or 0)))
            restored[w]={s=ws,refund=refund}
        elseif ws.grenade and not valid(resolve(key)) and not a.grenadeUnsafe and (a.thrown[ws.grenade] or 0)>=(ws.fields.count or 1) and not p:HasWeapon(ws.class) and weapons.GetStored(ws.class) then
            local recovered=p:Give(ws.class,true); if valid(recovered) then trackReplacement(key,recovered); restored[recovered]={s=ws,refund=true} end
        elseif valid(resolve(key)) then safeAmmo=false end
    end
    if safeAmmo then
        for id in pairs(p:GetAmmo()) do if not s.ammo[id] then p:SetAmmo(0,id) end end
        for id,v in pairs(s.ammo or {}) do if game.GetAmmoName(id)~='Grenade' then p:SetAmmo(v,id) end end
    elseif corpseInv and corpseInv.Ammo then
        for id,v in pairs(corpseInv.Ammo) do if game.GetAmmoName(id)~='Grenade' then p:SetAmmo(math.min(v,s.ammo[id] or 0),id) end end
    end
    -- Recover only armor still present on the same body, not armor looted by outsiders.
    if valid(corpse) then p.armors=S.Copy(corpse.armors or corpse:GetNetVar('Armor',{})); corpse.armors={}; corpse:SetNetVar('Armor',{}) end
    p.armors_health=p.armors_health or {}
    for k,v in pairs(p.armors or {}) do if s.armors and s.armors[k]==v and s.armorsHealth then p.armors_health[k]=s.armorsHealth[k] end end
    if p.SyncArmor then p:SyncArmor() end
    if hg.RenewInv then hg.RenewInv(p) end
    local active=resolve(s.active)
    if valid(active) and active:GetOwner()==p then p:SelectWeapon(active:GetClass()); if p.SetActiveWeapon then p:SetActiveWeapon(active) end end
    -- Selection/deploy can overwrite native fields; synchronize only after selection.
    for w,v in pairs(restored) do if valid(w) and w:GetOwner()==p then restoreReload(w,v.s,v.refund) end end
    if valid(corpse) then
        -- Unclaimed items remain in the world; never delete someone else's loot with the corpse.
        for _,w in pairs(corpseInv and corpseInv.Weapons or {}) do
            if valid(w) and w:GetParent()==corpse then w:SetParent(NULL); w:SetPos(corpse:GetPos()); w:SetNoDraw(false); w:DrawShadow(true); w:RemoveSolidFlags(FSOLID_NOT_SOLID) end
        end
        corpse.override=true; corpse:Remove()
    end
    local o=owners[p]; if o then o.death=nil; p:SetNWFloat('BZ.Mandom.Death',0) end
    a.done=true; q.restoring[p]=nil
end
local function complete(q)
    if session~=q then return end
    -- Resolve ground weapons before returning held weapons. Never recreate arbitrary SWEPs.
    for w in pairs(q.groundTargets) do if valid(w) and (valid(w:GetOwner()) or valid(w:GetParent())) then guard('return ground weapon',detachWeapon,w,q) end end
    -- Discard newly spawned local grenades before refunding any safely identifiable throw.
    for _,a in ipairs(q.entries) do
        if (a.kind=='grenade' or a.kind=='prop') and not a.target and valid(a.e) and a.new then a.e:Remove(); a.done=true end
    end
    local restoredCount,revived,failed=0,0,0
    for _,a in ipairs(q.entries) do
        if a.kind=='player' then
            local dead=valid(a.e) and not a.e:Alive()
            local ok=guard('restore player',restorePlayer,a,q); q.restoring[a.e]=nil
            if not ok or not a.done then failed=failed+1; ErrorNoHalt('[BZR MANDOM] incomplete player restore: '..tostring(a.e)..'\n') else restoredCount=restoredCount+1; if dead and a.e:Alive() then revived=revived+1 end end
        end
    end
    for _,a in ipairs(q.entries) do
        if a.kind=='corpse' and a.target then
            if valid(a.visual) then guard('corpse pose',S.Pose,a.visual,a.target,false); a.done=true end
        elseif a.kind~='player' and a.target then
            if a.kind=='throwable' and not valid(a.e) and valid(resolve(a.e)) then
                -- If a throwable existed at the target time and was picked up, convert its
                -- exact replacement back to the world object, not a second copy.
                local actual=resolve(a.e)
                if actual:IsWeapon() and not q.weaponTargets[actual] and not a.target.constrained and not a.target.special then
                    local made=S.Recreate(a.target); if valid(made) then if detachWeapon(actual,q) then trackReplacement(a.e,made); actual:Remove(); watchThrowable(made); a.done=true else made:Remove() end end
                end
            elseif a.kind=='weapon' and valid(resolve(a.e)) and resolve(a.e):IsWeapon() and not valid(resolve(a.e):GetOwner()) then
                local w=resolve(a.e); guard('restore ground weapon',S.Pose,w,a.target,false); guard('sync ground weapon',restoreReload,w,a.target.weapon,false); a.done=true
            elseif valid(a.e) and S.Kind(a.e)==a.kind then
                guard('restore object',S.RestoreObject,a.e,a.target); a.done=true
            elseif not valid(a.e) and a.kind~='throwable' then guard('recreate object',S.Recreate,a.target); a.done=true end
        end
    end
    outcomes[q.owner]=string.format('restored=%d revived=%d failed=%d',restoredCount,revived,failed)
    endSession(false)
end
local function play(q)
    if session~=q then return end
    local f=math.Clamp((CurTime()-q.start)/C.Duration,0,1)
    if f>=1 then complete(q); return end
    local t=q.now-C.Seconds*f
    for _,a in ipairs(q.entries) do
        local s=frame(a.track,t)
        if not a.cancelled and valid(a.visual) and s then
            -- A standing snapshot cannot drive ragdoll physics; move the whole rag by its delta.
            if a.visual:IsRagdoll() and not s.phys then
                -- GetPos can lag behind a manually positioned frozen ragdoll.
                -- Use the actual root physics position to avoid accumulating offsets.
                local root=a.visual:GetPhysicsObjectNum(0)
                local offset=a.rootOffset or (valid(root) and root:GetPos()-a.visual:GetPos() or Vector(0,0,0)); a.rootOffset=offset
                local delta=s.pos+offset-(valid(root) and root:GetPos() or a.visual:GetPos())
                for i=0,math.min(a.visual:GetPhysicsObjectCount(),C.MaxPhysics)-1 do local b=a.visual:GetPhysicsObjectNum(i); if valid(b) then b:SetPos(b:GetPos()+delta) end end
            else guard('play pose',S.Pose,a.visual,s,true) end
            if a.kind=='player' and valid(a.e) and a.e:Alive() then
                a.playEye=s.eye
                -- Z-CITY's CanControlFake early return skips its own hidden-player movement.
                if a.visual:IsRagdoll() and s.camPos then a.e:SetPos(s.camPos); a.e:SetEyeAngles(s.eye) end
            end
        end
    end
end
-- Only serialize animation keys at activation, inside the existing FX packet.
-- No additional timer or stream. Keep each viewer's own track first.
local function echoKeys(a,now)
    if a.echoKeys then return a.echoKeys end
    local out={}
    a.echoKeys=out
    local model=a.e:GetModel()
    local origin
    local function add(s)
        if not s or not s.t or s.t<now-C.Seconds-0.13 or s.t>now then return end
        local ms=math.floor((now-s.t)*1000+0.5)
        if #out>0 and ms<=out[#out].ms then return end
        local ok=s.alive and not s.rag and not s.blocked and not s.vehicle and s.pose
            and s.epoch==a.target.epoch and s.model==model
        if ok then
            origin=origin or s.pos
            if not a.moving and origin:DistToSqr(s.pos)>9 then a.moving=true end
        else
            origin=nil
        end
        out[#out+1]={ms=ms,s=ok and s or nil}
    end
    add(a.live)
    local tr=a.track
    for i=0,tr.count-1 do
        add(tr.frames[(tr.head-i-1)%MAX+1])
        if #out>=80 then break end
    end
    return out
end
local function sendRewind(q,viewer)
    local candidates={}
    local origin=viewer:GetPos()
    for e,a in pairs(q.players) do
        if valid(e) and (viewer==e or (a.visual==e and viewer:TestPVS(e))) then
            candidates[#candidates+1]={entry=a,d=viewer==e and -1 or origin:DistToSqr(e:GetPos())}
        end
    end
    table.sort(candidates,function(a,b) return a.d<b.d end)
    net.Start('bz_mandom_fx')
    net.WriteVector(q.center); net.WriteFloat(C.Duration)
    local count=math.min(#q.entries,255)
    net.WriteUInt(count,8)
    for i=1,count do net.WriteEntity(valid(q.entries[i].visual) and q.entries[i].visual or NULL) end
    -- Do not use the limited slots or bandwidth on stationary bystanders.
    local tracksToSend={}
    for _,candidate in ipairs(candidates) do
        local a=candidate.entry
        echoKeys(a,q.now)
        if a.moving then tracksToSend[#tracksToSend+1]=a end
        if #tracksToSend==4 then break end
    end
    net.WriteUInt(#tracksToSend,3)
    for _,a in ipairs(tracksToSend) do
        local keys=a.echoKeys
        net.WriteEntity(a.e); net.WriteUInt(#keys,7)
        for _,k in ipairs(keys) do
            local s=k.s
            net.WriteUInt(k.ms,13); net.WriteBool(s~=nil)
            if s then
                net.WriteVector(s.pos); net.WriteAngle(s.ang)
                net.WriteUInt(s.pose.seq,16); net.WriteUInt(s.pose.cycle,8)
                for j=1,#C.EchoParams do net.WriteUInt(s.pose[j],8) end
            end
        end
    end
    net.Send(viewer)
end
function M.Suppress(p)
    if session and session.owner==p then endSession(true) end
end
function M.TemporalBusy() return session~=nil end
local function activate(p)
    if p.BZPocketLink then return false,'pocket dimension' end
    if BZ.TimeStop and BZ.TimeStop.Busy() then return false end
    if BZ.Suppressed and BZ.Suppressed(p) then return false end
    if BZ.Evade and BZ.Evade.IsCaptured and BZ.Evade.IsCaptured(p) then return false,'stylish evade capture' end
    local o=owners[p]; if not o then return false,'not owner' end
    if session then return false,'rewind in progress' end
    local now=CurTime()
    if now<o.cooldown then return false,'cooldown' end
    if now<math.max(o.given,recordStart)+C.Seconds then return false,'history' end
    -- Reject a console bind + raw request on the same tick, never the first
    -- valid press just after the history or cooldown boundary.
    if o.lastAttempt==now then return false,'duplicate' end
    o.lastAttempt=now
    local center=position(p,o); local cutoff=now-C.Seconds; local own=targetFrame(tracks[p],cutoff)
    if not center or not own or not own.alive then return false,'no living history' end
    if (BZ.Diver and BZ.Diver.active[p]) or own.blocked or own.vehicle or (epochs[p] or 0)~=own.epoch then return false,'body/epoch' end
    local q={owner=p,center=center,now=now,start=now,entries={},players={},protected={},restoring={},weaponTargets={},groundTargets={}}
    for e,tr in pairs(tracks) do
        local target=targetFrame(tr,cutoff); local live=tr.last; local kind=tr.kind
        local b
        if valid(e) then if kind=='player' then b=S.Body(e) else b=e end end
        local pos=valid(b) and b:WorldSpaceCenter() or (kind=='player' and lastBody[e]) or live.center
        -- A living entity outside the recording area must not be selected by a stale pose.
        if valid(e) and kind=='player' and (e.BZPocketLink or (not valid(b) and e:Alive()) or (BZ.Diver and BZ.Diver.active[e])) then pos=nil end
        if (e==p or near(pos,{center},C.Radius)) then
            if kind=='player' then
                if valid(e) and not e:Alive() and target and not target.alive and target.epoch==(epochs[e] or 0) and valid(b) and b==target.body then
                    q.entries[#q.entries+1]={e=e,kind='corpse',target=target,track=tr,visual=b,live=live}
                elseif valid(e) and target and target.alive and target.epoch==(epochs[e] or 0) and not target.vehicle and not target.blocked
                    and (not e:Alive() or (not e:InVehicle() and e:GetMaterial()~='NULL' and (not valid(b) or b:GetMaterial()~='NULL'))) then
                    local hull=target.rag and {StartSolid=false,AllSolid=false} or util.TraceHull({start=target.pos+Vector(0,0,2),endpos=target.pos+Vector(0,0,2),mins=Vector(-15,-15,0),maxs=Vector(15,15,math.min(70,target.ducking and target.duckMax and target.duckMax.z or target.hullMax and target.hullMax.z or 70)),mask=MASK_PLAYERSOLID_BRUSHONLY})
                    local a={e=e,kind=kind,target=target,track=tr,visual=b,live=live,frozen=e:IsFrozen(),god=e:HasGodMode(),thrown={}}
                    if not hull.StartSolid and not hull.AllSolid then
                    q.entries[#q.entries+1]=a; q.players[e]=a
                    for w in pairs(target.weapons) do local actual=resolve(w); if valid(actual) then q.weaponTargets[actual]=e end end
                    end
                end
            elseif kind~='weapon' or valid(resolve(e)) then
                local held=kind=='weapon' and valid(e) and valid(e:GetOwner())
                if (target and (not valid(e) or S.Kind(e)==kind or held) and not target.trap and not target.constrained)
                    or (kind=='grenade' and not target and (live.created or tr.first)>cutoff and not live.trap)
                    or (kind=='prop' and not target and live.spawned and live.spawned>cutoff and not live.map and not live.constrained) then
                    if held then b=nil end
                    q.entries[#q.entries+1]={e=e,kind=kind,target=target,track=tr,visual=b,live=live,new=not target,held=held}
                end
            end
        end
    end
    if not q.players[p] then return false,'unsafe destination' end
    -- A dropped weapon is only rewound from a holder inside the selected group.
    for i=#q.entries,1,-1 do local a=q.entries[i]
        local actual=resolve(a.e)
        if (a.kind=='weapon' or a.kind=='throwable') and valid(actual) and q.weaponTargets[actual] then table.remove(q.entries,i)
        elseif a.kind=='weapon' and a.target and valid(actual) and actual:IsWeapon() then q.groundTargets[actual]=true end
    end
    -- Never return spent grenades if their live projectile crossed the boundary or history is incomplete.
    for e,tr in pairs(tracks) do
        if tr.kind=='grenade' and (tr.last.created or tr.first)>cutoff then
            local g=tr.last; local owner=valid(g.owner2) and g.owner2 or g.owner; if valid(owner) and owner:IsRagdoll() then owner=owner:GetNWEntity('ply') end
            if q.players[owner] then
                local a=q.players[owner]
                if not near(valid(e) and e:WorldSpaceCenter() or g.center,{center},C.Radius) or g.trap then a.grenadeUnsafe=true
                else a.thrown[g.class]=(a.thrown[g.class] or 0)+1 end
            end
        end
    end
    for _,a in pairs(q.players) do
        for w,ws in pairs(a.target.weapons) do
            local actual=resolve(w); if valid(actual) and valid(actual:GetOwner()) and actual:GetOwner()~=a.e and not q.players[actual:GetOwner()] then a.external=true end
            if ws.grenade and valid(w) and (w.InThrowing or w.ReadyToThrow) then a.grenadeUnsafe=true end
            if ws.grenade and valid(w) and valid(w:GetOwner()) and w:GetOwner()~=a.e and not q.players[w:GetOwner()] then a.grenadeUnsafe=true end
        end
    end
    -- Release possession before installing rewind camera/control hooks.
    if BZ.Puppet and BZ.Puppet.CancelPlayer then
        for e in pairs(q.players) do BZ.Puppet.CancelPlayer(e,'mind.rewind',true) end
    end
    session=q; for w in pairs(q.weaponTargets) do q.protected[w]=true end; o.cooldown=now+C.Cooldown; o.audioCooldown=true; p:SetNWFloat('BZ.Mandom.Cooldown',o.cooldown)
    local ok=guard('begin rewind',function()
        for _,a in ipairs(q.entries) do
            if a.kind=='player' then
                if a.e:Alive() then a.e:Freeze(true) end; a.e:GodEnable(); q.protected[a.e]=true
                if a.e.organism then a.org=a.e.organism; a.orgGod=a.org.godmode; a.org.godmode=true end
            end
            if valid(a.visual) then
                -- Record exact activation pose for cancellation, not the last timer sample.
                if a.kind=='player' or a.kind=='corpse' then local fresh=S.Player(a.e,now,epochs[a.e] or 0); if fresh then a.live=fresh end
                else a.live=S.Object(a.visual,now,a.kind) end
                q.protected[a.visual]=true
                if a.visual:IsRagdoll() and a.live.phys and a.live.phys[0] then a.rootOffset=a.live.phys[0].pos-a.live.pos end
                if a.kind=='grenade' then a.oldThink=a.visual.Think; a.visual.Think=function(ent) ent:NextThink(CurTime()+0.1); return true end end
                S.Pose(a.visual,a.live,true)
            end
        end
        local affected={}; for _,v in ipairs(player.GetHumans()) do if q.players[v] then affected[#affected+1]=v end end
        if #affected>0 then localSound(affected,false) end
        local recipients={}; for _,v in ipairs(player.GetHumans()) do if q.players[v] or near(v:GetPos(),{center},C.Radius+400) then recipients[#recipients+1]=v end end
        q.recipients=recipients
        for _,viewer in ipairs(recipients) do sendRewind(q,viewer) end
        for _,v in ipairs(player.GetHumans()) do
            local a=q.players[v]
            if a then
                local path={}; local n=36
                for i=0,n-1 do
                    local s=i==0 and a.live or frame(a.track,q.now-C.Seconds*i/(n-1)) or a.target
                    if not s.camPos then s=a.target end
                    path[#path+1]=s
                end
                net.Start('bz_mandom_camera'); net.WriteFloat(C.Duration); net.WriteUInt(#path,8)
                for _,s in ipairs(path) do net.WriteVector(s.camPos); net.WriteAngle(s.camAng) end
                net.Send(v)
            end
        end
        timer.Create(ID..'.Play',0.05,0,function() local done=guard('play',play,q); if not done then endSession(true) end end)
    end)
    if not ok then endSession(true); return false end
    return true
end
M.Activate=activate
local function requestActivation(p)
    if not valid(p) or not owners[p] then return end
    if BZ.Erasure and BZ.Erasure.IsActive(p) then rejects[p]='time erasure'; return end
    local ok,result,reason=pcall(activate,p)
    if not ok then ErrorNoHalt('[BZR MANDOM] activate: '..tostring(result)..'\n'); rejects[p]='runtime error'
    elseif not result and reason~='duplicate' then rejects[p]=reason or 'busy'
    elseif result then rejects[p]=nil end
end
-- Both the console bind and raw-key network request use the same server gate.
concommand.Add('bz_mandom',requestActivation)
net.Receive('bz_mandom_request',function(_,p) requestActivation(p) end)
concommand.Add('bz_mandom_status',function(p)
    if not valid(p) or not owners[p] then return end
    local n=0; for _ in pairs(tracks) do n=n+1 end
    p:PrintMessage(HUD_PRINTCONSOLE,string.format('[MANDOM] history %.1fs | tracks %d | cooldown %.1fs | dead %s\n',CurTime()-recordStart,n,math.max(0,owners[p].cooldown-CurTime()),tostring(not p:Alive())))
    local past=targetFrame(tracks[p],CurTime()-C.Seconds); p:PrintMessage(HUD_PRINTCONSOLE,'[MANDOM] past='..tostring(past and past.alive)..' | last rejection='..tostring(rejects[p] or 'none')..' | '..tostring(outcomes[p] or 'no rewind yet')..'\n')
    local center=position(p,owners[p]); for v,tr in pairs(tracks) do if tr.kind=='player' and valid(v) and not v:Alive() then local b=S.Body(v); local pos=valid(b) and b:WorldSpaceCenter() or lastBody[v] or tr.last.center; if near(pos,{center},C.Radius) then local old=targetFrame(tr,CurTime()-C.Seconds); p:PrintMessage(HUD_PRINTCONSOLE,string.format('  dead %s | past alive=%s epoch=%s/%s body=%s\n',v:Nick(),tostring(old and old.alive),tostring(old and old.epoch),tostring(epochs[v] or 0),tostring(valid(b)))) end end end
end)
