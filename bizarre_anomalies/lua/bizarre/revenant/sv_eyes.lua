-- Only active pairs own entities. State 1 forms, 2 hunts, 3 grips, 4 breaks, 5 executes.
local R,S=BZ.Revenant,BZ.Schultz
local A=R.C.abyss
local legs={'rleg','lleg'}
local feet={'R_Foot','L_Foot'}
local calves={'R_Calf','L_Calf'}
local up=Vector(0,0,1)
local hull=Vector(8,8,8)
local floorClearance=Vector(-7,-7,-2)
local probes={'Pelvis','Head1','R_Foot','L_Foot','Spine2'}
local controllers=setmetatable({},{__mode='k'})
local function anchor(q,i)
    local b=BZ.Body(q)
    return S.BonePoint(b,feet[i]) or S.BonePoint(b,calves[i])
end
local function candidate(p,q)
    return p~=q and S.Live(q) and not S.Hidden(q) and not q:InVehicle()
        and not (q.organism.rlegamputated and q.organism.llegamputated)
end
local points={'Spine2','Pelvis','Head1','R_Calf','L_Calf','R_UpperArm','L_UpperArm'}
local function aim(p,q,src,dir,best)
    if not candidate(p,q) then return end
    local body=BZ.Body(q)
    local delta=body:WorldSpaceCenter()-src
    local dot=delta:Dot(dir)
    if dot< -60 or dot>A.range+60 or delta:LengthSqr()-dot*dot>98^2 then return end
    local score=best
    local chosen
    for _,bone in ipairs(points) do
        local pos=S.BonePoint(body,bone)
        if pos then
            local v=pos-src
            local along=v:Dot(dir)
            local dist2=v:LengthSqr()
            local offset=math.max(0,dist2-along*along)
            local allowance=math.min(26,12+along*.016)
            if along>0 and dist2<=A.range^2 and offset<allowance^2 and offset<score*dist2 then
                local tr=util.TraceLine({start=src,endpos=pos,mask=MASK_SHOT,filter={p,BZ.Body(p),S.Held(p)}})
                if not tr.StartSolid and (not tr.Hit or tr.Entity==body or tr.Entity==q) then
                    score=offset/dist2; chosen=score
                end
            end
        end
    end
    return chosen
end
local function origin(p,sign)
    return S.Eyes(p)+p:GetRight()*sign*27+up*5+p:GetAimVector()*12
end
local function grip(s,a,ends)
    local q=a.q
    if not IsValid(q) then return end
    local n=0
    for i=1,2 do if a[i] and a[i].state<4 then n=n+1 end end
    net.Start('bz_rev_grip')
    net.WriteUInt(a.source,32)
    net.WriteFloat(ends)
    net.WriteUInt(n,2)
    net.Send(q)
end
local function remove(x)
    local e=x.e
    x.e=nil
    if IsValid(e) then e.bzHunt=nil; e:Remove() end
end
function R.StopEyes(s)
    local a=s.eyes
    if not a then return end
    s.eyes=nil
    if a.rag and controllers[a.rag]==a then controllers[a.rag]=nil end
    if a.phase==3 then grip(s,a,0) end
    for i=1,2 do if a[i] then remove(a[i]) end end
    if not s.removed then R.Sync(s) end
end
local function alive(a)
    for i=1,2 do if a[i] and a[i].state<4 and IsValid(a[i].e) then return true end end
end
local function breakEye(x,executed)
    local s=x.owner
    local a=s.eyes
    if not a or x.state>=4 then return end
    x.state=executed and 5 or 4
    if IsValid(x.e) then
        local pos=x.e:GetPos()
        net.Start('bz_rev_ash'); net.WriteVector(pos); net.SendPVS(pos)
    end
    remove(x)
    R.Sync(s)
    if not alive(a) then R.StopEyes(s)
    elseif a.phase==3 then grip(s,a,a.ends) end
end
function R.HitEye(e,d)
    local x=e.bzHunt
    if not x or x.state<2 or x.state>3 or d:GetDamage()<=0 then return end
    x.hp=x.hp-d:GetDamage()
    e:SetHealth(math.max(0,math.ceil(x.hp)))
    if x.hp<=0 then breakEye(x) end
