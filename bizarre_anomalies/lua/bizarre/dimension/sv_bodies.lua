local D=BZ.Dimension
local valid=IsValid
local function live(p)
    local o=valid(p) and p:IsPlayer() and p.organism
    return o and p:Alive() and o.owner==p and o.alive and hg.organism.list[p]==o
        and o.blood and o.blood>0 and not p:InVehicle()
end
-- A known flight/levitation state is not free admin noclip. Keep the
-- actual controller and its class on the human, never copy either to a bot.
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
    if BZ.Paradox.Protected(p) then return false,'another interaction controls the body' end
    if valid(p.FakeRagdollOld) or valid(p.OldRagdoll) then return false,'getting up' end
    if valid(p.FakeRagdoll) then return true end
    local move=p:GetMoveType()
    if move==MOVETYPE_WALK or (move==MOVETYPE_NOCLIP and flying(p)) then return true end
    return false,'movement mode '..tostring(move)
end

-- TB_BlastRestore can briefly clear otrub on a living Homelander or
-- Soldier Boy. Keep the existing link asleep without firing HG_OnOtrub a
-- second time (which would drop gear from the original inventory).
local function asleep(o)
    o.otrub=true
    o.canmove=false
    o.canmovehead=false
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
            asleep(o)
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

-- Scoped to the two newly created server actors. Never reset a participant,
-- their inventory or their class when a duel starts or ends.
local function ordinary(b)
    if b.PlayerClassName and b.PlayerClassName~='none' then b:SetPlayerClass() end
    -- Compound V's Org Clear and PlayerSpawn callbacks can queue TB.Restore
    -- from TBSaved. Remove the bot's grant before Clear and cancel that source.
    local tb=THEBOYS
    if tb and (b.TB or b.TBSaved or b.TBRevive or b.TBAT) then
        if b.TB and tb.StopStates then tb.StopStates(b) end
        if tb.Clear then tb.Clear(b) end
        b.TB,b.TBSaved,b.TBRevive,b.TBAT=nil,nil,nil,nil
        b.TBNoAmp,b.TBBlastT,b.TBSnap,b.IsRadiatedSoldier=nil,nil,nil,nil
    end
    -- The Boys' round modes scale damage for team 1, independently of class.
    if b:Team()~=TEAM_SPECTATOR then b:SetTeam(TEAM_SPECTATOR) end
    if b:HasGodMode() then b:GodDisable() end
    if b:GetNWBool('OOSD_Levitating',false) then b:SetNWBool('OOSD_Levitating',false) end
    if b:GetMoveType()==MOVETYPE_NOCLIP and not valid(b.FakeRagdoll) then b:SetMoveType(MOVETYPE_WALK) end
    b:SetMaxHealth(100)
    if b:Health()>100 then b:SetHealth(100) end
    b.armors,b.armors_health={},{}
    b:SyncArmor()
    b:SetArmor(0)
    b:SetNetVar('zc_equipment',{})
    b.organism.godmode=nil
    b.organism.superfighter=false
end
local function removeExtras(b,keep)
    local items=b:GetWeapons()
    for i=#items,1,-1 do
        local w=items[i]
        if valid(w) and w~=keep then
            -- StripWeapon is class-wide. Never strip the bound bat along
            -- with a second instance supplied by a late third-party loadout.
            if w:GetClass()==D.bat then w:Remove() else b:StripWeapon(w:GetClass()) end
        end
    end
    b:RemoveAllAmmo()
    hg.CreateInv(b)
end
-- Run after player_spawn / native loadout. Keep the actual weapon_melee
-- SWEP in charge of swing, blocking, stamina, injury gates and damage.
function D.PrepareBot(m)
    local b=m.bot
    if not valid(b) or not b:IsBot() or D.actors[b]~=m or not b:Alive() or valid(b.FakeRagdoll) then
        return refuse(m,'invalid, dead or ragdolled bot during loadout')
    end
    if not b.organism or b.organism.owner~=b or hg.organism.list[b]~=b.organism or b.organism==m.real then
        return refuse(m,'Z-City did not register a separate bot organism')
    end
    ordinary(b)
    b:Freeze(false)
    removeExtras(b,b:GetWeapon(D.bat))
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
    local bat=b:GetWeapon(D.bat)
    if not valid(bat) then
        m.issuing=true
        bat=b:Give(D.bat,true)
        m.issuing=nil
    end
    if not valid(bat) or bat:GetClass()~=D.bat or bat:GetOwner()~=b then
        return refuse(m,'could not equip '..D.bat)
    end
    -- HG drop and PlayerDropWeapon would otherwise end a duel on the
    -- first stun. Only this instance is bound, not the registered SWEP.
    bat.NoDrop,bat.bigNoDrop=true,true
    m.bat=bat
    D.Mark(m.session,bat)
    b:SelectWeapon(D.bat)
    return true
