local P,S=BZ.Paradox,BZ.Schultz
local C=P.C.invasion

-- Confirmed shots and double killers share the same owner-local order.
function P.LastHit(s)
    local last,n=nil,0
    for p,id in pairs(s.hits or {}) do
        if id>n and p~=s.p and S.Live(p) then last,n=p,id end
    end
    return last
end

function P.Look(x,point)
    local d=point-(x.e:GetPos()+Vector(0,0,x.low and 40 or 62))
    local a=d:Angle()
    local yaw=d:Length2D()>1 and a.y or x.e:GetAngles().y
    x.head=math.Clamp(math.AngleDifference(yaw,x.e:GetAngles().y),-48,48)
    x.aimPitch=math.Clamp(math.AngleDifference(0,a.p),-36,36)
    return yaw
end
local function seen(x,p,eyes)
    if p.organism.otrub then return false end
    local center=x.e:WorldSpaceCenter()
    local offset=center-eyes
    if offset:LengthSqr()>C.sight^2 then return false end
    local dir=p:EyeAngles():Forward()
    local fov=p:GetFOV()
    local angle=math.Clamp(fov>0 and fov*.5 or 45,12,60)
    local dot=math.cos(math.rad(angle))
    local filter={p,BZ.Body(p),x.e,S.Held(p)}
    -- A low sill may hide the torso while leaving the face exposed.
    for i=1,2 do
        local point=i==1 and center or x.e:GetPos()+Vector(0,0,62)
        if dir:Dot((point-eyes):GetNormalized())>=dot then
            if P.traces<1 then return nil end
            P.traces=P.traces-1
            local tr=util.TraceLine({start=eyes,endpos=point,filter=filter,mask=MASK_VISIBLE})
            if not tr.Hit and not tr.StartSolid then return true end
        end
    end
    return false
end
function P.Watch(x,t)
    local p=x.target
    if t>=(x.observe or 0) then
        local eyes=S.Eyes(p)
        local visible=seen(x,p,eyes)
        x.observe=t+C.observe
        x.eyes=eyes
        if visible==nil then x.observe=t
        elseif x.seen==nil then x.seen=visible
        elseif x.seen==visible then x.transition=nil
        elseif not x.transition then x.transition=t
        elseif t-x.transition>=C.hysteresis then x.seen=visible; x.transition=nil end
    end
    local walk,slow=p:GetWalkSpeed(),p:GetSlowWalkSpeed()
    x.speed=math.min(walk,x.seen and slow or walk)
    if x.e:IsOnFire() then x.e:Extinguish() end
end

-- Nearest hunter wins. Only an amplitude is disclosed, never a bearing,
-- entity id or position. Stopping one hunt cannot silence a different one.
local listening={}
local nextMix=0
local function gain(p,v)
    if v==(listening[p] or 0) then return end
    listening[p]=v>0 and v or nil
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_pp_proximity'); net.WriteUInt(v,8); net.Send(p)
end
function P.Silence()
    for p in pairs(listening) do gain(p,0) end
    nextMix=0
end
local mix={}
function P.Proximity(t,force)
    if not force and nextMix>t then return end
    nextMix=t+.18
    for _,s in pairs(P.owners) do
        local x=s.hunter
        if x and not x.dead and IsValid(x.e) and S.Live(x.target) and not x.target:IsBot() then
            local d=x.e:GetPos():Distance(BZ.Body(x.target):GetPos())
            local closeness=math.max(0,1-d/C.warningRange)
            if closeness>0 then
                mix[x.target]=math.max(mix[x.target] or 0,1+math.floor(254*closeness^2))
            end
        end
    end
    for p in pairs(listening) do if not mix[p] then gain(p,0) end end
    for p,v in pairs(mix) do gain(p,v); mix[p]=nil end
end
-- Damage is vetoed upstream. A short spark and a projected deflection
-- use the effect system only, never the Z-City projectile factory.
function P.Spark(x,d)
    local t=CurTime()
    if not d:IsBulletDamage() or t<(x.spark or 0) then return end
    x.spark=t+.055
    local pos=d:GetDamagePosition()
    local center=x.e:WorldSpaceCenter()
    if pos:DistToSqr(center)>65^2 then pos=center end
    local normal=(pos-center):GetNormalized()
    if normal:LengthSqr()<.01 then normal=-x.e:GetForward() end
    local incoming=d:GetDamageForce():GetNormalized()
    local bounce=incoming-normal*(2*incoming:Dot(normal))
    local data=EffectData()
    data:SetOrigin(pos)
    data:SetNormal((bounce+normal*.42):GetNormalized())
    data:SetMagnitude(1); data:SetScale(1); data:SetRadius(2)
    util.Effect('MetalSpark',data,true,true)
    local endpt=pos+(bounce+normal*.42):GetNormalized()*54
    local tr=util.TraceLine({start=pos,endpos=endpt,filter=x.e,mask=MASK_SHOT})
    if not tr.StartSolid then
        data:SetStart(pos); data:SetOrigin(tr.HitPos)
        util.Effect('Tracer',data,true,true)
    end
end
