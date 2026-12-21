local P,S=BZ.Paradox,BZ.Schultz
local C=P.C
local function match(e,p)
    e:SetSkin(p:GetSkin())
    e:SetMaterial(p:GetMaterial()); e:SetColor(p:GetColor())
    e:SetModelScale(p:GetModelScale(),0)
    for _,b in ipairs(p:GetBodyGroups()) do e:SetBodygroup(b.id,p:GetBodygroup(b.id)) end
    for i=0,#p:GetMaterials()-1 do e:SetSubMaterial(i,p:GetSubMaterial(i)) end
    e:SetNWVector('PlayerColor',p:IsPlayer() and p:GetPlayerColor() or p:GetNWVector('PlayerColor'))
    e:SetNWString('PlayerName',p:GetNWString('PlayerName',''))
    if e.SetNetVar and p.GetNetVar then
        local acc=p:GetNetVar('Accessories')
        if acc then e:SetNetVar('Accessories',istable(acc) and table.Copy(acc) or acc) end
        local armor=p:GetNetVar('Armor',p.armors or {})
        if istable(armor) then
            local worn={}
            for placement,item in pairs(armor) do
                if hg.armor and hg.armor[placement] and hg.armor[placement][item] then
                    worn[placement]=item
                    local mat=p:GetNWString('ArmorMaterials'..item,'')
                    if mat~='' then e:SetNWString('ArmorMaterials'..item,mat) end
                    e:SetNWInt('ArmorSkins'..item,p:GetNWInt('ArmorSkins'..item,0))
                end
            end
            e:SetNetVar('Armor',worn)
        end
    end
end
function P.Spawn(s,slot,target,t)
    local pos=P.SpawnPoint(s.p)
    if not pos then return end
    local original=slot==3 and target or s.p
    local spec=slot==3 and C.invasion or C.double
    local e=ents.Create(P.class)
    if not IsValid(e) then return end
    local yaw=s.p:EyeAngles().y
    e:SetModel(original:GetModel()); e:SetPos(pos); e:SetAngles(Angle(0,yaw,0))
    e:Spawn()
    if not IsValid(e) then return end
    local x={s=s,e=e,slot=slot,original=original,target=target,ends=t+spec.life,hp=spec.hp,
        speed=math.max(1,original:GetRunSpeed())*(spec.speed or 1),side=e:EntIndex()%2==0 and 1 or -1,
        base=yaw,yaw=yaw,turn=0,tilt=0,glance=t,duck=t+math.Rand(3,6),up=0,seqs={},last=t}
    e.BZParallel=x; s.slots[slot]=x
    local ok,err=pcall(function()
        match(e,original)
        e:SetMaxHealth(spec.hp); e:SetHealth(spec.hp)
        e:SetNWEntity('BZ.PP.Master',s.p)
        e:SetNWInt('BZ.PP.Slot',slot)
        x.order=slot==3 and 0 or target and P.O.HUNT or P.O.MIMIC
        P.Dress(x); P.Rest(x,0,yaw)
    end)
    if not ok then
        P.Destroy(x,'expired')
        ErrorNoHalt('[PARALLEL] spawn '..tostring(err)..'\n')
        return
    end
    P.FX('birth',x,BZ.Body(original))
    return x
end
local function blast(p,pos)
    local e=ents.Create(C.double.grenade)
    if not IsValid(e) then return end
    e:SetPos(pos); e:SetOwner(p); e.owner=p; e.shouldBoom=true
    e:Spawn()
    if not e.Explode then e:Remove(); return end
    e:SetNoDraw(true); e:SetSolid(SOLID_NONE); e:SetMoveType(MOVETYPE_NONE)
    e.timer=CurTime()-(e.timeToBoom or 0)
    e.PoopBomb=function() return false end
    e:Explode()
    if IsValid(e) and not e.Exploded then e:Remove() end
end

