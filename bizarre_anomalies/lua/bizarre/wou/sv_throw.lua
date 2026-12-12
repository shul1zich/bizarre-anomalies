-- Only HG hand throws. Capturing creation inside the native Throw call lets
-- us examine the fully initialized original before the first physics step.
local W,C=BZ.WOU,BZ.WOUConfig
local classes={ent_hg_grenade=true,ent_hg_grenade_impact=true,ent_hg_grenade_m67=true,ent_hg_grenade_type59=true,
    ent_hg_grenade_rgd5=true,ent_hg_grenade_hl2grenade=true,ent_hg_grenade_shg=true,ent_hg_grenade_flashbang=true,ent_hg_grenade_pipebomb=true,
    ent_hg_smokenade=true,ent_hg_molotov=true}
local capture
function W.ObserveThrow(e)
    if not IsValid(e) then return end
    if capture and e:GetClass()==capture.class then
        capture.ent=e
        if capture.ignore then e.BZWOUHandled=true; return end
        e.BZWOUThrower=capture.p
    end
    if e:GetClass()=='ent_throwable' or classes[e:GetClass()] then
        W.throwables[e]={born=CurTime(),kind=classes[e:GetClass()] and 'grenade' or 'throwable'}
    end
end
function W.ClearThrow(p)
    local r=W.throws[p]
    if not r then return end
    W.throws[p]=nil
    if IsValid(r.w) and r.w.Throw==r.wrapper then r.w.Throw=r.raw end
end
function W.CheckThrows()
    for p,r in pairs(W.throws) do
        if not W.Live(p) or not IsValid(r.w) or p:GetActiveWeapon()~=r.w or r.w:GetOwner()~=p then W.ClearThrow(p) end
    end
end

local function note(a,e,status,vel,changed)
    local function xyz(v) return string.format('(%.1f %.1f %.1f)',v.x,v.y,v.z) end
    a.projectile=e:GetClass()..' / '..status..' '..xyz(vel)..(changed and ' -> '..xyz(changed) or '')
    if W.Debugging() then print('[BZR WOU] '..a.projectile) end
end
function W.SlipChance(score)
    if score>=100 then return 0.7 elseif score>=75 then return 0.5
    elseif score>=60 then return 0.35 elseif score>=45 then return 0.2 end
    return 0
end
W.Register{id='grenade_slip',category='context',tier=2,min=45,short=true,cooldown=15,trigger='grenade',
    check=function(x)
        if x.trigger~='grenade' then
            if x.force then return true end
            return false,'waiting for live throw'
        end
        local g=x.v.throw
        if not g or not IsValid(g.ent) or g.ent.owner~=x.p or not IsValid(g.ph) then return false,'throw expired' end
        return true
    end,
    run=function(x)
        x.v.throw.ent.BZWOUReflected=true
        if x.v.throw.ph.Wake then x.v.throw.ph:Wake() end
        local vel=Vector(0,0,-12)
        x.v.throw.ph:SetVelocity(vel)
        note(x.a,x.v.throw.ent,'slip applied',x.v.throw.vel,vel)
        return true
    end}

local function reflect(x)
    local g=x.v.throw
    if not g or not IsValid(g.ent) or not IsValid(g.ph) or g.ent.BZWOUReflected then return false end
    g.ent.BZWOUReflected=true
    local delay=g.ent:GetClass()=='ent_throwable' and 0.10 or 0.035
    W.redirects[g.ent]={a=x.a,p=x.p,at=x.now+delay,expires=x.now+0.45,speed=g.speed,vel=g.vel}
    note(x.a,g.ent,'return prepared',g.vel)
    x.a.path='projectile / return scheduled'; x.a.source=g.ent:GetClass()
    return true
end
local function returnEvent(id,kind)
    W.Register{id=id,category='context',tier=2,min=45,short=true,cooldown=10,trigger=kind,
        check=function(x)
            if x.trigger~=kind then return x.force==true,nil end
            local g=x.v.throw
            return g~=nil and IsValid(g.ent) and IsValid(g.ph) and not g.ent.BZWOUReflected,'no live projectile'
        end,run=reflect}
end
returnEvent('return_to_sender','grenade')
returnEvent('returning_weapon','throwable')

local function threat(g,p,target,now)
    if not W.Live(target) or p==target then return end
    local body=BZ.Body(target)
    local delta=body:WorldSpaceCenter()-g.pos
    local along=delta:Dot(g.dir)
    if along<0 or along>1800 then return end
    if g.dir:Dot(delta:GetNormalized())>0.88 and delta:Length()<1200 then
        local tr=util.TraceLine({start=g.pos,endpos=body:WorldSpaceCenter(),filter={p,BZ.Body(p),g.ent},mask=MASK_SOLID})
        if not tr.Hit or tr.Entity==target or tr.Entity==body then return math.max(0.01,along/g.speed) end
    end
    local time=along/g.speed
    if time>C.Horizon then return end
    local from=g.pos
    for i=1,4 do
        local t=time*i/4
        local pt=g.pos+g.vel*t+W.Gravity()*(t*t*0.5)
        local tr=util.TraceLine({start=from,endpos=pt,filter={p,BZ.Body(p),g.ent},mask=MASK_SOLID})
        if tr.Hit then
            if tr.Entity==target or tr.Entity==body then return t end
            return
        end
        from=pt
    end
    if from:DistToSqr(body:WorldSpaceCenter()+body:GetVelocity()*time)<112^2 then return time end
