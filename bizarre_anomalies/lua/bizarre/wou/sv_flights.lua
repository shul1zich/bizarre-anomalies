-- Short bounded lifetime for collision observers, never for real items.
local W,C=BZ.WOU,BZ.WOUConfig
function W.CountFlights(owner)
    local total,mine=0,0
    for _,r in ipairs(W.flights) do
        for _,b in ipairs(r.bodies) do
            if b.model and IsValid(b.ent) then
                total=total+1
                if owner==r.a.owner then mine=mine+1 end
            end
        end
    end
    return total,mine
end
function W.FlightRoom(x,need)
    if #W.flights>=C.MaxFlights then return false end
    local total,mine=W.CountFlights(x.a.owner)
    return total+need<=C.TempGlobal and mine+need<=C.TempOwner
end

local function clean(r)
    for _,b in ipairs(r.bodies) do
        local e=b.ent
        if IsValid(e) then
            if b.callback then e:RemoveCallback('PhysicsCollide',b.callback) end
            if b.sound then e:StopSound(b.sound) end
            if b.group and e:GetCollisionGroup()==COLLISION_GROUP_NONE then e:SetCollisionGroup(b.group) end
            if b.model and e.BZWOUTemp then e:Remove() end
        end
    end
end
local function finish(index)
    local r=table.remove(W.flights,index)
    clean(r)
end
function W.CleanupFlights(p)
    for i=#W.flights,1,-1 do
        local a=W.flights[i].a
        if not p or p==a.q or p==a.owner then finish(i) end
    end
end

local function watch(r,b)
    b.callback=b.ent:AddCallback('PhysicsCollide',function(_,data)
        if not data or (data.Speed or 0)<32 then return end
        local hit=data.HitEntity
        if r.grenade and hit==r.grenade then r.a.path=r.id..' / grenade contact' end
        if r.bodies[2] and hit==r.bodies[2].ent then r.a.path=r.id..' / transfer' end
        if r.hit or not W.Live(r.a.q) or (hit~=r.a.q and hit~=BZ.Body(r.a.q)) then return end
        r.hit=data.Speed
        r.a.contacts=(r.a.contacts or 0)+1
        r.a.path=string.format('%s / contact %.0f',r.id,data.Speed)
        -- Do not create a ragdoll or change collision state inside VPhysics.
        r.impact=true
    end)
end

local function space(pos,half,ignore)
    local tr=util.TraceHull({start=pos,endpos=pos,mins=-half,maxs=half,mask=MASK_SOLID,filter=ignore})
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end
local function spawn(b)
    local e=ents.Create('prop_physics')
    if not IsValid(e) then return false,'entity limit' end
    b.ent=e; e.BZWOUTemp=true
    e:SetModel(b.model.path)
    e:SetAngles(b.angle or Angle(0,0,0))
    local lo,hi=e:GetModelBounds()
    if not lo or not hi then return false,'invalid model bounds' end
    local half=(hi-lo)*0.5
    local center=(lo+hi)*0.5
    if b.angle then
        if math.max(half.x,half.y)>math.max(b.model.half.x,b.model.half.y)+2
            or math.min(half.x,half.y)>math.min(b.model.half.x,b.model.half.y)+2 then return false,'car size' end
        center:Rotate(b.angle)
        half=b.half
    end
    if half.x>b.half.x+2 or half.y>b.half.y+2 or half.z>b.half.z+2 then return false,'model larger than planned' end
    if not space(b.pos,half) then return false,'spawn obstruction' end
    e:SetPos(b.pos-center)
    e:Spawn()
    if not IsValid(e) then return false,'spawn rejected' end
    e:Activate()
    if not IsValid(e) or e:GetPhysicsObjectCount()~=1 or not e:IsSolid() then return false,'no rigid body' end
    local min,max=e:WorldSpaceAABB()
    if not space((min+max)*0.5,(max-min)*0.5,e) then return false,'physics bounds obstructed' end
    return true
end