-- Debris only, no owner reference, organism, inventory or corpse rewards.
local function fall(x,t)
    local e=x.e
    local rag=ents.Create('prop_ragdoll')
    if not IsValid(rag) then return end
    x.s.falls[rag]=t+C.fall
    rag.dontPickup=true
    rag:SetModel(e:GetModel()); rag:SetPos(e:GetPos()); rag:SetAngles(e:GetAngles())
    rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    rag:Spawn()
    if not IsValid(rag) then return end
    rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    match(rag,e)
    rag:SetRenderMode(RENDERMODE_TRANSALPHA)
    rag:SetNWFloat('BZ.PP.Fall',t)
    e:SetupBones()
    for i=0,rag:GetPhysicsObjectCount()-1 do
        local ph=rag:GetPhysicsObjectNum(i)
        local bone=rag:TranslatePhysBoneToBone(i)
        local m=bone>=0 and e:GetBoneMatrix(bone)
        if IsValid(ph) and m then
            ph:SetPos(m:GetTranslation()); ph:SetAngles(m:GetAngles())
            ph:SetVelocity((x.velocity or vector_origin)+e:GetAngles():Forward()*(6+i*.8))
            ph:Wake()
        end
    end
    P.FX('fall',x,rag)
end
function P.CleanFalls(s,t)
    for rag,finish in pairs(s.falls) do
        if not IsValid(rag) or t>=finish then
            if IsValid(rag) then rag:Remove() end
            s.falls[rag]=nil
        elseif finish-t<.86 then
            local color=rag:GetColor()
            color.a=math.floor(255*((finish-t)/.86)^1.55)
            rag:SetColor(color)
        end
    end
end

-- One short-lived latch per victim even with several simultaneous owners.
-- SetupMove affects only locomotion. Weapons, view and the victim's input
-- remain live, and the Source movement solver still clips against the map.
local pulls={}
local function pull(p,mv)
    local x=pulls[p]
    if x and x.warn and CurTime()<x.warn and IsValid(x.e) and BZ.Body(p)==p then
        P.PullMove(mv,x.e:GetPos())
    end
end
local function cancel(x)
    if x.target and pulls[x.target]==x then
        pulls[x.target]=nil
        if not next(pulls) then hook.Remove('SetupMove','BZ.Parallel.Pull') end
    end
    if not x.warn then return end
    x.warn=nil; x.s.dirty=true
    if IsValid(x.e) then x.e:SetNWFloat('BZ.PP.Fuse',0) end
end
function P.Destroy(x,why)
    if not x or x.dead then return end
    local s,e=x.s,x.e
    cancel(x)
    x.dead=true
    s.slots[x.slot]=nil
    if s.focus==x.slot then s.focus=s.slots[1] and 1 or s.slots[2] and 2 or nil end
    if IsValid(e) then
        e.BZParallel=nil
        if why~='lost' then
            if why=='broken' then P.FX('breakup',x) end
            e:Remove()
        end
    end
    if not s.clearing then P.Sync(s) end
end
local function reveal(x,d)
    local q=d:GetAttacker()
    if IsValid(q) and not q:IsPlayer() then q=BZ.PlayerOfBody(q) or q:GetOwner() end
    local s=x.s
    if not S.Live(q) or q==s.p or s.p:IsBot() or BZ.Suppressed(s.p) then return end
    s.marks[q]=CurTime()+C.mark
    net.Start('bz_pp_reveal')
    net.WriteUInt(q:EntIndex(),16); net.WriteUInt(q:UserID(),32); net.WriteFloat(s.marks[q])
    net.Send(s.p)
end
function P.Hurt(x,d)
    if x.dead or d:GetDamage()<=0 then return end
    x.hp=math.max(0,x.hp-d:GetDamage())
    x.e:SetHealth(math.ceil(x.hp))
    if x.hp<=0 then reveal(x,d); P.Destroy(x,'broken') else x.s.dirty=true end
end
local function near(e,b,limit,target)
    local p=e:NearestPoint(b:WorldSpaceCenter())
    local q=b:NearestPoint(p)
    if p:DistToSqr(q)>limit*limit then return false end
    local tr=util.TraceLine({start=e:WorldSpaceCenter(),endpos=b:WorldSpaceCenter(),filter={e,b,target},mask=MASK_SHOT})
    return not tr.Hit and not tr.StartSolid
