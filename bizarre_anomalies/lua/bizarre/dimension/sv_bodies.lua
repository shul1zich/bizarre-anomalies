local D=BZ.Dimension
local valid=IsValid
local function live(p)
    local o=valid(p) and p:IsPlayer() and p.organism
    return o and p:Alive() and o.owner==p and o.alive and hg.organism.list[p]==o
        and o.blood and o.blood>0 and not p:InVehicle()
end
-- A known flight/levitation state is not free admin noclip.
local function flying(p)
    local tb=THEBOYS
    if tb and p.TB and tb.NW and tb.NW.Flying and p:GetNWBool(tb.NW.Flying,false) then return true end
    return p:GetNWBool('OOSD_Levitating',false)
end
function D.Available(p,s)
    if not live(p) or p:IsBot() then return false,'not a live human on foot' end
    local m=D.members[p]
    if m and m.session~=s then return false,'already in a duel' end
    if s and s.pair[1].p==p and BZ.Suppressed(p) then return false,'owner suppressed' end
    local view=p:GetViewEntity()
    if valid(view) and view~=p and view~=p.FakeRagdoll then return false,'another camera' end
    -- OFF AXIS handles Fake and Fake Up itself. A suppressed target can
    -- still be challenged. Do not steal a body mid-transfer or inside BSP.
    if BZ.Diver.active[p] then return false,'inside geometry' end
    if BZ.HipBusy and BZ.HipBusy(p) or BZ.Puppet and BZ.Puppet.IsBusy(p) then
        return false,'another session controls the body'
    end
    if BZ.Paradox.Protected(p) then return false,'another interaction controls the body' end
    if valid(p.FakeRagdollOld) or valid(p.OldRagdoll) then return false,'getting up' end
    if valid(p.FakeRagdoll) then return true end
    local move=p:GetMoveType()
    if move==MOVETYPE_WALK or (move==MOVETYPE_NOCLIP and flying(p)) then return true end
    return false,'movement mode '..tostring(move)
end

local function sleepBody(p,r)
    -- TB.FakeWrapped vetoes hg.Fake even with HG's force parameter,
    -- including the flight landing grace and A-Train's safe interval.
    if not (THEBOYS and THEBOYS.FakeWrapped and p.TB) then return hg.Fake(p,r,true,r~=nil) end
    local old=p.TBForceFake
    p.TBForceFake=true
    local ok,err=xpcall(hg.Fake,debug.traceback,p,r,true,r~=nil)
    p.TBForceFake=old
    if not ok then error(err,0) end
end

-- Keep Z-City's own 10 Hz driver. A non-player without fakePlayer is
-- declared dead by Org Think/Main. Its supported NPC branch processes
-- lungs, blood, pain and pulse for a living owner independent of Player.
local unbindPulse
local function pulse(native,owner,o,dt)
    local result=native(owner,o,dt)
    local m=D.originals[owner]
    if m and m.real==o then
        m.lastReal=CurTime()
        m.natural=o.needotrub
        o.needotrub=true
        if not o.alive then D.End(m.session,'real_death') end
    else
        m=D.actors[owner]
        if m and m.temporary==o then
            m.lastTemp=CurTime()
            if D.debug then
                local closed=o.otrub or o.needotrub or false
                if closed~=m.eyeState then
                    m.eyeState=closed
                    D.Diagnose(m.session,'temp eyes uid='..m.uid..' closed='..tostring(closed))
                end
            end
            -- Main calls Player:Kill() after this module. End the duel
            -- before the real Player reaches the engine's death pipeline.
            if not o.alive then
                m.lost=true
                -- sv_input reads this immediately after Org Think Call and
                -- issues an indefinite soundfade on a dead Player. Leave
                -- this carrier alive only until disposal, record loss above.
                o.alive=true
                o.needotrub=true
                D.End(m.session,'temporary_death')
            end
        end
    end
    return result
