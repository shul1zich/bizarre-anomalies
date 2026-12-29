local S,R=BZ.Schultz,BZ.Revenant
local C=R.C
local serial=0
local lower,upper=Vector(-16,-16,0),Vector(16,16,72)
local up=Vector(0,0,1)

-- Legacy fallback only for servers without the external Scurvy model.
local function faceMaterial()
    if C.appearance.face~='' then return C.appearance.face end
    if R.face~=nil then return R.face end
    R.face=false
    local mdl='models/player/corpse1.mdl'
    if not util.IsValidModel(mdl) then return end
    local probe=ents.Create('prop_dynamic')
    if not IsValid(probe) then return end
    probe:SetModel(mdl)
    for _,m in ipairs(probe:GetMaterials()) do
        if m:find('face') or m:find('head') then R.face=m; break end
    end
    probe:Remove()
    return R.face
end
-- Only the runtime appearance is changed. The profile editor and the
-- Steam name are never written. Reuse the same preset across lives.
-- Export of tests/fixtures/form2.json. Ship the values as Lua because
-- mounted addons may not expose arbitrary JSON in the GAME search path.
local form={
    model='models/skum/player/scurvy.mdl',skin=15,
    tint=Vector(0.027450980618596077,0.027450980618596077,0.0313725508749485),
    groups={
        [0]=1, -- head
        [1]=4, -- pants
        [2]=18, -- torso
        [3]=15, -- headgear
        [4]=0, -- bandanna
        [5]=0, -- mask
        [6]=0, -- hat_mask
        [7]=0, -- fullmask
        [8]=0, -- eyes
        [9]=2, -- hands
    }
}
local warned=false
local function capture(p)
    local x={skin=p:GetSkin(),material=p:GetMaterial(),groups={},materials={},model=p:GetModel(),
        color=p:GetColor(),tint=p:GetPlayerColor(),name=p:GetNWString('PlayerName','')}
    for _,g in ipairs(p:GetBodyGroups() or {}) do x.groups[g.id]=p:GetBodygroup(g.id) end
    for i=0,#(p:GetMaterials() or {})-1 do x.materials[i]=p:GetSubMaterial(i) end
    return x
end
local function applySlots(p,x)
    p:SetSkin(x.skin)
    p:SetMaterial(x.material or '')
    p:SetSubMaterial()
    for i,v in pairs(x.groups) do p:SetBodygroup(i,v) end
    if x.materials then
        for i,v in pairs(x.materials) do p:SetSubMaterial(i,v) end
    end
    p:SetPlayerColor(x.tint)
    p:SetNWVector('PlayerColor',x.tint)
end
function R.Dress(s)
    local p=s.p
    if not hg.Appearance then return end
    if not s.look then
        s.original=p.CurAppearance and table.Copy(p.CurAppearance)
        s.look=capture(p)
        local accessories=p:GetNetVar('Accessories')
        s.look.accessories=type(accessories)=='table' and table.Copy(accessories) or accessories
    end
    local preset=table.Copy(C.appearance)
    s.form2=util.IsValidModel(form.model)
    if s.form2 then
        preset.AModel=form.model
        preset.AAttachments={}
    elseif not warned then
        warned=true
        ErrorNoHalt('[REVENANT] Missing '..form.model..' on server. Using native appearance.\n')
    end
    preset.AName='ШУЛЬЦ'
    hg.Appearance.ForceApplyAppearance(p,preset)
    s.applied=p.CurAppearance
    if s.form2 then
        applySlots(p,form)
        return
    end
    local face=faceMaterial()
    if face then
        local slot=hg.Appearance.FacemapsModels[p:GetModel()]
        for i,m in ipairs(p:GetMaterials()) do if m==slot then p:SetSubMaterial(i-1,face) end end
    end
end
function R.Pain(s)
    local org=s.p.organism
    if s.org~=org then s.org=org; s.oldPain=org.analgesia or 0 end
    local st=org.stamina
    if st and st.max then st[1]=st.max end
    org.analgesia=math.max(org.analgesia or 0,1)
end
function R.Undress(s)
    local p=s.p
    if not IsValid(p) then return end
    local o=p.organism
    if o and s.org==o and o.analgesia and o.analgesia<=1 and not ((o.analgesiaAdd or 0)>0) then
        o.analgesia=math.min(o.analgesia,s.oldPain)
    end
    if s.look and p.CurAppearance==s.applied then
        local x=s.look
        if s.original and s.original.AModel then
            hg.Appearance.ForceApplyAppearance(p,table.Copy(s.original))
        else
            p.CurAppearance=s.original
        end
        p:SetNetVar('Accessories',x.accessories)
        if x.model and x.model~=p:GetModel() then p:SetModel(x.model) end
        if x.color then p:SetColor(x.color) end
        if x.name then p:SetNWString('PlayerName',x.name) end
        applySlots(p,x)
    end
end

