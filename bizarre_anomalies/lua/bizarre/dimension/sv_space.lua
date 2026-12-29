local D=BZ.Dimension
local up,probe=Vector(0,0,1),Vector(1,1,1)
local mask=bit.bor(MASK_PLAYERSOLID,MASK_SOLID,MASK_WATER,CONTENTS_LADDER)
local lo,hi=Vector(-18,-18,0),Vector(18,18,76)
local cache={}
local buffer=Vector(80,80,40)
local function obstructed(a,b,mins,maxs,filter)
    local tr=util.TraceHull({start=a,endpos=b,mins=mins,maxs=maxs,mask=mask,filter=filter})
    return tr.Hit or tr.StartSolid or tr.AllSolid or tr.HitSky
end
local function validPoint(v)
    return math.abs(v.x)<16380 and math.abs(v.y)<16380 and math.abs(v.z)<16380 and util.IsInWorld(v)
end

-- Reject actual hazards, not the AABB of fog/sound/reverb volumes. Collision
-- is checked separately against the whole shell, including its thickness.
local unsafe={trigger_hurt=true,trigger_teleport=true,trigger_push=true,trigger_gravity=true,
    trigger_changelevel=true,trigger_vphysics_motion=true,trigger_multiple=true,trigger_once=true}
local function inSky(mid,job)
    for _,sky in ipairs(job.skies) do
        if IsValid(sky) then
            local eye=sky:GetPos()
            if eye:DistToSqr(mid)<128^2 then return true end
            -- PVS can include the playable side of a sky_camera area.
            -- A clear path to the camera or an isolated sky cluster is unsafe.
            if sky:TestPVS(mid) then
                local tr=util.TraceLine({start=eye,endpos=mid,mask=MASK_SOLID_BRUSHONLY})
                if not tr.Hit or tr.HitSky then return true end
                local playable=false
                for _,e in ipairs(job.landmarks) do
                    if IsValid(e) and e:TestPVS(mid) then playable=true; break end
                end
                if not playable then return true end
            end
        end
    end
    return false
end

function D.SpaceFree(c,size,job)
    local height=D.heights[size]
    local mid=c+up*(height*.5)
    local pad=D.thickness+4
    local r=size*.5+pad
    local half=Vector(r,r,height*.5+pad)
    if not validPoint(mid) then return false,'solid_or_void' end
    if math.abs(mid.x)+r>=16380 or math.abs(mid.y)+r>=16380 or math.abs(mid.z)+half.z>=16380 then
        return false,'bounds'
    end
    for _,s in pairs(D.sessions) do
        if s.center then
            local v=c-s.center
            local x=r+s.size/2+pad
            if math.abs(v.x)<x and math.abs(v.y)<x and v.z<D.heights[s.size]+pad*2
                and v.z> -height-pad*2 then return false,'reserved' end
        end
    end
    local tr=util.TraceHull({start=mid,endpos=mid+up*.25,mins=-half,maxs=half,mask=mask})
    if tr.HitSky then return false,'sky' end
    if tr.Hit or tr.StartSolid or tr.AllSolid then
        return false,IsValid(tr.Entity) and not tr.Entity:IsWorld() and 'entity' or 'bsp_or_water'
    end
    for x=-1,1,2 do
        for y=-1,1,2 do
            for z=-1,1,2 do
                if not validPoint(mid+Vector(x*r,y*r,z*half.z)) then return false,'corner' end
            end
        end
    end
    if inSky(mid,job) then return false,'skybox' end
    -- Leave an approach buffer between the invisible solid walls and
    -- neighbouring players, NPCs and map spawns, also on cache reuse.
    for _,e in ipairs(ents.FindInBox(mid-half-buffer,mid+half+buffer)) do
        local k=e:GetClass()
        if e:IsPlayer() or e:IsNPC() or e:IsNextBot() then return false,'occupied' end
        if k:find('^info_player_') or k=='gmod_player_start' then return false,'spawnpoint' end
        if unsafe[k] then return false,k end
    end
    return true
