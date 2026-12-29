local D=BZ.Dimension
local valid=IsValid
local function private(s,e,p)
    if p~=s.pair[1].p and p~=s.pair[2].p then e:SetPreventTransmit(p,true) end
end
function D.Mark(s,e)
    if not valid(e) or s.objects[e] or e:IsWorld() then return end
    if e:IsPlayer() and not D.actors[e] then return end
    e.BZPocket=s.id
    s.objects[e]=true
    for _,p in ipairs(player.GetHumans()) do private(s,e,p) end
end
local function viewer(p)
    if p:IsBot() then return end
    for _,s in pairs(D.sessions) do
        for e in pairs(s.objects) do if valid(e) then private(s,e,p) end end
    end
end
local function visibility(p)
    local m=D.members[p]
    if not m then return end
    for _,x in ipairs(m.session.pair) do
        if valid(x.bot) then AddOriginToPVS(BZ.Body(x.bot):WorldSpaceCenter()) end
    end
end

local function room(e)
    if not valid(e) then return end
    if e.BZPocket then return D.sessions[e.BZPocket] end
    if e:IsWorld() then return end
    local owner=e:GetOwner()
    if valid(owner) and owner.BZPocket then return D.sessions[owner.BZPocket] end
end
-- First gate at the native damage router, plus a conventional damage hook
-- for entities whose damage does not run through Z-City.
function D.Barrier(e,d)
    local target=room(e)
    local a=d:GetAttacker()
    local source=room(a) or room(d:GetInflictor())
    if not source and not target then return end
    if source and source==target and source.phase=='fight' then return end
    if target and target.phase=='fight' and not source and valid(a) and a:IsWorld()
        and d:IsDamageType(bit.bor(DMG_FALL,DMG_CRUSH)) then return end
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
    -- Native PAS is centred on the physical listener. Route the resolved
    -- sample privately to both remote views and suppress its public copy.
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
        -- Allow the one Give call, never a world bat, a duplicate or the
        -- other actor's weapon. HG's loadout can run again after a getup.
        if e~=m.bat and not (m.issuing and e:GetClass()==D.bat and not e.BZPocket) then return false end
    elseif e.BZPocket or D.members[p] and D.members[p].link then return false end
end
local function noUse(p,e)
    if D.actors[p] or D.members[p] and D.members[p].link or valid(e) and e.BZPocket then return false end
end
local function equip(w,p)
    local m=D.actors[p]
    if not m then return end
    D.Mark(m.session,w)
    if m.bat and w~=m.bat then m.extra=true end
end
local function switch(p,_,w)
    local m=D.actors[p]
    if m and m.bat and w~=m.bat and valid(w) then return true end
end
local function rag(p,r)
    local m=D.actors[p]
    if m and valid(r) then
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
local registry,oldAlive,visibleAlive
function D.BindBoundary(add)
    -- Z-City feeds spectator selection from CheckAlive, which includes
    -- living TEAM_SPECTATOR bots. CheckPlaying already filters that team.
    if zb and isfunction(zb.CheckAlive) then
        registry,oldAlive=zb,zb.CheckAlive
        local original=oldAlive
        visibleAlive=function(...)
            local list=original(...)
            for i=#list,1,-1 do
                if D.actors[list[i]] then table.remove(list,i) end
            end
            return list
        end
        registry.CheckAlive=visibleAlive
    end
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
    add('PlayerInitialSpawn',function(p) D.ClaimBot(p); viewer(p) end)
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
        if D.members[p] and D.members[p].link then return false end
    end)
    add('PlayerCanLegAttack',function(p)
        if D.members[p] and D.members[p].link then return false end
    end)
end
function D.FreeBoundary()
    if registry and registry.CheckAlive==visibleAlive then registry.CheckAlive=oldAlive end
    registry,oldAlive,visibleAlive=nil,nil,nil
    if wrapped and (hook.GetTable().PlayerCanHearPlayersVoice or {}).RealisticVoice==wrapped then
        hook.Add('PlayerCanHearPlayersVoice','RealisticVoice',oldVoice)
    end
    oldVoice,wrapped=nil,nil
end
