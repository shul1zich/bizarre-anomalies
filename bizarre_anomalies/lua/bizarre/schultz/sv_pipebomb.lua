local S=BZ.Schultz
local C=S.C
local function nearby(s,src)
    local candidates={}
    for _,q in ipairs(player.GetAll()) do
        if q~=s.p and S.Live(q) then
            local body=BZ.Body(q)
            local pos=body:WorldSpaceCenter()
            local dist=src:DistToSqr(pos)
            if dist<C.bombRadius^2 then
                candidates[#candidates+1]={p=q,body=body,dist=dist,pos=pos}
            end
        end
    end
    table.sort(candidates,function(a,b) return a.dist<b.dist end)
    s.bombTarget=nil
    for i=1,math.min(#candidates,C.bombCandidates) do
        if s.budget then
            if s.budget.candidates<=0 then break end
            s.budget.candidates=s.budget.candidates-1
        end
        local c=candidates[i]
        for _,pt in ipairs({c.pos,c.body==c.p and c.p:EyePos() or c.body:GetPos()}) do
            local tr=util.TraceLine({start=src,endpos=pt,filter=s.bomb,mask=MASK_SHOT})
            if not tr.StartSolid and not tr.AllSolid and (not tr.Hit or tr.Entity==c.body or tr.Entity==c.p) then
                s.bombTarget=c.p
                return pt-src
            end
        end
        s.blind=s.blind+1
        s.refusal='bomb visibility blocked'
    end
end
function S.Bounce(v,n,delta,index)
    if v:Dot(n)>0 then n=-n end
    local out=(v-n*(2*v:Dot(n))):GetNormalized()
    if delta then
        local toward=delta:GetNormalized()
        local tangent=toward-n*toward:Dot(n)
        local biased=tangent+n*math.max(.44,toward:Dot(n))
        out=(out*.27+biased:GetNormalized()*.88):GetNormalized()
    end
    local keep=math.max(.55,.965-.036*math.max(0,index-3))
    return out*math.min(850,v:Length()*keep)
end
function S.BombTick(s,t)
    if not s.bomb then return end
    if not IsValid(s.bomb) or s.bomb.Exploded then
        -- A native dud stays in the scene with Exploded=true. It no longer
        -- owns the charge and must not retain this player's callback.
        if IsValid(s.bomb) then s.bomb.PhysicsCollide=s.metal end
        s.bomb=nil; s.metal=nil; s.contact=nil
        if not s.budget then S.Sync(s) end
        return
    end
    local hit=s.contact
    if not hit then return end
    s.contact=nil
    local e=s.bomb
    local phys=e:GetPhysicsObject()
    if e.Exploded or not IsValid(phys) or e:IsPlayerHolding() then return end
    local dir=nearby(s,e:GetPos())
    s.bounces=s.bounces+1
    phys:SetVelocity(S.Bounce(hit.v,hit.n,dir,s.bounces))
end
function S.ThrowPipe(s,t,direction)
    if IsValid(s.bomb) then return S.Reject(s,'bomb active') end
    local p=s.p
    local body=BZ.Body(p)
    local src,dir=p:EyePos(),direction or p:GetAimVector()
    if body~=p then
        src=S.BonePoint(body,p.organism.rarmamputated and 'L_Hand' or 'R_Hand')
        if not src then return S.Reject(s,'throw blocked') end
    end
    local tr=util.TraceHull({start=src,endpos=src+dir*26,filter=body==p and p or {p,body,s.gun},
        mins=Vector(-4,-4,-4),maxs=Vector(4,4,4),mask=MASK_SOLID})
    if tr.Hit or tr.StartSolid then return S.Reject(s,'throw blocked') end
    local e=ents.Create('ent_hg_grenade_pipebomb')
    if not IsValid(e) then return false end
    e:SetPos(tr.HitPos); e:SetAngles(dir:Angle()); e:SetOwner(p)
    e.owner=p; e.owner2=p; e.team=p:Team(); e.steamid=p:SteamID()
    e:Spawn()
    local phys=e:GetPhysicsObject()
    if not IsValid(phys) or not e.Arm then e:Remove(); return false end
    e.CreateTime=t
    e:Arm(t)
    phys:SetVelocity(dir*720+body:GetVelocity())
    p:AnimRestartGesture(GESTURE_SLOT_GRENADE,ACT_HL2MP_GESTURE_RANGE_ATTACK_GRENADE,true)
    s.bomb=e; s.bounces=0; s.blind=0; s.bombTarget=nil
    -- The base collision method only plays a metal sound. Rate-limit it on
    -- this instance. Never change physics in the simulation callback itself.
    local nextSound,nextHit=0,0
    local metal=e.PhysicsCollide
    s.metal=metal
    e.PhysicsCollide=function(ent,data,other)
        if ent~=s.bomb or data.Speed<52 then return end
        local now=CurTime()
        if now>=nextSound then
            nextSound=now+.10
            if metal then metal(ent,data,other) else ent:EmitSound(C.metal,68) end
        end
        if now<nextHit or s.bounces>=C.bombContacts or s.contact then return end
        if IsValid(data.HitEntity) and (data.HitEntity:IsPlayer() or data.HitEntity:IsRagdoll() or data.HitEntity:IsNPC()) then return end
        nextHit=now+.035
        s.contact={v=data.OurOldVelocity,n=data.HitNormal}
    end
    return true
end
S.active.pipe=function(s,t) return S.ThrowPipe(s,t) end
