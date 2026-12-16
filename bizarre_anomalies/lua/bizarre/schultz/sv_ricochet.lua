local S=BZ.Schultz
local C=S.C
-- Reconcile against the real drum on every rotation, on external
-- unloads and *before* inserting new rounds. A new round cannot inherit
-- the charge of a lost one. Cooldown belongs to the last charge leaving.
function S.Reconcile(s,step)
    local w=s.gun
    if s.six and S.Rounds(w)~=6 then s.six=false end
    if IsValid(w) and w:GetNWBool('BZ.S.Six',false)~=(s.six==true) then
        w:SetNWBool('BZ.S.Six',s.six==true)
    end
    local old=s.special
    s.mask,s.special=S.Align(s.mask,IsValid(w) and w.Drum or {},step or 0)
    if old>0 and s.special==0 then
        s.cd.ricochet=CurTime()+S.Forms[s.form].cooldown.ricochet
    end
    if IsValid(w) and w:GetNWInt('BZ.S.Charges',0)~=s.mask then
        w:SetNWInt('BZ.S.Charges',s.mask)
    end
end
S.active.ricochet=function(s,t)
    if s.special>0 then return S.Reject(s,'already charged') end
    if S.Rounds(s.gun)==0 then return S.Reject(s,'empty drum') end
    if not hg.PhysBullet or not hg.PhysBullet.CreateBullet then return S.Reject(s,'no PhysBullet') end
    -- Charge in place. No deploy, no interruption of another active stance.
    s.mask,s.special=S.Align(63,s.gun.Drum,0)
    return true
end

local frame,work=-1,0
local function finish(b,why)
    b.bzReason=why
    if not b.Removed then b:Die() end
end
local function removed(b)
    local s=b.bzOwner
    if not s then return end
    local why=b.bzReason or 'native'
    s.reasons[why]=(s.reasons[why] or 0)+1
    s.bullets[b]=nil
    b.bzOwner=nil
end
local function stopped(b,_,reason)
    b.bzReason=reason
end
function S.BulletTick(s,t)
    for b,deadline in pairs(s.bullets) do
        if b.Removed then removed(b)
        elseif t>=deadline then finish(b,'time') end
    end
end
function S.ClearBullets(s)
    for b in pairs(s.bullets) do finish(b,'cleanup') end
    s.bullets={}
end
local function effects(s,tr,dir,t)
    if (s.nextImpact or 0)>t then return end
    s.nextImpact=t+.048
    local fx=EffectData()
    fx:SetOrigin(tr.HitPos); fx:SetNormal(tr.HitNormal)
    fx:SetMagnitude(1); fx:SetScale(.6); fx:SetRadius(1)
    util.Effect('Sparks',fx,true,true)
    local line=EffectData()
    line:SetStart(tr.HitPos-dir*math.min(80,tr.StartPos:Distance(tr.HitPos)))
    line:SetOrigin(tr.HitPos)
    util.Effect('Tracer',line,true,true)
    if (s.nextRing or 0)>t then return end
    s.nextRing=t+.095
    sound.Play(C.metal,tr.HitPos,68,math.random(111,128),.63)
