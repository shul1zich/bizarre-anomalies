local S,R=BZ.Schultz,BZ.Revenant
local C=R.C
local active,queue,kicks={},{},{}
local id='BZ.Revenant.Draw'
local cursor,nextScan=1,0
local function queueDraw(p,w)
    if IsValid(p) and IsValid(w) then queue[p]={weapon=w,untilTime=CurTime()+.45} end
end
local function kick(p)
    -- LegAttack runs this veto hook before animation. Wait for InLegKick
    -- to prove it actually started, then reproduce its contact hull.
    kicks[p]={prior=p.InLegKick or 0,expires=CurTime()+.12}
end
local function kickTarget(p)
    local low=p:KeyDown(IN_DUCK) or p:Crouching()
    local pos=low and p:GetPos()+p:OBBCenter()-p:GetUp()*5 or p:EyePos()
    local angle=p:EyeAngles()
    angle.p=low and 0 or math.max(10,angle.p)
    local r=Vector(5,5,5)
    local tr=util.TraceHull({start=pos,endpos=pos+angle:Forward()*82,filter={p,BZ.Body(p)},mins=-r,maxs=r})
    if not tr.StartSolid then return tr.Entity end
end
local function release(s)
    s.quick=false
    s.seen=nil
    active[s.p]=nil
    if next(active) then return end
    for _,event in ipairs({'PlayerSwitchWeapon','WeaponEquip','PlayerCanLegAttack'}) do hook.Remove(event,id) end
    queue={}; kicks={}; cursor=1; nextScan=0
end
local function notify(s,target,auto,angle)
    net.Start('bz_rev_assist')
    net.WriteBool(target~=nil)
    if target then
        net.WriteEntity(target)
        net.WriteBool(auto)
        net.WriteAngle(angle)
        net.WriteFloat(CurTime()+C.assist)
    end
    net.Send(s.p)
end
function R.Forget(p)
    queue[p]=nil; kicks[p]=nil
    for _,other in pairs(active) do other.seen[p]=nil end
    for _,other in pairs(R.owners) do
        if other.assist and other.assist.target==p then
            other.assist=nil
            if IsValid(other.p) then notify(other) end
        end
    end
end
function R.Cancel(s)
    if s.quick then release(s) end
    if s.assist and IsValid(s.p) then notify(s) end
    s.assist=nil
    R.Forget(s.p)
end
local function kind(w)
    if not IsValid(w) then return end
    if C.poisons[w:GetClass()] or C.poisons[w.Base] then return 'poison' end
    return S.Kind(w)
end
function R.Stance(s,t)
    if s.quick then release(s); return true end
    local p=s.p
    if not S.Free(p,t) or s.assist or s.gun.reload or S.Rounds(s.gun)==0 or p.organism.rarmamputated then return false end
    p:SelectWeapon(S.C.hands)
    local held=p:GetActiveWeapon()
    if not IsValid(held) or held:GetClass()~=S.C.hands then return false end
    if not next(active) then
        hook.Add('PlayerSwitchWeapon',id,function(a,_,w) queueDraw(a,w) end)
        hook.Add('WeaponEquip',id,function(w,a) queueDraw(a,w) end)
        hook.Add('PlayerCanLegAttack',id,kick)
    end
    s.reloadRequest=nil
    s.quick=true; s.seen={}
    active[p]=s
    for _,q in ipairs(player.GetAll()) do s.seen[q]=S.Held(q) or false end
    return true
end
local function inView(s,a)
    local p=s.p
    local v=BZ.Body(a):WorldSpaceCenter()-p:EyePos()
    local eye=p:EyeAngles()
    local d=v:Dot(eye:Forward())
    if d<=0 then return false end
    local f=p:GetFOV()
    local width=math.tan(math.rad((f>0 and f or 90)*.5))*d
    return math.abs(v:Dot(eye:Right()))<=width*.75*(s.aspect or 4/3) and math.abs(v:Dot(eye:Up()))<=width*.75
