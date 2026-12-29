local W,C=BZ.WOU,BZ.WOUConfig
function W.Live(p)
    return IsValid(p) and p:IsPlayer() and not p.BZPocket and p:Alive() and type(p.organism)=='table' and p.organism.owner==p
end

function W.Forced(p,now)
    if BZ.TimeStop and BZ.TimeStop.Frozen(p) then return true end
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
    return IsValid(w) and (w.ishgweapon or w.Base=='homigrad_base' or (weapons.IsBasedOn and weapons.IsBasedOn(w:GetClass(),'homigrad_base')))
        and (w:GetClass():sub(1,10)~='weapon_bz_' or w:GetClass()=='weapon_bz_schultz' or w:GetClass()=='weapon_bz_schultz_ii') and not w.ismelee2 and isfunction(w.Shoot) and isfunction(w.FireBullet)
end

local function direct(from,target,start,point)
    local tr=util.TraceLine({start=start,endpos=point,filter={from,BZ.Body(from),from:GetActiveWeapon()},mask=MASK_SHOT})
    return not tr.Hit or tr.Entity==target or tr.Entity==BZ.Body(target)
end

-- All rejection data stays on the server. Bound storage and console output
-- even when PhysBullet reports every pellet through two launch hooks.
local function reject(p,stage,reason,target)
    if not W.Debugging() then return end
    local id=IsValid(p) and p:UserID() or 0
    local now=CurTime()
    local key=p or false
    local data=W.rejected[key] or {next=0}
    W.rejected[key]=data
    data.last=stage..' / '..reason
    local s=target and W.owners[target]
    if s and s.pairs[p] then s.pairs[p].rejected=data.last end
    if now>=data.next then
        data.next=now+0.5
        print('[BZR WOU] attacker='..id..' rejected '..data.last)
    end
end

local function playerOf(e)
    if not IsValid(e) then return end
    local p=BZ.PlayerOfBody(e)
    if p then return p end
    if IsValid(e.weapon) then e=e.weapon end
    if e.IsWeapon and e:IsWeapon() then return BZ.PlayerOfBody(e:GetOwner()) end
end

local function report(attacker,target,kind,now,record,criticalBefore)
    if attacker==target then return end
    if not W.Live(attacker) or not W.Live(target) or W.Forced(attacker,now) or W.Forced(target,now)
        or W.FateLocked(attacker) or W.artificial[attacker] or W.InputArtificial(attacker,now) or attacker.organism.otrub then
        reject(attacker,kind,'forced, locked or inactive',target)
        return
    end
    W.Conflict(attacker,target,now)
    local s=W.owners[attacker]
    if s then W.Aggression(W.Pair(s,target),true,kind,now) end
    -- A real launch or impact survives a transient native stun. Execution is still gated by Allowed.
    s=W.owners[target]
    if s then
        local a=W.Pair(s,attacker)
        local ok,why=W.Aggression(a,false,kind,now,record,criticalBefore)
        if not ok then reject(attacker,kind,why,target); return end
    end
    return true
end

