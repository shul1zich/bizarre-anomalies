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
    if #W.flights>=C.MaxFlights or need>0 and not W.EdictRoom() then return false end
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
-- Death can be dispatched by another entity's VPhysics callback. Detach
-- records now, batch the actual physics teardown for the next safe frame.
local retired={}
local function flush()
    local batch=retired
    retired={}
    for _,r in ipairs(batch) do clean(r) end
end
local function finish(index,defer)
    local r=table.remove(W.flights,index)
    if not r then return end
    r.done=true
    if W.Debugging() then print('[BZR WOU] '..r.id..' completed / '..(r.hit and 'contact' or r.wait and 'cancelled' or 'no contact')) end
    if defer then
        retired[#retired+1]=r
        if #retired==1 then timer.Simple(0,flush) end
    else clean(r) end
end
function W.CleanupFlights(p,defer)
    for i=#W.flights,1,-1 do
        local a=W.flights[i].a
        if not p or p==a.q or p==a.owner then finish(i,defer) end
    end
end

local function watch(r,b)
    b.callback=b.ent:AddCallback('PhysicsCollide',function(_,data)
        if r.done or not data or (data.Speed or 0)<32 then return end
        local hit=data.HitEntity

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
    if not W.EdictRoom() or not W.Finite(b.pos,32768) or not W.Finite(b.half,160)
        or (b.angle and not (math.abs(b.angle.y)<=540)) then return false,'invalid spawn or edict ceiling' end
    local e=ents.Create('prop_physics')
    if not IsValid(e) then return false,'entity limit' end
    b.ent=e; e.BZWOUTemp=true
    e:SetModel(b.model.path)
    e:SetAngles(b.angle or Angle(0,0,0))
    local lo,hi=e:GetModelBounds()
    if not W.Finite(lo,360) or not W.Finite(hi,360) then return false,'invalid model bounds' end
    local half=(hi-lo)*0.5
    local center=(lo+hi)*0.5
    if b.angle then
        if half.z>b.half.z+1 then return false,'car height' end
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
    if not plan or not plan[1] or not W.Finite(plan[1].velocity,1150)
        or plan[1].velocity:LengthSqr()>1150^2 then return false end
    local count=0
    for _,b in ipairs(plan) do if b.model then count=count+1 end end
    if not W.FlightRoom(x,count) then return false end
    local r={a=x.a,id=id,bodies=plan,started=x.now,ends=x.now+(count>0 and C.TempLife or 2)}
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
    -- Keep the impulse consistent with the traced arc. Critical strength
    -- is already part of the flight-time calculation.
    ph:SetVelocity(first.velocity)
    if first.spin then ph:AddAngleVelocity(first.spin) end
    if W.Debugging() then print('[BZR WOU] '..id..' launched '..tostring(first.ent)..' / '..first.origin) end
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

function W.WatchDrop(x,w,id)
    id=id or 'betrayal_of_weapon'
    local r={a=x.a,id=id,bodies={{ent=w}},ends=x.now+4.0,wait=0}
    W.reserved[w]=x.now+8
    W.flights[#W.flights+1]=r
    x.a.path=id..' / prepared'; x.a.source=id=='loose_weapon' and 'loose HG' or 'HG inventory'
end
-- Ownerless HG FireBullet/PrimaryAttack call owner-only methods. Use the
-- engine bullet API on the same physical SWEP, after checking a real chamber.
-- Aim correction is local to the loose weapon, never to a player's camera.
function W.LooseShot(e,p,a)
    if not W.Gun(e) or not e.Primary or IsValid(e:GetOwner()) or not e.FireBullets or not e.SetClip1
        or e:Clip1()<1 or e.drawBullet==false or e.reload then return false end
    local ammo=hg.ammotypeshuy and hg.ammotypeshuy[e.Primary.Ammo]
    local settings=ammo and ammo.BulletSettings
    if not settings or settings.IsBlank then return false end
    local body=BZ.Body(p); local goal=body:WorldSpaceCenter()-Vector(0,0,22)
    local bone=body.LookupBone and body:LookupBone('ValveBiped.Bip01_L_Calf')
    if bone and body.GetBonePosition then local bp=body:GetBonePosition(bone); if isvector(bp) then goal=bp end end
    local src=e:WorldSpaceCenter()+Vector(0,0,5)
    local att=e.LookupAttachment and e.GetAttachment and e:GetAttachment(e:LookupAttachment('muzzle'))
    if att and att.Pos then src=att.Pos+Vector(0,0,4) end
    local delta=goal-src
    if delta:Length()<8 or delta:Length()>420 then return false end
    local dir=delta:GetNormalized()
    local tr=util.TraceLine({start=src,endpos=goal,filter=e,mask=MASK_SHOT})
    if tr.StartSolid or (tr.Hit and tr.Entity~=p and tr.Entity~=body) then return false end
    if e.SetAngles then e:SetAngles(dir:Angle()) end
    -- Read attachment again after turning; the shot originates at the model.
    att=e.LookupAttachment and e.GetAttachment and e:GetAttachment(e:LookupAttachment('muzzle'))
    if att and att.Pos then src=att.Pos+Vector(0,0,4); dir=(goal-src):GetNormalized() end
    tr=util.TraceLine({start=src,endpos=goal,filter=e,mask=MASK_SHOT})
    if tr.StartSolid or (tr.Hit and tr.Entity~=p and tr.Entity~=body) then return false end
    if not W.Finite(src,32768) or not W.Finite(dir,1.01) then return false end
    local n=e:Clip1()
    if type(e.Drum)=='table' then
        if e.Drum[1]~=1 or not e.ShiftDrum or not e.SendDrum then return false end
        e.Drum[1]=-1
        e:ShiftDrum(1)
        e:SendDrum()
    end
    e:SetClip1(n-1); if e.SetNWInt then e:SetNWInt('Clip1',n-1) end
    e.drawBullet=e.AutomaticDraw and n>1 or false
    local bullet={Src=src,Dir=dir,Attacker=e,Inflictor=e,IgnoreEntity=e,Num=1,
        Damage=math.Clamp(tonumber(settings.Damage) or 20,8,28),Force=math.Clamp(tonumber(settings.Force) or 10,1,20),
        Spread=Vector(0.008,0.008,0),AmmoType=e.Primary.Ammo,Distance=1200,Tracer=1,Filter={e},DontUsePhysBullets=true}
    local ok,err=pcall(e.FireBullets,e,bullet)
    -- The engine may have dispatched a callback before raising. Never
    -- refund or retry an ambiguous shot.
    if not ok then a.reaction='loose shot / '..tostring(err); return false end
    local snd=e.Primary.Sound
    if type(snd)=='table' then snd=snd[1] end
    if e.EmitSound and type(snd)=='string' then pcall(e.EmitSound,e,snd,80,100,0.8) end
    a.reaction='loose weapon / one shot'; return true
end

local function spin(r)
    local b=r.bodies[1]
    local e,p=b.ent,r.a.q
    if not IsValid(e) then return false end
    r.wait=r.wait+1
    if IsValid(e:GetOwner()) then return not r.free and e:GetOwner()==p and CurTime()<r.ends-3 end
    -- The nested zero-delay HG callback restores the hand transform.
    if not r.free then r.free=true; return true end
    if e:IsPlayerHolding() or BZ.Mandom.IsProtected(e) or IsValid(e:GetParent())
        or W.Immobile(p,CurTime()) or W.Forced(p,CurTime()) then return false end
    local ph=e:GetPhysicsObject()
    local src=e:WorldSpaceCenter()
    local delta=BZ.Body(p):WorldSpaceCenter()-src
    if not IsValid(ph) then return CurTime()<r.ends-0.2 end
    if not W.Finite(src,32768) or not W.Finite(delta,2048) or not W.Finite(p:GetVelocity(),5000)
        or not ph:IsMotionEnabled() or constraint.HasConstraints(e) or delta:Length()>(r.id=='loose_weapon' and 600 or 350) or delta:Length()<3 then return false end
    if not W.PathBudget(CurTime()) then return true end
    if (r.id=='unfortunate_discharge' or r.id=='loose_weapon') and W.Gun(e) and not r.attempted then
        r.attempted=true
        r.shot=W.LooseShot(e,p,r.a)
        if r.done or not IsValid(e) or not IsValid(ph) or IsValid(e:GetOwner()) then return false end
    end
    local ext=Vector(3,3,3)
    local tr=util.TraceHull({start=src,endpos=src+delta,mins=-ext,maxs=ext,filter={p,e},mask=MASK_SOLID})
    if tr.StartSolid or (tr.Hit and tr.Entity~=p and tr.Entity~=BZ.Body(p)) then
        if not r.lifted then r.lifted=true; ph:Wake(); ph:SetVelocity(Vector(0,0,155)) end
        return CurTime()<r.ends-0.2
    end
    b.group=e:GetCollisionGroup()
    e:SetCollisionGroup(COLLISION_GROUP_NONE)
    watch(r,b)
    ph:Wake()
    local vel=delta:GetNormalized()*(r.a.score>=95 and 880 or 600)+Vector(0,0,30)+p:GetVelocity()
    ph:SetVelocity(vel:GetNormalized()*math.min(vel:Length(),1000))
    ph:AddAngleVelocity(Vector(380,160,70))
    r.a.path=r.id..' / clear, launched'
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
    if r.id=='road_accident' and not r.hit and r.started and now-r.started>0.30 then
        local e=r.bodies[1].ent
        if IsValid(e) and e:GetVelocity():LengthSqr()<100^2 then
            a.path='road_accident / blocked after launch'; return false
        end
    end
    if r.impact then
        r.impact=nil
        local v=W.victims[p]
        if v and v.safe<=now and not W.Immobile(p,now) and not W.Forced(p,now) and not p:InVehicle() then
            if W.Debugging() then print('[BZR WOU] '..r.id..' contact '..math.floor(r.hit)) end
            if (r.id=='road_accident' or r.id=='flying_disaster' or r.id=='heavy_object_fall' or r.id=='chain_reaction' or r.id=='rolling_object' or r.id=='betrayal_of_weapon' or r.id=='loose_weapon' or r.id=='unfortunate_discharge') and r.hit>(a.score>=95 and 55 or 85) and not p:IsBerserk() and hg.Fake then
                hg.Fake(p,nil,true)
            else p:ViewPunch(Angle(4,1,2)) end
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
        if W.flights[i]==r and (not ok or not keep) then
            if not r.hit and r.a.path and r.a.path:find('launched',1,true) then r.a.path=r.id..' / missed or blocked' end
            finish(i)
        end
    end
end
