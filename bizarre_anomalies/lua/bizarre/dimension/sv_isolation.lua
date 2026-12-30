-- Only objects created by the trial go into s.objects. Borrowed Player,
-- inventory and cosmetic entities are hidden for exactly this session.
local D=BZ.Dimension
local valid=IsValid
local scoped,pending={},{}
util.AddNetworkString('bz_pd_occlude')
local function roster(s,uid,recipient,on)
    net.Start('bz_pd_occlude')
    net.WriteUInt(s.id,32)
    net.WriteUInt(uid,32)
    net.WriteBool(on)
    net.Send(recipient)
end
local function private(x,p)
    local s,e=x.session,x.ent
    if not valid(p) or p==s.pair[1].p or p==s.pair[2].p or x.hidden[p] then return end
    if e.GetPreventTransmit and e:GetPreventTransmit(p) then return end
    x.hidden[p]=true
    if x.uid then roster(s,x.uid,p,true) end
    e:SetPreventTransmit(p,true)
end
local function seal(s,e,m)
    if not valid(e) or e:IsWorld() or D.originals[e] or scoped[e] then return end
    local x={session=s,ent=e,member=m,hidden={},uid=e:IsPlayer() and e:UserID()}
    s.private[e]=x
    scoped[e]=x
    for _,p in ipairs(player.GetHumans()) do private(x,p) end
    if e:IsPlayer() or e:IsRagdoll() or e:GetClass()=='prop_physics' then
        x.changed=not e:GetCustomCollisionCheck()
        if x.changed then e:SetCustomCollisionCheck(true) end
        e:CollisionRulesChanged()
    end
end
local function release(x)
    local e,s=x.ent,x.session
    scoped[e],s.private[e]=nil,nil
    -- PlayerDisconnected and EntityRemoved can arrive in either order.
    -- A deleted player has no usable UserID, so keep the ID from entry.
    local live=valid(e) and not (e.IsMarkedForDeletion and e:IsMarkedForDeletion())
    for p in pairs(x.hidden) do
        if valid(p) then
            if x.uid then roster(s,x.uid,p,false) end
            if live then e:SetPreventTransmit(p,false) end
        end
    end
    if not live then return end
    if x.changed then e:SetCustomCollisionCheck(false) end
    if x.changed~=nil then e:CollisionRulesChanged() end
end
function D.Mark(s,e)
    if not valid(e) or s.objects[e] or e:IsWorld() or e:IsPlayer() or D.originals[e] then return end
    local x=scoped[e]
    if x then
        if x.session~=s or x.member and x.member.gear.keep[e] then return end
        x.member=nil
    end
    s.created=s.created+1
    e.BZPocket=s.id
    s.objects[e]=true
    seal(s,e)
end
function D.PanelReady(s,e)
    -- Reapply after PhysicsInitBox creates its solid. Do not SetNoDraw
    -- server-side: participants need the panel for client prediction.
    e:SetCustomCollisionCheck(true)
    e:CollisionRulesChanged()
    e:DrawShadow(false)
    D.RefreshPrivacy(s,e)
end
-- Spawn and owner changes can rebuild an entity's transmit state. Only
-- reapply exclusions this room owns, never unhide a third party's entities.
function D.RefreshPrivacy(s,e)
    local x=s.private[e]
    if not x then return end
    for p in pairs(x.hidden) do
        if valid(p) then e:SetPreventTransmit(p,true) end
    end
end
function D.Hide(m)
    local p,s=m.p,m.session
    seal(s,p,m)
    for w in pairs(m.gear.keep) do seal(s,w,m) end
    D.WatchSignals()
end
function D.Show(m)
    for _,x in pairs(m.session.private) do
        if x.member==m then D.Protect(release,x) end
    end
end
function D.ReleaseRoom(s)
    for _,x in pairs(s.private) do D.Protect(release,x) end
    for _,v in pairs(D.actors) do if v.session~=s then return end end
    D.UnwatchSignals()
