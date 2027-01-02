-- Only the challenge SWEP belongs to the grant. The revolver, two
-- organisms and room remain owned by the independent session lifecycle.
local D=BZ.Dimension
local id='deadly_gamble'
local owners={}
local events={'PlayerDeath','PlayerSilentDeath','PlayerDisconnected','PlayerSpawn'}
local listener='BZ.DeadlyGamble'
local listen
local function revoke(p,w,lifecycle)
    if not w or owners[p]~=w then return false end
    owners[p]=nil
    if not next(owners) then
        for _,event in ipairs(events) do hook.Remove(event,listener) end
    end
    if IsValid(p) then
        BZ.SetAnomalyActive(p,id,false)
        local bag=p.inventory and p.inventory.Weapons
        if bag and bag[D.class]==w then bag[D.class]=nil end
    end
    local m=D.members[p]
    -- Death, disconnect and respawn already have their own return reasons.
    if not lifecycle and m and m.session.pair[1]==m and not m.session.disposing then
        D.End(m.session,'admin')
    end
    return true
end
function D.Owns(p,w)
    return IsValid(w) and owners[p]==w and w:GetOwner()==p
end
function D.Apply(p)
    if not IsValid(p) or not p:IsPlayer() or p:IsBot() or not p:Alive() or D.members[p] then return false end
    if D.Owns(p,owners[p]) then return true end
    local w=p:GetWeapon(D.class)
    if not IsValid(w) then w=p:Give(D.class,true) end
    if not IsValid(w) or w:GetOwner()~=p or w:GetClass()~=D.class then return false end
    if not next(owners) then listen() end
    owners[p]=w
    w:CallOnRemove('BZ.DeadlyGamble',function(removed) revoke(p,removed) end)
    BZ.SetAnomalyActive(p,id,true)
    return true
end
local function strip(p,lifecycle)
    local w=owners[p]
    if not revoke(p,w,lifecycle) then return false end
    if IsValid(w) then w:Remove() end
    return true
end
function D.Remove(p) return strip(p,false) end
function D.Reset()
    for p in pairs(owners) do D.Remove(p) end
end
local function remove(p) strip(p,true) end
local function spawn(p)
    if not OverrideSpawn then remove(p) end
end
listen=function()
    for _,event in ipairs(events) do
        hook.Add(event,listener,event=='PlayerSpawn' and spawn or remove)
    end
end