end
-- Per-projectile replacement for Class_Bullet:Hit. Native Think dispatches the
-- actual trace damage first and terminates on an organism. CalcHit can choose
-- penetration, so PostRicochet alone cannot force reflection.
local function reflect(b,tr,remaining,speed)
    local s=b.bzOwner
    if not s or s.removed then return finish(b,'cleanup') end
    local t=CurTime()
    if t>=s.bullets[b] then return finish(b,'time') end
    local e=tr.Entity
    if s.reflection and IsValid(e) and e.BZDouble==s and BZ.Revenant.CommandClone(s,e) then return finish(b,"double") end
    -- Physical damage is dispatched before Hit. A successful coin redirect
    -- has already consumed this segment and queued its single continuation.
    if IsValid(e) and e.BZRedirected==true then return finish(b,'redirect') end
    if IsValid(e) and (e.organism or e:IsPlayer() or e:IsNPC() or e:IsRagdoll()) then return finish(b,'organism') end
    if tr.HitSky or tr.AllSolid or tr.StartSolid or tr.MatType==MAT_SLOSH or tr.MatType==MAT_FLESH
        or not tr.HitWorld and not IsValid(e) then return finish(b,'surface') end
    local tick=engine.TickCount()
    if frame~=tick then frame=tick; work=0 end
    if b.bzFrame~=tick then b.bzFrame=tick; b.bzStep=0 end
    if b.bzStep>=C.perTick or b.bzHits>=(s.reflection or C).contacts or work>=C.globalHits then return finish(b,'limit') end
    local n=tr.HitNormal
    local dir=tr.Normal or b.Vel:GetNormalized()
    if n:LengthSqr()<.9 or dir:Dot(n)>=0 or speed<90 then return finish(b,'stalled') end
    b.bzHits=b.bzHits+1; b.bzStep=b.bzStep+1; work=work+1
    s.ricochets=s.ricochets+1
    local out=(dir-n*(2*dir:Dot(n))+VectorRand()*.035):GetNormalized()
    if out:Dot(n)<=0 then out=dir-n*(2*dir:Dot(n)) end
    b.Pos=tr.HitPos+n*.35
    if not s.reflection then b.TraceFilter={s.gun} end -- FORM I can strike its owner
    local after=speed*(s.reflection and s.reflection.keep or .965)
    b:SetVelocity(out*after)
    effects(s,tr,dir,t)
    -- Native Think uses the second return for this frame and the third for
    -- the following frame. Only spend the fraction left after the contact.
    return out,math.max(.01,math.min(remaining,after)*(1-tr.Fraction)),after
end
function S.FireSpecial(s,pose,ammo)
    ammo=ammo or C.ammo
    -- PrimaryShoot already rotated the real drum and will decrement Clip1.
    local w,p=s.gun,s.p
    local src,dir
    if pose then
        src,dir=pose.src,pose.dir
    else
        local _,pos,ang=w:GetTrace(true)
        if not pos or not ang or not hg.PhysBullet then return S.Reject(s,'muzzle unavailable') end
        local wall=util.TraceLine({start=p:EyePos(),endpos=pos,filter={p,w,BZ.Body(p)},mask=MASK_SHOT})
        if wall.Hit or wall.StartSolid then return S.Reject(s,'muzzle obstructed') end
        src,dir=pos,ang:Forward()
    end
    local lifetime=(s.reflection or C).lifetime
    local settings=hg.ammotypeshuy[ammo].BulletSettings
    local b={Src=src,Dir=dir,AmmoType=ammo,Attacker=p,Inflictor=w,
        TraceFilter={p,w,BZ.Body(p)},Num=1,Speed=settings.Speed,Damage=settings.Damage,
        Force=settings.Force/1.5,Distance=settings.Speed*52.5*lifetime*1.2,LifeTime=lifetime,
        -- Client uses the stock Hit implementation, which must stop its
        -- predicted tracer at the first contact. The server sends impact FX
        -- along the actual reflected path and never predicts penetration.
        DieOnHit=true,NoNetworkUpdate=true,
        AirResistMul=.000009,Hit=reflect,
        BZSchultz=true,bzOwner=s,bzHits=0}
    if s.reflection then
        -- PhysBullet dispatches damage BEFORE Hit. Its server trace must
        -- filter the actual live body even when it changes in mid-flight.
        b.NoNetwork=true -- native filter serializer only accepts entities
        b.Penetration=0
        b.PhysPenetrationMul=0
        b.TraceMask=CONTENTS_GRATE and bit.bor(MASK_SHOT,CONTENTS_GRATE) or MASK_SHOT
        b.TraceFilter=function(e)
            if e==p or e==w or e==BZ.Body(p) then return false end
            if pose and pose.ignore and pose.ignore[e] then return false end
            if IsValid(w) and (e==w.fakeGun or e==w.worldModel) then return false end
            return not (IsValid(e) and e.GetOwner and e:GetOwner()==p and (e:IsWeapon() or e:IsRagdoll()))
        end
    end
    S.Launch(s,b)
    return true
end
function S.Launch(s,b)
    b.PostRemove=removed
    b.OnStopped=stopped
    -- CreateBullet runs its first Think synchronously, including removal.
    s.bullets[b]=CurTime()+(s.reflection or C).lifetime
    hg.PhysBullet.CreateBullet(b)
end