-- Map authors can veto destinations. A reachable hull path is required
-- when returning locally, even on maps with no navigation mesh.
function R.Space(p,pos,ignore)
    if not util.IsInWorld(pos) or not util.IsInWorld(pos+up*72) then return false end
    for _,box in ipairs(C.excluded[game.GetMap()] or {}) do
        if pos:WithinAABox(box[1],box[2]) then return false end
    end
    if hook.Run('BZRevenantCanOccupy',p,pos)==false then return false end
    local q={start=pos,endpos=pos,mins=lower,maxs=upper,mask=MASK_PLAYERSOLID,filter=ignore}
    local tr=util.TraceHull(q)
    if tr.Hit or tr.StartSolid or tr.AllSolid then return false end
    q.endpos=pos-up*8
    local floor=util.TraceHull(q)
    if not floor.Hit or floor.StartSolid or floor.HitNormal.z<.7 then return false end
    if IsValid(floor.Entity) and (floor.Entity:IsPlayer() or floor.Entity:IsRagdoll()) then return false end
    return true
end
local function destination(s,d)
    local center=d.center
    local ignore={s.p,d.body}
    local step=up*30
    -- Rotate the samples between retries. Spread the search over ticks
    -- when several bodies expire at once, including the final centre point.
    local count=#C.rings*8
    for _=1,16 do
        if R.searchBudget<=0 then return end
        R.searchBudget=R.searchBudget-1
        local k=d.cursor or 0
        local r=C.rings[math.floor(k/8)+1]
        d.cursor=(k+1)%count
        local ang=math.rad(k*45+d.id*71+d.tries*13)
        local point=center+Vector(math.cos(ang),math.sin(ang),0)*r
        local q=util.TraceLine({start=point+up*30,endpos=point-up*112,mask=MASK_PLAYERSOLID,filter=ignore})
        if q.Hit and not q.StartSolid and not q.HitSky and q.HitNormal.z>=.7 then
            local pos=q.HitPos+up*2
            local ray=util.TraceHull({start=center+up*12,endpos=pos+step,mins=Vector(-4,-4,-4),
                maxs=Vector(4,4,4),mask=MASK_SOLID_BRUSHONLY,filter=ignore})
            if (r==0 or not ray.Hit and not ray.StartSolid) and R.Space(s.p,pos,ignore) then return pos end
        end
        if d.cursor==0 then d.tries=d.tries+1; return end
    end
end
function R.VerifySpawn(s,t)
    local v,p=s.verify,s.p
    if not v or not S.Live(p) or s.death or BZ.Body(p)~=p or t>v.ends+.1 then s.verify=nil; return end
    if t<v.next then return end
    v.next=t+.08
    -- Z-City and map hooks may overwrite SetPos after PlayerSpawn.
    -- Allow normal movement. Recheck the hull before any correction.
    if p:GetPos():DistToSqr(v.pos)>96^2 then
        local pos=R.Space(p,v.pos,{p}) and v.pos or destination(s,v)
        if not pos then return end
        p:SetPos(pos); p:SetLocalVelocity(vector_origin)
        v.pos=pos
    elseif t>=v.ends then s.verify=nil end
end
local function beginDeath(s)
    if s.killing or s.death or not S.Live(s.p) or BZ.Suppressed(s.p) then return false end
    s.killing=true
    s.p:Kill()
    s.killing=nil
    return s.death~=nil
end
function R.Return(s)
    if not R.Conscious(s,CurTime()) then return false end
    return beginDeath(s)
end
-- HG_OnOtrub fires before Org Think writes org.otrub and can still be
-- followed by native death. Observe the committed edge on the owner tick,
-- outside the physiology callback, including direct unconsciousness writes.
function R.Blackout(s)
    if s.p.BZPocketLink==true then s.unconscious=true; return false end
    local o=s.p.organism
    if not o.otrub then s.unconscious=false; return false end
    if s.unconscious or not o.alive then return false end
    s.unconscious=true
    return beginDeath(s)
end
net.Receive('bz_rev_return',function(_,p)
    local s=R.owners[p]
    if s then R.Return(s) end
end)
function R.Died(p,_,killer)
    R.ForgetLocks(p)
    local denied=BZ.Suppressed(p) or p.BZPocketLink==true
    R.DropTarget(p,'death')
    local s=R.owners[p]
    if not s or s.death then return end
    R.EndSight(s)
    if not denied and not s.killing and killer~=p and S.Live(killer) then R.Mark(s,killer) end
    s.useTick,s.useBody,s.tap,s.kick=nil,nil,nil,nil
    R.Abort(s); R.ClearActors(s); R.ClearBombs(s)
    serial=serial+1
    local body=p.RagdollDeath or p:GetNWEntity('RagdollDeath')
    s.death={blocked=denied,id=serial,body=body,center=IsValid(body) and body:WorldSpaceCenter() or p:GetPos()+up*24,
        ends=CurTime()+C.respawn,team=p:Team(),tries=0}
    s.tap=nil; s.reloadRequest=nil; s.org=nil; s.verify=nil
    R.Cancel(s)
    S.ClearBullets(s)
    R.Clean(s)
    R.Sync(s)
