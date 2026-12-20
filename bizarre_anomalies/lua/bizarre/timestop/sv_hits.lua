local T=BZ.TimeStop
local C=T.C
local function owner(ent)
    if not IsValid(ent) then return end
    if ent:IsPlayer() then return ent end
    return BZ.PlayerOfBody(ent)
end
local accepted=bit.bor(DMG_BULLET,DMG_BUCKSHOT,DMG_SLASH,DMG_CLUB,DMG_BLAST,DMG_ENERGYBEAM,DMG_SNIPER)
local passive=bit.bor(DMG_FALL,DMG_DROWN,DMG_POISON,DMG_SLOWBURN,DMG_DROWNRECOVER,DMG_CRUSH)
-- Only the post-injury event includes Z-City's computed harm (including wound bleed).
-- Settle on the next server frame to reject lethal hits and organism replacement.
function T.Injury(victim,dmg,_,body,harm)
    if T.releasing or T.world or BZ.Damage.IsReplaying() then return end
    local p=owner(body) or owner(victim)
    local s=T.owners[p]
    if not s or not T.Live(p) or BZ.Suppressed(p) or dmg:GetDamage()<=0 or (harm or 0)<=0 then return end
    if not dmg:IsDamageType(accepted) or dmg:IsDamageType(passive) then return end
    local a=dmg:GetAttacker()
    if not IsValid(a) then return end
    if not a:IsPlayer() and not a:IsNPC() then a=owner(a) or a:GetOwner() end
    if not IsValid(a) or a==p or not (a:IsPlayer() or a:IsNPC()) then return end
    local points=math.min(C.maxPerHit,dmg:GetDamage()*.65+math.min(harm*100,dmg:GetDamage()*2)*.35)
    local q=T.prep
    if q and q.owner==p then
        q.impact=q.impact+points
        if q.impact>=C.interrupt then T.Interrupt() end
    end
    if s.pending and s.organism==p.organism then s.pending=s.pending+points; return end
    s.pending,s.organism=points,p.organism
    timer.Simple(0,function()
        if T.owners[p]~=s or not s.pending then return end
        local amount,org=s.pending,s.organism
        s.pending,s.organism=nil,nil
        if T.Live(p) and p.organism==org and org.alive and not BZ.Suppressed(p) then T.Add(p,amount) end
    end)
end

function T.Tracer(q,pos,dir,shooter)
    if not pos or not dir or dir:LengthSqr()<.001 or q.count>=256 then return end
    q.count=q.count+1
    local unit=dir:GetNormalized()
    local tr=util.TraceLine({start=pos,endpos=pos+unit*22,mask=MASK_SHOT,filter=shooter})
    local tip=tr.HitPos-unit*math.min(1,tr.Fraction*22)
    net.Start('bz_ts_trace',true); net.WriteVector(tip); net.WriteNormal(unit); net.SendPVS(tip)
end
function T.Fire(ent,b)
    local q=T.world
    if not q then return end
    -- PhysBullet replacement, if earlier in the hook order, has already consumed
    -- this event. Otherwise replay through EntityFireBullets once at release.
    local shot={}
    for k,v in pairs(b) do
        if isvector(v) then shot[k]=Vector(v)
        elseif k=='Filter' and istable(v) then shot[k]=table.Copy(v)
        else shot[k]=v end
    end
    shot.DisableLagComp=true
    q.hits[#q.hits+1]={ent=ent,shot=shot,lua=ent.FireLuaBullets and (b.MaxPenLen or b.Diameter or isnumber(b.Spread))}
    T.Tracer(q,shot.Src,shot.Dir,shot.Attacker or ent)
    return false
end

-- DamageInfo() can be shared/reused by the engine. Store values, never userdata.
local fields={'Damage','DamageType','DamageForce','DamagePosition','ReportedPosition','AmmoType','DamageCustom','MaxDamage','BaseDamage'}
function T.Damage(ent,dmg)
    local q=T.world
    if not q or not IsValid(ent) or dmg:GetDamage()<=0 or BZ.Damage.IsReplaying() then return end
    local p=owner(ent)
    if p and not T.Frozen(p) then return end
    local h={ent=ent,p=p,org=p and p.organism,a=dmg:GetAttacker(),inf=dmg:GetInflictor(),values={}}
    for _,k in ipairs(fields) do
        local get=dmg['Get'..k]
        if get and dmg['Set'..k] then h.values[k]=get(dmg) end
    end
    q.hits[#q.hits+1]=h
    dmg:SetDamage(0); dmg:SetDamageForce(vector_origin)
    return true
end
function T.Replay(h)
    local e=h.ent
    if not IsValid(e) then return end
    if h.shot then
        if h.lua then e:FireLuaBullets(h.shot) else e:FireBullets(h.shot) end
        return
    end
    if h.p and (not T.Live(h.p) or h.p.organism~=h.org or (e~=h.p and BZ.Body(h.p)~=e)) then return end
    local d=DamageInfo()
    for _,k in ipairs(fields) do
        local v=h.values[k]
        if v~=nil then d['Set'..k](d,v) end
    end
    d:SetAttacker(IsValid(h.a) and h.a or game.GetWorld())
    d:SetInflictor(IsValid(h.inf) and h.inf or d:GetAttacker())
    e:TakeDamageInfo(d)
end