end
function D.ResetCache() cache={} end

-- Do not retain coroutines, entities or live player references in the cache.
local function remember(size,c)
    local t=cache[size] or {}
    cache[size]=t
    for i=#t,1,-1 do if t[i]:DistToSqr(c)<1 then table.remove(t,i) end end
    table.insert(t,1,c)
    if #t>8 then table.remove(t) end
end
local function reverseDigits(n,b)
    local f,x=1/b,0
    while n>0 do
        x=x+f*(n%b)
        n=math.floor(n/b)
        f=f/b
    end
    return x
end
local function bounds()
    local world=game.GetWorld and game.GetWorld()
    if world and world.GetModelBounds then
        local a,b=world:GetModelBounds()
        if a and b and b.x-a.x>400 and b.y-a.y>400 and b.z-a.z>224 then return a,b end
    end
    return Vector(-16380,-16380,-16380),Vector(16380,16380,16380)
end

-- Seed from map data as well as both humans. Limit duplicate spawns in
-- tightly packed teams. All heavy column probes run inside the worker.
local function seeds(job,s)
    local spots,seen={},{}
    local function add(e)
        if not IsValid(e) then return end
        local pos=e:GetPos()
        local key=math.Round(pos.x/192)..'/'..math.Round(pos.y/192)..'/'..math.Round(pos.z/128)
        if seen[key] then return end
        seen[key]=true
        job.landmarks[#job.landmarks+1]=e
        spots[#spots+1]=pos
    end
    for _,m in ipairs(s.pair) do add(m.p) end
    for i,e in ipairs(ents.FindByClass('info_player_*')) do
        add(e)
        if #spots>=16 or i>=128 then break end
    end
    local a,b=bounds()
    local middle=(a+b)*.5
    local base=spots[1]
    spots[#spots+1]=Vector(middle.x,middle.y,base.z)
    for _,v in ipairs({{1,0},{-1,0},{0,1},{0,-1},{1,1},{-1,-1},{-1,1},{1,-1}}) do
        spots[#spots+1]=base+Vector(v[1]*1430,v[2]*1430,0)
    end
    local columns={}
    -- Low discrepancy samples spread across the map instead of walking
    -- an enormous grid from one corner. Include the centre explicitly.
    for i=0,111 do
        local x=i==0 and middle.x or a.x+(b.x-a.x)*reverseDigits(i,2)
        local y=i==0 and middle.y or a.y+(b.y-a.y)*reverseDigits(i,3)
        columns[#columns+1]=Vector(x,y,base.z)
    end
    job.spots,job.columns,job.min,job.max=spots,columns,a,b
end

local function worker(s,job)
    seeds(job,s)
    local function probe(p,dir)
        coroutine.yield()
        if not validPoint(p) then return end
        local t=util.TraceLine({start=p,endpos=Vector(p.x,p.y,dir*16380),mask=MASK_SOLID_BRUSHONLY})
        if t.Hit and not t.StartSolid and not t.AllSolid then return t.HitPos.z end
    end
    for _,size in ipairs(D.sizes) do
        if not job.fixed or job.fixed==size then
            local h=D.heights[size]
            local seen={}
            local stats={size=size,tested=0,reasons={}}
            job.stats[#job.stats+1]=stats
            local function attempt(v,kind)
                local key=math.Round(v.x)..'/'..math.Round(v.y)..'/'..math.Round(v.z)
                if seen[key] then return end
                seen[key]=true
                job.kind,job.size=kind,size
                coroutine.yield()
                stats.tested=stats.tested+1
                job.total=job.total+1
                local ok,reason=D.SpaceFree(v,size,job)
                if ok then
                    return true
                end
                stats.reasons[reason]=(stats.reasons[reason] or 0)+1
                job.rejected=reason
            end
            if job.anchor then
                if attempt(job.anchor,'manual') then return job.anchor,size end
            else
                for _,c in ipairs(cache[size] or {}) do
                    if attempt(c,'cache') then return c,size end
                end
                -- Only real air pockets below the playspace can pass the
                -- same BSP tests. No void / noclip workaround.
                for _,v in ipairs(job.spots) do
                    for _,z in ipairs({h+48,h+192,896,1536,2560,4096}) do
                        local c=v-up*z
                        if attempt(c,'below') then return c,size end
                    end
                end
                for _,v in ipairs(job.spots) do
                    local top=probe(v+up*48,1)
                    if top and top>v.z+h+192 then
                        local c=Vector(v.x,v.y,top-h-24)
                        if attempt(c,'above') then return c,size end
                    end
                    for _,z in ipairs({2816,1536,928,4608,7168}) do
                        local c=v+up*z
                        if attempt(c,'above') then return c,size end
                    end
                end
                local low,high=job.min.z,job.max.z
                for i,v in ipairs(job.columns) do
                    local z=low+(high-low)*reverseDigits(i,5)
                    for _,alt in ipairs({z,v.z+1024,high-h-32,v.z-1024,v.z+320}) do
                        local c=Vector(v.x,v.y,alt)
                        if attempt(c,'remote') then return c,size end
                    end
                    -- Fit an interval between local surfaces, including
                    -- underground areas on maps with several storeys.
                    local p=v+up*48
                    local top=probe(p,1)
                    if top then
                        local c=Vector(v.x,v.y,top-h-24)
                        if attempt(c,'remote') then return c,size end
                    end
                end
                -- Last resort: a protected physical enclosure inside a
                -- clear playable volume. Keep all spawn points outside.
                local function interior(v)
                    local floor=probe(v+up*48,-1)
                    if not floor then return end
                    local c=Vector(v.x,v.y,floor+D.thickness+8)
                    if attempt(c,'interior') then return c end
                end
                for _,list in ipairs({job.columns,job.spots}) do
                    for _,v in ipairs(list) do
                        local c=interior(v)
                        if c then return c,size end
                    end
                end
                -- A low indoor hall on an otherwise large BSP may lie
                -- entirely between two map-wide samples. Fit the footprint
                -- on either side of real spawn/participant positions.
                local stride=size/2+144
                for i=1,math.min(16,#job.landmarks) do
                    local v=job.spots[i]
                    for x=-1,1 do
                        for y=-1,1 do
                            if x~=0 or y~=0 then
                                local c=interior(v+Vector(x*stride,y*stride,0))
                                if c then return c,size end
                            end
                        end
                    end
                end
            end
            D.Log(s,('tested %d positions at %dx%dx%d'):format(stats.tested,size,size,h))
        end
    end
end

function D.BeginSearch(s)
    local job={total=0,stats={},anchor=D.anchor,fixed=D.anchorSize,skies=ents.FindByClass('sky_camera'),landmarks={}}
    s.search=job
    job.thread=coroutine.create(function() return worker(s,job) end)
end
function D.SearchReport(job)
    if not job then return '-' end
    local result={('checked=%d mode=%s lastReject=%s'):format(job.total,job.kind or '-',job.rejected or '-')}
    for _,stat in ipairs(job.stats) do
        local row={}
        for reason,n in pairs(stat.reasons) do row[#row+1]=reason..'='..n end
        table.sort(row)
        result[#result+1]=('%dx%dx%d tested=%d [%s]'):format(stat.size,stat.size,D.heights[stat.size],
            stat.tested,table.concat(row,', '))
    end
    return table.concat(result,' | ')
end
local clock=SysTime or os.clock
local quota,deadline
function D.SearchBudget()
    quota,deadline=32,nil
end
function D.Scan(s)
    local job=s.search
    deadline=deadline or clock()+.00125
    for _=1,24 do
        if quota<=0 or clock()>=deadline then return end
        quota=quota-1
        local ok,c,size=coroutine.resume(job.thread)
        if not ok then error(c) end
        if coroutine.status(job.thread)=='dead' then
            job.thread,job.spots,job.columns,job.skies,job.landmarks=nil,nil,nil,nil,nil
            D.lastSearch=D.SearchReport(job)
            D.Log(s,D.lastSearch)
            if not c then return false,'pd.space' end
            local built,reason=D.OpenRoom(s,c,size)
            -- A provisional empty hull is not sufficient. Cache only after
            -- all six physical faces and both spawn points have succeeded.
            if built and not job.anchor then remember(size,c) end
            return built,reason
        end
    end
end

function D.SafeSpawn(s,pos,ignore)
    if not validPoint(pos) or obstructed(pos,pos+up,lo,hi,ignore) then return false end
    local tr=util.TraceHull({start=pos,endpos=pos-up*12,mins=lo,maxs=Vector(18,18,1),
        mask=MASK_PLAYERSOLID,filter=ignore})
    return tr.Hit and not tr.StartSolid and tr.Entity==s.panels[1] and tr.HitNormal.z>.95
end
function D.OpenRoom(s,center,size)
    s.center,s.size,s.panels=center,size,{}
    local boxes=D.Panels(center,size)
    for i,box in ipairs(boxes) do
        local e=ents.Create(D.panel)
        if not IsValid(e) then return false,'pd.panel' end
        s.panels[i]=e
        e.origin,e.half=box[1],box[2]
        e:SetPos(box[1])
        D.Mark(s,e)
        e:Spawn()
        if not IsValid(e) or not IsValid(e:GetPhysicsObject()) then return false,'pd.panel' end
        e:Activate()
    end
    -- Check six actual collision faces from inside, including the small
    -- map fallback. Refuse missing solids even if Spawn succeeded.
    local mid=center+up*(D.heights[size]/2)
    for i,box in ipairs(boxes) do
        local tr=util.TraceHull({start=mid,endpos=box[1],mins=-probe,maxs=probe,mask=MASK_PLAYERSOLID})
        if tr.StartSolid or not tr.Hit or tr.Entity~=s.panels[i] then return false,'pd.panel' end
    end
    local offset=math.min(D.spacing/2,size/2-64)
    for i,m in ipairs(s.pair) do
        m.spawn=center+Vector(i==1 and -offset or offset,0,4)
        m.angle=Angle(0,i==1 and 0 or 180,0)
        if not D.SafeSpawn(s,m.spawn) then return false,'pd.spawn' end
    end
    return true
end

-- A direct trace wins. For a near miss, compare visible body points by
-- angular error. Trace each point with the real geometry still in place.
function D.Target(p)
    local origin,dir=p:EyePos(),p:GetAimVector()
    local tr=util.TraceLine({start=origin,endpos=origin+dir*D.range,mask=MASK_SHOT,filter=p})
    local function usable(q)
        return IsValid(q) and q~=p and q:IsPlayer() and not q:IsBot() and q:Alive()
            and p:GetPos():DistToSqr(q:GetPos())<=D.range^2
    end
    local hit=BZ.PlayerOfBody(tr.Entity)
    if usable(hit) then return hit end
    local best,dot=nil,math.cos(math.rad(6))
    for _,q in ipairs(player.GetHumans()) do
        if usable(q) and not D.members[q] then
            local b=BZ.Body(q)
            for _,point in ipairs({b:WorldSpaceCenter(),q:EyePos()}) do
                local delta=point-origin
                local n=delta:GetNormalized():Dot(dir)
                if n>dot and delta:LengthSqr()<=D.range^2 then
                    local sight=util.TraceLine({start=origin,endpos=point,filter=p,mask=MASK_SHOT})
                    if not sight.Hit or sight.Entity==q or sight.Entity==b then
                        best,dot=q,n
                    end
                end
            end
        end
    end
    return best
end
