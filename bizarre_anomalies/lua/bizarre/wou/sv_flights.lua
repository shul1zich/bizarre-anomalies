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
function W.InFlight(q)
    local n=0
    for _,r in ipairs(W.flights) do
        if r.a.q==q and not r.wait and not r.done and IsValid(r.bodies[1].ent) then n=n+1 end
    end
    return n
end
function W.FlightRoom(x,need)
    local storm=W.LastCalamity(x.a,x.now or CurTime())
    if W.InFlight(x.a.q)>=C.TargetFlights then return false end
    if #W.flights>=(storm and C.LastFlights or C.MaxFlights) or need>0 and not W.EdictRoom() then return false end
    local total,mine=W.CountFlights(x.a.owner)
    return total+need<=(storm and C.LastTempGlobal or C.TempGlobal) and mine+need<=(storm and C.LastTempOwner or C.TempOwner)
end

local function clean(r)
    for _,b in ipairs(r.bodies) do
        local e=b.ent
        if IsValid(e) then
            if b.callback then e:RemoveCallback('PhysicsCollide',b.callback) end
            if b.sound then e:StopSound(b.sound) end
            if b.model and e.BZWOUTemp then
                e:Remove()
            end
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
    if r.near and not r.hit and not defer then
        W.Stat(r.a,'near')
        local v=W.victims[r.a.q]
        if v then W.RecordOutcome(v,'near',CurTime()) end
    end
    if W.Debugging() then print('[BZR WOU] '..r.id..' completed / '..(r.shot and 'discharged' or r.hit and 'contact' or r.wait and 'cancelled' or 'no contact')) end
    if defer then
        retired[#retired+1]=r
        if #retired==1 then timer.Simple(0,flush) end
    else clean(r) end
end
function W.CleanupFlights(p,defer)
    for i=#W.flights,1,-1 do
        local a=W.flights[i].a
        if not p or p==a.q or p==a.owner then
            finish(i,defer)
        end
    end
end

local function watch(r,b)
    b.callback=b.ent:AddCallback('PhysicsCollide',function(_,data)
        if r.done or not data or (data.Speed or 0)<32 then return end
        local hit=data.HitEntity
        local now=CurTime()
        if b.chain and W.chains[r.a.q]==b.chain and (data.Speed or 0)>65 then
            b.chain.next=math.min(b.chain.next,now+0.30)
        end

        if r.hit or not W.Live(r.a.q) or (hit~=r.a.q and hit~=BZ.Body(r.a.q)) then return end
        local v=W.victims[r.a.q]
        W.Stat(r.a,'contacts')
        if v then v.contact=now+3; W.RecordOutcome(v,'impact',now) end
        if r.id=='falling_object' and data.HitPos then
            local eye=r.a.q:EyePos()
            local head=r.a.q:LookupBone('ValveBiped.Bip01_Head1')
            local pos=head and r.a.q:GetBonePosition(head)
            if pos and pos:DistToSqr(eye)<20^2 then eye=pos end
            r.head=data.HitPos:DistToSqr(eye)<=12^2
        end
        r.hit=data.Speed
        r.a.contacts=(r.a.contacts or 0)+1
        r.a.path=string.format('%s / contact %.0f',r.id,data.Speed)
        -- Do not create a ragdoll or change collision state inside VPhysics.
        r.impact=not b.scenery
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
    if not b.angle and (half.x>b.half.x+2 or half.y>b.half.y+2 or half.z>b.half.z+2) then
        -- Remember measured dimensions for the next route, not this one.
        b.model.half=half
    end
    if half.x>b.half.x+2 or half.y>b.half.y+2 or half.z>b.half.z+2 then return false,'model larger than planned' end
    if not space(b.pos,half) then return false,'spawn obstruction' end
    e:SetPos(b.pos-center)
    if e.SetKeyValue then e:SetKeyValue('spawnflags','256') end -- prevent +use pickup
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
    if not ran or not ok or not W.Live(x.a.owner) or not W.owners[x.a.owner] or not W.Live(x.p) then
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
    W.Stat(x.a,'launches')
    W.Stat(x.a,first.model and 'temporary' or 'existing')
    if first.model then x.v.lastModel=first.model.path end
    if first.direction then x.v.lastDirection=first.direction end
    if W.Debugging() then print('[BZR WOU] '..id..' launched '..tostring(first.ent)..' / '..first.origin) end
    x.a.source=first.origin..(plan[2] and ' -> '..plan[2].origin or '')
    x.a.pathRefusal=nil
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
    local r={a=x.a,id=id,force=x.force,bodies={{ent=w}},ends=x.now+4.0,wait=0}
    W.reserved[w]=x.now+8
    W.flights[#W.flights+1]=r
    x.a.path=id..' / prepared'; x.a.source='HG inventory'
end
-- HG resolves anatomy from the position and direction in DamageInfo.
-- Send exactly one local injury through its normal entity damage hook.
local function calf(body)
    local side=math.random(2)==1 and 'L' or 'R'
    local name='ValveBiped.Bip01_'..side..'_Calf'
    local bone=body:LookupBone(name)
    if not bone then return end
    local pos,ang=body:GetBonePosition(bone)
    if not pos or pos:DistToSqr(body:WorldSpaceCenter())>96^2 then return end
    if ang and body.GetHitBoxCount then
        for i=0,(body:GetHitBoxCount(0) or 0)-1 do
            if body:GetHitBoxBone(i,0)==bone then
                local lo,hi=body:GetHitBoxBounds(i,0)
                if lo and hi then return LocalToWorld((lo+hi)*0.5,angle_zero,pos,ang),name,pos,ang end
            end
        end
    end
    return pos,name,pos,ang
end
local function muzzle(e,held)
    if held and e.GetTrace then
        local ok,_,src=pcall(e.GetTrace,e,true)
        if ok and src then return src end
    end
    local id=e.LookupAttachment and e:LookupAttachment('muzzle')
    local att=id and id>0 and e:GetAttachment(id)
    return att and att.Pos or e:WorldSpaceCenter()+Vector(0,0,4)
end
local function presentation(e,p,src,dir)
    local suppressed=e.GetNWBool and e:GetNWBool('Supressor') or e.Supressor
    local snd=(suppressed and e.SupressedSound) or e.Primary.Sound or e.Primary.SoundFP
    local path='sounds_zcity/'..e:GetClass():gsub('^weapon_','')..(suppressed and '/supressor.wav' or '/close.wav')
    if file.Exists('sound/'..path,'GAME') then snd=path end
    if type(snd)=='table' then snd=snd[1] end
    if type(snd)=='table' then snd=snd[1] end
    local recipients=RecipientFilter()
    recipients:AddPVS(src)
    if recipients.AddPAS then recipients:AddPAS(src) end
    recipients:RemovePlayer(p)
    local function play(to,personal)
        net.Start('bz_wou_discharge')
        net.WriteVector(src); net.WriteVector(dir)
        net.WriteString(type(snd)=='string' and snd or '')
        net.WriteBool(personal)
        net.Send(to)
    end
    play(recipients,false)
    if not p:IsBot() then play(p,true) end
end
function W.LegShot(e,p,a,held)
    if not W.Live(p) or not W.Live(a.owner) or not W.owners[a.owner] or not W.Gun(e)
        or not e.Primary or not e.SetClip1 or e:Clip1()<1 or e.reload
        or (held and (e:GetOwner()~=p or p:GetActiveWeapon()~=e))
        or (not held and IsValid(e:GetOwner())) then return false end
    local ammo=hg.ammotypeshuy and hg.ammotypeshuy[e.Primary.Ammo]
    local settings=ammo and ammo.BulletSettings
    if not settings or settings.IsBlank then return false end
    local drum=type(e.Drum)=='table'
    if drum and (e.Drum[1]~=1 or not e.ShiftDrum or not e.SendDrum) or not drum and e.drawBullet==false then return false end
    local body=BZ.Body(p)
    local goal,boneName,bonePos,boneAng=calf(body)
    if not goal then return false end
    local ph=not held and e:GetPhysicsObject()
    if not held and (not IsValid(ph) or not ph:IsMotionEnabled()) then return false end
    local src=muzzle(e,held)
    if not W.Finite(src,32768) or src:DistToSqr(goal)>600^2 then return false end
    if ph and e.SetAngles then
        local ang=(goal-src):Angle()
        if e.GetAngles then ang=LerpAngle(0.28,e:GetAngles(),ang) end
        e:SetAngles(ang)
        src=muzzle(e,false)
    end
    local dir=(goal-src):GetNormalized()
    if not W.Finite(dir,1.01) or dir:LengthSqr()<0.9 then return false end
    local tr=util.TraceLine({start=src,endpos=goal,filter={e,p,body,e.worldModel},mask=MASK_SHOT})
    if tr.StartSolid or tr.AllSolid or tr.Hit then a.reaction='blocked leg trace'; return false end
    local d=DamageInfo()
    d:SetDamageType(DMG_BULLET); d:SetDamage(math.Clamp(tonumber(settings.Damage) or 20,8,28))
    -- HG retraces from the entry position. Start just outside the calf
    -- when the model exposes a matching leg hitbox.
    local entry=util.TraceLine({start=goal-dir*12,endpos=goal,filter=e,mask=MASK_SHOT})
    if entry.Entity==body and entry.HitPos and not entry.StartSolid
        and (entry.HitGroup==HITGROUP_LEFTLEG or entry.HitGroup==HITGROUP_RIGHTLEG) then
        goal=entry.HitPos-dir*0.2
    end
    d:SetAttacker(e); d:SetInflictor(e); d:SetDamagePosition(goal)
    if d.SetAmmoType and e.GetPrimaryAmmoType then d:SetAmmoType(e:GetPrimaryAmmoType()) end
    d:SetReportedPosition(src); d:SetDamageForce(dir*math.Clamp(tonumber(settings.Force) or 10,1,20))
    local n=e:Clip1()
    if drum then e.Drum[1]=-1; e:ShiftDrum(1); e:SendDrum() end
    e:SetClip1(n-1); e:SetNWInt('Clip1',n-1)
    e.drawBullet=drum and e.Drum[1]==1 or not drum and e.AutomaticDraw and n>1 or false
    if held then W.WeaponSync(p,e,0,false) else
        ph:Wake(); ph:SetVelocity(-dir*105+Vector(0,0,36)); ph:AddAngleVelocity(Vector(0,67,22))
    end
    local class=e:GetClass()
    local sent=pcall(presentation,e,p,src,dir)
    -- HG sorts wounds by severity. Preserve every pre-existing entry by
    -- reference, including its position and blood loss.
    local wounds=body.organism and body.organism.wounds
    local before={}
    if wounds then for _,w in ipairs(wounds) do before[w]=true end end
    local prev=W.artificial[p]; W.artificial[p]=true
    local ok,err=pcall(body.TakeDamageInfo,body,d)
    W.artificial[p]=prev
    if ok and boneAng and wounds and IsValid(body) and body.organism and body.organism.wounds==wounds then
        for _,w in ipairs(wounds) do
            if not before[w] and w[5]==CurTime() and w[4]~=boneName then
                w[2],w[3]=WorldToLocal(goal,dir:Angle(),bonePos,boneAng)
                w[4]=boneName
            end
        end
    end
    a.reaction=string.format('%s clip=%d->%d recoil=%s fx=%s injury dispatched=%s',class,n,n-1,tostring(not held),tostring(sent),tostring(ok))
    if not ok then ErrorNoHalt('[BZR WOU] '..tostring(err)..'\n') end
    return true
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
        or not ph:IsMotionEnabled() or constraint.HasConstraints(e) or delta:Length()>350 or delta:Length()<3 then return false end
    if not W.PathBudget(CurTime()) then return true end
    if r.id=='unfortunate_discharge' and e.BoundingRadius then
        local ground=util.TraceLine({start=src,endpos=src-Vector(0,0,math.min(25,e:BoundingRadius()+4)),
            filter={p,e},mask=MASK_SOLID})
        if not ground.Hit then return CurTime()<r.ends-0.1 end
    end
    if W.Gun(e) then r.shot=W.LegShot(e,p,r.a,false) end
    return false
end

local function update(r,now)
    local a=r.a
    local p=a.q
    if now>=r.ends or not W.Live(p) or not W.Live(a.owner) or not W.owners[a.owner] then return false end
    if r.wait then
        if not r.force and (not a.active or W.Forced(a.owner,now)) then return false end
        if spin(r) then return true end
        if r.shot then a.path=r.id..' / simulated shot completed'; a.pathRefusal=nil
        else a.pathRefusal='drop unavailable or path blocked' end
        return false
    end
    if r.id=='road_accident' and not r.hit and r.started and now-r.started>0.30 then
        local e=r.bodies[1].ent
        if IsValid(e) and e:GetVelocity():LengthSqr()<100^2 then
            a.path='road_accident / blocked after launch'; return false
        end
    end
    if not r.near and not r.hit and now-r.started<=1.2 and now>=(r.sampleAt or 0) then
        r.sampleAt=now+0.08
        local e=r.bodies[1].ent
        if IsValid(e) then
            local pt=e.WorldSpaceCenter and e:WorldSpaceCenter() or r.bodies[1].pos
            r.near=pt:DistToSqr(BZ.Body(p):WorldSpaceCenter())<=136^2
        end
    end
    if r.impact then
        r.impact=nil
        local v=W.victims[p]
        if v and v.safe<=now and not W.Window(a,now) and not W.Immobile(p,now) and not W.Forced(p,now) and not p:InVehicle() then
            if W.Debugging() then print('[BZR WOU] '..r.id..' contact '..math.floor(r.hit)) end
            if r.id=='tripping_object' then
                if p:IsOnGround() and p:GetVelocity():Length2D()>55 then W.Stumble(p,v,a,now) end
            elseif r.head and not p:IsBerserk() and hg.Fake then
                hg.Fake(p,nil,true)
            elseif (r.id=='road_accident' or r.id=='flying_disaster' or r.id=='heavy_object_fall' or r.id=='chain_reaction' or r.id=='rolling_object') and r.hit>(a.score>=95 and 55 or 85) and not p:IsBerserk() and hg.Fake then
                hg.Fake(p,nil,true)
            else p:ViewPunch(Angle(4,1,2)) end
        end
    end
    for _,b in ipairs(r.bodies) do
        if IsValid(b.ent) then return true end
    end
    return false
end
function W.PhysicsTick()
    if BZ.TimeStop and BZ.TimeStop.world then return end
    if not next(W.throws) and #W.flights==0 then return end
    local now=CurTime()
    W.CheckThrows(now)
    for i=#W.flights,1,-1 do
        local r=W.flights[i]
        -- A damage hook can synchronously tear down the entire list.
        if r and not r.done and r.step~=now then
            r.step=now
            local ok,keep=pcall(update,r,now)
            if not ok then ErrorNoHalt('[BZR WOU] physics '..tostring(keep)..'\n') end
            if W.flights[i]==r and (not ok or not keep) then
                if not r.hit and r.a.path and r.a.path:find('launched',1,true) then r.a.path=r.id..' / missed or blocked' end
                finish(i)
            end
        end
    end
end
