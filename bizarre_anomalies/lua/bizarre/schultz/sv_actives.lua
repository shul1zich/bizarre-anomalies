local S=BZ.Schultz
local C=S.C
local function bombTarget(s,t)
    if S.Live(s.attacker) and t-s.hitAt<=C.attackMemory then return s.attacker end
    for a,time in pairs(s.aim) do
        if t-time<.3 and S.Live(a) and S.Muzzle(a,a:GetActiveWeapon())==s.p then return a end
    end
    local closest,dist
    for a in pairs(s.marks) do
        if S.Live(a) then
            local d=s.p:GetPos():DistToSqr(BZ.Body(a):GetPos())
            if not dist or d<dist then closest,dist=a,d end
        end
    end
    local a=closest or BZ.PlayerOfBody(s.p:GetEyeTrace().Entity)
    if S.Live(a) and a~=s.p then return a end
end

function S.Bounce(v,n,delta)
    local reflected=v-n*(2*v:Dot(n))
    local bias=delta:GetNormalized()
    -- Do not bias into the contact plane, or inject speed on each collision.
    bias=bias-n*bias:Dot(n)
    return (reflected:GetNormalized()+bias*.46):GetNormalized()*math.min(v:Length()*.82,740)
end
local function throw(s,t)
    if IsValid(s.bomb) then return false end
    local p=s.p
    local a=bombTarget(s,t)
    local src,dir=p:EyePos(),p:GetAimVector()
    local tr=util.TraceHull({start=src,endpos=src+dir*26,filter=p,mins=Vector(-4,-4,-4),
        maxs=Vector(4,4,4),mask=MASK_SOLID})
    if tr.Hit or tr.StartSolid then return false end
    local e=ents.Create('ent_hg_grenade_pipebomb')
    if not IsValid(e) then return false end
    e:SetPos(tr.HitPos)
    e:SetAngles(dir:Angle())
    e:SetOwner(p)
    e.owner=p; e.owner2=p; e.team=p:Team(); e.steamid=p:SteamID()
    e:Spawn()
    local phys=e:GetPhysicsObject()
    if not IsValid(phys) or not e.Arm then e:Remove(); return false end
    e:Arm(t)
    phys:SetVelocity(dir*720+p:GetVelocity())
    p:AnimRestartGesture(GESTURE_SLOT_GRENADE,ACT_HL2MP_GESTURE_RANGE_ATTACK_GRENADE,true)
    s.bomb=e
    local nextHit=0
    s.callback=e:AddCallback('PhysicsCollide',function(ent,data)
        if ent~=s.bomb or not S.Live(a) or data.Speed<90 or nextHit>CurTime()
            or IsValid(data.HitEntity) and (data.HitEntity:IsPlayer() or data.HitEntity:IsRagdoll()) then return end
        nextHit=CurTime()+.11
        s.bounce=S.Bounce(data.OurOldVelocity,data.HitNormal,BZ.Body(a):WorldSpaceCenter()-data.HitPos)
    end)
    S.Used(s,'pipe',t)
    return true
end
local function disarm(s,a,src)
    if not S.Live(a) or a==s.p then return false end
    local held=a:GetActiveWeapon()
    if not S.Combat(held) or held.NoDrop or a:GetNWFloat('willsuicide',0)>0 then return false end
    local point=S.Point(BZ.Body(a),'R_Hand')
    local tr=util.TraceLine({start=src,endpos=point,mask=MASK_SHOT,filter={s.p,s.gun}})
    if tr.StartSolid or tr.Hit and tr.Entity~=held and BZ.PlayerOfBody(tr.Entity)~=a then return false end
    if held.ReadyToThrow and held.Throw and held.ENT then
        local fuse=held.SpoonTime or CurTime()
        held.ReadyToThrow=false
        held:Throw(0,fuse,nil,Vector(),Angle())
        held:Remove()
    else
        hg.drop(a,held,nil,40)
        s.kick={w=held,at=CurTime()+.08,dir=a:GetRight()*165+Vector(0,0,48)}
    end
    local fx=EffectData()
    fx:SetOrigin(point); fx:SetNormal((src-point):GetNormalized()); fx:SetMagnitude(1); fx:SetScale(1); fx:SetRadius(2)
    util.Effect('Sparks',fx,true,true)
    S.Sound(a,'disarm')
    return true
end
function S.Disarm(w)
    local p=w:GetOwner()
    local s=S.owners[p]
    if not s or s.gun~=w or not s.disarm then return false end
    s.disarm=nil
    w:SetNWBool('BZ.S.Disarm',false)
    local a,src=S.Muzzle(p,w)
    S.Used(s,'disarm',CurTime())
    return a and disarm(s,a,src) or false
end

