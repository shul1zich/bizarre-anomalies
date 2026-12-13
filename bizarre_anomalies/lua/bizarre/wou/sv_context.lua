local W,C=BZ.WOU,BZ.WOUConfig

-- Server evidence of recent aggression in either direction, not team identity.
function W.Conflict(p,q,now)
    if p==q then return end
    W.conflicts[p]=W.conflicts[p] or {}
    W.conflicts[p][q]=now+C.FriendHistory
end
local function conflict(p,q,now)
    return (W.conflicts[p] and (W.conflicts[p][q] or 0)>now)
        or (W.conflicts[q] and (W.conflicts[q][p] or 0)>now)
end
function W.ClearContext(p)
    if W.assists[p] then W.Cancel(W.assists[p].a,'participant left') end
    W.held[p]=nil; W.draws[p]=nil; W.meds[p]=nil
    W.conflicts[p]=nil
    for _,v in pairs(W.victims) do if v.friendSight then v.friendSight[p]=nil end end
    for _,row in pairs(W.conflicts) do row[p]=nil end
end

local function medicine(w)
    if not IsValid(w) or W.Gun(w) or not isfunction(w.PrimaryAttack) then return false end
    return w.ScrappersSlot=='Medicine' or isfunction(w.Heal) and
        (w.Base=='weapon_bandage_sh' or w.Base=='weapon_hg_medicine_base'
        or type(w.modeValues)=='table' or type(w.modeValuesdef)=='table')
end
W.Medicine=medicine
local function injured(o)
    return (o.wounds and next(o.wounds)~=nil) or (o.blood or 5000)<4500 or (o.pain or 0)>5
end
W.Register{id='medicine_drop',category='context',short=true,cooldown=12,
    check=function(x)
        if not medicine(x.w) then return false,'need usable HG medicine' end
        local m=W.meds[x.p]
        if not x.force and (not m or m.w~=x.w or not m.action) then return false,'waiting for equip or use' end
        if m and m.dropping and m.dropping>x.now then return false,'already dropping' end
        local ok,why=W.Droppable(x,true)
        if not ok then return false,why end
        return true,x.w,injured(x.o) and 5 or 1
    end,
    run=function(x,w)
        -- hg.drop is deferred. Suppress the initiating input and only that
        -- item's inputs until HG performs the handoff. Never edit modeValues.
        W.meds[x.p]={w=w,dropping=x.now+0.25}
        hg.drop(x.p,w,nil,x.a.score>=75 and 85 or 12)
        return true
    end}

local function eligible(a,p,now,r)
    local testing=r and r.force
    if p==a.q or p==a.owner then return false,'owner or target' end
    if not W.Live(p) or not W.Live(a.q) then return false,'not live Z-City player' end
    if W.Immobile(p,now) or W.Forced(p,now) or p:InVehicle() or W.FateLocked(p) or W.artificial[p] then return false,'actor controlled' end
    if not testing and conflict(p,a.q,now) then return false,'recent conflict' end
    if p:GetPos():DistToSqr(a.q:GetPos())>C.FriendRadius^2 then return false,'out of range' end
    local v=W.victims[p] or {}
    if not testing and (v.recovery and W.Window(v.recovery,now) or (v.safe or 0)>now) then return false,'actor recovering' end
    if v.running or (not testing and (v.friendUntil or 0)>now) or (W.assists[p] and W.assists[p]~=r) then return false,'actor busy' end
    local w=p:GetActiveWeapon()
    if not W.Gun(w) or w:GetOwner()~=p or not w.Primary then return false,'need equipped HG gun' end
    if v.jam and v.jam.weapon==w and v.jam.ends>now then return false,'gun jammed' end
    if v.pending and v.pending.weapon==w then return false,'another action armed on this gun' end
    if W.bursts[p] or W.friendInput[p] then return false,'already firing' end
    if not W.ArtificialReady(w,now) then return false,'not loaded / deploy / reload / cooldown' end
    if not w.GetTrace then return false,'no muzzle adapter' end
    local ammo=hg.ammotypeshuy and hg.ammotypeshuy[w.Primary.Ammo]
    if not ammo or not ammo.BulletSettings or ammo.BulletSettings.IsBlank then return false,'ammo unsupported or blank' end
    if r and r.obj and r.obj.w~=w then return false,'weapon switched' end
    return true
