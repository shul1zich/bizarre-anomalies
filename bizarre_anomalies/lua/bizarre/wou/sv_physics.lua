-- Plans are valid for a single synchronous engine selection. Only references
-- to nearby entities are cached. A launched body is never steered again.
local W,C=BZ.WOU,BZ.WOUConfig
local up=Vector(0,0,1)
local models={
    small={{'props_junk/garbage_glassbottle003a',10},{'props_debris/concrete_chunk05g',11},
        {'props_junk/metal_paintcan001a',13},{'props_junk/garbage_metalcan001a',9}},
    medium={{'props_c17/chair02a',26},{'props_vehicles/tire001c_car',22},
        {'props_junk/wood_crate001a',23},{'props_c17/oildrum001',26}},
    heavy={{'props_c17/furniturefridge001a',44},{'props_wasteland/laundry_washer003',36},
        {'props_c17/furniturewashingmachine001a',35},{'props_wasteland/controlroom_filecabinet002a',37}},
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

function W.PathBudget(now)
    if W.pathReset<=now then W.paths=0; W.pathReset=now+C.Scan end
    if W.paths>=C.MaxPaths then return false end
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

local function arc(x,b,goal,dt,target)
    local g=W.Gravity()
    local velocity=(goal-b.pos-g*(0.5*dt*dt))*(1/dt)
    if velocity:LengthSqr()>850^2 then return nil,'excess velocity' end
    local from=b.pos
    local filter={target or x.p,b.ent}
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

-- Two bodies, one impulse. The first has to physically reach the second.
local function route(x,kind,b,i,second)
    local fall=kind=='falling_object' or kind=='heavy_object_fall'
    local chain=kind=='chain_reaction'
    local intercept=kind=='return_to_sender'
    local size=math.max(b.half.x,b.half.y,b.half.z)
    local pos=x.p:WorldSpaceCenter()
    local dir=peripheral(x,i)
    local t=0.38
    local goal,target
    if intercept then
        local g=x.v.throw
        if not g or not IsValid(g.ent) then return nil,'no live throw' end
        t=math.Clamp(g.time*0.52,0.17,0.38)
        if t>=g.time then return nil,'too late' end
        target=g.ent
        goal=g.pos+g.vel*t+W.Gravity()*(0.5*t*t)
        if not b.pos then
            local lateral=Vector(-g.dir.y,g.dir.x,0):GetNormalized()*(i%2==1 and 1 or -1)
            b.pos=goal+lateral*(t*710)+g.dir*12+up*(t*275)
            if i>=3 then b.pos=goal+up*(t*460)+lateral*(t*525)-g.dir*(t*290) end
        end
    elseif fall then
        if not b.pos then
            local height=(i<=2 and 170 or 98)+size
            b.pos=x.pos+up*height+dir*(size+24)
        end
        local dz=b.pos.z-pos.z
        if dz<50 or dz>260 or W.Gravity().z>=-1 then return nil,'height' end
        t=math.sqrt(2*dz/-W.Gravity().z)
        if t>C.Horizon then return nil,'fall time' end
        goal=forecast(x,t)
        if (goal-b.pos):Length2D()>t*330 then return nil,'fall lateral speed' end
    elseif chain and not second then
        if not b.pos then
            local point=x.pos+dir*112+Vector(x.vel.x,x.vel.y,0)*0.26
            local floor=support(point+up*60,110,x.p)
            if not floor then return nil,'no support for second body' end
            b.pos=floor.HitPos+up*(b.half.z+3)
        end
        if b.pos:DistToSqr(pos)<60^2 or b.pos:DistToSqr(pos)>215^2 then return nil,'second body distance' end
        local to=forecast(x,0.54)
        if not clear(b.pos,to,b.half,{x.p,b.ent}) or traffic(x,b.pos,to,0.28,0.54,size) then return nil,'second path' end
        b.axis=(b.pos-to):GetNormalized()
    elseif chain then
        t=0.28; goal=second.pos; target=second.ent
        if not b.pos then b.pos=goal+second.axis*115+up*48 end
        if b.pos:DistToSqr(goal)<64^2 or (b.pos-goal):GetNormalized():Dot(second.axis)<0.68 then return nil,'chain angle' end
    else
        if not b.pos then b.pos=pos+dir*(i<=2 and 198 or 116)+up*(size+8) end
        local dist=(b.pos-pos):Length()
        if dist<55 then return nil,'too close' end
        t=math.Clamp(dist/590,0.26,C.Horizon)
        goal=forecast(x,t)
    end
    if not b.ent then
        local delta=b.pos-x.p:EyePos()
        if delta:Length()<size+58 or x.p:GetAimVector():Dot(delta:GetNormalized())>(intercept and 0.68 or 0.57) then return nil,'in view' end
        if not support(b.pos,410,x.p) or not clear(b.pos,b.pos,b.half) then return nil,'no free supported origin' end
    end
    if chain and not second then return b end
    return arc(x,b,goal,t,target)
end

local function source(x,kind,second)
    local heavy=kind=='heavy_object_fall'
    local strong=kind=='flying_disaster' and x.a.score>=75
    local pool=heavy and models.heavy or strong and models.medium or models.small
    local min,max=heavy and 30 or 0.35,heavy and 170 or strong and 55 or 18
    local tried,why=0,'no suitable source'
    local list=W.World(x.v,x.now,W.Boosted(x.a,x.now))
    for index,e in ipairs(list) do
        if index>C.MaxChecks or tried>=4 then break end
        local ph,origin=W.FreeObject(e,x)
        if ph and (not second or e~=second.ent) and ph:GetMass()>=min and ph:GetMass()<=max and e:BoundingRadius()<=68 then
            if not W.PathBudget(x.now) then return nil,'path budget' end
            tried=tried+1
            local size=math.max(1,e:BoundingRadius()*0.48)
            local half=Vector(size,size,size)
            if e.WorldSpaceAABB then
                local lo,hi=e:WorldSpaceAABB()
                half=(hi-lo)*0.48
            end
            local b={pos=e:WorldSpaceCenter(),ent=e,origin=origin,half=half,min=min,max=max}
            local plan
            plan,why=route(x,kind,b,1,second)
            if plan then return plan end
        end
    end
    if not W.FlightRoom(x,1+(second and second.model and 1 or 0)) then return nil,'temporary prop limit' end
    local offset=math.random(#pool)
    for i=1,5 do
        local model=dimensions(pool[(offset+i-1)%#pool+1])
        if model then
            if not W.PathBudget(x.now) then return nil,'path budget' end
            local plan
            plan,why=route(x,kind,{model=model,half=model.half,origin='temporary',min=min,max=max},i,second)
            if plan then return plan end
        else why='model unavailable' end
    end
    return nil,why
end

local function road(x)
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
        if not W.PathBudget(x.now) then return nil,'path budget' end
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

local function physical(id,tier,min,cd,weight)
    W.Register{id=id,physical=true,category='world',tier=tier,min=min,cooldown=cd,weight=weight,
        trigger=id=='return_to_sender' and 'grenade' or nil,
        check=function(x)
            if id=='return_to_sender' and x.trigger~='grenade' then
                if x.force then return true end
                return false,'waiting for a threatening throw'
            end
            if x.plan then return true,x.plan end
            if not W.FlightRoom(x,0) then return false,'flight limit' end
            local b,why,second
            if id=='road_accident' then b,why=road(x)
            elseif id=='chain_reaction' then
                second,why=source(x,id)
                if second then b,why=source(x,id,second) end
            else b,why=source(x,id) end
            if not b then x.a.pathRefusal=id..' / '..tostring(why); return false,why end
            return true,{b,second}
        end,
        run=function(x,plan) return W.Launch(x,id,plan or x.plan) end}
end
physical('flying_disaster',2,35,16,3.4)
physical('falling_object',2,40,20,2.1)
physical('heavy_object_fall',4,100,40,2)
physical('road_accident',4,100,C.RoadGap,3)
physical('return_to_sender',2,45,18,1)
physical('chain_reaction',3,75,22,2.3)
