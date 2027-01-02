local D=BZ.Dimension
local valid=IsValid
include('bizarre/dimension/sv_isolation.lua')
include('bizarre/dimension/sv_signals.lua')
local room=D.RoomOf
-- First gate at the native damage router, plus a conventional damage hook
-- for entities whose damage does not run through Z-City.
function D.Barrier(e,d)
    local target=room(e)
    local a=d:GetAttacker()
    local source=room(a) or room(d:GetInflictor())
    if not source and not target then return end
    if target and target.trial and target.trial.AllowDamage then
        if target==source and target.phase=='fight' and target.trial.AllowDamage(target,e,d) then return nil,true end
        d:SetDamage(0);d:SetDamageForce(vector_origin)
        return true
    end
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
    if valid(e) and not e:IsWorld() then
        if not s then return end
        if not pos or not D.Inside(s,pos,48) then pos=e:WorldSpaceCenter() end
    else
        s=D.RoomAt(pos)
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

-- Native HG runs the foot strain calculation first, then this hook,
-- then the PAS-wide EmitSound. Only replace that last part for a duel.
local function step(p,pos,_,path,volume)
    local m=D.actors[p]
    if not m then return end
    if path and not valid(p.FakeRagdoll) and not p:IsWalking() and not p:Crouching() then
        local custom='zcitysnd/'..path
        if SoundDuration(custom)>0 then path=custom end
        acoustic({Entity=p,Pos=pos,SoundName=path,SoundLevel=75,Volume=volume,Pitch=math.random(95,105)})
    end
    return true
end
local function blockPickup(p,e)
    local m=D.actors[p]
    if m then
        if m.issuing~=e:GetClass() or e.BZPocket and m.receiving~=e then return false end
    elseif e.BZPocket or room(e) then return false end
end
local function noUse(p,e)
    if D.actors[p] or room(e) then return false end
end
local function equip(w,p)
    local m=D.actors[p]
    if not m or m.gear and m.gear.keep[w] then return end
    D.Mark(m.session,w)
    if not m.issuing and w~=m.hands and not (m.issued and m.issued[w]) then
        m.extra=m.extra or {}
        m.extra[w]=true
    end
end
local function switch(p,_,w)
    local m=D.actors[p]
    if m and valid(w) and not m.session.trial.CanSelect(m,w) then return true end
end
local function rag(p,r)
    local m=D.actors[p]
    if m and valid(r) and r~=m.rag then
        D.Mark(m.session,r)
        if valid(r.bull) then D.Mark(m.session,r.bull) end
    end
end
-- Some callbacks consume the first non-nil result. Wrap the exact Z-City
-- voice entry so registration order cannot turn the private pair into 3D
-- voice at the sleeping bodies. Never overwrite another addon's later hook.
local oldVoice,wrapped,oldWarp,warp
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
    -- A non-nil pitch adjustment can short-circuit EntityEmitSound.
    oldWarp=(hook.GetTable().EntityEmitSound or {}).TimeWarpSounds
    if oldWarp then
        local pitch=oldWarp
        warp=function(data)
            local changed=pitch(data)
            if changed and acoustic(data)==false then return false end
            return changed
        end
        hook.Add('EntityEmitSound','TimeWarpSounds',warp)
    end
    add('HG_PlayerFootstep',step)
    add('EntityEmitSound',acoustic)
    add('EntityTakeDamage',D.Barrier)
    D.BindIsolation(add)
    add('PlayerCanPickupWeapon',blockPickup)
    add('PlayerCanPickupItem',noUse)
    add('PlayerUse',noUse)
    add('PhysgunPickup',noUse)
    add('CanProperty',function(p,_,e) return noUse(p,e) end)
    add('CanTool',function(p,tr) return noUse(p,tr.Entity) end)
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
        if m and (m.session.trial.locked or m.session.phase~='fight') then return false end
    end)
end
function D.FreeBoundary()
    if wrapped and (hook.GetTable().PlayerCanHearPlayersVoice or {}).RealisticVoice==wrapped then
        hook.Add('PlayerCanHearPlayersVoice','RealisticVoice',oldVoice)
    end
    if warp and (hook.GetTable().EntityEmitSound or {}).TimeWarpSounds==warp then
        hook.Add('EntityEmitSound','TimeWarpSounds',oldWarp)
    end
    oldWarp,warp=nil,nil
    D.FreeIsolation()
    oldVoice,wrapped=nil,nil
end
