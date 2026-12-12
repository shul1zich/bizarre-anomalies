local W,C=BZ.WOU,BZ.WOUConfig
function W.Live(p)
    return IsValid(p) and p:IsPlayer() and p:Alive() and type(p.organism)=='table' and p.organism.owner==p
end

function W.Forced(p,now)
    return (W.displaced[p] or 0)>now or p:IsFrozen()
        or BZ.Mandom.IsProtected(p) or BZ.Mandom.IsProtected(BZ.Body(p))
        or BZ.Erasure.IsActive(p) or BZ.Erasure.IsAffected(p)
        or BZ.Evade.IsCaptured(p) or BZ.Evade.IsLocked(p)
        or BZ.Puppet.IsBusy(p) or BZ.HipBusy(p) or BZ.Debt.IsLocked(p)
        or BZ.Doors.Controls(p) or p:GetMaterial()=='NULL' or p.Abnormalties_Invisible
        or (p.GetNetVar and p:GetNetVar('disappearance',false))
end

function W.Immobile(p,now)
    local o=p.organism
    return BZ.Body(p)~=p or IsValid(p.OldRagdoll) or IsValid(p.FakeRagdollOld)
        or o.otrub or o.incapacitated or o.canmove==false
        or (o.stun or 0)>now or (o.lightstun or 0)>now or p:GetMoveType()==MOVETYPE_NONE and not p:InVehicle()
        or (p.GetNetVar and p:GetNetVar('handcuffed',false))
end

function W.Gun(w)
    return IsValid(w) and w.ishgweapon and not w.ismelee2 and isfunction(w.Shoot) and isfunction(w.FireBullet)
end

local function direct(from,target,start,point)
    local tr=util.TraceLine({start=start,endpos=point,filter={from,BZ.Body(from),from:GetActiveWeapon()},mask=MASK_SHOT})
    return not tr.Hit or tr.Entity==target or tr.Entity==BZ.Body(target)
end

local function report(attacker,target,kind,now)
    if attacker==target or not (W.owners[attacker] or W.owners[target]) then return end
    if not W.Live(attacker) or not W.Live(target) or W.Forced(attacker,now) or W.Forced(target,now)
        or W.FateLocked(attacker) or W.artificial[attacker] or attacker.organism.otrub then return end
    local s=W.owners[attacker]
    -- A conscious owner firing from a native ragdoll can start a conflict too.
    if s then W.Aggression(W.Pair(s,target),true,kind,now) end
    if W.Immobile(attacker,now) then return end
    s=W.owners[target]
    if s then W.Aggression(W.Pair(s,attacker),false,kind,now) end
end

-- Observe actual Z-City organism input after the damage router. A forwarded
-- mirror wound, settled debt or secondary environmental injury is not intent.
function W.OnDamage(target,d,_,body)
    if not d or BZ.Damage.IsReplaying() or d:GetDamage()<=0 then return end
    target=BZ.PlayerOfBody(body) or BZ.PlayerOfBody(target)
    local p=BZ.PlayerOfBody(d:GetAttacker())
    if not p or not target or not (W.owners[p] or W.owners[target]) or BZ.Mirror.IsRedirecting(target) then return end
    if d:IsDamageType(DMG_BLAST+DMG_CRUSH+DMG_BURN+DMG_FALL) then return end
    local shot=d:IsDamageType(DMG_BULLET+DMG_BUCKSHOT)
    if not shot and not d:IsDamageType(DMG_SLASH+DMG_CLUB) then return end
    local now=CurTime()
    local inf=d:GetInflictor()
    if IsValid(inf) and IsValid(inf.weapon) then inf=inf.weapon end
    if IsValid(inf) and inf~=p and not (inf:IsWeapon() and inf:GetOwner()==p) then return end
    local a=W.owners[target] and W.owners[target].pairs[p]
    local b=W.owners[p] and W.owners[p].pairs[target]
    local intended=(a and (a.intentAt or 0)>now) or (b and (b.ownerIntentAt or 0)>now)
    if not intended then
        local delta=BZ.Body(target):WorldSpaceCenter()-p:GetShootPos()
        if delta:LengthSqr()<1 or p:GetAimVector():Dot(delta:GetNormalized())<(shot and 0.94 or 0.45) then return end
        if not direct(p,target,p:GetShootPos(),BZ.Body(target):WorldSpaceCenter()) then return end
        if not p:KeyDown(IN_ATTACK) and not p:KeyDown(IN_ATTACK2) then
            if shot or (p:GetNWFloat('InLegKick',0)<=now and (W.swings[p] or 0)<now-0.8) then return end
        end
    end
    -- A delayed hit may cross the fire-rate window. Never book a second
    -- attempt for a projectile already observed at launch.
    local credited=a and (a.launchUntil or 0)>now
    report(p,target,shot and not credited and 'shotHit' or 'hit',now)