end
-- HG also calls Kill directly on a broken neck and on removal of a
-- controlled rag. Guard only the exact live Player + temporary pair.
local meta,neck,breakNeck
local kills={}
local function dieOutside(r)
    local m=D.originals[r]
    if not m or m.real~=r.organism then return end
    m.real.alive=false
    D.End(m.session,'real_death')
end
local function livingBody(r) return r.organism and r.organism.alive end
local function noRecipient() end
-- The NPC branch calls Kill for superfighters and Notify on analgesic
-- overdose. Neither operation should target the human in the room.
local function bindRag(m)
    local r=m.rag
    m.ragKill=r.Kill
    r.Kill=dieOutside
    if not r.Notify then r.Notify=noRecipient end
end
local function releaseRag(m)
    local r=m.rag
    if not valid(r) then return end
    r:RemoveCallOnRemove('BZ.Pocket.Real')
    r.override=m.override
    if r.Kill==dieOutside then r.Kill=m.ragKill end
    if r.Notify==noRecipient then r.Notify=nil end
end
function D.AttachPhysiology()
    unbindPulse=BZ.Damage.Layer(hg.organism.module.pulse,pulse)
    neck=hg.BreakNeck
    if neck then
        local native=neck
        breakNeck=function(e,...)
            if not D.originals[e] then return native(e,...) end
            -- Only this HG call assumes a detached rag has Player:Alive.
            -- Do not leave Alive installed: send_info_org uses its presence
            -- to decide whether it has a player to send private data to.
            local old=e.Alive
            e.Alive=livingBody
            local ok,err=xpcall(native,debug.traceback,e,...)
            if valid(e) then e.Alive=old end
            if not ok then error(err,0) end
        end
        hg.BreakNeck=breakNeck
    end
    meta=FindMetaTable('Player')
    for _,key in ipairs({'Kill','KillSilent'}) do
        local original=meta[key]
        if original then
            local function intercept(p,...)
                local m=D.actors[p]
                if m and m.temporary and p.organism==m.temporary then
                    m.lost=true
                    D.End(m.session,'temporary_death')
                    return
                end
                return original(p,...)
            end
            kills[key]={native=original,guard=intercept}
            meta[key]=intercept
        end
    end
end
function D.DetachPhysiology()
    if unbindPulse then unbindPulse();unbindPulse=nil end
    for key,v in pairs(kills) do
        if meta[key]==v.guard then meta[key]=v.native end
        kills[key]=nil
    end
    if breakNeck and hg.BreakNeck==breakNeck then hg.BreakNeck=neck end
end

local function sync(p,r)
    p:SetNWEntity('FakeRagdoll',r or NULL)
    net.Start('Player Ragdoll')
    net.WriteEntity(p)
    net.WriteEntity(r or NULL)
    net.Broadcast()
end
local function unlinkRag(p,r)
    hg.ragdollFake[p]=nil
    p.FakeRagdoll=nil
    if valid(r) then
        r.ply=nil
        r:SetNWEntity('ply',NULL)
        if valid(r.bull) then r.bull.ply=nil end
    end
    sync(p)
end
local function walk(p)
    p:SetMoveType(MOVETYPE_WALK)
    p:SetCollisionGroup(COLLISION_GROUP_PLAYER)
    p:SetRenderMode(RENDERMODE_NORMAL)
    p:DrawWorldModel(true)
    p:DrawShadow(true)
    p:SetLocalVelocity(vector_origin)
end
local function publish(p,o)
    p.fullsend=true
    o.sendPlyTime=0
    p:SetNetVar('wounds',o.wounds or {})
    p:SetNetVar('arterialwounds',o.arterialwounds or {})
    if hg.send_bareinfo then hg.send_bareinfo(o) end
    if hg.send_organism then hg.send_organism(o,p) end
end

