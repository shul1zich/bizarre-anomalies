-- Only a previously validated player/prop pair may opt out. Never edit
-- the prop's flags or collision group. ShouldCollide must be a pure lookup.
local D=BZ.Diver
local id='BZ.Diver.Props'
local exemptions={}
local function collide(a,b)
    local x,y=exemptions[a],exemptions[b]
    if x and x.set[b] or y and y.set[a] then return false end
end
local function apply(p,set)
    local s=exemptions[p]
    if not IsValid(p) then
        exemptions[p]=nil
    elseif next(set) then
        if not s then
            if not next(exemptions) then hook.Add('ShouldCollide',id,collide) end
            s={old=p:GetCustomCollisionCheck()}
            exemptions[p]=s
        end
        s.set=set
        if not s.old then p:SetCustomCollisionCheck(true) end
        p:CollisionRulesChanged()
    elseif s then
        exemptions[p]=nil
        if not s.old then p:SetCustomCollisionCheck(false) end
        p:CollisionRulesChanged()
    end
    if not next(exemptions) then hook.Remove('ShouldCollide',id) end
end
function D.ClearProps(p)
    if exemptions[p] then apply(p,{}) end
end

if CLIENT then
    net.Receive('bz_diver_props',function()
        local set={}
        for i=1,net.ReadUInt(3) do
            local prop=net.ReadEntity()
            if IsValid(prop) then set[prop]=true end
        end
        apply(LocalPlayer(),set)
    end)
    return
end
util.AddNetworkString('bz_diver_props')
local limit=4
-- ignoreworld is local to this query. Include actual prop collision
-- meshes only, never every entity whose bounding box is in the room.
local pad=Vector(.5,.5,0)
local function probe(q,a,b,filter,margin)
    local tr=util.TraceHull({start=a,endpos=b,mins=margin and q.lo-margin or q.lo,maxs=margin and q.hi+margin or q.hi,mask=MASK_PLAYERSOLID,
        ignoreworld=true,filter=filter})
    if (tr.Hit or tr.StartSolid or tr.AllSolid) and IsValid(tr.Entity) then return tr.Entity end
end
function D.Obstacle(q,a,b)
    return probe(q,a,b,D.Furniture,pad)
end
-- Rising paths are eased, not straight. Subdivide only their remaining
-- exit section, so an object below the path is not exempted by a chord.
local function lane(q,first,last,filter)
    local n=math.abs(q.a.z-q.b.z)<.5 and 1 or math.max(1,math.ceil(math.abs(last-first)*6))
    local a=D.Point(q,first)
    if n==1 then return probe(q,a,D.Point(q,last),filter) end
    -- Max second derivative of smoothstep is 6. Chord error <= 6 * span^2 / 8.
    local margin=vector_up*(.75*(last-first)^2*math.abs(q.b.z-q.a.z))
    if not probe(q,a,D.Point(q,last),filter,margin) then return end
    for i=1,n do
        local b=D.Point(q,first+(last-first)*i/n)
        local e=probe(q,a,b,filter)
        if e then return e end
        a=b
    end
end
function D.Collect(q)
    local set={}
    local used=0
    if D.Furniture(q.barrier) then set[q.barrier]=true; used=1 end
    local function valid(e)
        return not set[e] and D.Furniture(e)
    end
    q.propFrom=math.max(0,(q.far-q.radius)/q.length)
    for i=1+used,limit+1 do
        local e=lane(q,q.propFrom,1,valid)
        if not e then q.props=set; return true end
        if i>limit then return false end
        set[e]=true
    end
end
local function update(p,set)
    local old=exemptions[p]
    if not old and not next(set) then return end
    local n,changed=0,false
    for e in pairs(set) do
        n=n+1
        if not old or not old.set[e] then changed=true end
    end
    if old then
        for e in pairs(old.set) do if not set[e] then changed=true end end
    end
    if not changed then return end
    apply(p,set)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_diver_props')
    net.WriteUInt(n,3)
    for prop in pairs(set) do net.WriteEntity(prop) end
    net.Send(p)
end
-- Wait for CMoveData (or the emergency relocation) to be committed.
-- Never re-enable a pair at a predicted point while the actual body
-- still intersects it. A moving prop may have crossed the exit meanwhile.
local pending={}
local function retain(q,set)
    local old=exemptions[q.p]
    if not old then return end
    local pos=q.p:GetPos()
    for e in pairs(old.set) do
        if not set[e] and IsValid(e) and probe(q,pos,pos,function(other) return other==e end) then
            set[e]=true
        end
    end
end
local function settle()
    for p,q in pairs(pending) do
        local set={}
        if IsValid(p) and p:Alive() and not IsValid(p.FakeRagdoll) then retain(q,set) end
        update(p,set)
        if not next(set) then pending[p]=nil end
    end
    if not next(pending) then hook.Remove('Tick',id) end
end
function D.PairStart(q)
    pending[q.p]=nil
    update(q.p,q.props)
    q.propTime=CurTime()+.15
end
function D.PairCheck(q,t)
    if t<q.propTime then return end
    q.propTime=t+.15
    local first=q.propFrom
    if q.k<first-.06 and not exemptions[q.p] then return end
    local set={}
    if q.k<=first and D.Furniture(q.barrier) then set[q.barrier]=true end
    retain(q,set)
    local n=0
    for _ in pairs(set) do n=n+1 end
    local function valid(e)
        return e~=q.barrier and not set[e] and D.Furniture(e)
    end
    if q.k<first and q.sign==-1 then update(q.p,set); return end
    local start=math.max(q.k,first)
    local dest=q.sign==-1 and first or 1
    -- Only the remaining exit corridor, including a prop moved into it
    -- since admission. Never turn off collisions for the whole room.
    for i=n+1,limit do
        local e=lane(q,start,dest,valid)
        if not e then break end
        set[e]=true
    end
    update(q.p,set)
end
function D.FlushProps()
    settle()
end
function D.PairEnd(q)
    local p=q.p
    if not exemptions[p] then return end
    pending[p]=q
    hook.Add('Tick',id,settle)
end
function D.ForgetProps(p)
    pending[p]=nil
    update(p,{})
    if not next(pending) then hook.Remove('Tick',id) end
end