end

local function intended(p,q,kind,now)
    report(p,q,kind,now)
    local a=W.owners[q] and W.owners[q].pairs[p]
    local b=W.owners[p] and W.owners[p].pairs[q]
    if a then
        a.intentAt=now+C.Aggression
        if kind=='shot' then a.launchUntil=now+C.Aggression end
    end
    if b then b.ownerIntentAt=now+C.Aggression end
end

-- One short ray per logical shot at most, including PhysBullet's pellet loop.
-- Start with a visible body hit. A narrow, unobstructed near miss is evidence
-- only against a known owner, never against every player in a cone.
function W.OnShot(ent,data)
    local p=BZ.PlayerOfBody(data.Attacker or data.Shooter) or BZ.PlayerOfBody(ent)
    if not p and IsValid(ent) and ent:IsWeapon() then p=ent:GetOwner() end
    if not W.Live(p) or W.artificial[p] then return end
    if W.FateLocked(p) then return false end
    if not p:KeyDown(IN_ATTACK) and not p:KeyDown(IN_ATTACK2) then return end
    if (data.penetrated or 0)>0 or (data.DistanceTraveled or 0)>0 then return end
    local now=CurTime()
    if W.shots[p]==now or W.Forced(p,now) or BZ.Damage.IsReplaying() then return end
    local src,dir=data.Src or data.Pos,data.Dir or data.Vel
    if not isvector(src) or not isvector(dir) or dir:LengthSqr()<0.001 then return end
    W.shots[p]=now
    dir=dir:GetNormalized()
    local tr=util.TraceLine({start=src,endpos=src+dir*math.min(data.Distance or 8000,32768),
        mask=MASK_SHOT,filter={p,BZ.Body(p),p:GetActiveWeapon()}})
    local target=BZ.PlayerOfBody(tr.Entity)
    if target then intended(p,target,'shot',now); return end
    local best,dist
    local all=W.owners[p] and player.GetAll()
    for key,val in pairs(all or W.owners) do
        local q=all and val or key
        if q~=p and W.Live(q) then
            local pt=BZ.Body(q):WorldSpaceCenter()
            local rel=pt-src
            local along=rel:Dot(dir)
            if along>0 and (not dist or along<dist) and (src+dir*along):DistToSqr(pt)<32^2
                and direct(p,q,src,pt) then best=q; dist=along end
        end
    end
    if best then intended(p,best,'shot',now) end
end

local function melee(p,now)
    local w=p:GetActiveWeapon()
    if not IsValid(w) then return end
    local stamp
    if w.ismelee2 and w.GetLastAttack then stamp=w:GetLastAttack()
    elseif w:GetClass()=='weapon_hands_sh' or w:GetClass()=='weapon_hg_coolhands' then stamp=w.attacked end
    local kick=p:GetNWFloat('InLegKick',0)
    if kick>now then stamp=kick end
    if not isnumber(stamp) or stamp<=now-C.Scan or W.swings[p]==stamp then return end
    W.swings[p]=stamp
    local start=p:GetShootPos()
    local tr=util.TraceLine({start=start,endpos=start+p:GetAimVector()*85,mask=MASK_SHOT,filter={p,w}})
    local q=BZ.PlayerOfBody(tr.Entity)
    if q then intended(p,q,'swing',now) end
end

local function frame(p,now)
    local b=BZ.Body(p)
    local v=b:GetVelocity()
    local veh=p:InVehicle() and p:GetVehicle()
    if IsValid(veh) then
        local car=veh:GetParent()
        if not IsValid(car) then car=veh end
        v=car.GetDriver and car:GetDriver()==p and car:GetVelocity() or vector_origin
    end
    local speed=v:Length2D()
    local w=p:GetActiveWeapon()
    local f={p=p,pos=b:WorldSpaceCenter(),src=p:GetShootPos(),look=p:GetAimVector(),
        speed=speed,dir=Vector(v.x,v.y,0):GetNormalized(),w=w,
        blocked=W.Forced(p,now),disabled=W.Immobile(p,now)}
    if not f.blocked and not f.disabled then
        melee(p,now)
        if W.Gun(w) and w.IsZoom and not W.FateLocked(p) then
            local ok,zoom=pcall(w.IsZoom,w)
            f.armed=ok and zoom
        end
    end
    return f
