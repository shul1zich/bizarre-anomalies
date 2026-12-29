local D=BZ.Dimension
local valid=IsValid
local function live(p)
    local o=valid(p) and p:IsPlayer() and p.organism
    return o and p:Alive() and o.owner==p and o.alive and hg.organism.list[p]==o
        and o.blood and o.blood>0 and not p:InVehicle()
end
function D.Available(p,s)
    if not live(p) or p:IsBot() or p:GetViewEntity()~=p then return false end
    local m=D.members[p]
    if m and m.session~=s then return false end
    if BZ.Axis.Active(p) or BZ.Diver.active[p] or BZ.Paradox.Protected(p) or BZ.Suppressed(p)
        or valid(p.FakeRagdollOld) or valid(p.OldRagdoll) then return false end
    return valid(p.FakeRagdoll) or p:GetMoveType()==MOVETYPE_WALK
end

-- Org Think resets needotrub every iteration. Extend the decision AFTER
-- lungs/blood/pain, BEFORE the native wake edge. PUPPET owns a different
-- module (pulse). Nothing snapshots, drains or replaces a human organism.
local installed
function D.AttachPhysiology()
    local t=hg.organism.module.metabolism
    local original=t[2]
    local function step(owner,o,dt)
        local result=original(owner,o,dt)
        local m=D.members[owner]
        if m and m.link and m.real==o and o.alive then
            o.needotrub=true
            m.lastOrg=CurTime()
        elseif D.actors[owner] and D.actors[owner].temporary==o then
            D.actors[owner].lastTemp=CurTime()
        end
        return result
    end
    installed={t=t,step=step,original=original}
    t[2]=step
end
function D.DetachPhysiology()
    if installed and installed.t[2]==installed.step then installed.t[2]=installed.original end
    installed=nil
end

-- GM:PlayerSpawn normally calls KillSilent on the first Z-City spawn.
-- Never touch a human's join or any other test bot.
function D.ClaimBot(b)
    local m=D.creating
    if not m or not valid(b) or not b:IsBot() or b:Nick()~=m.name then return end
    if m.bot and m.bot~=b then return end
    m.bot=b
    b.initialspawn=nil
    D.actors[b]=m
    D.Mark(m.session,b)
end
local function refuse(m,why,key)
    D.Log(m.session,'user '..m.uid..' '..why,true)
    return false,key or 'pd.actor'
end
function D.MakeBot(m,index)
    local s=m.session
    m.name=('BZ room %d.%d'):format(s.id,index)
    D.creating=m
    local ok,b=pcall(player.CreateNextBot,m.name)
    D.creating=nil
    if not ok then error(b) end
    if not valid(b) or not b:IsBot() then return refuse(m,'player.CreateNextBot returned '..tostring(b)) end
    if m.bot and m.bot~=b then return refuse(m,'unexpected bot after PlayerSpawn') end
    m.bot=b
    D.actors[b]=m
    D.Mark(s,b)
    if not b:Alive() then
        b.initialspawn=nil
        b:Spawn()
    end
    if not b:Alive() then return refuse(m,'bot not alive after Spawn') end
    b:UnSpectate()
    b:SetTeam(TEAM_SPECTATOR)
    b:SetMoveType(MOVETYPE_WALK)
    b:SetPos(m.spawn)
    b:SetEyeAngles(m.angle)
    b:SetLocalVelocity(vector_origin)
    return true
end

-- Run after player_spawn / native loadout. Never give these entities or
-- references to the original owner. Bots may already have sandbox gear.
function D.PrepareBot(m)
    local b=m.bot
    if not valid(b) or not b:IsBot() or not b:Alive() or valid(b.FakeRagdoll) then
        return refuse(m,'invalid, dead or ragdolled bot during loadout')
    end
    if not b.organism or b.organism.owner~=b or hg.organism.list[b]~=b.organism then
        return refuse(m,'Z-City did not register a separate bot organism')
    end
    if b.PlayerClassName and b.PlayerClassName~='none' then b:SetPlayerClass() end
    b:GodDisable()
    b:Freeze(false)
    -- PlayerLoadout may already have supplied native hands. Reuse that
    -- instance so Give never races a SWEP marked for deferred removal.
    for _,w in ipairs(b:GetWeapons()) do
        if w:GetClass()~=D.hands then b:StripWeapon(w:GetClass()) end
    end
    b:RemoveAllAmmo()
    hg.CreateInv(b)
    b.armors,b.armors_health={},{}
    b:SyncArmor()
    b:SetArmor(0)
    b:SetNetVar('zc_equipment',{})
    b:SetMaxHealth(100)
    b.organism.godmode=nil
    hg.organism.Clear(b.organism)
    m.temporary=b.organism
    m.lastTemp=CurTime()
    if not live(b) or b.organism.otrub or not b.organism.stamina then
        return refuse(m,'inactive organism after hg.organism.Clear')
    end
    b:SetCollisionGroup(COLLISION_GROUP_PLAYER)
    b:SetMoveType(MOVETYPE_WALK)
    b:SetPos(m.spawn)
    b:SetEyeAngles(m.angle)
    b:SetLocalVelocity(vector_origin)
    local hands=b:GetWeapon(D.hands)
    if not valid(hands) then hands=b:Give(D.hands,true) end
    if not valid(hands) or hands:GetOwner()~=b then return refuse(m,'could not equip '..D.hands) end
    b:SelectWeapon(D.hands)
    m.hands=hands
    D.Mark(m.session,hands)
    return true