end
-- One muzzle ray per armed participant, independent of the number of owners.
-- HG GetTrace(true) refreshes the world model and returns trace, position, angle.
local function muzzleTarget(p,w)
    local ok,_,pos,ang=pcall(w.GetTrace,w,true)
    if not ok or not W.Finite(pos,32768) or not ang or not ang.Forward then return nil,'muzzle unavailable' end
    local dir=ang:Forward()
    if not W.Finite(dir,2) then return nil,'invalid direction' end
    local filter={p,w,BZ.Body(p)}
    for _,e in pairs({w.worldModel,w.fakeGun,w.GetWeaponEntity and w:GetWeaponEntity()}) do
        if IsValid(e) then filter[#filter+1]=e end
    end
    local tr=util.TraceLine({start=pos,endpos=pos+dir*(C.FriendRadius+100),mask=MASK_SHOT,filter=filter})
    if tr.StartSolid or tr.AllSolid then return nil,'muzzle obstructed' end
    return BZ.PlayerOfBody(tr.Entity),tr.Hit and 'obstructed / other target' or 'not aiming'
end
local function aimed(p,w,q,now)
    return not p:KeyDown(IN_ATTACK) and not p:KeyDown(IN_USE) and W.ArtificialReady(w,now)
        and muzzleTarget(p,w)==q
end

local function auto(w)
    local ammo=hg.ammotypeshuy and hg.ammotypeshuy[w.Primary.Ammo]
    local pellets=ammo and ammo.BulletSettings and ammo.BulletSettings.NumBullet or 1
    if type(w.Drum)=='table' or pellets>1 or (w.NumBullet or 1)>1 or (w.IsPistolHoldType and w:IsPistolHoldType()) then return false end
    local primary=w.Primary
    if primary.RealAutomatic~=nil then return primary.RealAutomatic==true end
    if primary.Automatic~=nil then return primary.Automatic==true end
    local stored=weapons.GetStored(w:GetClass())
    return stored and stored.Primary and stored.Primary.Automatic==true
end

W.Register{id='friendly_fire',category='context',short=true,cooldown=C.FriendGap,trigger='friendly',
    check=function(x)
        if not x.force and (x.v.friendUntil or 0)>x.now then return false,'participant cooldown' end
        local r=x.v.pending
        if r and (r.e.id~='friendly_fire' or x.reaction=='friendly') then r=nil end
        if x.trigger=='friendly' and not x.plan and x.actor then
            local ok,why=eligible(x.a,x.actor,x.now)
            if not ok then return false,why end
            local w=x.actor:GetActiveWeapon()
            return true,{p=x.actor,w=w,clip=w:Clip1()}
        end
        if x.trigger=='friendly' then
            local b=x.plan
            if not b or not IsValid(b.w) or b.w:Clip1()~=b.clip or not eligible(x.a,b.p,x.now,r) or not aimed(b.p,b.w,x.p,x.now) then return false,'aim lost' end
            return true,b
        end
        if not x.force then return false,'automatic from natural muzzle aim' end
        local rejects={}
        for _,p in ipairs(x.actor and {x.actor} or player.GetAll()) do
            local ok,why=eligible(x.a,p,x.now,x.force and {force=true} or nil)
            if ok then
                local w=p:GetActiveWeapon()
                return true,{p=p,w=w,clip=w:Clip1()}
            end
            if p~=x.a.owner and p~=x.a.q then rejects[#rejects+1]=tostring(p:UserID())..': '..(why or 'not aiming') end
        end
        return false,'no eligible third party / '..(#rejects>0 and table.concat(rejects,', ') or 'need third player')
    end,
    arm=function(r)
        r.expires=CurTime()+C.FriendWindow
        W.assists[r.obj.p]=r
        return true
    end,
    cancel=function(r)
        if W.assists[r.obj.p]==r then W.assists[r.obj.p]=nil end
    end,
    invalid=function(r) return not eligible(r.a,r.obj.p,CurTime(),r) end,
    run=function(x,b)
        -- Native action, no command, camera angle or GetTrace rewrite.
        -- Subsequent automatic rounds run through StepBursts.
        W.Unguard(b.p)
        W.artificial[b.p]=true
        local ok,result=pcall(W.ArtificialShot,b.p,b.w,x.now)
        W.artificial[b.p]=nil
        if not IsValid(b.w) then return false end
        if ok and result==false and b.w:Clip1()==b.clip then
            -- Actual usercmd injection only when the native invocation failed
            -- without consuming a round. Never fire twice after a partial call.
            local automatic=auto(b.w)
            W.friendInput[b.p]={w=b.w,a=x.a,left=automatic and math.min(3,b.clip) or 1,shots=0,expires=x.now+2.5,next=x.now,force=x.force}
            x.v.friendUntil=x.now+C.FriendGap
            W.Victim(b.p).friendUntil=x.now+C.FriendActorGap
            x.a.reaction='friendly_fire / native refused, input queued'
            return true
        end
        if not ok or result~=true or b.w:Clip1()~=b.clip-1 then
            x.a.reaction='friendly_fire / launch not confirmed'
            return false
        end
        if not W.Live(x.a.owner) or not W.Live(x.p) or not W.owners[x.a.owner] then return true end
        x.v.friendUntil=x.now+C.FriendGap
        local actor=W.Victim(b.p)
        actor.friendUntil=x.now+C.FriendActorGap
        local primary=b.w.Primary
        local automatic=auto(b.w)
        if automatic and b.w:Clip1()>0 then
            W.bursts[b.p]={w=b.w,a=x.a,left=math.min(2,b.w:Clip1()),expires=x.now+2,next=x.now+math.max(0.05,tonumber(primary.Wait) or 0.1),shots=1,force=x.force}
        end
        x.a.reaction="friendly_fire / 1 shot"
        return true
    end}

local function observe(a,p,now,target,reason)
    local v=W.Victim(a.q)
    local sight=v.friendSight and v.friendSight[p]
    if target~=a.q then
        if sight then
            sight.lost=sight.lost or now
            if now-sight.lost>=C.FriendReset then v.friendSight[p]=nil end
        end
        if W.Debugging() then a.friendRay=p:UserID()..' / '..reason end
        return
    end
    if sight then sight.lost=nil; return end
    local ok,why=eligible(a,p,now)
    if ok then ok,why=W.Allowed(a,v,now,false,'friendly') end
    if ok and (v.safe>now or (v.cool.friendly_fire or 0)>now or (v.friendUntil or 0)>now) then
        ok,why=false,'target recovery / cooldown'
    end
    if not ok then
        if W.Debugging() then a.friendReject=p:UserID()..' / natural aim, muzzle confirmed / '..why end
        return
    end
    v.friendSight=v.friendSight or setmetatable({},{__mode='k'})
    v.friendSight[p]={owner=a.owner}
    local chance=W.LastCalamity(a,now) and 1 or W.Band(a.score).friend
    W.Stat(a,'rolls')
    local pass=chance==1 or math.random()<chance
    local result='missed roll'
    if pass then
        W.Stat(a,'passed')
        -- Same registered incident, no pending slot. Revalidate the actual muzzle
        -- immediately before native fire. Do not disturb a pending landing etc.
        local fired,err=W.Attempt(a,v,now,'friendly_fire',false,'friendly',p)
        result=fired and (a.reaction or 'initiated') or tostring(err)
    end
    if W.Debugging() then
        a.friendReason=string.format('%d natural aim / muzzle confirmed / ready / %.0f%% / %s / %s',
            p:UserID(),100*chance,pass and 'pass' or 'fail',result)
    end
end

function W.ScanFriends(now)
    if now<W.nextFriend then return end
    W.nextFriend=now+C.FriendScanTime
    local targets={}
    for _,s in pairs(W.owners) do
        for q,a in pairs(s.pairs) do
            if a.active and a.awakened and a.score>=45 and a.defense<=now and W.Live(q) and W.Live(a.owner) then
                local ok,why=W.Allowed(a,W.Victim(q),now,false,'friendly')
                if ok then
                    local best=targets[q]
                    local rank=a.score+(W.LastCalamity(a,now) and 101 or 0)
                    if not best or rank>best.rank then targets[q]={a=a,pos=q:GetPos(),rank=rank} end
                elseif W.Debugging() then a.friendReject=why end
            end
        end
    end
    if not next(targets) then return end
    local roster=player.GetAll()
    local used=0
    for i=1,#roster do
        local index=(W.friendCursor+i-1)%#roster+1
        local p=roster[index]
        if W.Live(p) and not W.assists[p] and not W.bursts[p] and not W.friendInput[p] then
            local w=p:GetActiveWeapon()
            local gun=W.Gun(w) and w.GetTrace
            local checked,target,reason
            for q,row in pairs(targets) do
                local a=row.a
                if p~=q and p~=a.owner then
                    if not gun or p:GetPos():DistToSqr(row.pos)>C.FriendRadius^2 then
                        local v=W.victims[q]
                        if v and v.friendSight and v.friendSight[p] then observe(a,p,now,nil,'away / holstered') end
                    elseif not p:KeyDown(IN_ATTACK) and not p:KeyDown(IN_USE) then
                        if not checked then
                            if used>=C.FriendSightBudget then W.friendCursor=index-1; return end
                            used=used+1
                            local ok
                            ok,target,reason=pcall(muzzleTarget,p,w)
                            if not ok then target=nil; reason='muzzle adapter error' end
                            checked=true
                        end
                        observe(a,p,now,target,reason)
                    end
                end
            end
        end
    end
    W.friendCursor=0
end

local function medicalInput(p,w,cmd,now,equipped)
    local m=W.meds[p]
    if not m or m.w~=w then m={w=w}; W.meds[p]=m; equipped=true end
    local use=cmd.KeyDown and (cmd:KeyDown(IN_ATTACK) or cmd:KeyDown(IN_ATTACK2))
    local pressing=use and not m.held
    m.held=use
    if (equipped or pressing) and not (m.dropping and m.dropping>now) and (pressing or (m.next or 0)<=now) then
        m.next=now+0.35
        local best
        for _,s in pairs(W.owners) do
            local a=s.pairs[p]
            if a and a.active and a.score>=45 and (not best or a.score>best.score) and W.Allowed(a,W.Victim(p),now,false,'medicine',true) then best=a end
        end
        local chance=pressing and (injured(p.organism) and 0.97 or 0.9) or 0.65
        if best and (best.score>=75 or math.random()<chance) then
            m.action=true
            local v=W.Victim(p)
            if (v.cool.medicine_drop or 0)<=now then
                if v.pending and not v.pending.force then W.Cancel(v.pending.a,'medical use') end
                if W.assists[p] then W.Cancel(W.assists[p].a,'medical use') end
                W.Attempt(best,v,now,'medicine_drop',false,'medicine',nil,nil,true)
            end
            m.action=nil
        end
    end
    if W.meds[p] and W.meds[p].dropping and W.meds[p].dropping>now then
        cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2)
    end
end

function W.ContextCommand(p,cmd,now)
    if not W.Live(p) then return end
    local w=p:GetActiveWeapon()
    if IsValid(w) and w.ENT then W.GuardThrow(p,w) end
    local d=W.draws[p]
    if W.held[p]~=w then W.held[p]=nil end
    if d and (now>d.expires or not IsValid(d.w)) then W.draws[p]=nil; d=nil end
    local equipped=d and w==d.w and w:GetOwner()==p and W.held[p]~=w
    if equipped and not d.confirmed then
        d.confirmed=now
        if W.Gun(w) then d.expires=now+C.FriendWindow end
    end
    if d and d.confirmed and not equipped then W.draws[p]=nil end
    if equipped and w.deploy and not medicine(w) then return end
    if equipped then
        W.held[p]=w
        if W.Gun(w) and W.ArtificialReady(w,now) then
            local best
            for _,s in pairs(W.owners) do
                local a=s.pairs[p]
                if a and a.active and a.score>=75 and (not best or best.score<a.score)
                    and W.Allowed(a,W.Victim(p),now,false,'draw') then best=a end
            end
            if best and math.random()<C.DrawChance then W.Attempt(best,W.Victim(p),now,'accidental_discharge',false,'draw') end
        end

        W.draws[p]=nil
    end
    if medicine(w) then medicalInput(p,w,cmd,now,equipped) else W.meds[p]=nil end
    local r=W.assists[p]
    if not r or (r.checkAt or 0)>now then return end
    r.checkAt=now+0.05
    if r.expires<=now or r.e.invalid(r) then W.Cancel(r.a,'friendly window expired or participant changed')
    elseif not (cmd.KeyDown and (cmd:KeyDown(IN_ATTACK) or cmd:KeyDown(IN_USE))) and aimed(p,w,r.a.q,now) then
        W.Trigger(r.a.q,'friendly')
    end
end

local function liveBurst(p,r,now)
    local a,w=r.a,r.w
    local s=W.owners[a.owner]
    local v=W.victims[p]
    return now<r.expires and W.Live(p) and W.Live(a.q) and W.Live(a.owner)
        and s and s.pairs[a.q]==a and (r.force and W.Debugging() or (not r.force and a.active and a.defense<=now))
        and (r.force or not W.Window(a,now)) and not W.Forced(p,now) and not W.Immobile(p,now) and not W.FateLocked(p)
        and not W.Forced(a.q,now) and not W.Immobile(a.q,now) and not W.Forced(a.owner,now)
        and (r.force or not conflict(p,a.q,now)) and p:GetPos():DistToSqr(a.q:GetPos())<=C.FriendRadius^2
        and IsValid(w) and w:GetOwner()==p and p:GetActiveWeapon()==w and not w.reload and not w.deploy
        and not (v and v.jam and v.jam.weapon==w and v.jam.ends>now)
end

function W.StepBursts(now)
    for p,r in pairs(W.bursts) do
        local w=r.w
        if not liveBurst(p,r,now) or p:KeyDown(IN_ATTACK) or p:KeyDown(IN_USE) or w:Clip1()<=0
            or now>=r.next and W.ArtificialReady(w,now) and not aimed(p,w,r.a.q,now) then
            W.bursts[p]=nil
        elseif now>=r.next and W.ArtificialReady(w,now) then
            local clip=w:Clip1()
            W.Unguard(p); W.artificial[p]=true
            local ok,result=pcall(W.ArtificialShot,p,w,now)
            W.artificial[p]=nil
            if not ok or not result or not IsValid(w) or w:Clip1()~=clip-1 then W.bursts[p]=nil
            else
                r.left=r.left-1; r.shots=r.shots+1
                r.a.reaction='friendly_fire / '..r.shots..' shots'
                r.next=now+math.max(0.05,tonumber(w.Primary.Wait) or 0.1)
                if r.left<=0 then W.bursts[p]=nil end
            end
        end
    end
end

function W.InputArtificial(p,now)
    local r=W.friendInput and W.friendInput[p]
    return r and r.sent and now<=r.sent+0.25
end
function W.StepFriendlyInput(now)
    for p,r in pairs(W.friendInput) do
        local w=r.w
        if not liveBurst(p,r,now) then
            r.a.reaction='friendly_fire / input expired after '..r.shots..' shots'; W.friendInput[p]=nil
        elseif r.sent then
            local spent=r.clip-w:Clip1()
            if spent~=0 and (spent~=1 or W.LaunchCount(p)<=r.launches) then
                W.WeaponSync(p,w,0,false)
                r.a.reaction='friendly_fire / unexpected clip or missing launch'
                W.friendInput[p]=nil
            elseif spent==1 then
                if r.shots==0 then
                    W.Stat(r.a,'success')
                    W.RecordOutcome(W.Victim(r.a.q),'impact',now)
                end
                r.shots=r.shots+spent; r.left=r.left-spent; r.sent=nil
                r.next=now+math.max(0.07,tonumber(w.Primary.Wait) or 0.1)
                local own=not (game and game.SinglePlayer and game.SinglePlayer())
                r.a.reaction='friendly_fire / verified '..r.shots..' input shots'
                W.WeaponSync(p,w,0,false,own)
                if r.left<=0 then W.friendInput[p]=nil end
            elseif now-r.sent>0.15 then
                r.a.reaction='friendly_fire / input refused, no round spent'
                W.friendInput[p]=nil
            end
        end
    end
end
function W.FriendlyInput(p,cmd,now)
    local r=W.friendInput[p]
    if not r or not cmd.AddKey or not liveBurst(p,r,now) then return false end
    if cmd:KeyDown(IN_ATTACK) or cmd:KeyDown(IN_USE) then W.friendInput[p]=nil; return false end
    if r.sent or now<r.next or now>=r.expires or not W.ArtificialReady(r.w,now) then return false end
    if not aimed(p,r.w,r.a.q,now) then W.friendInput[p]=nil; return false end
    local v=W.Victim(p)
    if v.jam then return false end -- don't manufacture bullets through a jam
    W.Unguard(p)
    r.clip=r.w:Clip1(); r.sent=now; r.launches=W.LaunchCount(p)
    cmd:AddKey(IN_ATTACK)
    return true
end