end
function R.LostEye(e)
    local x=e.bzHunt
    if x then x.e=nil; breakEye(x) end
end
function R.Seek(s,t)
    local p=s.p
    if s.eyes or not p:KeyDown(IN_USE) then return false end
    local use=p:GetUseEntity()
    if IsValid(use) and not BZ.PlayerOfBody(use) then return false end
    local src,dir=S.Eyes(p),p:GetAimVector()
    local best,q=math.huge
    for _,other in ipairs(player.GetAll()) do
        local score=aim(p,other,src,dir,best)
        if score then best,q=score,other end
    end
    if not q then R.Sync(s,R.cue.miss); return false end
    local a={q=q,source=p:UserID(),phase=1,ends=t+A.lock,last=t,seen=t,next=t+.04}
    s.eyes=a
    for i=1,2 do
        if not q.organism[legs[i]..'amputated'] and anchor(q,i) then
            local e=ents.Create('bz_rev_eye')
            if not IsValid(e) then R.StopEyes(s); return false end
            local x={e=e,state=1,sign=i==1 and 1 or -1,hp=A.hp,owner=s}
            a[i]=x; e.bzHunt=x
            e:SetPos(origin(p,x.sign)); e:SetAngles(p:EyeAngles()); e:Spawn()
            e:SetNWFloat('birth',t); e:SetNWInt('leg',i)
        end
    end
    if not alive(a) then R.StopEyes(s); return false end
    R.Sync(s)
    return true
end
local function launch(s,a,t)
    s.cd.abyss=t+A.cooldown
    a.phase=2; a.launched=t; a.ends=t+A.hunt
    local box=Vector(A.radius,A.radius,A.radius)
    for i=1,2 do
        local x=a[i]
        if x and x.state==1 then
            x.state=2
            local e=x.e
            e:SetNWFloat('launch',t)
            -- MASK_SHOT includes debris. Walking players don't collide with it.
            e:SetSolid(SOLID_BBOX); e:SetCollisionBounds(-box,box)
            e:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
        end
    end
    a.side=s.p:GetRight()
    R.Sync(s)
end
local function contact(s,a,x,t)
    local q=a.q
    if a.phase==2 then
        if not IsValid(q.FakeRagdoll) then hg.Fake(q) end
        if s.eyes~=a or not IsValid(q.FakeRagdoll) or not S.Live(q) then R.StopEyes(s); return end
        a.rag=q.FakeRagdoll; a.phase=3; a.ends=t+A.pull
    end
    x.state=3
    x.e:SetNWEntity('grip',a.rag)
    grip(s,a,a.ends)
    R.Sync(s)
end
local function attached(a)
    for i=1,2 do if a[i] and a[i].state==3 and IsValid(a[i].e) then return true end end
