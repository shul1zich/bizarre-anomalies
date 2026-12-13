-- Plans are valid for a single synchronous engine selection. Only references
-- to nearby entities are cached. A launched body is never steered again.
local W,C=BZ.WOU,BZ.WOUConfig
local up=Vector(0,0,1)
function W.Finite(v,limit)
    return isvector(v) and math.abs(v.x)<=limit and math.abs(v.y)<=limit and math.abs(v.z)<=limit
end
function W.EdictRoom()
    return not ents.GetEdictCount or ents.GetEdictCount()<C.EdictCeiling
end
local models={
    small={{'props_debris/concrete_chunk04a',12},{'props_debris/concrete_chunk05g',11},
        {'props_junk/metal_paintcan001a',13},{'props_junk/garbage_metalcan001a',9}},
    medium={{'props_c17/chair02a',26},{'props_vehicles/tire001c_car',22},
        {'props_junk/wood_crate001a',23},{'props_c17/oildrum001',26}},
    roll={{'props_vehicles/tire001c_car',22},{'props_junk/watermelon01',13}},
    heavy={{'props_c17/furniturefridge001a',44},{'props_wasteland/laundry_washer003',36},
        {'props_c17/furniturewashingmachine001a',35},{'props_wasteland/controlroom_filecabinet002a',37},
        {'props_junk/wood_crate001a',23},{'props_c17/furnituredresser001a',46}},
    car={{'props_vehicles/car004a_physics',120},{'props_vehicles/car002a_physics',120},
        {'props_vehicles/car003a_physics',120},{'props_vehicles/car001a_physics',120}}
}
local bounds={}
local function dimensions(m)
    local path='models/'..m[1]..'.mdl'
    if bounds[path]~=nil then return bounds[path] end
    if not util.IsValidModel(path) or not util.IsValidProp(path) or (hg.expItems and hg.expItems[path]) then
        bounds[path]=false
        return
    end
    -- Older branches expose model bounds on Entity only. In that case use
    -- conservative planning bounds and check the real box BEFORE Spawn.
    local lo,hi
    if util.GetModelBounds then lo,hi=util.GetModelBounds(path) end
    local half=hi and (hi-lo)*0.5 or (m[2]==120 and Vector(112,49,38) or Vector(m[2],m[2],m[2]))
    if math.min(half.x,half.y,half.z)<1 or math.max(half.x,half.y,half.z)>140 then return end
    bounds[path]={path=path,half=half}
    return bounds[path]
end

function W.PathBudget(now,a)
    if W.pathReset<=now then W.paths=0; W.pathReset=now+C.Scan end
    if W.paths>=(a and W.LastCalamity(a,now) and C.LastPaths or C.MaxPaths) then return false end
    W.paths=W.paths+1
    return true
end
function W.Gravity()
    return physenv.GetGravity()
end
local function clear(a,b,ext,filter)
    local tr=util.TraceHull({start=a,endpos=b,mins=-ext,maxs=ext,mask=MASK_SOLID,filter=filter})
    return not (tr.StartSolid or tr.AllSolid or tr.Hit)
end
local function support(pos,depth,filter)
    local tr=util.TraceLine({start=pos,endpos=pos-up*depth,mask=MASK_SOLID,filter=filter})
    if not tr.StartSolid and tr.Hit and tr.HitNormal.z>0.65 and not tr.HitSky then return tr end
end
local function forecast(x,t)
    local vel=x.vel
    if vel:LengthSqr()>440^2 then vel=vel:GetNormalized()*440 end
    return x.p:WorldSpaceCenter()+vel*t+(x.ground and vector_origin or W.Gravity()*(0.5*t*t))
end

