local D=BZ.Dimension
local valid=IsValid
local function private(s,e,p)
    if p~=s.pair[1].p and p~=s.pair[2].p then e:SetPreventTransmit(p,true) end
end
function D.Mark(s,e)
    if not valid(e) or s.objects[e] or e:IsWorld() then return end
    if e:IsPlayer() or D.originals[e] then return end
    s.created=s.created+1
    e.BZPocket=s.id
    s.objects[e]=true
    for _,p in ipairs(player.GetHumans()) do private(s,e,p) end
end
local function hide(m,p)
    if p==m.p or D.members[p] and D.members[p].session==m.session or m.hidden[p] then return end
    if m.p.GetPreventTransmit and m.p:GetPreventTransmit(p) then return end
    m.p:SetPreventTransmit(p,true)
    m.hidden[p]=true
end
function D.Hide(m)
    m.hidden={}
    for _,p in ipairs(player.GetHumans()) do hide(m,p) end
end
function D.Show(m)
    if not m.hidden or not valid(m.p) then return end
    for p in pairs(m.hidden) do if valid(p) then m.p:SetPreventTransmit(p,false) end end
    m.hidden=nil
end
local function viewer(p)
    if p:IsBot() then return end
    for _,s in pairs(D.sessions) do
        for e in pairs(s.objects) do if valid(e) then private(s,e,p) end end
        for _,m in ipairs(s.pair) do if m.hidden then hide(m,p) end end
    end
end
local function visibility(p)
    local m=D.members[p]
    if m and m.session.center then
        AddOriginToPVS(m.session.center+vector_up*48)
        -- Stream the original again before rejoining a dragged rag.
        if m.session.phase=='returning' and valid(m.rag) then AddOriginToPVS(m.rag:GetPos()) end
    end
end
local function room(e)
    if not valid(e) or e:IsWorld() or D.originals[e] then return end
    if e.BZPocket then return D.sessions[e.BZPocket] end
    local m=D.actors[e] or D.actors[e:GetOwner()]
    return m and m.session
end
-- First gate at the native damage router, plus a conventional damage hook
-- for entities whose damage does not run through Z-City.
function D.Barrier(e,d)
    local target=room(e)
    local a=d:GetAttacker()
    local source=room(a) or room(d:GetInflictor())
    if not source and not target then return end
    if source and source==target and source.phase=='fight' then return nil,true end
    if target and target.phase=='fight' and not source and valid(a) and a:IsWorld()
        and d:IsDamageType(bit.bor(DMG_FALL,DMG_CRUSH)) then return nil,true end
    d:SetDamage(0)
    d:SetDamageForce(vector_origin)
    return true
end
local function voice(listener,speaker)
    local a,b=D.members[listener],D.members[speaker]
    if a and a.link or b and b.link then
        return a~=nil and b~=nil and a.session==b.session and a.link==true and b.link==true,false
    end
end
local function acoustic(data)
    local e=data.Entity
    local s=room(e)
    local pos=data.Pos
    if not pos and valid(e) and not e:IsWorld() then pos=e:WorldSpaceCenter() end
    if not s and pos then
        for _,q in pairs(D.sessions) do
            if q.center and D.Inside(q,pos,4) then s=q; break end
        end
    end
    if not s then return end
    -- Keep server-side room audio private even in a shared PAS.
    local path=data.SoundName
    if s.phase=='fight' and path and path~='' and #path<=256 then
        net.Start('bz_pd_sfx',true)
        net.WriteUInt(s.id,32)
        net.WriteString(path)
        net.WriteVector(pos or s.center)
        net.WriteUInt(math.Clamp(data.SoundLevel or 75,0,255),8)
        net.WriteUInt(math.Clamp(data.Pitch or 100,0,255),8)
        net.WriteUInt(math.Round(math.Clamp(data.Volume or 1,0,1)*255),8)
        net.Send({s.pair[1].p,s.pair[2].p})
    end
    return false
end