end

local function release(p,e,mul,kind)
    kind=kind or 'grenade'
    local now=CurTime()
    if IsValid(e) and (mul or e.BZWOUThrower==p or (not IsValid(e.owner) and e.GetOwner and BZ.PlayerOfBody(e:GetOwner())==p)) then
        -- Retain existing native attribution; repair only a missing/stale lastOwner
        -- when the actual Throw wrapper captured the original throwing player.
        if not IsValid(e.owner) or mul then e.owner=p; e.owner2=p end
    end
    if not W.Live(p) or not IsValid(e) or e.owner~=p or e.BZWOUHandled
        or W.Forced(p,now) or W.FateLocked(p) then return end
    if kind=='grenade' and not classes[e:GetClass()] then return end
    if kind=='throwable' and (e:GetClass()~='ent_throwable' or not isstring(e.wep) or IsValid(e.bombowner)) then return end
    local ph=e:GetPhysicsObject()
    if not IsValid(ph) or not ph:IsMotionEnabled() then return end
    local velocity=ph:GetVelocity()
    -- Source may not expose the just-set velocity until simulation resumes.
    -- Only the inspected base Throw is wrapped, so its initial vector is known.
    if velocity:LengthSqr()<35^2 and mul then velocity=p:GetAimVector()*(mul/1.5)+BZ.Body(p):GetVelocity() end
    local pos=e:WorldSpaceCenter()
    if not W.Finite(velocity,5000) or not W.Finite(pos,32768) then return end
    if velocity:LengthSqr()< (kind=='grenade' and 35 or 125)^2 or pos:DistToSqr(p:EyePos())>400^2 then return end
    e.BZWOUHandled=true
    local g={ent=e,ph=ph,pos=pos,vel=velocity,dir=velocity:GetNormalized(),speed=velocity:Length()}
    local v=W.Victim(p)
    local pending=v.pending
    local selected,closest,first,wasActive
    local threats={}
    if W.owners[p] then
        for _,q in ipairs(player.GetAll()) do
            if threat(g,p,q,now) then W.Report(p,q,'swing',now) end
        end
    end
    for owner,st in pairs(W.owners) do
        local time=threat(g,p,owner,now)
        local priorPair=st.pairs[p]
        if not time and priorPair and priorPair.awakened and priorPair.active and priorPair.score>=75
            and priorPair.defense<=now and W.Live(owner) then
            local delta=BZ.Body(owner):WorldSpaceCenter()-g.pos
            if delta:LengthSqr()<=C.Radius^2 and g.dir:Dot(delta:GetNormalized())>0.42 then time=0.5 end
        end
        threats[owner]=time
        if time and owner~=p then
            local a=W.Pair(st,p)
            local prior=a.awakened
            local marked=W.Marked(a,now) and not prior
            local confirmed=W.Report(p,owner,'swing',now)
            if confirmed and a.defense<=now and a.awakened and (not closest or time<closest) then
                selected=a; closest=time; first=marked; wasActive=prior
            end
        end
    end
    local function attempt(a)
        if not a or a.defense>now then return end
        local id=kind=='throwable' and 'returning_weapon' or 'return_to_sender'
        if pending and pending.force and pending.e.trigger==kind then return W.Trigger(p,kind) end
        if not threats[a.owner] then
            if kind=='grenade' and a.score>=75 and a.active and W.Live(a.owner) and not W.Forced(a.owner,now)
                and BZ.Body(a.owner):WorldSpaceCenter():DistToSqr(pos)<C.Near^2 and a.firstUnmarked~=now then
                return reflect({a=a,p=p,v=v,now=now})
            end
            if kind=='grenade' and a.awakened and a.active and math.random()<W.SlipChance(a.score) then
                return W.Attempt(a,v,now,'grenade_slip',false,kind)
            end
            return
        end
        if first then
            if not v.pending or not v.pending.force then
                if v.pending then W.Cancel(v.pending.a,'first marked throw') end
                return reflect({a=a,p=p,v=v,now=now})
            end
            return
        end
        if not wasActive then return end
        if a.score>=75 then
            -- Already spawned real projectile: don't subject return to a
            -- victim ragdoll, unrelated reservation or world-event cooldown.
            if v.pending and v.pending.e.trigger==kind then W.Cancel(v.pending.a,'critical projectile') end
            if kind=='grenade' and math.random()<0.20 and (v.cool.grenade_slip or 0)<=now
                and W.Attempt(a,v,now,'grenade_slip',false,kind,nil,nil,true) then return true end
            local ok=reflect({a=a,p=p,v=v,now=now})
            if ok then a.reaction=id..' / direct critical return' end
            return ok
        end
        if kind=='grenade' and (v.cool.grenade_slip or 0)<=now and math.random()<W.SlipChance(a.score) then
            if v.pending and not v.pending.force then W.Cancel(v.pending.a,'live throw') end
            if W.Attempt(a,v,now,'grenade_slip',false,kind) then return true end
        end
        return W.Defend(a,kind,now,e)
    end
    v.throw=g
    local ok,err=pcall(function()
        if pending and pending.force and pending.e.trigger==kind then return attempt(pending.a) end
        if not selected and kind=='grenade' then
            for _,st in pairs(W.owners) do
                local a=st.pairs[p]
                if a and a.awakened and a.active and a.defense<=now and (not selected or a.score>selected.score) then selected=a end
            end
        end
        attempt(selected)
    end)
    v.throw=nil
    if not ok then error(err) end