end
function R.Corpse(p,body)
    local s=R.owners[p]
    if not s or not s.death or not IsValid(body) then return end
    s.death.body=body
    s.death.center=body:WorldSpaceCenter()
    if body.inventory and body.inventory.Weapons then
        body.inventory.Weapons[C.class]=nil
        body:SetNetVar('Inventory',body.inventory)
    end
end
local function revive(s,d,pos)
    local p=s.p
    -- Bypass server round loadouts/team changes only. Do NOT broadcast
    -- "Override Spawn": unlike FakeUp this is a new life. The client must
    -- run both Player Getup and Player Spawn (camera, FX and inventory).
    local previous=OverrideSpawn
    OverrideSpawn=true
    local ok,err=pcall(function()
        p:UnSpectate()
        if p:Team()~=d.team then p:SetTeam(d.team) end
        p:Spawn()
    end)
    OverrideSpawn=previous
    if not ok then ErrorNoHalt('[REVENANT] '..tostring(err)..'\n'); return end
    if not IsValid(p) or not p:Alive() or s.death~=d or s.removed then return end
    if not p.organism or p.organism.owner~=p then hg.organism.Add(p) end
    if util.NetworkStringToID('Player Ragdoll')~=0 then
        net.Start('Player Ragdoll'); net.WriteEntity(p); net.WriteEntity(NULL); net.Broadcast()
    end
    p.RagdollDeath=nil; p.FakeRagdoll=nil; p.OldRagdoll=nil; p.FakeRagdollOld=nil
    if hg.ragdollFake then hg.ragdollFake[p]=nil end
    for _,field in ipairs({'RagdollDeath','FakeRagdoll','FakeRagdollOld','spect'}) do p:SetNWEntity(field,NULL) end
    p.ragdoll_index=0; p.gottarespawn=nil; p.viewmode=3; p.chosenSpectEntity=nil
    p.lastSpectTarget=nil; p.chosenspect=nil; p.suiciding=false; p.posture=0
    p.ActiveWeapon=nil -- Fake caches the weapon of the previous body.
    p:SetNWInt('viewmode',p.viewmode)
    p:SetLocalVar('stun',0)
    p:SetViewEntity(p)
    p:SetNoDraw(false); p:SetRenderMode(RENDERMODE_NORMAL)
    p:DrawWorldModel(true); p:DrawShadow(true)
    p:SetCollisionGroup(COLLISION_GROUP_PLAYER)
    p:SetHull(lower,upper); p:SetHullDuck(lower,Vector(16,16,36))
    p:SetViewOffset(up*64); p:SetViewOffsetDucked(up*28)
    p:SetMoveType(MOVETYPE_WALK)
    p:SetPos(pos); p:SetLocalVelocity(vector_origin)
    s.verify={id=d.id,center=d.center,pos=pos,ends=CurTime()+.32,next=CurTime()+.01,tries=0}
    hg.organism.list[p]=p.organism
    hg.organism.Clear(p.organism)
    -- CreateInv covers the loot table only. Reset the independent native
    -- weapon slots before Give, without replaying unrelated spawn hooks.
    local spawn=hook.GetTable and hook.GetTable()['Player Spawn']
    local resetSlots=spawn and spawn['homigrad-weapons-inv2']
    if type(resetSlots)=='function' then resetSlots(p) end
    hg.CreateInv(p)
    p.armors={}; p.armors_health={}
    p:SyncArmor()
    if p.ScreenFade then p:ScreenFade(16,Color(0,0,0,0),0,0) end
end
function R.LifeTick(s,t)
    local d,p=s.death,s.p
    if d.blocked and not p:Alive() then return end
    if not p:Alive() then
        if t<d.ends or t<(d.retry or 0) then return end
        d.retry=t+.08
        if not d.exploded then
            if IsValid(d.body) then d.center=d.body:WorldSpaceCenter() end
            if not R.CorpseBlast(s,d.center) then d.retry=t+.5; return end
            d.exploded=true
            if IsValid(d.body) then d.body:Remove() end
        end
        if s.removed or s.death~=d or not IsValid(p) then return end
        local pos=destination(s,d)
        if not pos then return end
        revive(s,d,pos)
    end
    -- An outside respawn (e.g. MANDOM) wins over the pending cycle.
    if s.removed or s.death~=d or not S.Live(p) then return end
    s.death=nil
    s.unconscious=p.organism.otrub==true
    R.Dress(s)
    R.Pain(s)
    if not R.Issue(s) then R.Remove(p); return end
    if not IsValid(p:GetActiveWeapon()) and p:HasWeapon(S.C.hands) then
        p:SelectWeapon(S.C.hands)
    end
end