end

local function signs(a,f,o,now,dt)
    local delta=o.pos-f.pos
    local dist=delta:Length()
    local t=a.track or {}
    a.track=t
    local towards=Vector(delta.x,delta.y,0):GetNormalized()
    local view=(o.pos-f.src):GetNormalized()
    local facing=f.look:Dot(view)
    local advancing=f.speed>=C.MinSpeed and f.dir:Dot(towards)>=C.MoveDot
    local closing=t.dist and (t.dist-dist)/math.max(0.01,dt) or 0
    local retreat=f.speed>C.MinSpeed and f.dir:Dot(towards)<-0.25
    local visible=false
    if (advancing or f.armed) and facing>C.LookDot then
        if W.traces<C.SightBudget then
            W.traces=W.traces+1
            visible=direct(f.p,o.p,f.src,o.pos)
        else
            -- A saturated budget never certifies a new contact.
            return {blocked='sight budget'}
        end
    end
    local aim=false
    if visible and f.armed then
        if not f.checked and f.w.GetTrace and W.traces<C.SightBudget then
            W.traces=W.traces+1
            f.checked=true
            local ok,tr,pos,ang=pcall(f.w.GetTrace,f.w,true)
            if ok and tr and pos and ang then f.ray=tr.Entity; f.muzzle=pos; f.barrel=ang:Forward() end
        end
        if f.barrel then
            aim=f.ray==o.p or f.ray==BZ.Body(o.p)
                or f.barrel:Dot((o.pos-f.muzzle):GetNormalized())>=C.AimDot
        else aim=facing>=C.AimDot end
    end
    if closing< -C.Closing and o.speed>C.MinSpeed then
        t.escape=(t.escape or 0)+dt
        if t.escape>=0.6 then t.escaped=now end
    elseif closing>C.Closing and t.escaped and now-t.escaped<C.HistorySeconds and advancing and facing>0.9 then
        t.returned=now
        t.escape=0
        t.escaped=nil
    else t.escape=0 end
    if t.lastDir and o.speed>C.MinSpeed and t.lastDir:Dot(o.dir)<0.6 then
        t.turn=now; t.turnDir=o.dir; t.followDir=f.dir
    end
    if t.turn and now-t.turn>0.2 and now-t.turn<2 and advancing and t.followDir:Dot(f.dir)<0.7
        and f.dir:Dot(t.turnDir)>0.88 and facing>0.88 then
        if t.matched and now-t.matched<C.HistorySeconds then t.repeated=now end
        t.matched=now; t.turn=nil
    end
    t.lastDir=o.speed>=C.MinSpeed and o.dir or nil
    t.dist=dist
    return {visible=visible,aim=aim,moving=advancing and facing>C.LookDot,
        retreat=retreat,closing=closing>C.Closing,focus=facing>0.965,
        intercept=o.speed<30 or f.dir:Dot(o.dir)<0.55,
        matched=t.repeated and now-t.repeated<C.HistorySeconds,
        returned=t.returned and now-t.returned<C.HistorySeconds}
end

function W.Scan(now,dt)
    local frames,roster={},{}
    W.traces=0
    W.rotate=(W.rotate or 0)+1
    for _,p in ipairs(player.GetAll()) do
        if W.Live(p) then frames[p]=frame(p,now) end
    end
    for p in pairs(W.owners) do roster[#roster+1]=p end
    for i=1,#roster do
        local p=roster[(i+W.rotate-1)%#roster+1]
        local s=W.owners[p]
        local o=frames[p]
        if o then
            for q,f in pairs(frames) do
                if p~=q then
                    local near=o.pos:DistToSqr(f.pos)<=C.Radius^2
                    local a=s.pairs[q]
                    if near and not a and (f.armed or f.speed>=C.MinSpeed) then a=W.Pair(s,q) end
                    if a then
                        local x
                        if f.disabled or f.blocked or o.blocked then x={blocked='control'}
                        elseif near or a.active then x=signs(a,f,o,now,dt)
                        else x={} end
                        W.StepIntent(a,x,now,dt)
                        if not a.active and a.score==0 and a.defense<=now and now-a.hostile>C.Conflict
                            and a.aim==0 and a.chase==0 and (not near or now-a.seen>C.HistorySeconds) then
                            s.pairs[q]=nil
                        end
                    end
                end
            end
        end
    end
end
