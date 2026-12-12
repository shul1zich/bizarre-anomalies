-- Only HG hand throws. Capturing creation inside the native Throw call lets
-- us examine the fully initialized original before the first physics step.
local W,C=BZ.WOU,BZ.WOUConfig
local classes={ent_hg_grenade=true,ent_hg_grenade_m67=true,ent_hg_grenade_type59=true,
    ent_hg_grenade_rgd5=true,ent_hg_grenade_hl2grenade=true,ent_hg_grenade_shg=true}
local capture
function W.ObserveThrow(e)
    if capture and IsValid(e) and e:GetClass()==capture.class then capture.ent=e end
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
        x.v.throw.ph:SetVelocity(Vector(0,0,-12))
        return true
    end}

local function threat(g,p,target,now)
    if not W.Live(target) or p==target then return end
    local body=BZ.Body(target)
    local delta=body:WorldSpaceCenter()-g.pos
    local along=delta:Dot(g.dir)
    if along<20 or along>C.WorldRadius or not W.PathBudget(now) then return end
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

local function release(p,e,mul)
    local now=CurTime()
    if not W.Live(p) or not IsValid(e) or not classes[e:GetClass()] or e.owner~=p or e.owner2~=p
        or not isnumber(e.timer) or W.Forced(p,now) or W.FateLocked(p) or p.organism.otrub then return end
    local ph=e:GetPhysicsObject()
    if not IsValid(ph) or not ph:IsMotionEnabled() then return end
    local velocity=ph:GetVelocity()
    -- Source may not expose the just-set velocity until simulation resumes.
    -- Only the inspected base Throw is wrapped, so its initial vector is known.
    if velocity:LengthSqr()<1 then velocity=p:GetAimVector()*(mul/1.5)+BZ.Body(p):GetVelocity() end
    local pos=e:WorldSpaceCenter()
    if velocity:LengthSqr()<125^2 or pos:DistToSqr(p:EyePos())>100^2 then return end
    local g={ent=e,ph=ph,pos=pos,vel=velocity,dir=velocity:GetNormalized(),speed=velocity:Length()}
    local v=W.Victim(p)
    local pending=v.pending
    local selected,closest
    local threats={}
    if W.owners[p] then
        for _,q in ipairs(player.GetAll()) do
            if threat(g,p,q,now) then W.Report(p,q,'swing',now) end
        end
    end
    for owner,s in pairs(W.owners) do
        local time=threat(g,p,owner,now)
        threats[owner]=time
        if time and W.Report(p,owner,'swing',now) then
            local a=s.pairs[p]
            if a.defense<=now and (not closest or time<closest) then
                selected=a; closest=time
            end
        end
    end
    local function attempt(a,force)
        if not a or a.defense>now then return end
        local s=W.owners[a.owner]
        g.time=threats[a.owner]
        if force then
            if pending.e.id=='return_to_sender' and not g.time then return end
            return W.Trigger(p,'grenade')
        end
        if not W.Allowed(a,v,now) or (g.time and s.defenseReady>now) then return end
        -- An eligible slip has its own absolute odds, never multiplied by a
        -- second roll. A successful slip never also schedules an interception.
        if (v.cool.grenade_slip or 0)<=now and math.random()<W.SlipChance(a.score) then
            if v.pending and v.pending.a==a and not v.pending.force then W.Cancel(a,'live throw') end
            if W.Attempt(a,v,now,'grenade_slip',false,'grenade') then
                if g.time then
                    s.attempts=s.attempts+1; s.successes=s.successes+1
                    s.defenseReady=now+C.DefenseGap
                end
                a.reaction='grenade / grenade_slip'
                return true
            end
        end
        if g.time then W.Defend(a,'grenade',now,e) end
    end
    v.throw=g
    local ok,err=pcall(function()
        if pending and pending.e.trigger=='grenade' then return attempt(pending.a,true) end
        if not selected then
            for _,s in pairs(W.owners) do
                local a=s.pairs[p]
                if a and a.active and a.defense<=now and (not selected or a.score>selected.score) then selected=a end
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
    if not base or w.Throw~=base.Throw then return end
    local r={w=w,raw=w:GetTable().Throw,old=w.Throw}
    r.wrapper=function(self,mul,...)
        if self~=w or self:GetOwner()~=p or p:GetActiveWeapon()~=self or not isnumber(mul) or mul<=0
            or not self.InThrowing or capture or W.throws[p]~=r then return r.old(self,mul,...) end
        local record={class=self.ENT}
        capture=record
        local ok,result=pcall(r.old,self,mul,...)
        capture=nil
        if not ok then error(result) end
        local ran,err=pcall(release,p,record.ent,mul)
        if not ran then ErrorNoHalt('[BZR WOU] release '..tostring(err)..'\n') end
        return result
    end
    W.throws[p]=r
    w.Throw=r.wrapper
end
