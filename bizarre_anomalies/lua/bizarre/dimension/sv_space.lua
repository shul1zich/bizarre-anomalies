local D=BZ.Dimension
local up,probe=Vector(0,0,1),Vector(1,1,1)
local mask=bit.bor(MASK_PLAYERSOLID,MASK_SOLID,MASK_WATER,CONTENTS_LADDER)
local lo,hi=Vector(-18,-18,0),Vector(18,18,76)
local cache={}
local function obstructed(a,b,mins,maxs,filter)
    local tr=util.TraceHull({start=a,endpos=b,mins=mins,maxs=maxs,mask=mask,filter=filter})
    return tr.Hit or tr.StartSolid or tr.AllSolid or tr.HitSky
end
local function validPoint(v)
    return math.abs(v.x)<16380 and math.abs(v.y)<16380 and math.abs(v.z)<16380 and util.IsInWorld(v)
end

-- Sweep the complete exterior volume, not rays along the edges. Leave
-- clearance so an outside player's hull cannot touch the room from a ledge.
function D.SpaceFree(c,size,skies)
    local h=D.height/2
    local mid=c+up*h
    local r=size/2+D.thickness+48
    local half=Vector(r,r,h+D.thickness+48)
    if not validPoint(mid) then return false end
    for _,s in pairs(D.sessions) do
        if s.center then
            local v=c-s.center
            local x=r+s.size/2+D.thickness
            if math.abs(v.x)<x and math.abs(v.y)<x and math.abs(v.z)<D.height+96 then return false end
        end
    end
    if obstructed(mid,mid+up,-half,half) then return false end
    for x=-1,1,2 do
        for y=-1,1,2 do
            for z=-1,1,2 do
                if not validPoint(mid+Vector(x*r,y*r,z*half.z)) then return false end
            end
        end
    end
    for _,sky in ipairs(skies) do
        if sky:GetPos():DistToSqr(mid)<2048^2 or sky:TestPVS(mid) then return false end
    end
    for _,e in ipairs(ents.FindInBox(mid-half,mid+half)) do
        if e:IsPlayer() or e:IsNPC() or e:IsNextBot() or e:GetClass():find('^trigger_') then return false end
    end
    return true
end
local function positions(p)
    local a=p:GetPos()
    local x,y=math.Round(a.x/256)*256,math.Round(a.y/256)*256
    local out={}
    -- First try the top of an open air column, then sample a small
    -- fixed lattice above the players, including roofs over indoor starts.
    local sky=util.TraceLine({start=p:EyePos(),endpos=Vector(a.x,a.y,16380),mask=MASK_SOLID_BRUSHONLY})
    if sky.Hit and sky.HitPos.z>a.z+1296 then
        out[1]=Vector(x,y,math.floor(sky.HitPos.z)-D.height-96)
    end
    for _,offset in ipairs({{0,0},{1280,0},{-1280,0},{0,1280},{0,-1280},{1280,1280},{-1280,-1280}}) do
        for _,z in ipairs({2816,1536,928,4608,7168}) do
            out[#out+1]=Vector(x+offset[1],y+offset[2],math.floor(a.z)+z)
        end
    end
    return out
end
local function search(p)
    local skies=ents.FindByClass('sky_camera')
    local points=D.anchor and {D.anchor} or positions(p)
    for _,size in ipairs(D.sizes) do
        if not D.anchor then
            for _,c in ipairs(cache[size] or {}) do
                if D.SpaceFree(c,size,skies) then return c,size end
            end
        end
        for _,c in ipairs(points) do
            if D.SpaceFree(c,size,skies) then
                if not D.anchor then
                    local t=cache[size] or {}
                    cache[size]=t
                    table.insert(t,1,c)
                    if #t>8 then table.remove(t) end
                end
                return c,size
            end
        end
    end
end
function D.ResetCache() cache={} end

function D.SafeSpawn(s,pos,ignore)
    if not validPoint(pos) or obstructed(pos,pos+up,lo,hi,ignore) then return false end
    local tr=util.TraceHull({start=pos,endpos=pos-up*12,mins=lo,maxs=Vector(18,18,1),
        mask=MASK_PLAYERSOLID,filter=ignore})
    return tr.Hit and not tr.StartSolid and tr.Entity==s.panels[1] and tr.HitNormal.z>.95
end
function D.OpenRoom(s)
    local center,size=search(s.pair[1].p)
    if not center then return false,'pd.space' end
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
    local mid=center+up*(D.height/2)
    for i,box in ipairs(boxes) do
        local tr=util.TraceHull({start=mid,endpos=box[1],mins=-probe,maxs=probe,mask=MASK_PLAYERSOLID})
        if tr.StartSolid or not tr.Hit or tr.Entity~=s.panels[i] then return false,'pd.panel' end
    end
    for i,m in ipairs(s.pair) do
        m.spawn=center+Vector(i==1 and -D.spacing/2 or D.spacing/2,0,4)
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