end
local function swap(p,q)
    if not S.Free(q,CurTime()) or not p:OnGround() or not q:OnGround() then return false end
    local from,to=p:GetPos(),q:GetPos()
    local ignore={p,q}
    if not R.Space(p,to,ignore) or not R.Space(q,from,ignore) then return false end
    local hands=q:GetWeapon(S.C.hands)
    if not IsValid(hands) then return false end
    q:SelectWeapon(S.C.hands)
    if q:GetActiveWeapon()~=hands then return false end
    if R.owners[p] then R.owners[p].verify=nil end
    if R.owners[q] then R.owners[q].verify=nil end
    p:SetPos(to); q:SetPos(from)
    p:SetLocalVelocity(vector_origin); q:SetLocalVelocity(vector_origin)
    return true
end
local function spend(s,t)
    local p,w=s.p,s.gun
    for i=1,C.chambers do
        if w.Drum[1]==1 then break end
        w:ShiftDrum(1)
    end
    local charged=S.Charged(s.mask,1)
    w.Drum[1]=-1
    w:ShiftDrum(1)
    w.BZRRound=nil
    R.Commit(s)
    w:SetLastShootTime(t)
    w.Primary.Next=t+w.Primary.Wait
    w:SetNextPrimaryFire(w.Primary.Next)
    return charged
end
function R.Disarm(s,t)
    local p,w=s.p,s.gun
    if w.reload or p.organism.rarmamputated or w:Clip1()<1 or S.Rounds(w)==0
        or (w.Primary.Next or 0)>t or not hg.organism.AmputateLimb then return false end
    local q,item,shot=S.DisarmTarget(s)
    if not q then R.Sync(s,R.cue.miss); return false end
    local org=q.organism
    local left=org.rarmamputated
    if left and org.larmamputated then return false end
    if left then
        local pos=S.BonePoint(BZ.Body(q),'L_Hand')
        if pos then
            local tr=util.TraceLine({start=shot.src,endpos=pos,filter={p,w,BZ.Body(p)},mask=MASK_SHOT})
            if tr.Entity==BZ.Body(q) and not tr.StartSolid then
                shot.pos,shot.dir,shot.tr=pos,(pos-shot.src):GetNormalized(),tr
            end
        end
    end
    local v=BZ.WOU.victims[p]
    if v and v.jam and v.jam.weapon==w and v.jam.ends>t then return false end
    if BZ.WOU.owners[q] and BZ.WOU.BeforeShot(p,w,t,true,shot.dir,q) then return false end
    if not R.Personal(p,w) or w:Clip1()<1 or S.Held(q)~=item then return false end
    R.Cancel(s)
    p:SelectWeapon(C.class)
    if S.Held(p)~=w then return false end
    S.FinishDraw(w)
    if BZ.Body(p)~=p then
        local hand=S.BonePoint(BZ.Body(p),'R_Hand')
        if not hand then return false end
        local tr=util.TraceLine({start=hand,endpos=shot.pos,filter={p,w,BZ.Body(p),w.fakeGun},mask=MASK_SHOT})
        if tr.StartSolid or tr.Entity~=BZ.Body(q) then return false end
        shot.src,shot.tr,shot.dir=hand,tr,(shot.pos-hand):GetNormalized()
    end
    spend(s,t)
    p:SetEyeAngles(shot.dir:Angle())
    net.Start('bz_rev_cut'); net.WriteAngle(shot.dir:Angle()); net.Send(p)
    S.ShotFlash(s,shot)
    S.ReleaseItem(s,q,item,t)
    local limb=left and 'larm' or 'rarm'
    if S.Live(q) and not org[limb..'amputated']
        and not (BZ.Inverse and BZ.Inverse.BlockAction(q,6,shot.pos)) then
        hg.organism.AmputateLimb(org,limb)
    end
    R.Confirmed(s,shot.pos)
    return true
end
local function shoot(s,shot,t)
    local charged=spend(s,t)
    S.ShotFlash(s,shot)
    if charged then
        if S.FireSpecial(s,{src=shot.src,dir=shot.dir},C.ammo) then R.Confirmed(s,shot.pos,true) end
        return
    end
    local p,w=s.p,s.gun
    local ammo=hg.ammotypeshuy[C.ammo].BulletSettings
    local b={Attacker=p,Inflictor=w,AmmoType=C.ammo,Src=shot.src,Dir=shot.dir,
        Filter={w,p},Num=1,Spread=vector_origin,Force=ammo.Force/1.5,Damage=ammo.Damage,
        Penetration=ammo.Penetration*C.penetrationMultiplier,Diameter=ammo.Diameter,
        MaxPenLen=100,penetrated=0,Callback=hg.bulletHit,DontUsePhysBullets=true}
    w:FireLuaBullets(b)
    R.Confirmed(s,shot.pos)