end

function W.GuardThrow(p,w)
    if not IsValid(w) or not classes[w.ENT] or not w.Throw or w:GetOwner()~=p then return end
    if W.throws[p] and W.throws[p].w==w then return end
    W.ClearThrow(p)
    local base=weapons.GetStored('weapon_hg_grenade_tpik')
    if not base then return end
    local r={w=w,raw=rawget(w:GetTable(),'Throw'),old=w.Throw}
    r.wrapper=function(self,mul,...)
        if self~=w or not isnumber(mul) or (mul>0 and (self:GetOwner()~=p or p:GetActiveWeapon()~=self))
            or capture or W.throws[p]~=r then return r.old(self,mul,...) end
        local record={class=self.ENT,p=p,ignore=mul<=0}
        capture=record
        local ok,result=pcall(r.old,self,mul,...)
        capture=nil
        if not ok then error(result) end
        if record.ignore then return result end
        local ran,err=pcall(release,p,record.ent,mul)
        if not ran then ErrorNoHalt('[BZR WOU] release '..tostring(err)..'\n') end
        return result
    end
    W.throws[p]=r
    w.Throw=r.wrapper
end

-- ent_throwable identity/owner/wep contract is also used by MANDOM. Wait for
-- native initialization, not ordinary hg.drop, and never manufacture a copy.
function W.StepThrowables(now)
    for e,r in pairs(W.throwables) do
        if not IsValid(e) or e.BZWOUHandled or now-r.born>0.35 then W.throwables[e]=nil
        elseif (W.Live(e.owner) or W.Live(e.BZWOUThrower) or (e.GetOwner and W.Live(BZ.PlayerOfBody(e:GetOwner())))) and ((r.kind=='throwable' and isstring(e.wep)) or (r.kind=='grenade' and isnumber(e.timer))) then
            local ph=e:GetPhysicsObject()
            if IsValid(ph) and ph:GetVelocity():LengthSqr()>=(r.kind=='grenade' and 35 or 125)^2 then
                W.throwables[e]=nil
                local p=W.Live(e.BZWOUThrower) and e.BZWOUThrower or W.Live(e.owner) and e.owner or BZ.PlayerOfBody(e:GetOwner())
                local ok,err=pcall(release,p,e,nil,r.kind)
                if not ok then ErrorNoHalt('[BZR WOU] throwable '..tostring(err)..'\n') end
            end
        end
    end
end

function W.StepRedirects(now)
    for e,r in pairs(W.redirects) do
        if not IsValid(e) or not W.Live(r.p) or not W.Live(r.a.owner) or not W.owners[r.a.owner] or now>r.expires then
            r.a.projectile=(r.a.projectile or '')..' / expired'
            W.redirects[e]=nil
        elseif now>=r.at then
            W.redirects[e]=nil
            local ph=e:GetPhysicsObject()
            if IsValid(ph) and ph:IsMotionEnabled() then
                local goal=BZ.Body(r.p):WorldSpaceCenter()
                local delta=goal-e:WorldSpaceCenter()
                local throwable=e:GetClass()=='ent_throwable'
                local t=math.Clamp(delta:Length()/math.Clamp(r.speed,throwable and 650 or 350,throwable and 1500 or 850),0.08,0.85)
                local vel=(delta-W.Gravity()*(0.5*t*t))*(1/t)
                if not W.Finite(vel,5000) or vel:LengthSqr()<1 then vel=-r.vel end
                local top=throwable and 1500 or 850
                vel=vel:GetNormalized()*math.Clamp(vel:Length(),throwable and 500 or 180,top)
                -- ent_throwable ignores its engine owner until its 0.5s timer. Clear only
                -- collision ownership, not Lua owner used by native DamageInfo and pickup.
                if e.SetOwner then e:SetOwner(NULL) end
                if throwable and e.SetCollisionGroup then e:SetCollisionGroup(COLLISION_GROUP_NONE) end
                if ph.Wake then ph:Wake() end
                ph:SetVelocity(vel); r.a.path='projectile / reversed'
                note(r.a,e,'return applied',r.vel,vel)
                if throwable and e.AeroDrag and e.SetAngles then
                    e:SetAngles(vel:Angle())
                end
            else r.a.path='projectile / physics unavailable'; note(r.a,e,'cancelled',r.vel) end
        end
    end
end