-- sv_input.lua passes (player, DamageInfo, hitgroup, entity, harm, boxes, holes).
-- PhysBullet reports the shooter as inflictor. Z-City may replace it with the
-- current SWEP before this callback, including after a switch or key release.
function W.OnDamage(target,d,_,body)
    if not d then return end
    local criticalBefore=W.beforeDamage[d]; W.beforeDamage[d]=nil
    target=BZ.PlayerOfBody(body) or BZ.PlayerOfBody(target)
    local p=playerOf(d:GetAttacker())
    if not target then return end
    local function skip(why) reject(p,'HomigradDamage',why,target) end
    if not p then skip('unknown attacker'); return end
    local artificial=W.artificialFlights[p]
    if artificial and artificial.expires>=CurTime() and d:IsDamageType(DMG_BULLET+DMG_BUCKSHOT) then
        -- The HG PhysBullet plugin records the actual entity immediately
        -- before DispatchTraceAttack. Never mask a subsequent voluntary shot.
        for b in pairs(artificial.bullets) do
            if b.AttackedEnts and b.AttackedEnts[body or target] then
                artificial.bullets[b]=nil
                skip('friendly fire projectile'); return
            end
        end
    end
    if BZ.Damage.IsReplaying() or BZ.Mirror.IsRedirecting(target) or W.artificial[p] then
        skip('replay, redirect or artificial'); return
    end
    if d:GetDamage()<=0 or d:IsDamageType(DMG_BLAST+DMG_CRUSH+DMG_BURN+DMG_FALL) then
        skip('indirect or zero damage'); return
    end
    local shot=d:IsDamageType(DMG_BULLET+DMG_BUCKSHOT)
    if not shot and not d:IsDamageType(DMG_SLASH+DMG_CLUB) then skip('damage type'); return end
    local now=CurTime()
    local a=W.owners[target] and W.owners[target].pairs[p]
    local b=W.owners[p] and W.owners[p].pairs[target]
    local launches=shot and ((a and a.launches) or (b and b.ownerLaunches))
    while launches and launches[1] and launches[1].expires<now do table.remove(launches,1) end
    -- A missed shot has no impact callback. Prefer the most recent
    -- compatible launch over a stale miss when a new press has arrived.
    local launch=launches and launches[#launches]
    local inf=d:GetInflictor()
    if IsValid(inf) and inf.BZWOUReflected then skip('returned projectile'); return end
    if IsValid(inf) and IsValid(inf.weapon) then inf=inf.weapon end
    if (W.reserved[inf] or 0)>CurTime() then skip('incident object'); return end
    local source=playerOf(inf)
    if source~=p and not (shot and launch and (not IsValid(inf) or launch.weapon==inf)) then
        skip('unverified inflictor'); return
    end
    if not shot and not ((a and (a.intentAt or 0)>now) or (b and (b.ownerIntentAt or 0)>now)) then
        local delta=BZ.Body(target):WorldSpaceCenter()-p:GetShootPos()
        if delta:LengthSqr()<1 or p:GetAimVector():Dot(delta:GetNormalized())<0.45
            or not direct(p,target,p:GetShootPos(),BZ.Body(target):WorldSpaceCenter()) then
            skip('unconfirmed melee'); return
        end
        if not p:KeyDown(IN_ATTACK) and not p:KeyDown(IN_ATTACK2)
            and p:GetNWFloat('InLegKick',0)<=now and (W.swings[p] or 0)<now-0.8 then
            skip('no melee action'); return
        end
    end
    -- Consume one association, never charge another attempt for a late impact.
    -- If the launch hook was missed, the native direct hit establishes both.
    if shot and a and a.impactFrame==now then skip('same tick / pellet'); return end
    if launch then
        while launches[1] and launches[1].record~=launch.record do table.remove(launches,1) end
        table.remove(launches)
    end
    local inferShot=shot and not launch
    if report(p,target,inferShot and 'shotHit' or 'hit',now,launch and launch.record,criticalBefore==true) and shot then
        local current=W.owners[target]
        if current and current.pairs[p] then current.pairs[p].impactFrame=now end
    end
end

W.Report=report

local function intended(p,q,kind,now,w)
    local a=W.owners[q] and W.owners[q].pairs[p]
    if not (kind=='shot' and a and a.preview==now) and not report(p,q,kind,now) then return end
    a=W.owners[q] and W.owners[q].pairs[p]
    local b=W.owners[p] and W.owners[p].pairs[q]
    if kind=='shot' then
        -- Projectiles can overlap in flight. Share one bounded queue between
        -- the two directions of an owner-vs-owner conflict.
        local launches=(a and a.launches) or (b and b.ownerLaunches) or {}
        while launches[1] and (launches[1].expires<now or #launches>=16) do table.remove(launches,1) end
        launches[#launches+1]={expires=now+C.ProjectileLife,weapon=w,record=a and a.action}
        if a then a.launches=launches end
        if b then b.ownerLaunches=launches end
    else
        if a then a.intentAt=now+0.8 end
        if b then b.ownerIntentAt=now+0.8 end
    end
    return a
end

-- Never extend the near-miss segment through a solid hit. At contact range
-- a long HG world model can put the muzzle beyond the body. Accept only a
-- second, unobstructed eye hit along essentially the same direction.
local function ray(p,w,src,dir,distance,filter)
    if not W.Finite(src,32768) or not W.Finite(dir,2) then return nil,'invalid trace' end
    local ignore={p,BZ.Body(p)}
    local function omit(e) if IsValid(e) and not e:IsPlayer() then ignore[#ignore+1]=e end end
    if IsValid(w) then
        omit(w); omit(w.worldModel); omit(w.fakeGun)
        if w.GetWeaponEntity then omit(w:GetWeaponEntity()) end
    end
    if type(filter)=='table' then
        for _,item in ipairs(filter) do
            if IsValid(item) and (item==p.OldRagdoll or (item.GetOwner and item:GetOwner()==p)) then omit(item) end
        end
    end
    local tr=util.TraceLine({start=src,endpos=src+dir*distance,mask=MASK_SHOT,filter=ignore})
    local target=BZ.PlayerOfBody(tr.Entity)
    if target and target~=p then return target end
    local eye=p:GetShootPos()
    if eye:DistToSqr(src)<96^2 and dir:Dot(p:GetAimVector())>0.90 then
        local close=util.TraceLine({start=eye,endpos=eye+p:GetAimVector()*math.min(distance,96),
            mask=MASK_SHOT,filter=ignore})
        local body=BZ.PlayerOfBody(close.Entity)
        if body and body~=p and not close.StartSolid and BZ.Body(body):WorldSpaceCenter():DistToSqr(eye)<=110^2 then return body end
    end
    if tr.StartSolid or tr.AllSolid then return nil,'muzzle obstructed' end
    if tr.Hit and tr.HitPos then distance=math.min(distance,(tr.HitPos-src):Length()) end
    local best,dist
    local all=W.owners[p] and player.GetAll()
    for key,val in pairs(all or W.owners) do
        local q=all and val or key
        if q~=p and W.Live(q) then
            local pt=BZ.Body(q):WorldSpaceCenter()
            local along=(pt-src):Dot(dir)
            local motion=math.min(12,BZ.Body(q):GetVelocity():Length2D()*0.04)
            local primary=IsValid(w) and w.Primary
            local ammo=primary and hg.ammotypeshuy and hg.ammotypeshuy[primary.Ammo]
            local spread=tonumber(ammo and ammo.BulletSettings and ammo.BulletSettings.Spread
                or primary and primary.Spread) or 0
            local pair=W.owners[q] and W.owners[q].pairs[p]
            local margin=math.min(80,35+motion+along*(0.075+math.Clamp(spread,0,0.025))+(pair and pair.active and 5 or 0))
            if along>0 and along>0.88*(pt-src):Length() and math.abs(dir.z)<0.94 and along<=distance and (not dist or along<dist) and (src+dir*along):DistToSqr(pt)<margin^2
                and direct(p,q,src,pt) then best=q; dist=along end
        end
    end
    return best,tr.Hit and 'blocked ray' or 'no visible target on ray'
end

function W.BeforeShot(p,w,now,armed,commandDir,confirmedTarget)
    if BZ.Damage.IsReplaying() or W.artificial[p] or W.InputArtificial(p,now) or W.Forced(p,now) then return end
    local dir=commandDir or p:GetAimVector()
    local ok,_,pos,ang=pcall(w.GetTrace,w,true)
    if not ok then pos=nil; ang=nil end
    -- QUICK DRAW has already checked its own fixed server trajectory before
    -- deployment. The holstered world model can still point elsewhere.
    local target=confirmedTarget or (pos and ang and ray(p,w,pos,ang:Forward(),8000))
    if not target and (not ang or dir:Dot(ang:Forward())>0.94) then
        local eyeTarget=ray(p,w,p:GetShootPos(),dir,8000)
        if eyeTarget and (not pos or direct(p,eyeTarget,pos,BZ.Body(eyeTarget):WorldSpaceCenter())) then target=eyeTarget end
    end
    -- Spread must not reinterpret a confirmed command against someone else.
    local press=W.presses[p]
    if press then press.at=now; press.target=target end
    if not target or BZ.Suppressed and BZ.Suppressed(target) then return end
    local s=W.owners[target]
    if not s then
        if W.owners[p] then report(p,target,'shot',now) end
        return
    end
    local old=s.pairs[p]
    if old and old.preview==now then return old.commandBlocked==true end
    if not report(p,target,'shot',now) then return end
    local a=s.pairs[p]
    local action=a.action
    a.preview=now
    local emergency=W.LastCalamity(a,now)
    if action.decided and not emergency and action.blocked then
        -- A new post-recovery round with the trigger still held may hit.
        action.blocked=false
    end
    if action.decided then
        -- A held burst cannot roll a fresh refusal every tick. A short
        -- interruption ends when the weapon recovers.
        a.commandBlocked=emergency and now>action.time or false
        return a.commandBlocked
    end
    s.attempts=s.attempts+1
    a.impact=nil
    action.decided=true; a.commandBlocked=false; a.requested=(a.requested or 0)+1
    if a.firstUnmarked==now or a.defense>now then return false end
    if not emergency and a.firstMarked~=now and math.random()>=W.DefenseChance(a,now) then return false end
    local v=W.Victim(p)
    if v.pending and not v.pending.force and v.pending.e.trigger=='shot' then W.Cancel(v.pending.a,'direct defense') end
    local blocked
    if a.firstMarked==now or not W.Gun(w) then
        blocked=W.EmptyFallback(p,w,a,now,a.firstMarked==now)
    elseif not emergency and not armed then
        local roll=math.random()
        local id
        if roll>=0.95 then id='weapon_drop'
        elseif roll>=0.80 and a.score>=75 then
            id=a.score>=95 and roll<0.81 and v.critical<=now and 'empty_hope' or 'magazine_failure'
        elseif roll>=0.55 and a.score>=45 then id='weapon_jam' end
        if id and a.score>=W.registry[id].min and (v.cool[id] or 0)<=now and (a.cool[id] or 0)<=now then
            blocked=W.Attempt(a,v,now,id,false,'shot',nil,nil,true)
        end
    end
    if not blocked then blocked=W.FirstMisfire(p,w,a,now,emergency and math.min(0.55,a.lastEnd-now) or nil) end
    a.commandBlocked=blocked==true or emergency or a.firstMarked==now
    action.blocked=a.commandBlocked
    if a.commandBlocked then
        s.successes=s.successes+1
        if not a.recover then W.Recover(a,now) end
    end
    return a.commandBlocked
end

function W.OnShot(ent,data,phys)
    if not data then return end
    local p=playerOf(data.Shooter) or playerOf(data.Attacker) or playerOf(ent) or playerOf(data.Inflictor)
    local function skip(reason) reject(p,phys and 'BulletPostSetup' or 'EntityFireBullets',reason) end
    if not W.Live(p) then return end
    if phys and (data.penetrated or 0)==0 and (data.DistanceTraveled or 0)==0 then W.NoteBullet(p,true) end
    local v=W.victims[p]
    if W.artificial[p] or W.InputArtificial(p,CurTime()) then
        if phys then
            local r=W.artificialFlights[p] or {bullets=setmetatable({},{__mode='k'})}
            r.bullets[data]=true; r.expires=CurTime()+C.ProjectileLife; W.artificialFlights[p]=r
        end
        return
    end
    if not phys and v and v.jam and v.jam.weapon==p:GetActiveWeapon() and v.jam.ends>CurTime()
        and (data.penetrated or 0)==0 and (data.DistanceTraveled or 0)==0 then
        v.vetoes=(v.vetoes or 0)+1
        return false
    end
    if W.FateLocked(p) then skip('FATE lock'); return false end
    if (data.penetrated or 0)>0 or (data.DistanceTraveled or 0)>0 then skip('continuation'); return end
    local now=CurTime()
    local missed=W.missed[p]
    local source=phys and 'phys' or 'engine'
    if W.shots[p]==now or (missed and missed[source]==now) then skip('same tick / pellet'); return end
    if W.Forced(p,now) or BZ.Damage.IsReplaying() then skip('forced or replay'); return end
    local src=(phys and data.Pos) or data.Src or data.Pos
    local dir=(phys and data.Vel) or data.Dir or data.Vel
    if not isvector(src) or not isvector(dir) or dir:LengthSqr()<0.001 then skip('invalid ray'); return end
    local w=IsValid(data.Inflictor) and data.Inflictor or p:GetActiveWeapon()
    local press=W.presses[p]
    local q,why
    if press and press.at==now then q=press.target; why='no directed command'
    else q,why=ray(p,w,src,dir:GetNormalized(),math.min(data.Distance or 8000,32768),data.Filter) end
    if not q then
        -- Limit repeats per source, but let the other launch hook supply a
        -- better ray if HG translated this shot into a physical projectile.
        missed=missed or {}
        missed[source]=now; W.missed[p]=missed
        skip(why)
        return
    end
    W.shots[p]=now
    -- A launch callback is evidence only. Never roll a second refusal.
    intended(p,q,'shot',now,w)
end

-- Z-City weapon_melee:Attack returns a trace; Think applies damage AFTER
-- it returns. Check the real hit here, not after the 5 Hz scanner.
function W.ClearMelee(p)
    local r=W.meleeGuards[p]
    if not r then return end
    W.meleeGuards[p]=nil
    if IsValid(r.w) and r.w.Attack==r.wrapper then r.w.Attack=r.raw end
end
function W.GuardMelee(p,w)
    local old=W.meleeGuards[p]
    if old and old.w==w and w.Attack==old.wrapper then return end
    W.ClearMelee(p)
    if not IsValid(w) or not w.ismelee2 or not w.GetLastAttack or not w.GetInAttack then return end
    local base=weapons.GetStored('weapon_melee')
    if not base or not isfunction(base.Attack) or w.Attack~=base.Attack then return end
    local r={w=w,raw=rawget(w:GetTable(),'Attack'),old=w.Attack}
    r.wrapper=function(self,owner,ent,vellen,secondary,length,...)
        local tr=r.old(self,owner,ent,vellen,secondary,length,...)
        if not IsValid(self) or owner~=p or self:GetOwner()~=p then return tr end
        local q=tr and BZ.PlayerOfBody(tr.Entity)
        if not q and self.GetAttackLength and self:GetInAttack() then
            q=ray(p,self,p:GetShootPos(),p:GetAimVector(),math.min(160,self:GetAttackLength()+math.min(40,p:GetVelocity():Length()*0.05)+25))
        end
        local stamp=self:GetLastAttack()
        if not q or (not W.owners[q] and not W.owners[p]) or W.swings[p]==stamp then return tr end
        W.swings[p]=stamp
        local now=CurTime()
        local a=intended(p,q,'swing',now)
        if a and a.firstUnmarked~=now then
            local id=W.Defend(a,'melee',now,stamp)
            if id=='weapon_drop' or id=='loss_of_balance' then
                if IsValid(self) then self:SetInAttack(false) end
                return nil
            end
        end
        return tr
    end
    W.meleeGuards[p]=r; w.Attack=r.wrapper
end

-- Observe the actual HG attack timestamps just after command processing.
-- A player holding +attack does not manufacture additional swings.
function W.ObserveMelee(p,now)
    local w=p:GetActiveWeapon()
    if not IsValid(w) then return end
    local stamp
    if w.ismelee2 and w.GetLastAttack then
        if W.meleeGuards[p] and W.meleeGuards[p].w==w then return end
        -- A secondary custom attack may throw the weapon instead of swinging.
        if w.GetAttackType and w:GetAttackType()==2 and w.CustomAttack2 then return end
        stamp=w:GetLastAttack()
    elseif w:GetClass()=='weapon_hands_sh' or w:GetClass()=='weapon_hg_coolhands' then stamp=w.attacked
    elseif w.GetButtstockAttack and w:GetButtstockAttack()>0 then stamp=w:GetButtstockAttack() end
    local kick=p:GetNWFloat('InLegKick',0)
    if kick>now then stamp=kick end
    if not isnumber(stamp) or stamp<=0 or stamp<=now-C.Scan or W.swings[p]==stamp then return end
    local start=p:GetShootPos()
    local params={start=start,endpos=start+p:GetAimVector()*90,mask=MASK_SHOT,filter={p,w,BZ.Body(p)}}
    local tr=util.TraceLine(params)
    if not tr.Hit then
        params.maxs=Vector(9,9,10); params.mins=-params.maxs
        tr=util.TraceHull(params)
    end
    local q=BZ.PlayerOfBody(tr.Entity)
    if q and W.owners[q] then
        W.swings[p]=stamp
        local a=intended(p,q,'swing',now)
        if a and a.firstUnmarked~=now then
            local id=W.Defend(a,'melee',now,stamp)
            if (id=='weapon_drop' or id=='loss_of_balance') and IsValid(w) and w.SetInAttack then w:SetInAttack(false) end
        end
    elseif q and W.owners[p] then W.swings[p]=stamp; intended(p,q,'swing',now) end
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
        W.ObserveMelee(p,now)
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
    local retreat=f.speed>C.MinSpeed and f.dir:Dot(towards)<-0.25 and (not t.dist or closing< -C.Closing)
    local visible=false
    local uncertain=false
    if ((advancing or f.armed) and facing>C.LookDot) then
        if W.traces<C.SightBudget then
            W.traces=W.traces+1
            visible=direct(f.p,o.p,f.src,o.pos)
        else uncertain=true
        end -- A missed sight sample cannot erase known hostility or proximity.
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
                or not BZ.PlayerOfBody(f.ray) and f.barrel:Dot((o.pos-f.muzzle):GetNormalized())>=C.AimDot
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
    return {distance=dist,weapon=f.w,uncertain=uncertain,visible=visible,aim=aim,moving=advancing and facing>C.LookDot,
        retreat=retreat,outward=math.max(0,-f.dir:Dot(towards)*f.speed),
        followed=o.speed>C.MinSpeed and o.dir:Dot(towards)<-0.45,closing=closing>C.Closing,focus=facing>0.965,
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
                    -- Marks and attack evidence create pairs. Walking past an owner does not.
                    if a then
                        local x
                        if f.disabled or f.blocked or o.blocked then x={blocked='control',weapon=f.w}
                        elseif near or a.awakened then x=signs(a,f,o,now,dt)
                        else x={weapon=f.w,distance=(o.pos-f.pos):Length(),retreat=true} end
                        W.StepIntent(a,x,now,dt)
                        local v=W.victims[q]
                        if s.mark~=a and not (v and v.pending and v.pending.a==a)
                            and not a.awakened and not a.active and a.score==0 and a.defense<=now and now-a.hostile>C.Conflict
                            and a.aim==0 and a.chase==0 and (not near or now-a.seen>C.HistorySeconds) then
                            s.pairs[q]=nil
                        end
                    end
                end
            end
        end
    end
end