end
-- Overlapping casts have independent deadlines, but one velocity controller per body.
local function pull(s,a,dt)
    local rag=a.rag
    if not attached(a) then return end
    local master=controllers[rag]
    if master~=a and master and master.rag==rag and attached(master) then return end
    controllers[rag]=a
    local count=rag:GetPhysicsObjectCount()
    local total,speed,center=0,Vector(),Vector()
    for i=0,count-1 do
        local obj=rag:GetPhysicsObjectNum(i)
        if IsValid(obj) and obj:IsMotionEnabled() then
            local m=obj:GetMass()
            total=total+m; speed=speed+obj:GetVelocity()*m; center=center+obj:GetPos()*m
        end
    end
    if total<=0 then return end
    center=center/total; speed=speed/total
    local delta=BZ.Body(s.p):WorldSpaceCenter()-center
    delta.z=0 -- pull along the ground, never accumulate lift against gravity
    local dir=delta:GetNormalized()
    local dist=delta:Length()
    local room=math.max(0,dist-A.stop)
    local braking=A.limit^2/(2*A.accel)+20
    local filter={rag,a.q,s.p,BZ.Body(s.p)}
    for j=1,2 do if a[j] and IsValid(a[j].e) then filter[#filter+1]=a[j].e end end
    -- Brake before the leading limb, not just before the centre of mass.
    for _,bone in ipairs(probes) do
        if room<=0 then break end
        local p=S.BonePoint(rag,bone) or center
        local len=math.min(braking,room+12)
        local tr=util.TraceHull({start=p,endpos=p+dir*len,mins=floorClearance,maxs=hull,
            mask=MASK_PLAYERSOLID,filter=filter})
        if tr.StartSolid or tr.Hit then room=math.min(room,math.max(0,(tr.StartSolid and 0 or tr.Fraction*len)-12)) end
    end
    local desired=dir*math.min(A.limit,math.sqrt(2*A.accel*room),room*5)
    -- Do not cancel gravity, weapons or impacts. Damp only the planar drift.
    local dv=desired-Vector(speed.x,speed.y,0)
    local impulse=dv:GetNormalized()*math.min(dv:Length(),A.accel*dt)
    for i=0,count-1 do
        local obj=rag:GetPhysicsObjectNum(i)
        if IsValid(obj) and obj:IsMotionEnabled() then
            obj:ApplyForceCenter(impulse*obj:GetMass())
        end
    end
end
function R.HoldBody(p)
    if R.FilmLocked(p) then return false end
    for _,s in pairs(R.owners) do
        local a=s.eyes
        if a and a.q==p and a.phase==3 and a.rag==p.FakeRagdoll and attached(a) then return false end
    end
end
function R.EyeTick(s,t)
    local a,p=s.eyes,s.p
    local q=a.q
    if not candidate(p,q) or BZ.Suppressed(p) then return R.StopEyes(s) end
    local dt=math.Clamp(t-a.last,0,.05)
    a.last=t
    if a.phase==1 then
        if not p:KeyDown(IN_USE) or not S.Control(p,t) then return R.StopEyes(s) end
        if t>=a.next or t>=a.ends then
            a.next=t+.04
            if aim(p,q,S.Eyes(p),p:GetAimVector(),math.huge) then a.seen=t
            elseif t-a.seen>A.grace then return R.StopEyes(s) end
        end
    elseif a.phase==2 and t>=a.ends or a.phase==3 and (not IsValid(a.rag) or a.rag~=q.FakeRagdoll) then
        return R.StopEyes(s)
    end
    for i=1,2 do
        local x=a[i]
        if x and x.state<4 then
            local e=x.e
            local dest=anchor(q,i)
            if not IsValid(e) or not dest or q.organism[legs[i]..'amputated'] then
                breakEye(x)
            elseif x.state==1 then
                e:SetPos(origin(p,x.sign)); e:SetAngles((dest-e:GetPos()):Angle())
            elseif x.state==2 then
                if t>=a.launched+A.hunt or a.phase==3 and t>=a.ends then
                    breakEye(x)
                else
                    local delta=dest-e:GetPos()
                    local distance=delta:Length()
                    local swing=math.min(1,distance/240)*math.sin(math.min(1,(t-a.launched)/.85)*math.pi)
                    local dir=(delta:GetNormalized()+(a.side*(.31*x.sign)+up*.14)*swing):GetNormalized()
                    e:SetPos(e:GetPos()+dir*math.min(distance,A.speed*dt))
                    e:SetAngles(dir:Angle())
                    if e:GetPos():DistToSqr(dest)<=A.contact^2 then contact(s,a,x,t) end
                end
            else
                local pos=dest+up*10+(dest-a.rag:WorldSpaceCenter()):GetNormalized()*9
                e:SetPos(pos); e:SetAngles((S.Eyes(q)-pos):Angle())
            end
            if s.eyes~=a then return end
        end
    end
    if a.phase==1 and t>=a.ends then launch(s,a,t)
    elseif a.phase==3 then
        if t<a.ends then return pull(s,a,dt) end
        -- Confirmed removals win. Recheck both the native limb and the
        -- exact entity immediately before each independent operation.
        for i=1,2 do
            local x=a[i]
            if s.eyes==a and x and x.state==3 and IsValid(x.e) and x.hp>0 and S.Live(q)
                and S.Live(p) and not q.organism[legs[i]..'amputated'] then
                breakEye(x,true)
                hg.organism.AmputateLimb(q.organism,legs[i])
            end
        end
        if s.eyes==a then R.StopEyes(s) end
    end
end