function W.Launch(x,id,plan)
    if not plan or not plan[1] then return false end
    local count=0
    for _,b in ipairs(plan) do if b.model then count=count+1 end end
    if not W.FlightRoom(x,count) then return false end
    local r={a=x.a,id=id,bodies=plan,ends=x.now+(count>0 and C.TempLife or 2),
        grenade=id=='return_to_sender' and x.v.throw.ent or nil}
    local function prepare()
        for _,b in ipairs(plan) do
            if b.model then
                local ok,why=spawn(b)
                if not ok then return false,why end
            elseif not W.FreeObject(b.ent,x) then return false,'source changed' end
            local ph=b.ent:GetPhysicsObject()
            if not IsValid(ph) or not ph:IsGravityEnabled() or not ph:IsMotionEnabled()
                or ph:GetMass()<b.min or ph:GetMass()>b.max
                or (ph.IsCollisionEnabled and not ph:IsCollisionEnabled()) then return false,'unsafe mass or physics' end
            watch(r,b)
        end
        return true
    end
    local ran,ok,why=pcall(prepare)
    if not ran or not ok then
        x.a.pathRefusal=id..' / '..tostring(ran and why or ok)
        clean(r)
        return false
    end
    W.flights[#W.flights+1]=r
    local first=plan[1]
    for _,b in ipairs(plan) do W.reserved[b.ent]=x.now+C.RepeatGap end
    local ph=first.ent:GetPhysicsObject()
    ph:Wake()
    ph:SetVelocity(first.velocity)
    x.a.source=first.origin..(plan[2] and ' -> '..plan[2].origin or '')
    x.a.path=id..' / clear, launched'
    if first.road then
        W.roadReady=x.now+C.RoadGlobal; x.v.roadReady=x.now+C.RoadGap
        local sound='vehicles/v8/v8_firstgear_rev_loop1.wav'
        if file.Exists('sound/'..sound,'GAME') then
            first.sound=sound
            first.ent:EmitSound(sound,78,98,0.65)
        end
    end
    return true
end

function W.WatchDrop(x,w)
    local r={a=x.a,id='betrayal_of_weapon',bodies={{ent=w}},ends=x.now+1.1,wait=0}
    W.flights[#W.flights+1]=r
    x.a.path='waiting for hg.drop'; x.a.source='HG inventory'
end
local function spin(r)
    local b=r.bodies[1]
    local e,p=b.ent,r.a.q
    if not IsValid(e) then return false end
    r.wait=r.wait+1
    if IsValid(e:GetOwner()) then return e:GetOwner()==p and r.wait<=3 end
    -- The nested zero-delay HG callback restores the hand transform.
    if not r.free then r.free=true; return true end
    if e:IsPlayerHolding() or BZ.Mandom.IsProtected(e) or IsValid(e:GetParent())
        or W.Immobile(p,CurTime()) or W.Forced(p,CurTime()) then return false end
    local ph=e:GetPhysicsObject()
    local src=e:WorldSpaceCenter()
    local delta=p:EyePos()-Vector(0,0,6)-src
    if not IsValid(ph) or not ph:IsMotionEnabled() or delta:Length()>96 or delta:Length()<8 then return false end
    if not W.PathBudget(CurTime()) then return false end
    local ext=Vector(3,3,3)
    local tr=util.TraceHull({start=src,endpos=src+delta,mins=-ext,maxs=ext,filter={p,e},mask=MASK_SOLID})
    if tr.Hit or tr.StartSolid then return false end
    b.group=e:GetCollisionGroup()
    e:SetCollisionGroup(COLLISION_GROUP_NONE)
    watch(r,b)
    ph:Wake()
    ph:SetVelocity(delta:GetNormalized()*295+Vector(0,0,45)+p:GetVelocity())
    ph:AddAngleVelocity(Vector(380,160,70))
    r.a.path='betrayal_of_weapon / clear, launched'
    r.wait=nil
    return true
end

local function update(r,now)
    local a=r.a
    local p=a.q
    if now>=r.ends or not W.Live(p) or not W.Live(a.owner) or not W.owners[a.owner] then return false end
    if r.wait then
        if spin(r) then return true end
        a.pathRefusal='drop unavailable or path blocked'
        return false
    end
    if r.impact then
        r.impact=nil
        local v=W.victims[p]
        if v and v.safe<=now and not W.Immobile(p,now) and not W.Forced(p,now) and not p:InVehicle() then
            if r.id=='road_accident' and r.hit>150 and not p:IsBerserk() then hg.Fake(p,nil,true)
            elseif r.id=='betrayal_of_weapon' then p:ViewPunch(Angle(4,1,2)) end
        end
    end
    for _,b in ipairs(r.bodies) do
        if IsValid(b.ent) and (not b.group or not IsValid(b.ent:GetOwner())) then return true end
    end
    return false
end
function W.PhysicsTick()
    if not next(W.throws) and #W.flights==0 then return end
    local now=CurTime()
    W.CheckThrows(now)
    for i=#W.flights,1,-1 do
        local r=W.flights[i]
        local ok,keep=pcall(update,r,now)
        if not ok then ErrorNoHalt('[BZR WOU] physics '..tostring(keep)..'\n') end
        if not ok or not keep then finish(i) end
    end
end