end
-- Reuse the session's 10 Hz integrity pass. No timer, global player scan,
-- health refill or organism reset on damage, ragdoll or getup.
function D.CheckActor(m)
    local b,w=m.bot,m.bat
    if not valid(w) or w:GetOwner()~=b or not valid(b) or not b:IsBot() or D.actors[b]~=m then
        return refuse(m,'lost bound bat or actor')
    end
    local o=b.organism
    local t=b.TB
    if b.PlayerClassName and b.PlayerClassName~='none' or b:Team()~=TEAM_SPECTATOR
        or b:HasGodMode() or o.godmode or o.superfighter or b.TBSaved or b.TBRevive
        or b:GetMaxHealth()~=100 or b:Health()>100 or b:Armor()>0 or not b.armors or next(b.armors)
        or t and (t.ability or t.hasV or t.proto or t.v1 or t.tempEnds or t.boostEnds or t.guardUntil)
        or b:GetNWBool('OOSD_Levitating',false) then
        ordinary(b)
    end
    if m.extra then
        m.extra=nil
        removeExtras(b,w)
    end
    -- FakeUp can select weapon_hands_sh when its previous selection is
    -- gone. Re-select the existing bat only after the native getup.
    if b:GetActiveWeapon()~=w and o.canmove and not o.otrub and not valid(b.FakeRagdoll)
        and not valid(b.FakeRagdollOld) and not valid(b.OldRagdoll) then
        b:SelectWeapon(D.bat)
    end
    if valid(w.fakeGun) then D.Mark(m.session,w.fakeGun) end
    return true
end
function D.Confirm(m)
    local b=m.bot
    local available,why=D.Available(m.p,m.session)
    if not available or m.p.organism~=m.real then return refuse(m,why or 'organism changed','pd.busy') end
    if not live(b) or b.organism~=m.temporary then return refuse(m,'bot lost its organism') end
    if valid(b.FakeRagdoll) or b:HasGodMode() then return refuse(m,'bot ragdolled or invulnerable') end
    if b:GetActiveWeapon()~=m.bat or #b:GetWeapons()~=1 then
        return refuse(m,'unexpected loadout, active '..tostring(b:GetActiveWeapon()))
    end
    if b:Armor()>0 or next(b.armors) then return refuse(m,'bot received armour after loadout') end
    if b:GetPos():DistToSqr(m.spawn)>10^2 then
        return refuse(m,'bot moved from '..tostring(m.spawn)..' to '..tostring(b:GetPos()))
    end
    if not D.SafeSpawn(m.session,m.spawn,b) then return false,'pd.spawn' end
    return true
end

local function sleepBody(p)
    -- TB.FakeWrapped vetoes hg.Fake even with HG's force parameter,
    -- including the flight landing grace and A-Train's safe interval.
    if not (THEBOYS and THEBOYS.FakeWrapped and p.TB) then return hg.Fake(p,nil,true) end
    local old=p.TBForceFake
    p.TBForceFake=true
    local ok,err=xpcall(hg.Fake,debug.traceback,p,nil,true)
    p.TBForceFake=old
    if not ok then error(err,0) end
end
function D.Link(m)
    local p=m.p
    m.wasDown=valid(p.FakeRagdoll)
    m.wasOut=m.real.otrub
    m.original=p:EyeAngles()
    if not m.wasDown then sleepBody(p) end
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
    asleep(m.real)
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
    if valid(m.bat) and valid(m.bat.fakeGun) then D.Mark(m.session,m.bat.fakeGun) end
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
