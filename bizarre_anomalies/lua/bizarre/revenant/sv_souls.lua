local S,R=BZ.Schultz,BZ.Revenant
local C=R.C
local parts={{'R_Forearm','rarm'},{'L_Forearm','larm'},{'R_Calf','rleg'},{'L_Calf','lleg'},{'Head1'}}
local function filter(p,w)
    local f={p,BZ.Body(p)}
    if IsValid(w) then
        f[#f+1]=w
        if IsValid(w.worldModel) then f[#f+1]=w.worldModel end
        if IsValid(w.fakeGun) then f[#f+1]=w.fakeGun end
    end
    return f
end
function R.Focus(p)
    local src=S.Eyes(p)
    local tr=util.TraceLine({start=src,endpos=src+p:GetAimVector()*C.range,mask=MASK_SHOT,filter=filter(p,S.Held(p))})
    local q=BZ.PlayerOfBody(tr.Entity)
    if not tr.StartSolid and q and q~=p and S.Live(q) and not S.Hidden(q) then return q end
end
local function armed(s,t)
    local p,w=s.p,s.gun
    return R.Personal(p,w) and S.Held(p)==w and S.Control(p,t) and not p.organism.rarmamputated
        and not w.reload and not w.ReloadNext and not w.deploy and w:CanUse() and s.special==0
        and not s.quick and not s.assist and not BZ.Suppressed(p)
end
local function warn(s,x,ends)
    if not IsValid(x.target) then return end
    net.Start('bz_rev_warn')
    net.WriteUInt(s.p:UserID(),32)
    net.WriteFloat(ends)
    net.Send(x.target)
end
function R.Abort(s)
    local x=s.souls
    if not x then return end
    s.souls=nil
    if not x.index and IsValid(s.p) then warn(s,x,0) end
    if not s.removed then R.Sync(s) end
end
function R.Lock(s,t)
    if not armed(s,t) or S.Rounds(s.gun)~=5 or s.gun:Clip1()~=5 then return false end
    local q=R.Focus(s.p)
    if not q then R.Sync(s,R.cue.miss); return false end
    local x={target=q,ends=t+C.lockTime,next=t}
    s.souls=x
    warn(s,x,x.ends)
    return true
end
local function take(s,w,t)
    if w.Drum[1]~=1 or w:Clip1()<1 then return false end
    w.Drum[1]=-1
    w:ShiftDrum(1)
    w.BZRRound=nil
    R.Commit(s)
    w:SetLastShootTime(t)
    w.Primary.Next=t+C.shotInterval
    w:SetNextPrimaryFire(w.Primary.Next)
    return true
end
-- A target can die and respawn between two ticks.
function R.ForgetLocks(p)
    for _,s in pairs(R.owners) do
        if s.souls and s.souls.target==p then R.Abort(s) end
    end
end

function R.SoulsTick(s,t)
    local x=s.souls
    local q,p,w=x.target,s.p,s.gun
    if not S.Live(q) or S.Hidden(q) or not armed(s,t) then return R.Abort(s) end
    if not x.index and not p:KeyDown(IN_USE) then return R.Abort(s) end
    if t<x.next or R.actorBudget<=0 then return end
    R.actorBudget=R.actorBudget-1
    if not x.index then
        if S.Rounds(w)~=5 or w:Clip1()~=5 or R.Focus(p)~=q then return R.Abort(s) end
        if t<x.ends then x.next=math.min(t+.04,x.ends); return end
    end
    local index=x.index or 1
    local part=parts[index]
    local body=BZ.Body(q)
    local point=S.BonePoint(body,part[1])
    local src=BZ.Body(p)==p and p:EyePos() or S.BonePoint(BZ.Body(p),'R_Hand')
    if not point or not src then return R.Abort(s) end
    local dir=(point-src):GetNormalized()
    local tr=util.TraceLine({start=src,endpos=point+dir*2,mask=MASK_SHOT,filter=filter(p,w)})
    if tr.StartSolid or tr.Entity~=body then return R.Abort(s) end
    if BZ.WOU.owners[q] and BZ.WOU.BeforeShot(p,w,t,true,dir,q) then return R.Abort(s) end
    if s.souls~=x or not armed(s,t) or w.Drum[1]~=1 then return R.Abort(s) end
    if not x.index then
        warn(s,x,0)
        s.cd.souls=t+C.cooldown.souls
    end
    x.index=index+1; x.next=t+C.shotInterval
    if not take(s,w,t) then return R.Abort(s) end
    local ang=dir:Angle()
    p:SetEyeAngles(ang)
    net.Start('bz_rev_cut'); net.WriteAngle(ang); net.Send(p)
    S.ShotFlash(s,{src=src,dir=dir,tr=tr})
    -- Same localized trace dispatch as the base physical projectile.
    -- Do not amputate on a cancelled, reflected or absorbed hit.
    local meta=hg.ammotypeshuy[C.ammo].BulletSettings
    local d=DamageInfo()
    d:SetDamage(meta.Damage); d:SetDamageType(DMG_BULLET)
    d:SetDamagePosition(tr.HitPos); d:SetAmmoType(w:GetPrimaryAmmoType())
    d:SetAttacker(p); d:SetInflictor(w)
    d:SetDamageForce(dir*(game.GetAmmoForce(w:GetPrimaryAmmoType())*meta.Force/1.5))
    x.hit=d; x.body=body; x.limb=part[2]
    body:DispatchTraceAttack(d,tr,dir)
    x.hit=nil
    R.Confirmed(s,point)
    if index==5 or not S.Live(q) then R.Abort(s) end
end
-- Source can copy CTakeDamageInfo during DispatchTraceAttack. Correlate
-- synchronously by the specific body, attacker and personal SWEP instead.
function R.Wound(q,d,_,body,harm)
    if harm and harm>0 then R.SoulsDamage(body,d,true) end
end
function R.SoulsDamage(body,d,taken)
    if not taken or d:GetDamage()<=0 then return end
    local s=R.owners[d:GetAttacker()]
    local x=s and s.souls
    if not x or not x.hit or d:GetInflictor()~=s.gun or x.body~=body or not x.limb or not S.Live(x.target) then return end
    local org=x.target.organism
    local key=x.limb
    x.limb=nil
    if not org[key..'amputated'] then hg.organism.AmputateLimb(org,key) end
end