local lostBody
function D.Park(m)
    local p=m.p
    -- Never save the victim's costume as the real body's return look.
    if BZ.Hitman and BZ.Hitman.Reveal then BZ.Hitman.Reveal(BZ.Hitman.owners[p]) end
    D.Remember(m)
    p.BZPocketLink=true
    m.parking=true
    if not m.wasDown then sleepBody(p) end
    local r=p.FakeRagdoll
    if not valid(r) or r.organism~=m.real or not live(p) then return false end
    m.rag=r
    -- Cover the gap between entering fake and handing off the organism.
    -- HG's RemoveRag would otherwise kill a healthy parked player.
    D.originals[r]=m
    m.override=r.override
    r.override=true
    r:CallOnRemove('BZ.Pocket.Real',lostBody)
    m.allowLight=p.oldCanUseFlashlight
    m.where=r:GetPos()
    return true
end
lostBody=function(r)
    local m=D.originals[r]
    if not m then return end
    -- Disconnect the parent before Source reaps its children.
    if m.gear then
        for w in pairs(m.gear.items) do
            if valid(w) and w:GetParent()==r then w:SetParent(NULL) end
        end
    end
    hg.organism.list[r]=nil
    m.missing=true
    D.End(m.session,'original_removed')
end
-- HG modules allocate their mutable state at Org Clear. Reject an addon
-- that installs one shared wound/organ table instead of copying trauma.
function D.Separate(a,b)
    if a==b then return false end
    for k,v in pairs(a) do
        if k~='owner' and type(v)=='table' and v==b[k] then return false end
    end
    return true
end
function D.Exchange(m)
    local p,r,o=m.p,m.rag,m.real
    if not valid(r) or p.FakeRagdoll~=r or not live(p) or r.organism~=o or p.organism~=o then
        error('lost original during transfer')
    end
    m.detached=true
    m.realIndex=o.entindex
    m.natural=o.otrub
    m.lastReal=CurTime()
    D.originals[r]=m
    bindRag(m)
    -- hg.FakeUp would Spawn the player and delete this very body.
    -- Release only its controller. RemoveRag checks p.FakeRagdoll == self.
    unlinkRag(p,r)
    m.saved.Health=p:Health()
    r:SetHealth(m.saved.Health)
    r.fullsend=true
    r.PlayerClassName=m.saved.role
    o.owner,o.entindex,o.fakePlayer,o.isPly=r,r:EntIndex(),true,false
    o.otrub,o.needotrub,o.canmove,o.canmovehead=true,true,false,false
    o.holdingbreath=false
    hg.organism.list[r]=o
    r:SetNetVar('wounds',o.wounds or {})
    r:SetNetVar('arterialwounds',o.arterialwounds or {})
    if hg.send_bareinfo then hg.send_bareinfo(o) end

    -- Drop callbacks require an initialized organism. Park the equipment
    -- before Add replaces p.organism with a new, still empty table.
    D.ParkGear(m)
    m.temporary=hg.organism.Add(p)
    local t=m.temporary
    if not t or t==o or t.owner~=p or hg.organism.list[p]~=t then error('HG organism registration') end
    m.lastTemp=CurTime()
    D.actors[p]=m
    D.Hide(m)
    D.Suspend(m)
    hg.organism.Clear(t)
    if not live(p) or t.otrub or not t.stamina or not D.Separate(t,o) then
        error('HG did not create an independent healthy fighter')
    end
    D.Standard(m)
    walk(p)
    p:SetPos(m.spawn)
    p:SetEyeAngles(m.angle)
    m.session.trial.Arm(m)
    D.InspectChildren(m)
    publish(p,t)
    m.link=true
end
function D.RealDead(m)
    return m.detached and (not m.real.alive or m.real.headamputated
        or m.real.superfighter and valid(m.rag) and m.rag:Health()<=0)
end
function D.CheckBody(m,t)
    local p,r,o=m.p,m.rag,m.real
    if not valid(r) then return 'original_removed' end
    if D.RealDead(m) then return 'real_death' end
    if not m.temporary.alive or m.lost then return 'temporary_death' end
    if o.owner~=r or r.organism~=o or hg.organism.list[r]~=o or not o.fakePlayer
        or p.organism~=m.temporary or hg.organism.list[p]~=m.temporary then return 'organism_changed' end
    if t-m.lastTemp>2 or t-m.lastReal>2 then return 'physiology_stalled' end
    if not D.Inside(m.session,BZ.Body(p):WorldSpaceCenter(),2) then return 'escaped' end
    m.where=r:GetPos()
    D.CheckPowers(m)
    return m.session.trial.Check(m)
