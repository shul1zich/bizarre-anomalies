local S=BZ.Schultz
local C=S.C
function S.SetSpecial(s,n)
    s.special=n
    if IsValid(s.gun) then s.gun:SetNWBool('BZ.S.Special',n>0) end
    S.Sync(s)
end
S.active.ricochet=function(s,t)
    if s.special>0 or s.waiting then return S.Reject(s,'already charged') end
    if not hg.PhysBullet or not hg.PhysBullet.CreateBullet then return S.Reject(s,'no PhysBullet') end
    if not S.Draw(s,t) then return false end
    if S.Rounds(s.gun)==6 and not s.gun.reload then S.SetSpecial(s,6)
    else s.waiting=true end
    return true
end
function S.Reloaded(s)
    local charged=s.waiting
    s.waiting=nil
    S.Activity(s,CurTime())
    -- Opening another drum ends an existing charge, never topping it up.
    S.SetSpecial(s,charged and S.Rounds(s.gun)==6 and 6 or 0)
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
    if IsValid(e) and (e.organism or e:IsPlayer() or e:IsNPC() or e:IsRagdoll()) then return finish(b,'organism') end
    if tr.HitSky or tr.AllSolid or tr.StartSolid or tr.MatType==MAT_SLOSH or tr.MatType==MAT_FLESH
        or not tr.HitWorld and not IsValid(e) then return finish(b,'surface') end
    local tick=engine.TickCount()
    if frame~=tick then frame=tick; work=0 end
    if b.bzFrame~=tick then b.bzFrame=tick; b.bzStep=0 end
    if b.bzStep>=C.perTick or b.bzHits>=C.contacts or work>=C.globalHits then return finish(b,'limit') end
    local n=tr.HitNormal
    local dir=tr.Normal or b.Vel:GetNormalized()
    if n:LengthSqr()<.9 or dir:Dot(n)>=0 or speed<90 then return finish(b,'stalled') end
    b.bzHits=b.bzHits+1; b.bzStep=b.bzStep+1; work=work+1
    s.ricochets=s.ricochets+1
    local out=(dir-n*(2*dir:Dot(n))+VectorRand()*.035):GetNormalized()
    if out:Dot(n)<=0 then out=dir-n*(2*dir:Dot(n)) end
    b.Pos=tr.HitPos+n*.35
    b.TraceFilter={s.gun} -- the shooter can now be struck
    local after=speed*.965
    b:SetVelocity(out*after)
    effects(s,tr,dir,t)
    -- Native Think uses the second return for this frame and the third for
    -- the following frame. Only spend the fraction left after the contact.
    return out,math.max(.01,math.min(remaining,after)*(1-tr.Fraction)),after
end
function S.FireSpecial(s)
    -- PrimaryShoot already rotated the real drum and will decrement Clip1.
    local w,p=s.gun,s.p
    S.SetSpecial(s,s.special-1)
    local _,src,ang=w:GetTrace(true)
    if not src or not ang or not hg.PhysBullet then return S.Reject(s,'muzzle unavailable') end
    local wall=util.TraceLine({start=p:EyePos(),endpos=src,filter={p,w,BZ.Body(p)},mask=MASK_SHOT})
    if wall.Hit or wall.StartSolid then return S.Reject(s,'muzzle obstructed') end
    local settings=hg.ammotypeshuy[C.ammo].BulletSettings
    local b={Src=src,Dir=ang:Forward(),AmmoType=C.ammo,Attacker=p,Inflictor=w,
        TraceFilter={p,w,BZ.Body(p)},Num=1,Speed=settings.Speed,Damage=settings.Damage,
        Force=settings.Force/1.5,Distance=settings.Speed*52.5*C.lifetime*1.2,LifeTime=C.lifetime,
        -- Client uses the stock Hit implementation, which must stop its
        -- predicted tracer at the first contact. The server sends impact FX
        -- along the actual reflected path and never predicts penetration.
        DieOnHit=true,NoNetworkUpdate=true,
        AirResistMul=.000009,Hit=reflect,PostRemove=removed,OnStopped=stopped,
        BZSchultz=true,bzOwner=s,bzHits=0}
    -- CreateBullet runs its first Think synchronously, including removal.
    s.bullets[b]=CurTime()+C.lifetime
    hg.PhysBullet.CreateBullet(b)
end