local function blockPickup(p,e)
    local m=D.actors[p]
    if m then
        if m.issuing~=e:GetClass() or e.BZPocket then return false end
    elseif e.BZPocket then return false end
end
local function noUse(p,e)
    if D.actors[p] or valid(e) and (e.BZPocket or D.actors[e]) then return false end
end
local function equip(w,p)
    local m=D.actors[p]
    if not m or m.gear and m.gear.keep[w] then return end
    D.Mark(m.session,w)
    if not m.issuing and m.bat and w~=m.bat and w~=m.hands then
        m.extra=m.extra or {}
        m.extra[w]=true
    end
end
local function switch(p,_,w)
    local m=D.actors[p]
    if m and valid(w) and w~=m.bat and m.issuing~=w:GetClass() then return true end
end
local function rag(p,r)
    local m=D.actors[p]
    if m and valid(r) and r~=m.rag then
        D.Mark(m.session,r)
        if valid(r.bull) then D.Mark(m.session,r.bull) end
    end
end
local function remove(e)
    if e.BZPocket then
        local s=D.sessions[e.BZPocket]
        if s then s.objects[e]=nil end
    end
end
local function fence(p,mv)
    if D.actors[p] then return end
    local goal=mv:GetOrigin()
    for _,s in pairs(D.sessions) do
        if s.center and D.Inside(s,goal,0) then
            local prev=p:GetPos()
            if D.Inside(s,prev,0) then
                D.End(s,'intrusion')
            else
                mv:SetOrigin(prev)
                mv:SetVelocity(vector_origin)
            end
        end
    end
end

-- Some callbacks consume the first non-nil result. Wrap the exact Z-City
-- voice entry so registration order cannot turn the private pair into 3D
-- voice at the sleeping bodies. Never overwrite another addon's later hook.
local oldVoice,wrapped
function D.BindBoundary(add)
    oldVoice=(hook.GetTable().PlayerCanHearPlayersVoice or {}).RealisticVoice
    if oldVoice then
        local fn=oldVoice
        wrapped=function(a,b,...)
            local allow=voice(a,b)
            if allow~=nil then return allow,false end
            return fn(a,b,...)
        end
        hook.Add('PlayerCanHearPlayersVoice','RealisticVoice',wrapped)
    end
    add('PlayerCanHearPlayersVoice',voice)
    add('HG_PlayerCanHearPlayersVoice',voice)
    add('EntityEmitSound',acoustic)
    add('EntityTakeDamage',D.Barrier)
    add('PlayerInitialSpawn',viewer)
    add('SetupPlayerVisibility',visibility)
    add('FinishMove',fence)
    add('EntityRemoved',remove)
    add('PlayerCanPickupWeapon',blockPickup)
    add('PlayerCanPickupItem',noUse)
    add('PlayerUse',noUse)
    add('PhysgunPickup',noUse)
    add('GravGunPickupAllowed',noUse)
    add('CanPlayerEnterVehicle',noUse)
    add('ZB_CanLootInventory',function(p,e)
        if noUse(p,e)==false then return p,e,false end
    end)
    add('WeaponEquip',equip)
    add('PlayerSwitchWeapon',switch)
    add('Ragdoll_Create',rag)
    add('RagdollDeath',rag)
    add('Fake',rag)
    add('Should Fake Up',function(p)
        local m=D.members[p]
        if m and m.parking and not m.session.disposing and p.FakeRagdoll==m.rag then return false end
    end)
    add('CanPlayerSuicide',function(p) if D.actors[p] then return false end end)
    add('PlayerCanLegAttack',function(p)
        local m=D.actors[p]
        if m and m.session.phase~='fight' then return false end
    end)
end
function D.FreeBoundary()
    if wrapped and (hook.GetTable().PlayerCanHearPlayersVoice or {}).RealisticVoice==wrapped then
        hook.Add('PlayerCanHearPlayersVoice','RealisticVoice',oldVoice)
    end
    oldVoice,wrapped=nil,nil
end