-- In addition to a swept hull, reject a player likely to walk into a segment.
local function traffic(x,a,b,t0,t1,radius)
    if not x.traffic then
        x.traffic={}
        for _,p in ipairs(player.GetAll()) do
            if p~=x.p and IsValid(p) and p:Alive() then
                local body=BZ.Body(p)
                local pt=body:WorldSpaceCenter()
                if pt:DistToSqr(x.pos)<(C.WorldRadius+600)^2 then
                    x.traffic[#x.traffic+1]={pt,body:GetVelocity()}
                end
            end
        end
    end
    for _,other in ipairs(x.traffic) do
        local rel=a-other[1]-other[2]*t0
        local drift=b-a-other[2]*(t1-t0)
        local f=math.Clamp(-rel:Dot(drift)/math.max(0.01,drift:LengthSqr()),0,1)
        local d=rel+drift*f
        if d:Length2D()<radius+26 and math.abs(d.z)<radius+42 then return true end
    end
    return false
end

local function arc(x,b,goal,dt)
    local g=W.Gravity()
    local velocity=(goal-b.pos-g*(0.5*dt*dt))*(1/dt)
    if not W.Finite(velocity,1150) or velocity:LengthSqr()>1150^2 then return nil,'excess velocity' end
    local from=b.pos
    local filter={x.p,b.ent}
    local radius=math.max(b.half.x,b.half.y)
    for i=1,5 do
        local t=i*dt/5
        local to=b.pos+velocity*t+g*(0.5*t*t)
        if not clear(from,to,b.half,filter) then return nil,'blocked arc' end
        if traffic(x,from,to,t-dt/5,t,radius) then return nil,'bystander' end
        from=to
    end
    b.velocity=velocity
    return b
end

local function peripheral(x,i)
    local f=x.p:GetAimVector()
    f=Vector(f.x,f.y,0):GetNormalized()
    if f:LengthSqr()<0.5 then f=Vector(1,0,0) end
    local side=Vector(-f.y,f.x,0)
    if i==1 then return side end
    if i==2 then return -side end
    if i==3 then return -f end
    return (side*(i==4 and 1 or -1)-f):GetNormalized()
end

local function route(x,kind,b,i)
    local fall=kind=='falling_object' or kind=='heavy_object_fall'
    local size=math.max(b.half.x,b.half.y,b.half.z)
    local pos=BZ.Body(x.p):WorldSpaceCenter()
    if not W.Finite(pos,32768) or not W.Finite(x.vel,5000) or not W.Finite(b.half,160) then return nil,'invalid geometry' end
    local rotation=x.direction or (x.v.lastDirection and x.v.lastDirection%5+1) or 1
    b.direction=(i+rotation-2)%5+1
    b.scenery=x.scenery
    local dir=peripheral(x,b.direction)
    local t=0.38
    local goal
    if kind=='tripping_object' then
        local forward=Vector(x.vel.x,x.vel.y,0):GetNormalized()
        local target=x.pos+forward*math.Clamp(x.speed*0.34,48,108)
        local floor=support(target+up*30,50,{x.p,b.ent})
        if not floor or math.abs(floor.HitPos.z-x.pos.z)>12 or size>17 then return nil,'no clear footing' end
        local point=floor.HitPos+up*(b.half.z+2)
        b.pos=b.pos or point
        local delta=point-b.pos
        if delta:Length()>68 or math.abs(delta.z)>12 or (b.pos-x.pos):Dot(forward)<24
            or not clear(b.pos,point,b.half,{x.p,b.ent}) or traffic(x,b.pos,point,0,0.34,size) then
            return nil,'trip path blocked'
        end
        b.velocity=Vector(delta.x,delta.y,0)*2.8
        return b
    elseif kind=='rolling_object' then
        if not x.ground then return nil,'no footing' end
        local start=b.pos or x.pos+dir*(i<=2 and 154 or 99)+up*(size+12)
        local floor=support(start,size+36,b.ent)
        if not floor or math.abs(floor.HitPos.z-x.pos.z)>9 then return nil,'no level floor' end
        if not b.pos then b.pos=floor.HitPos+up*(b.half.z+3) end
        goal=forecast(x,0.37)
        goal=Vector(goal.x,goal.y,b.pos.z)
        local delta=goal-b.pos
        local d=delta:Length()
        if d<48 or d>260 or not clear(b.pos,goal,b.half,{x.p,b.ent})
            or traffic(x,b.pos,goal,0,0.37,size) then return nil,'rolling path blocked' end
        b.velocity=delta:GetNormalized()*math.min(d/0.37,480)
        local forward=b.velocity:GetNormalized()
        b.spin=Vector(-forward.y,forward.x,0)*math.min(900,math.deg(b.velocity:Length()/size))
        return b
    elseif fall then
        local head=x.scenery and BZ.Body(x.p):WorldSpaceCenter()+dir*155+up*12 or x.p:EyePos()+up*12
        local low=head+up*(b.half.z+6)
        if W.Gravity().z>=-1 then return nil,'gravity' end
        if not b.pos then
            local tr=util.TraceHull({start=low,endpos=low+up*132,mins=-b.half,maxs=b.half,mask=MASK_SOLID,filter=x.p})
            if tr.StartSolid or tr.AllSolid then return nil,'low ceiling' end
            b.pos=tr.Hit and tr.HitPos-up*3 or low+up*132
        end
        if x.scenery and (b.pos-pos):Length2D()<125 then return nil,'too near fallen player' end
        if b.pos.z<low.z or b.pos.z>low.z+145 or (b.pos-head):Length2D()>10 then return nil,'not overhead' end
        if not clear(b.pos,head,b.half,{x.p,b.ent}) or traffic(x,b.pos,head,0,0.75,size) then return nil,'fall blocked' end
        b.velocity=Vector(0,0,0)
        return b
    elseif x.scenery then
        -- Cross beside the body, even when reusing an existing map prop.
        -- Require horizontal separation along the whole segment, including
        -- the point closest to the player. No extra impact on contact.
        local side=Vector(-dir.y,dir.x,0)
        local offset=side*(size+88)
        b.pos=b.pos or pos+dir*164+offset+up*(size+12)
        goal=pos-dir*108+offset+up*18
        local rel=b.pos-pos
        local path=goal-b.pos
        local u=math.Clamp(-(rel.x*path.x+rel.y*path.y)/math.max(1,path.x^2+path.y^2),0,1)
        if (rel+path*u):Length2D()<size+76 then return nil,'too near fallen body' end
        t=math.Clamp(path:Length()/560,0.28,C.Horizon)
    else
        local height=x.height or 8
        if not b.pos then b.pos=pos+dir*(i<=2 and 198 or 92)+up*(size+height) end
        local dist=(b.pos-pos):Length()
        if dist<55 then return nil,'too close' end
        t=math.Clamp(dist/(x.a.score>=95 and 720 or 590),0.20,C.Horizon)
        goal=forecast(x,t)+(x.offset or vector_origin)
    end
    if not b.ent then
        local delta=b.pos-x.p:EyePos()
        if delta:Length()<size+30 then return nil,'too close' end
        if not clear(b.pos,b.pos,b.half) then return nil,'no free supported origin' end
    end
    return arc(x,b,goal,t)
end

local function source(x,kind)
    if kind=='tripping_object' and (not x.ground or x.speed<100 or x.p:WaterLevel()>=2) then return nil,'need running target' end
    local heavy=kind=='heavy_object_fall'
    local strong=kind=='flying_disaster' or kind=='chain_reaction' or kind=='rolling_object'
    local pool=kind=='rolling_object' and models.roll or heavy and models.heavy or strong and models.medium or models.small
    local min,max=heavy and 15 or strong and 3 or 0.35,heavy and 170 or strong and 85 or 18
    if kind=='tripping_object' then max=6 end
    local tried,why=0,'no suitable source'
    local list,busy=W.World(x.v,x.now,W.Boosted(x.a,x.now))
    if busy then return nil,busy end
    local fallback
    for index,e in ipairs(list) do
        if index>C.MaxChecks or tried>=4 then break end
        local ph,origin=W.FreeObject(e,x)
        if ph and not (x.skip and x.skip[e]) and (kind~='rolling_object' or (e:GetModel() or ''):find('tire',1,true)) and ph:GetMass()>=min and ph:GetMass()<=max and e:BoundingRadius()<=68 then
            if not W.PathBudget(x.now,x.a) then return nil,'path budget' end
            tried=tried+1
            local size=math.max(1,e:BoundingRadius()*0.48)
            local half=Vector(size,size,size)
            if e.WorldSpaceAABB then
                local lo,hi=e:WorldSpaceAABB()
                half=(hi-lo)*0.48
            end
            local b={pos=e:WorldSpaceCenter(),ent=e,origin=origin,half=half,min=min,max=max}
            local plan
            plan,why=route(x,kind,b,1)
            if plan then
                if kind~='flying_disaster' or x.a.aim<1.5 or (b.pos-x.pos):GetNormalized():Dot(x.p:GetAimVector())<0.35 then return plan end
                fallback=plan
            end
        end
    end
    if fallback then return fallback end
    if not W.FlightRoom(x,1) then return nil,'temporary prop limit' end
    local offset=math.random(#pool)
    if 'models/'..pool[offset][1]..'.mdl'==x.v.lastModel then offset=offset%#pool+1 end
    -- Try different models and directions, never substitute a light
    -- bottle for an unavailable heavy object.
    local tries=heavy and #pool or 5
    for i=1,tries do
        local model=dimensions(pool[(offset+i-2)%#pool+1])
        if model and not (x.skip and x.skip[model.path]) then
            if not W.PathBudget(x.now,x.a) then return nil,'path budget' end
            local plan
            plan,why=route(x,kind,{model=model,half=model.half,origin='temporary',min=min,max=max},i)
            if plan then return plan end
        end
    end
    return nil,why
end

local function road(x)
    if not W.Finite(x.pos,32768) or not W.Finite(x.vel,5000) then return nil,'invalid road origin' end
    if not x.ground or x.p:WaterLevel()>0 or not hg.Fake or x.p:IsBerserk() then return nil,'not on dry ground' end
    if W.roadReady>x.now or (x.v.roadReady or 0)>x.now then return nil,'road cooldown' end
    if not W.FlightRoom(x,1) then return nil,'temporary prop limit' end
    local model
    for _,m in ipairs(models.car) do model=dimensions(m); if model then break end end
    if not model then return nil,'car model unavailable' end
    local half=model.half
    local l,r=math.max(half.x,half.y),math.min(half.x,half.y)
    if l<58 or r<22 or half.z>58 then return nil,'car dimensions' end
    for i=1,3 do
        if not W.PathBudget(x.now,x.a) then return nil,'path budget' end
        local dir=peripheral(x,i)
        local side=Vector(-dir.y,dir.x,0)
        local goal=forecast(x,0.72)
        goal=Vector(goal.x,goal.y,x.pos.z+half.z+5)
        local start=goal+dir*460
        local finish=goal-dir*250
        local ext=Vector(math.abs(dir.x)*l+math.abs(side.x)*r,math.abs(dir.y)*l+math.abs(side.y)*r,half.z+1)
        local free=clear(start,start,ext) and clear(start,finish,ext,x.p)
            and not traffic(x,start,finish,0,1.15,l)
        if free then
            for j=0,8 do
                local pt=start-dir*(j*89)
                local sky=util.TraceLine({start=pt,endpos=pt+up*32768,filter=x.p,mask=MASK_SOLID})
                if not sky.HitSky then free=false; break end
                for _,d in ipairs({-1,0,1}) do
                    local floor=support(pt+side*(d*r),half.z+24,x.p)
                    if not floor or not floor.HitWorld or floor.HitNormal.z<0.985 or math.abs(floor.HitPos.z-x.pos.z)>3 then
                        free=false; break
                    end
                end
                if not free then break end
            end
        end
        if free then
            local ang=(-dir):Angle()
            if half.y>half.x then ang.y=ang.y-90 end
            return {model=model,origin='temporary car',pos=start,half=ext,angle=ang,
                velocity=-dir*700,min=160,max=3600,road=true}
        end
    end
    return nil,'requires open sky, flat road and clear lane'
end

-- Only spawn after selection. Rejecting a physics body consumes an
-- attempt, never an event. Every retry repeats geometry and budget checks.
local function launch(x,id,b)
    x.skip={}
    local limit=id=='heavy_object_fall' and 5 or 3
    for i=1,limit do
        if not b then break end
        if W.Launch(x,id,{b}) then return b end
        if id=='road_accident' or i==limit or not W.Live(x.a.owner) or not W.owners[x.a.owner] then break end
        x.skip[b.model and b.model.path or b.ent]=true
        b=source(x,id)
    end
end

local function physical(id,cd,weight)
    W.Register{id=id,physical=true,category='world',cooldown=cd,weight=weight,
        check=function(x)
            if x.plan then return true,x.plan end
            if not W.FlightRoom(x,0) then return false,'flight limit' end
            local b,why
            if id=='chain_reaction' and W.chains[x.p] then return false,'chain running' end
            if id=='road_accident' then b,why=road(x)
            else b,why=source(x,id) end
            if not b then x.a.pathRefusal=id..' / '..tostring(why); return false,why end
            return true,{b}
        end,
        run=function(x,plan)
            local b=launch(x,id,plan[1])
            if not b then return false end
            if id=='chain_reaction' then
                local goal=math.random(4,6)
                W.Stat(x.a,'links')
                x.a.links=1; x.a.goal=goal
                local chain={a=x.a,force=x.force,next=x.now+math.Rand(0.3,0.7),ends=x.now+6,tries=0,
                    deadline=W.LastCalamity(x.a,x.now) and x.a.lastEnd or nil,
                    goal=goal,links=1,last=b.model and b.model.path}
                W.chains[x.p]=chain
                b.chain=chain
            end
            return true
        end}
end
physical('flying_disaster',5,5)
physical('falling_object',20,2.1)
physical('heavy_object_fall',10,3)
physical('road_accident',C.RoadGap,3)
physical('chain_reaction',9,3.5)
physical('rolling_object',7,2)
physical('tripping_object',20,1.8)

function W.StepChains(now)
    for p,r in pairs(W.chains) do
        local s=W.owners[r.a.owner]
        local v=W.victims[p]
        if now>=r.ends or r.deadline and now>=r.deadline or not v or not W.Live(p) or not W.Live(r.a.owner) or not s or not W.Authorized(s)
            or W.Forced(p,now) or W.Forced(r.a.owner,now) or s.pairs[p]~=r.a
            or not r.force and (not r.a.active or r.a.defense>now or W.Window(r.a,now))
            or r.force and not W.Debugging() then
            W.chains[p]=nil
        elseif now>=r.next then
            r.tries=r.tries+1
            r.next=now+math.Rand(0.3,0.7)
            local side=W.Immobile(p,now) or v.down or v.safe>now
            local direction=1+(r.tries*2)%5
            local x={a=r.a,v=v,p=p,now=now,pos=p:GetPos(),vel=p:GetVelocity(),ground=p:IsOnGround(),
                direction=direction,scenery=side,skip={},height=4+(r.tries%3)*9}
            if r.last then x.skip[r.last]=true end
            if not side and r.links%2==1 then
                x.offset=peripheral(x,1+direction%5)*69
            end
            local b,why=source(x,'chain_reaction')
            if b and W.Launch(x,'chain_reaction',{b}) then
                W.Stat(r.a,'links')
                r.links=r.links+1; r.a.links=r.links
                r.last=b.model and b.model.path
                b.chain=r
                v.hardUntil=now+C.MinGap
            else
                W.Stat(r.a,'reject/'..(why or 'chain launch refused'))
                r.next=now+0.3
            end
            if r.links>=r.goal or r.tries>=10 then W.chains[p]=nil end
        end
    end
end