end
function D.RoomOf(e)
    if not valid(e) or e:IsWorld() or D.originals[e] then return end
    local x=scoped[e] or D.actors[e]
    if x then return x.session end
    local owner=e:GetOwner()
    local parent=e:GetParent()
    x=scoped[owner] or scoped[parent]
    return x and x.session
end
function D.RoomAt(pos)
    if not pos then return end
    for _,s in pairs(D.sessions) do
        if s.center and D.Inside(s,pos,3) then return s end
    end
end
local function viewer(p)
    if p:IsBot() then return end
    for e,x in pairs(scoped) do if valid(e) then private(x,p) end end
end
local function visibility(p)
    local m=D.members[p]
    if not m then return end
    local s=m.session
    if s.center then
        -- The centre and panel origins can occupy different BSP leaves.
        AddOriginToPVS(s.center+vector_up*48)
        for _,e in ipairs(s.panels) do
            if valid(e) then AddOriginToPVS(e.origin) end
        end
        if s.phase=='returning' and valid(m.rag) then AddOriginToPVS(m.rag:GetPos()) end
    end
end
-- Stable membership only. World collisions and the six supporting faces
-- within the same room keep the engine's default decision.
local function collide(a,b)
    local x,y=scoped[a],scoped[b]
    if not x and not y then return end
    if a:IsWorld() or b:IsWorld() then return end
    if not x or not y or x.session~=y.session then return false end
end
local function removed(e)
    pending[e]=nil
    local x=scoped[e]
    if not x then return end
    local s=x.session
    s.private[e],scoped[e],s.objects[e]=nil,nil,nil
    if x.uid then
        for p in pairs(x.hidden) do if valid(p) then roster(s,x.uid,p,false) end end
    end
end
-- Fake guns, bonemerged equipment and bullseyes need not be present
-- during WeaponEquip/Fake. Never infer ownership from proximity alone.
local function children(x,depth)
    local e=x.ent
    if not valid(e) or not e.GetChildren or depth>3 then return end
    for _,kid in ipairs(e:GetChildren()) do
        if valid(kid) and not kid:IsPlayer() and not scoped[kid] and not D.originals[kid] then
            seal(x.session,kid,x.member)
            if scoped[kid] then children(scoped[kid],depth+1) end
        end
    end
end
function D.InspectChildren(m)
    local x=scoped[m.p]
    if x then children(x,1) end
    for w in pairs(m.gear.keep) do if scoped[w] then children(scoped[w],1) end end
end
local function created(e)
    if next(D.actors) and not e:IsPlayer() then pending[e]=2 end
end
local function flush()
    for e,attempts in pairs(pending) do
        pending[e]=nil
        if valid(e) and not scoped[e] and not D.originals[e] then
            local x=scoped[e:GetParent()] or scoped[e:GetOwner()] or scoped[e.fakeOwner]
            if x and x.ent~=e and not x.session.disposing then
                -- New bona fide attachments inherit visibility, never a
                -- deletion flag. Owned ragdolls and weapons use Mark.
                if e.fakeOwner==x.ent and x.session.objects[x.ent] then D.Mark(x.session,e)
                else seal(x.session,e,x.member) end
                if scoped[e] then children(scoped[e],1) end
            elseif attempts>1 then
                -- Some attachments receive a parent in a zero-delay timer.
                pending[e]=attempts-1
            end
        end
    end
end
function D.FlushChildren()
    if next(pending) then D.Protect(flush) end
end
function D.BindIsolation(add)
    add('PlayerInitialSpawn',viewer)
    add('SetupPlayerVisibility',visibility)
    add('ShouldCollide',collide)
    add('EntityRemoved',removed)
    add('OnEntityCreated',created)
end
function D.ForgetViewer(p)
    for _,x in pairs(scoped) do x.hidden[p]=nil end
end
function D.FreeIsolation()
    pending={}
    D.UnwatchSignals()
end