end
function D.Confirm(m)
    local b=m.bot
    if not D.Available(m.p,m.session) or m.p.organism~=m.real then return false,'pd.busy' end
    if not live(b) or b.organism~=m.temporary then return refuse(m,'bot lost its organism') end
    if valid(b.FakeRagdoll) or b:HasGodMode() then return refuse(m,'bot ragdolled or invulnerable') end
    if not valid(m.hands) or b:GetActiveWeapon()~=m.hands or #b:GetWeapons()~=1 then
        return refuse(m,'unexpected loadout, active '..tostring(b:GetActiveWeapon()))
    end
    if b:Armor()>0 or next(b.armors) then return refuse(m,'bot received armour after loadout') end
    if b:GetPos():DistToSqr(m.spawn)>10^2 then
        return refuse(m,'bot moved from '..tostring(m.spawn)..' to '..tostring(b:GetPos()))
    end
    if not D.SafeSpawn(m.session,m.spawn,b) then return false,'pd.spawn' end
    return true
end
function D.Link(m)
    local p=m.p
    m.wasDown=valid(p.FakeRagdoll)
    m.wasOut=m.real.otrub
    m.original=p:EyeAngles()
    if not m.wasDown then hg.Fake(p,nil,true) end
    local r=p.FakeRagdoll
    if not valid(r) or r.organism~=m.real or not live(p) then
        return refuse(m,'hg.Fake did not preserve the original organism','pd.rag')
    end
    m.rag=r
    m.link=true
    p.BZPocketLink=true
    m.lastOrg=CurTime()
    -- Do not issue HG_OnOtrub / PlayerDropWeapon a second time. HG will
    -- keep simulating and sending this exact table on its normal schedule.
    m.real.otrub=true
    m.real.canmove=false
    m.real.canmovehead=false
    p.fullsend=true
    m.real.sendPlyTime=0
    return true
end
function D.Unlink(m,cleanup)
    if not m.link then return end
    m.link=nil
    local p,o=m.p,m.real
    if valid(p) then p.BZPocketLink=nil end
    if not valid(p) or not p:Alive() or not o.alive or p.organism~=o then return end
    p.fullsend=true
    o.sendPlyTime=0
    if p.FakeRagdoll~=m.rag or not valid(m.rag) then return end
    -- PreCleanupMap removes the ragdoll. Z-City's RemoveRag would kill
    -- its live owner, so use the native technical getup before map cleanup.
    if cleanup then
        hg.FakeUp(p,true,true)
    elseif not m.wasDown and not m.wasOut then
        D.waking[p]={rag=m.rag,org=o,untilTime=CurTime()+2}
    end
end
function D.CheckWake(p,w,t)
    if not valid(p) or not p:Alive() or p.organism~=w.org or not w.org.alive
        or D.members[p] or not valid(w.rag) or p.FakeRagdoll~=w.rag or t>w.untilTime then
        D.waking[p]=nil
    elseif not w.org.otrub and not w.org.needotrub and w.org.canmove and t>=(p.fakecd or 0) then
        D.waking[p]=nil
        -- GetUpPos uses the current pelvis, even after dragging. The
        -- native veto (spine, blood, restraints, lack of space) still wins.
        hg.FakeUp(p)
        if hg.send_organism and p:Alive() and p.organism==w.org then
            p.fullsend=true
            hg.send_organism(w.org,p)
        end
    end
end
function D.DisposeBot(m)
    local b=m.bot
    if not valid(b) or not b:IsBot() or D.actors[b]~=m then return end
    -- KillSilent before Kick prevents hg-killniers creating a late corpse.
    -- Keep ragdoll hooks bound through the whole native death sequence.
    if b:Alive() then D.Protect(b.KillSilent,b) end
    if not valid(b) then return end
    local s=m.session
    for _,k in ipairs({'RagdollDeath','FakeRagdoll','FakeRagdollOld','OldRagdoll','bull'}) do
        if valid(b[k]) then D.Mark(s,b[k]) end
    end
    local corpse=b:GetNWEntity('RagdollDeath')
    if valid(corpse) then D.Mark(s,corpse) end
    for _,w in ipairs(b:GetWeapons()) do D.Mark(s,w) end
    b:Kick('POCKET DIMENSION ended')
end
