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
W.Register{id='grenade_slip',category='context',short=true,cooldown=15,trigger='grenade',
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
    -- HG Throw sets the final velocity before returning. Do not give
    -- an impact grenade another physics frame towards the owner.
    if g.ent:GetClass()~='ent_throwable' then
        local delta=BZ.Body(x.p):WorldSpaceCenter()-g.ent:WorldSpaceCenter()
        local t=math.Clamp(delta:Length()/math.Clamp(g.speed,350,850),0.08,0.85)
        local vel=(delta-W.Gravity()*(0.5*t*t))*(1/t)
        if delta:Length()<60 or not W.Finite(vel,5000) or vel:Dot(g.vel)>=0 then vel=-g.vel end
        vel=vel:GetNormalized()*math.Clamp(vel:Length(),180,850)
        g.ent:SetOwner(NULL) -- only the engine collision owner
        if g.ph.Wake then g.ph:Wake() end
        g.ph:SetVelocity(vel)
        note(x.a,g.ent,'return applied',g.vel,vel)
        x.a.path='grenade / reversed'; x.a.source=g.ent:GetClass()
        return true
    end
    W.redirects[g.ent]={a=x.a,p=x.p,at=x.now+0.10,expires=x.now+0.45,speed=g.speed,vel=g.vel}
    note(x.a,g.ent,'return prepared',g.vel)
    x.a.path='projectile / return scheduled'; x.a.source=g.ent:GetClass()
    return true
end
local function returnEvent(id,kind)
    W.Register{id=id,category='context',short=true,cooldown=10,trigger=kind,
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
    local selected,closest
    for _,q in ipairs(player.GetAll()) do
        local st=W.owners[q]
        if q~=p and (st or W.owners[p]) and W.Live(q) then
            local time=threat(g,p,q,now)
            local prior=st and st.pairs[p]
            if not time and prior and prior.active and kind=='grenade' then
                local delta=BZ.Body(q):WorldSpaceCenter()-g.pos
                if delta:LengthSqr()<1200^2 and g.dir:Dot(delta:GetNormalized())>0.72 then
                    local tr=util.TraceLine({start=g.pos,endpos=g.pos+delta,filter={p,g.ent,BZ.Body(p)},mask=MASK_SOLID})
                    if not tr.Hit or tr.Entity==q or tr.Entity==BZ.Body(q) then time=0.6 end
                end
            end
            if time and (not closest or time<closest) then selected=q; closest=time end
        end
    end
    if selected then
        local st=W.owners[selected]
        selected=W.Report(p,selected,kind,now) and st and st.pairs[p] or nil
    end
    v.throw=g
    local ok,err=pcall(function()
        if pending and pending.force and pending.e.trigger==kind then return W.Trigger(p,kind) end
        local a=selected
        if not a or a.firstUnmarked==now or not a.active then return end
        local urgent=W.LastCalamity(a,now) or a.firstMarked==now
        if kind=='grenade' then
            if not urgent and a.score<45 then return end
            if math.random()<W.SlipChance(a.score) and (v.cool.grenade_slip or 0)<=now and
                W.Attempt(a,v,now,'grenade_slip',false,kind,nil,nil,true) then return end
        elseif not urgent and (a.score<45 or math.random()>=W.DefenseChance(a,now)) then return end
        if reflect({a=a,p=p,v=v,now=now}) then a.reaction=kind..' / return' end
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
        local s=W.owners[r.a.owner]
        if not IsValid(e) or not W.Live(r.p) or not W.Live(r.a.owner) or not s or not W.Authorized(s)
            or s.pairs[r.p]~=r.a or W.Forced(r.p,now) or W.Forced(r.a.owner,now) or now>r.expires then
            r.a.projectile=(r.a.projectile or '')..' / expired'
            W.redirects[e]=nil
        elseif now>=r.at then
            W.redirects[e]=nil
            local ph=e:GetPhysicsObject()
            if IsValid(ph) and ph:IsMotionEnabled() then
                local goal=BZ.Body(r.p):WorldSpaceCenter()
                local delta=goal-e:WorldSpaceCenter()
                local t=math.Clamp(delta:Length()/math.Clamp(r.speed,650,1500),0.08,0.85)
                local vel=(delta-W.Gravity()*(0.5*t*t))*(1/t)
                if not W.Finite(vel,5000) or vel:LengthSqr()<1 then vel=-r.vel end
                vel=vel:GetNormalized()*math.Clamp(vel:Length(),500,1500)
                -- ent_throwable ignores its engine owner until its 0.5s timer. Clear only
                -- collision ownership, not Lua owner used by native DamageInfo and pickup.
                if e.SetOwner then e:SetOwner(NULL) end
                if e.SetCollisionGroup then e:SetCollisionGroup(COLLISION_GROUP_NONE) end
                if ph.Wake then ph:Wake() end
                ph:SetVelocity(vel); r.a.path='projectile / reversed'
                note(r.a,e,'return applied',r.vel,vel)
                if e.AeroDrag and e.SetAngles then
                    e:SetAngles(vel:Angle())
                end
            else r.a.path='projectile / physics unavailable'; note(r.a,e,'cancelled',r.vel) end
        end
    end
end