end

local function detachTemporary(m)
    local p,t=m.p,m.temporary
    if not t then return end
    -- These callbacks close over an entity index and may otherwise write
    -- the previous body's wounds/pose into the next one.
    for _,prefix in ipairs({'dmgstack','send_info_org','faking_up','WoundsSend','Blood_burst','Blood_burst_input'}) do
        timer.Remove(prefix..p:EntIndex())
    end
    for _,k in ipairs({'FakeRagdoll','FakeRagdollOld','OldRagdoll'}) do
        local r=p[k]
        if valid(r) and r~=m.rag then
            r.override=true
            if valid(r.bull) then D.Mark(m.session,r.bull) end
            D.Mark(m.session,r)
        end
        p[k]=nil
    end
    p:SetNWEntity('FakeRagdollOld',NULL)
    unlinkRag(p)
    t.alive=false
    if hg.organism.list[p]==t then hg.organism.Remove(p) end
end
local function restore(m)
    local p,r,o=m.p,m.rag,m.real
    if not m.detached then return end
    releaseRag(m)
    hg.organism.list[r]=nil
    D.originals[r]=nil
    o.owner,o.entindex,o.fakePlayer,o.isPly=p,m.realIndex or p:EntIndex(),nil,true
    o.otrub,o.needotrub=m.natural,m.natural
    o.sendPlyTime=0
    p.organism=o
    hg.organism.list[p]=o
    if valid(r) then r.organism=o end
end
local function rejoin(m,dead)
    local p,r=m.p,m.rag
    local pos=valid(r) and r:GetPos() or m.where or m.pos
    walk(p)
    p:SetPos(pos)
    p:SetEyeAngles(m.original)
    if valid(r) then
        r.ply=p
        if valid(r.bull) then r.bull.ply=p end
        -- Re-use the real rag, including its bones, welds and current position.
        D.Protect(sleepBody,p,r)
        if p.FakeRagdoll~=r then
            p.FakeRagdoll=r
            hg.ragdollFake[p]=r
            r:SetNWEntity('ply',p)
            sync(p,r)
            p:SetRenderMode(RENDERMODE_NONE)
            p:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
        end
    elseif not dead then
        -- The old rag was removed, never wake at the room's coordinate.
        local place=hg.GetUpPos and hg.GetUpPos(p,pos,50,50)
        p:SetPos(place or m.pos)
        if m.wasDown or m.real.otrub or m.real.fake or not place then D.Protect(sleepBody,p) end
    end
end
-- Last-resort rollback if an addon throws outside the individual protected
-- calls in Return. Never reissue items, run a second death or call Spawn.
function D.Rescue(m,cleanup)
    local p,r,o=m.p,m.rag,m.real
    m.link=nil
    D.actors[p]=nil
    if r then
        D.originals[r]=nil
        hg.organism.list[r]=nil
        D.Protect(releaseRag,m)
    end
    if not valid(p) then return end
    p.BZPocketLink=nil
    if not m.detached then return end
    if p.organism~=o then
        D.Protect(D.Disarm,m)
        D.Protect(detachTemporary,m)
        o.owner,o.entindex,o.fakePlayer,o.isPly=p,m.realIndex or p:EntIndex(),nil,true
        o.otrub,o.needotrub=m.natural,m.natural
        p.organism=o
        hg.organism.list[p]=o
        if valid(r) then r.organism=o end
    end
    if not p:Alive() then return end
    local dead=D.RealDead(m)
    D.Protect(p.SetPos,p,valid(r) and r:GetPos() or m.where or m.pos)
    D.Protect(D.Show,m)
    if not m.restoredPowers then D.Protect(D.RestorePowers,m,dead) end
    if not m.restoredGear then D.Protect(D.ReturnGear,m) end
    if not valid(p.FakeRagdoll) then D.Protect(rejoin,m,dead) end
    D.Protect(publish,p,o)
    if dead and p:Alive() then D.Protect(p.Kill,p) end
    if not dead and p:Alive() then D.QueueWake(m,cleanup) end