end
local function respond(s,a,t,event)
    local p,w=s.p,s.gun
    if not s.quick or a==p or not S.Live(a) or S.Hidden(a) or BZ.WOU.Forced(a,t)
        or not S.Free(p,t) or not R.Personal(p,w) or w.reload or p.organism.rarmamputated
        or S.Rounds(w)==0 or w:Clip1()<1 then return end
    if p:EyePos():DistToSqr(BZ.Body(a):WorldSpaceCenter())>C.range^2 then return end
    local shot=S.Anatomy(s,a,'Head1')
    if not shot then return end
    local auto=event~='aim'
    local v=BZ.WOU.victims[p]
    if v and v.jam and v.jam.weapon==w and v.jam.ends>t then return end
    if auto and BZ.WOU.owners[a] and BZ.WOU.BeforeShot(p,w,t,true,shot.dir,a) then return end
    if not R.Personal(p,w) or not s.quick then return end
    s.drawing=true
    p:SelectWeapon(C.class)
    s.drawing=nil
    if p:GetActiveWeapon()~=w then return end
    S.FinishDraw(w)
    release(s)
    if not auto and not inView(s,a) and swap(p,a) then
        event='swap'
        shot.dir=(a:EyePos()-p:EyePos()):GetNormalized()
    end
    s.reaction=event
    local turn=shot.dir:Angle()
    p:SetEyeAngles(turn)
    notify(s,a,auto,turn)
    if auto then shoot(s,shot,t)
    else s.assist={target=a,ends=t+C.assist} end
    R.Sync(s)
end
function R.Track(s,t)
    local x=s.assist
    if t>=x.ends then s.assist=nil; return end
    if not S.Free(s.p,t) or not S.Live(x.target) or S.Hidden(x.target)
        or S.Held(s.p)~=s.gun or not S.Anatomy(s,x.target,'Head1') then
        s.assist=nil; notify(s)
    end
end
local function draw(a,w,t,budget)
    for p,s in pairs(active) do
        if budget<=0 then return 0 end
        if s.seen[a]~=(w or false) then
            s.seen[a]=w or false
            if p~=a and kind(w) then
                budget=budget-1
                respond(s,a,t,'draw')
            end
        end
    end
    return budget
end
function R.Scan(t)
    if not next(active) then return end
    local budget=C.drawBudget
    for a,x in pairs(kicks) do
        if budget<=0 then break end
        if not S.Live(a) or t>x.expires then kicks[a]=nil
        elseif (a.InLegKick or 0)>math.max(x.prior,t) then
            kicks[a]=nil
            local s=active[kickTarget(a)]
            if s then respond(s,a,t,'kick') end
            budget=budget-1
        end
    end
    -- Drawing REQUIEM can synchronously queue another switch. Dispatch
    -- from a snapshot so that the live event table is never rehashed mid-loop.
    if next(queue) then
        local pending=queue
        queue={}
        for a,x in pairs(pending) do
            if not next(active) then break end
            if S.Live(a) and IsValid(x.weapon) and t<=x.untilTime then
                if budget>0 and S.Held(a)==x.weapon then budget=draw(a,x.weapon,t,budget)
                elseif not queue[a] then queue[a]=x end
            end
        end
    end
    if t<nextScan or not next(active) then return end
    nextScan=t+C.scan
    local list=player.GetAll()
    local scans=C.scanBudget
    for _=1,#list do
        if scans<=0 or not next(active) then break end
        if cursor>#list then cursor=1 end
        local a=list[cursor]
        cursor=cursor+1
        if S.Live(a) then
            local w=S.Held(a)
            -- Reconcile missed events such as ragdoll ActiveWeapon changes.
            budget=draw(a,w,t,budget)
            if kind(w)=='gun' and next(active) then
                scans=scans-1
                local s=active[S.Muzzle(a,w)]
                if s and s.seen[a]==w then respond(s,a,t,'aim') end
            end
        end
    end
end
