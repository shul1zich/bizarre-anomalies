local P,S=BZ.Paradox,BZ.Schultz
local up=Vector(0,0,1)
local function solid(pos,mins,maxs,filter)
    if not util.IsInWorld(pos) then return true end
    local h=util.TraceHull({start=pos,endpos=pos,mins=mins,maxs=maxs,mask=MASK_PLAYERSOLID,filter=filter})
    return h.StartSolid or h.AllSolid or h.Hit
end
-- Check support rather than snapping either participant to an arbitrary nearby point.
local function ground(pos,filter,above,below)
    local tr=util.TraceLine({start=pos+up*above,endpos=pos-up*below,filter=filter,mask=MASK_PLAYERSOLID})
    if not tr.Hit or tr.StartSolid or tr.HitSky or tr.HitNormal.z<.68 then return end
    if IsValid(tr.Entity) and (tr.Entity:IsPlayer() or tr.Entity:IsRagdoll() or tr.Entity.BZParallel) then return end
    return tr.HitPos+up
end
function P.SpawnPoint(p)
    local body=BZ.Body(p)
    local origin=body:GetPos()
    local filter={p,body}
    for _,offset in ipairs({0,52,-52,98,-98,160}) do
        local dir=Angle(0,p:EyeAngles().y+offset,0):Forward()
        local pos=ground(origin+dir*72,filter,32,74)
        if pos and not solid(pos,P.mins,P.maxs,filter) and P.OnMesh(pos) then
            local tr=util.TraceHull({start=body:WorldSpaceCenter(),endpos=pos+up*35,filter=filter,
                mins=Vector(-12,-12,-12),maxs=Vector(12,12,12),mask=MASK_PLAYERSOLID})
            if not tr.Hit and not tr.StartSolid then return pos end
        end
    end
end
-- Z-City CreateFake uses a hidden, non-moving prop linked to the active SWEP.
local function handProp(body)
    local gun=body.fakeGun
    if IsValid(gun) and IsValid(gun.fakeOwner) and gun.fakeOwner.fakeGun==gun then return gun end
end
function P.Aim(p,order,exact,redirect)
    local b=BZ.Body(p)
    local src=S.Eyes(p)
    local dir=p:EyeAngles():Forward()
    local filter={p,b,S.Held(p)}
    local gun=handProp(b)
    if gun then filter[#filter+1]=gun end
    if order then for _,x in pairs(P.owners[p].slots) do filter[#filter+1]=x.e end end
    local own=not order and P.Select(P.owners[p].slots,src,dir) or 0
    local target,tr=P.Pick(p,src,dir,filter,not exact and not (redirect and own>0))
    if order then return target,tr end
    return target,own
end
-- A dive has one visible position: the physics body. Stand only over
-- navigable support with a clear cylinder and no wall between it and the rag.
local footing={vector_origin,Vector(34,0,0),Vector(-34,0,0),Vector(0,34,0),Vector(0,-34,0),
    Vector(35,35,0),Vector(-35,35,0),Vector(35,-35,0),Vector(-35,-35,0)}
function P.Landing(x,wide)
    local rag=x.dive.rag
    if not IsValid(rag) then return end
    local src=rag:WorldSpaceCenter()
    local filter={rag,x.e}
    for i=1,wide and #footing or 5 do
        local offset=footing[i]
        local dest=ground(src+offset,filter,18,72)
        if dest and not solid(dest,P.mins,P.maxs,filter) and P.OnMesh(dest) then
            local tr=util.TraceLine({start=src,endpos=dest+up*30,filter=filter,mask=MASK_PLAYERSOLID})
            if not tr.Hit and not tr.StartSolid then return dest end
        end
    end
end
function P.SwapPlan(s,x,save)
    local p=s.p
    if not x or x.inv or x.dead or not IsValid(x.e) or x.hp<=0 or BZ.TimeStop.world or BZ.Mandom.TemporalBusy() or p:InVehicle() then return end
    local body=BZ.Body(p)
    local filter={p,body,x.e}
    local rag=body~=p
    local gun=rag and handProp(body)
    if gun then filter[#filter+1]=gun end
    local from=body:GetPos()
    local dest=x.e:GetPos()
    if x.dive then
        dest=P.Landing(x)
        if not dest then return end
        filter[#filter+1]=x.dive.rag
    end
    local source=rag and ground(from,filter,8,66) or from
    if not ground(dest,filter,3,14) or solid(dest,P.mins,P.maxs,filter) then return end
    if save then
        -- Nothing travels back on LAST CHANCE. Only the exit must fit.
        source=source or from
    elseif not source or not ground(source,filter,3,14) or solid(source,P.mins,P.maxs,filter)
        or source:DistToSqr(dest)<34^2 then return end
    local plan={old=source,to=dest,view=p:EyeAngles(),seq=p:GetSequence(),cycle=p:GetCycle(),rag=rag}
    if rag then
        if constraint.HasConstraints(body) then return end
        -- Never Spawn inside the damage router. A manual exchange can
        -- stand up using Z-City, including its organism and restraint vetoes.
        if not save and hg and hg.FakeUp and p.FakeRagdoll==body and p.organism and not p.organism.otrub
            and hook.Run('Should Fake Up',p)==nil then
            local lo,hi=p:GetHull()
            if solid(dest,lo,hi,filter) then return end
            plan.rise=body
            return plan
        end
        local delta=dest-source
        plan.parts=BZ.Erasure.RagParts(body)
        if #plan.parts==0 then return end
        for _,part in ipairs(plan.parts) do
            local ph=part.ph
            if not ph:IsMotionEnabled() or solid(part.pos+delta,part.mins,part.maxs,filter) then return end
            part.to=part.pos+delta
        end
        if gun and gun:GetMoveType()==MOVETYPE_NONE then
            plan.gun=gun; plan.hand=gun:GetPos()+delta
            if solid(plan.hand,gun:OBBMins(),gun:OBBMaxs(),filter) then return end
        end
        plan.to=from+delta
    else
        local lo,hi
        if p:Crouching() then lo,hi=p:GetHullDuck() else lo,hi=p:GetHull() end
        if solid(dest,lo,hi,filter) then return end
    end
    return plan
end
function P.Exchange(s,x,plan,t,save)
    local p,e=s.p,x.e
    local carry=not save and P.Capture(p,plan,t)
    if plan.rise then
        if p.FakeRagdoll~=plan.rise or not hg.FakeUp(p,true,true) or IsValid(p.FakeRagdoll) then return false end
        if x.dead or not IsValid(e) or s.removed or not p:Alive() then return false end
    end
    if x.dive then P.EndDive(x) end
    if x.rising then
        x.rising=nil; e:SetNWFloat('BZ.PP.DownEnd',0); e:SetNetVar('BZ.PP.Down',false)
    end
    if BZ.WOU then BZ.WOU.Displaced(p) end
    -- Suppress Source interpolation between the two unrelated positions.
    if not save and EF_NOINTERP and not e:IsEffectActive(EF_NOINTERP) then
        e:AddEffects(EF_NOINTERP); x.cut=t+.12
    end
    if not save then e:SetPos(plan.old) else e:SetNotSolid(true) end
    if plan.parts then
        for _,part in ipairs(plan.parts) do part.ph:SetPos(part.to); part.ph:Wake() end
    end
    if IsValid(plan.gun) then plan.gun:SetPos(plan.hand) end
    p:SetPos(plan.to)
    if plan.rise then p:SetEyeAngles(plan.view) end
    if carry then P.Continue(x,carry,t) end
    return true
end