end
function D.Return(m,cleanup)
    local p,r=m.p,m.rag
    if not m.parking then return end
    m.link=nil
    local dead=D.RealDead(m)
    if not valid(p) then
        if r then hg.organism.list[r]=nil;D.originals[r]=nil end
        D.actors[p]=nil
        hg.organism.list[p]=nil
        releaseRag(m)
        m.real.alive=false
        return
    end
    if not m.detached and r then
        D.originals[r]=nil
        releaseRag(m)
        if not valid(r) and p:Alive() then
            unlinkRag(p)
            D.Protect(rejoin,m,false)
        end
    end
    if m.detached then
        D.Protect(D.Disarm,m)
        D.Protect(detachTemporary,m)
        D.actors[p]=nil
        restore(m)
        if p:Alive() then
            -- If another addon vetoes PickupWeapon, leave it beside the
            -- original rather than on the floor of the disposable room.
            p:SetPos(valid(r) and r:GetPos() or m.where or m.pos)
            D.Protect(D.Show,m)
            m.restoredPowers=D.Protect(D.RestorePowers,m,dead)
            m.restoredGear=D.Protect(D.ReturnGear,m)
            D.Protect(rejoin,m,dead)
            p.oldCanUseFlashlight=m.allowLight
            if m.allowLight and not valid(p.FakeRagdoll) then p:AllowFlashlight(true) end
            D.Protect(publish,p,m.real)
        end
    end
    if dead and p:Alive() then
        -- DoPlayerDeath now sees the original rag and organism. Never spawn
        -- a loser or manually increment frags/deaths.
        D.Protect(p.Kill,p)
    end
    p.BZPocketLink=nil
    if not dead and p:Alive() then D.QueueWake(m,cleanup) end
end
function D.QueueWake(m,cleanup)
    local p=m.p
    if cleanup and valid(p.FakeRagdoll) then
        D.BeforeCleanup(p)
    elseif not m.wasDown and not m.wasOut and valid(p.FakeRagdoll) then
        D.waking[p]={id=m.session.id,uid=m.uid,rag=p.FakeRagdoll,org=m.real,after=CurTime()+.18,untilTime=CurTime()+2.5}
    end
end
function D.BeforeCleanup(p)
    local r=p.FakeRagdoll
    if not valid(r) or not p:Alive() then return end
    local o=p.organism
    if not o.otrub and not o.needotrub and o.canmove and not o.fake then
        D.Protect(hg.FakeUp,p,false,true)
    end
    if valid(r) and p.FakeRagdoll==r then
        -- Cleanup will delete this entity. Release RemoveRag's lethal
        -- link first. HG's next Org Think re-fakes a patient still down.
        r.override=true
        local where=r:GetPos()
        unlinkRag(p,r)
        walk(p)
        if p.oldCanUseFlashlight then p:AllowFlashlight(true) end
        p:SetPos(where)
    end
end
function D.CheckWake(p,w,t)
    if not valid(p) or not p:Alive() or p.organism~=w.org or not w.org.alive
        or D.members[p] or not valid(w.rag) or p.FakeRagdoll~=w.rag or t>w.untilTime then
        if D.debug then D.Log(w,'camera uid='..w.uid..' release native, timeout='..tostring(t>w.untilTime)) end
        D.waking[p]=nil
    elseif t>=w.after and not w.org.otrub and not w.org.needotrub and w.org.canmove and t>=(p.fakecd or 0) then
        D.waking[p]=nil
        hg.FakeUp(p) -- all native medical, speed and clearance vetoes apply
        if D.debug then D.Log(w,'camera uid='..w.uid..' getup, rag='..tostring(valid(p.FakeRagdoll))) end
    end
end
