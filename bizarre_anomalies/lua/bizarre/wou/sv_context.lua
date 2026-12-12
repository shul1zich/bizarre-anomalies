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
    for _,row in pairs(W.conflicts) do row[p]=nil end
end

local function medicine(w)
    if not IsValid(w) or not isfunction(w.Heal) or type(w.modeValues)~='table'
        or not isfunction(w.PrimaryAttack) or W.Gun(w) then return false end
    if not (w.ScrappersSlot=='Medicine' or w.Base=='weapon_bandage_sh' or w.Base=='weapon_hg_medicine_base'
        or w:GetClass()=='weapon_painkillers_tpik') then return false end
    for _,amount in pairs(w.modeValues) do
        if isnumber(amount) and amount>0 then return true end
    end
    return false
end
local function injured(o)
    return (o.wounds and next(o.wounds)~=nil) or (o.blood or 5000)<4500 or (o.pain or 0)>5
end
W.Register{id='medicine_drop',category='context',tier=2,min=30,short=true,cooldown=12,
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
    if p==a.q or p==a.owner or not W.Live(p) or not W.Live(a.q) or W.Immobile(p,now) or W.Forced(p,now)
        or p:InVehicle() or W.FateLocked(p) or W.artificial[p] or conflict(p,a.q,now)
        or p:GetPos():DistToSqr(a.q:GetPos())>C.FriendRadius^2 then return false end
    local v=W.victims[p] or {}
    if v.pending or v.running or (v.safe or 0)>now or (v.gap or 0)>now or (v.friendUntil or 0)>now
        or (W.assists[p] and W.assists[p]~=r) then return false end
    local w=p:GetActiveWeapon()
    if not W.Loaded({p=p,w=w,v=v}) or not w.GetTrace or w.UsePhysBullets
        or GetGlobalBool('PhysBullets_ReplaceDefault',false) then return false end
    local ammo=hg.ammotypeshuy and hg.ammotypeshuy[w.Primary.Ammo]
    if not ammo or not ammo.BulletSettings or ammo.BulletSettings.IsBlank then return false end
    if r and (r.obj.w~=w or r.obj.clip~=w:Clip1()) then return false end
    return true
end
local function aimed(p,w,q,now)
    if p:KeyDown(IN_ATTACK) or p:KeyDown(IN_USE) or not W.Ready(w,now) then return false end
    local tr,pos,ang=w:GetTrace(true)
    if not tr or not pos or not ang or tr.StartSolid or BZ.PlayerOfBody(tr.Entity)~=q then return false end
    local params={start=p:EyePos(),endpos=pos,mask=MASK_SHOT,filter={p,w,w.worldModel}}
    local toMuzzle=util.TraceLine(params)
    if toMuzzle.Hit or toMuzzle.StartSolid then return false end
    params.start=pos; params.endpos=pos+ang:Forward()*(C.FriendRadius+100)
    local path=util.TraceLine(params)
    return not path.StartSolid and BZ.PlayerOfBody(path.Entity)==q
end

W.Register{id='friendly_fire',category='context',tier=3,min=60,short=true,cooldown=C.FriendGap,trigger='friendly',
    check=function(x)
        if (x.v.friendUntil or 0)>x.now then return false,'participant cooldown' end
        local r=x.v.pending
        if x.trigger=='friendly' then
            local b=x.plan
            if not b or not eligible(x.a,b.p,x.now,r) or not aimed(b.p,b.w,x.p,x.now) then return false,'aim lost' end
            return true,b
        end
        if not x.actor and not x.force then return false,'waiting for third party equip' end
        for _,p in ipairs(x.actor and {x.actor} or player.GetAll()) do
            if eligible(x.a,p,x.now) then
                local w=p:GetActiveWeapon()
                return true,{p=p,w=w,clip=w:Clip1()}
            end
        end
        return false,'no eligible third party / conflict, range or unsupported HG'
    end,
    arm=function(r)
        local d=W.draws[r.obj.p]
        r.expires=(not r.force and d and d.confirmed or CurTime())+C.FriendWindow
        W.assists[r.obj.p]=r
        return true
    end,
    cancel=function(r)
        if W.assists[r.obj.p]==r then W.assists[r.obj.p]=nil end
    end,
    invalid=function(r) return not eligible(r.a,r.obj.p,CurTime(),r) end,
    run=function(x,b)
        -- One native HG action. Neither a command, a view angle nor a
        -- GetTrace result is rewritten. Only synchronous FireLuaBullets.
        W.Unguard(b.p)
        W.artificial[b.p]=true
        local ok,err=pcall(b.w.PrimaryAttack,b.w,true)
        W.artificial[b.p]=nil
        if not ok then error(err) end
        if not IsValid(b.w) or b.w:Clip1()~=b.clip-1 then return false end
        x.v.friendUntil=x.now+C.FriendGap
        local actor=W.Victim(b.p)
        actor.friendUntil=x.v.friendUntil
        actor.gap=x.now+C.MinGap
        return true
    end}

local function draw(p,now)
    local best
    for _,s in pairs(W.owners) do
        for _,a in pairs(s.pairs) do
            if a.score>=60 and a.active and a.defense<=now and (not best or a.score>best.score)
                and eligible(a,p,now) and W.Allowed(a,W.Victim(a.q),now) then best=a end
        end
    end
    if best and math.random()<C.FriendChance then
        W.Attempt(best,W.Victim(best.q),now,'friendly_fire',false,nil,p)
    end
end

local function medicalInput(p,w,cmd,now,equipped)
    local m=W.meds[p]
    if not m or m.w~=w then m={w=w}; W.meds[p]=m end
    local use=cmd.KeyDown and (cmd:KeyDown(IN_ATTACK) or cmd:KeyDown(IN_ATTACK2))
    local pressing=use and not m.held
    m.held=use
    if (equipped or pressing) and (m.next or 0)<=now then
        m.next=now+0.35
        local best
        for _,s in pairs(W.owners) do
            local a=s.pairs[p]
            if a and a.active and a.score>=30 and (not best or a.score>best.score) and W.Allowed(a,W.Victim(p),now) then best=a end
        end
        local chance=pressing and injured(p.organism) and 0.78 or pressing and 0.48 or 0.3
        if best and math.random()<chance then
            m.action=true
            W.Attempt(best,W.Victim(p),now,'medicine_drop')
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
    if equipped and w.deploy then return end
    if equipped then
        W.held[p]=w
        if W.Gun(w) then draw(p,now) end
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