end
local function fuse(x,t,dt,body)
    local target,e=x.target,x.e
    if target:InVehicle() or pulls[target] and pulls[target]~=x then
        cancel(x); P.Rest(x,dt); return
    end
    if not near(e,body,x.warn and C.invasion.pull+26 or C.invasion.pull,target) then
        cancel(x); P.Chase(x,target,t,dt); return
    end
    if not x.warn then
        if not next(pulls) then hook.Add('SetupMove','BZ.Parallel.Pull',pull) end
        pulls[target]=x
        x.warn=t+C.invasion.fusion; x.s.dirty=true
        e:SetNWFloat('BZ.PP.Fuse',x.warn)
        P.FX('fusion',x,body)
    end
    if t>=x.warn then
        P.FX('merge',x,body)
        P.Destroy(x,'spent')
        if S.Live(target) and not P.Protected(target) then
            BZ.ZCity.Amputate(target,{'larm','rarm','lleg','rleg'})
            if target:Alive() then target:Kill() end
        end
        return
    end
    if body~=target then
        local ph=body:GetPhysicsObject()
        if IsValid(ph) and ph:IsMotionEnabled() then
            local to=e:WorldSpaceCenter()-body:WorldSpaceCenter()
            to.z=0
            ph:ApplyForceCenter(to:GetNormalized()*math.min(850,to:Length()*13)*ph:GetMass())
        end
    end
    local offset=body:GetPos()-e:GetPos()
    if offset:Length2D()<36 then
        P.Rest(x,dt,offset:Angle().y)
    else P.Chase(x,target,t,dt) end
end
local function hunt(x,t,dt,b)
    if not x.warn and not near(x.e,b,C.double.radius,x.target) then P.Chase(x,x.target,t,dt); return end
    if not x.warn then
        x.warn=t+C.double.warning; x.s.dirty=true
        x.e:SetNWFloat('BZ.PP.Fuse',x.warn)
        P.Rest(x,dt)
        P.FX('warning',x,b)
    elseif t>=x.warn then
        local pos=x.e:WorldSpaceCenter()
        P.FX('explode',x)
        P.Destroy(x,'spent')
        blast(x.s.p,pos)
    end
end
local paused={'ends','identity','escape','reload','nextShot','duck','glance','up'}
function P.Update(x,t)
    local s,e,target=x.s,x.e,x.target
    if not IsValid(e) then P.Destroy(x,'lost'); return end
    if x.cut and t>=x.cut then e:RemoveEffects(EF_NOINTERP); x.cut=nil end
    local elapsed=math.max(0,t-x.last)
    x.last=t
    if BZ.TimeStop.world or BZ.Mandom.TemporalBusy() then
        for _,k in ipairs(paused) do if x[k] then x[k]=x[k]+elapsed end end
        if not x.frozen then x.frozen=true; cancel(x); e:SetPlaybackRate(0); s.dirty=true end
        return
    end
    if x.frozen then
        x.frozen=nil; e:SetPlaybackRate(1); s.dirty=true
        if x.carry and x.carry.pose then e:SetNWFloat('BZ.PP.DownEnd',x.identity) end
    end
    if t>=x.ends then fall(x,t); P.Destroy(x,'expired'); return end
    if target and not S.Live(target) then
        if x.slot==3 then P.Destroy(x,'expired'); return end
        P.Retarget(x,nil); target=nil
    end
    local dt=math.min(.1,elapsed)
    if target and (P.Protected(target) or P.Protected(s.p)) then cancel(x); P.Rest(x,dt); return end
    if x.slot~=3 and x.order~=P.O.HUNT then P.Behave(x,t,dt); return end
    if t>=(x.visual or 0) then P.Dress(x); x.visual=t+.25 end
    local b=BZ.Body(target)
    if x.slot==3 then fuse(x,t,dt,b) else hunt(x,t,dt,b) end
end