-- Replicate a bounded set of fixed points, never a stream of aim commands.
local function brass(s,done)
    local v=s.volley
    net.Start('bz_schultz_brass')
    net.WriteUInt(s.p:EntIndex(),16)
    net.WriteUInt(done and 0 or #v.points,3)
    if not done then
        net.WriteFloat(v.deadline)
        for _,pt in ipairs(v.points) do net.WriteVector(pt) end
    end
    net.Broadcast()
end
local function clear(s)
    if s.volley then brass(s,true) end
    s.volley=nil
    if IsValid(s.gun) then s.gun:SetNWBool('BZ.S.Volley',false) end
end
function S.Cancel(s)
    clear(s)
    s.disarm=nil
    if IsValid(s.gun) then s.gun:SetNWBool('BZ.S.Disarm',false) end
end
local function release(s)
    local v=s.volley
    local p=s.p
    local fallback=p:GetEyeTrace().HitPos
    clear(s)
    S.Sync(s,'volley')
    for i,pt in ipairs(v.points) do
        local dir=((v.goals[i] or fallback)-pt):GetNormalized()
        if util.IsInWorld(pt) and dir:LengthSqr()>.9 then S.Projectile(p,p,pt,dir,0) end
    end
end
function S.Commands(s,cmd)
    local v=s.volley
    local l,r=cmd:KeyDown(IN_ATTACK),cmd:KeyDown(IN_ATTACK2)
    if v.ready and not v.confirm then
        if l and not v.left and #v.goals<v.count then
            local p=s.p
            local src=p:EyePos()
            local tr=util.TraceLine({start=src,endpos=src+cmd:GetViewAngles():Forward()*C.range,mask=MASK_SHOT,filter={p,s.gun}})
            v.goals[#v.goals+1]=tr.HitPos
            S.Sync(s)
        end
        if r and not v.right or #v.goals==v.count then v.confirm=true end
    end
    v.left=l; v.right=r
    cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2); cmd:RemoveKey(IN_RELOAD)
end
local function volleyTick(s,t)
    local p,w,v=s.p,s.gun,s.volley
    if not S.Free(p,t) or not IsValid(w) or w:GetOwner()~=p or w.reload then clear(s); S.Sync(s); return end
    if v.ready then
        if v.confirm or t>=v.deadline then release(s) end
        return
    end
    if p:GetActiveWeapon()~=w then
        if t>v.start+.6 then clear(s); S.Sync(s) end
        return
    end
    if t<v.next then return end
    local i=#v.points+1
    local src,ang=p:EyePos(),p:EyeAngles()
    local dest=src+ang:Forward()*58+ang:Right()*((i-(v.count+1)/2)*7)+ang:Up()*-4
    local tr=util.TraceLine({start=src,endpos=dest,mask=MASK_SHOT,filter={p,w}})
    local refused=false
    if BZ.WOU.owners and next(BZ.WOU.owners) then
        refused=BZ.WOU.BeforeShot(p,w,t,true,ang:Forward())
        if s.volley~=v then return end
    end
    if tr.StartSolid or tr.Fraction<.15 or refused or not S.Spend(w) then
        clear(s); S.Sync(s); return
    end
    if i==1 then S.Used(s,'curtain',t) end
    v.points[i]=tr.HitPos-ang:Forward()*2
    S.Flash(p,src,ang:Forward())
    v.next=t+1/v.count
    if i==v.count then
        v.ready=true; v.deadline=t+3
        S.Sync(s,'stop')
    end
    brass(s)
end
function S.ActivesTick(s,t)
    if s.bomb then
        if not IsValid(s.bomb) then
            s.bomb=nil; s.bounce=nil; S.Sync(s)
        elseif s.bounce then
            local phys=s.bomb:GetPhysicsObject()
            if IsValid(phys) and not s.bomb.Exploded then
                phys:SetVelocity(s.bounce)
                S.Sound(s.bomb,'bounce')
            end
            s.bounce=nil
        end
    end
    local k=s.kick
    if k and t>=k.at then
        s.kick=nil
        if IsValid(k.w) and not IsValid(k.w:GetOwner()) and not IsValid(k.w:GetParent()) then
            local phys=k.w:GetPhysicsObject()
            if IsValid(phys) then phys:AddVelocity(k.dir) end
        end
    end
    if s.volley then volleyTick(s,t) end
end
function S.Use(s,id,t)
    if not C.unlock[id] or not S.Ready(s,id,t) or not S.Available(s,t) then return false end
    if id=='pipe' then return throw(s,t) end
    local w=s.gun
    if not IsValid(w) or w.reload or S.Rounds(w)==0 or w:GetOwner()~=s.p then return false end
    if id=='disarm' then
        s.disarm=not s.disarm
        w:SetNWBool('BZ.S.Disarm',s.disarm)
    elseif id=='curtain' and not s.disarm then
        s.volley={points={},goals={},start=t,next=t,count=S.Rounds(w),deadline=t+4, left=true,right=true}
        w:SetNWBool('BZ.S.Volley',true)
    else return false end
    s.p:SelectWeapon(C.class)
    S.Sync(s)
    return true
end
net.Receive('bz_schultz_use',function(len,p)
    local s=S.owners[p]
    if not s or len~=3 or (s.lastUse or -1)+.18>CurTime() then return end
    s.lastUse=CurTime()
    local id=C.order[net.ReadUInt(3)]
    if id=='pipe' or id=='disarm' or id=='curtain' then S.Use(s,id,s.lastUse) end
end)
