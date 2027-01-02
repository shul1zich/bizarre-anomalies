-- Only copy the runtime fields read by HG's Identifier and character
-- renderer. Never replace the account, saved appearance or the organism.
local H,S=BZ.Hitman,BZ.Schultz
local function slots(model)
    local models=hg.Appearance and hg.Appearance.PlayerModels
    if not models then return {} end
    for _,list in ipairs(models) do
        local preset=list[model]
        if type(preset)=='table' then return preset.submatSlots or {} end
    end
    return {}
end
local function capture(e,otherModel)
    local x={model=e:GetModel(),name=e:GetNWString('PlayerName',''),skin=e:GetSkin(),
        material=e:GetMaterial(),color=e:GetColor(),groups={},materials={},clothes={}}
    if e:IsPlayer() then x.tint=e:GetPlayerColor() end
    x.network=e:GetNWVector('PlayerColor',x.tint or Vector(1,1,1))
    local accessories=e:GetNetVar('Accessories')
    x.accessories=type(accessories)=='table' and table.Copy(accessories) or accessories
    for _,g in ipairs(e:GetBodyGroups() or {}) do x.groups[g.id]=e:GetBodygroup(g.id) end
    for i=0,math.min(31,#e:GetMaterials()-1) do
        local mat=e:GetSubMaterial(i)
        if mat and mat~='' then x.materials[i]=mat end
    end
    local function remember(k)
        -- "Colthes" is the spelling used by Z-City on both realms.
        x.clothes[k]=e:GetNWString('Colthes'..k,'')
    end
    remember('main')
    for k in pairs(slots(x.model)) do remember(k) end
    for k in pairs(slots(otherModel)) do remember(k) end
    return x
end
local function dress(e,x)
    if e:GetModel()~=x.model then e:SetModel(x.model) end
    e:SetSkin(x.skin)
    e:SetMaterial(x.material or '')
    e:SetColor(x.color)
    e:SetSubMaterial()
    for i,mat in pairs(x.materials) do e:SetSubMaterial(i,mat) end
    for i,n in pairs(x.groups) do e:SetBodygroup(i,n) end
    if e:IsPlayer() then e:SetPlayerColor(x.tint or x.network) end
    e:SetNWVector('PlayerColor',x.network)
    e:SetNWString('PlayerName',x.name)
    for k,v in pairs(x.clothes) do e:SetNWString('Colthes'..k,v) end
    e:SetNetVar('Accessories',x.accessories)
end
function H.RefreshMask(s)
    -- HG can rebuild the player during OverrideSpawn. Reapply the same
    -- snapshot once on get-up, even if the source corpse has been removed.
    if s.mask then dress(s.p,s.mask.look) end
end
function H.Reveal(s,silent)
    local mask=s and s.mask
    if not mask then return end
    local p=s.p
    s.mask=nil
    s.harm,s.landed,s.next,s.last=0,nil,CurTime(),CurTime()
    if not IsValid(p) then return end
    dress(p,mask.original)
    local body=BZ.Body(p)
    if body~=p and body:GetModel()==mask.look.model then dress(body,mask.original) end
    if not silent then H.Sync(s,true) end
end
function H.Disguise(p,w)
    local s=H.Active(p)
    if not s or s.mask or s.vanish or s.w~=w or p:GetActiveWeapon()~=w
        or not S.Free(p,CurTime()) or p:IsFrozen() or p:GetNWBool('BZ.Puppet.Busy')
        or p.organism.otrub or p.organism.needotrub or p.organism.canmove==false
        or p:GetNetVar('handcuffed',false) or BZ.Erasure.IsActive(p) then return false end
    local rag=H.Corpse(p)
    if not rag or not util.IsValidModel(rag:GetModel()) then return false end
    local look=capture(rag,p:GetModel())
    s.mask={original=capture(p,look.model),look=look}
    s.harm,s.landed,s.next=0,nil,CurTime()
    local ok,err=xpcall(dress,debug.traceback,p,look)
    if not ok then
        H.Reveal(s,true)
        ErrorNoHalt('[HITMAN] DISGUISE '..tostring(err)..'\n')
        return false
    end
    H.Sync(s,true)
    return true
end
util.AddNetworkString('bz_hitman_reveal')
net.Receive('bz_hitman_reveal',function(_,p)
    H.Reveal(H.Active(p))
end)
-- Run ahead of the HG corpse creator. The real body's model is also
-- restored when the player was already down before the fatal hit.
H.hooks.DoPlayerDeath=function(p) H.Reveal(H.owners[p],true) end
