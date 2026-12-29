-- Only server combat queries use these boxes. The movement hull, the
-- rendered skeleton and the ragdoll are never modified here.
local A=BZ.Axis
local H={targets={}}
A.Hits=H
local min,max,abs=math.min,math.max,math.abs
local X,Y,Z=Vector(1,0,0),Vector(0,1,0),vector_up
local axes={X,Y,Z}
local function dot(v,w) return v:Dot(w) end
local function support(r,k) return r.x*abs(k.x)+r.y*abs(k.y)+r.z*abs(k.z) end

-- Keep only the changing gravity frame. During Source lag compensation
-- GetPos() already contains the rewound foot pivot. Match that position to
-- a short, bounded history. Never rewind players a second time.
local capacity=math.min(144,math.ceil(1/engine.TickInterval())+2)
function H.Remember(s,n)
    local p=s.p
    if not s.turn and n.z>.99999 then s.axisPath=nil;return end
    local h=s.axisPath or {index=0}
    s.axisPath=h
    local pos,t=p:GetPos(),CurTime()
    local prev=h[h.index]
    if prev and (prev.time==t or (prev.pos:DistToSqr(pos)<.0001 and prev.up:Dot(n)>.999999)) then
        prev.pos,prev.up,prev.time=pos,n,t
        return
    end
    h.index=h.index%capacity+1
    local q=h[h.index] or {}
    q.pos,q.up,q.time=pos,n,t
    h[h.index]=q
end
local function normal(s,origin)
    local t=CurTime()
    local n=A.Up(s,t)
    local h=s.axisPath
    if not h or s.paused then return n end
    local last=h[h.index]
    if not last or last.pos:DistToSqr(origin)<.02 then return n end
    local best=1.5*1.5
    for j=1,capacity-1 do
        local v=h[(h.index-j-1)%capacity+1]
        if not v or t-v.time>1 then break end
        local delta=last.pos-v.pos
        local len=delta:LengthSqr()
        if len>.0001 and len<64^2 and last.time-v.time<.12 then
            local k=math.Clamp((origin-v.pos):Dot(delta)/len,0,1)
            local distance=(v.pos+delta*k):DistToSqr(origin)
            if distance<best and v.up:Dot(last.up)>0 then
                best=distance
                n=(v.up*(1-k)+last.up*k):GetNormalized()
                if best<.002 then break end
            end
        end
        last=v
    end
    return n
end
local function bonePos(p,name)
    local b=p:LookupBone('ValveBiped.Bip01_'..name)
    local m=b and p:GetBoneMatrix(b)
    if m then return m:GetTranslation() end
end
local function skeletonUp(p)
    local head=bonePos(p,'Head1')
    local l,r=bonePos(p,'L_Foot'),bonePos(p,'R_Foot')
    local low=l and r and (l+r)*.5 or bonePos(p,'Pelvis')
    if head and low and head:DistToSqr(low)>12^2 then return (head-low):GetNormalized() end
end

-- Some servers build already-rotated player bones, others leave them
-- upright. Choose the source frame from the actual skeleton, preserving
-- the animation's offsets instead of straightening individual limbs.
function H.Frame(s)
    local p=s.p
    local origin=p:GetPos()
    local n=normal(s,origin)
    local eye=p:EyeAngles()
    local f=eye:Forward()
    if abs(f:Dot(n))>.99999 and s.facing then f=s.facing end
    local desired=A.Flat(f,n):AngleEx(n)
    local observed=skeletonUp(p)
    local renderAngle=p.GetRenderAngles and p:GetRenderAngles()
    local source=Angle(0,p:GetAngles().y,0)
    if observed then
        local best=observed.z
        local function candidate(a)
            if not a then return end
            local score=observed:Dot(a:Up())
            if score>=best-.0001 then source=a;best=score end
        end
        candidate(s.modelAngle)
        candidate(renderAngle)
        candidate(desired)
    elseif renderAngle then source=renderAngle end
    local rotate=source:Up():Dot(n)<.99999 or source:Forward():Dot(desired:Forward())<.99999
    return {p=p,origin=origin,up=n,source=source,target=desired,rotate=rotate}
end
function H.Map(frame,pos,ang)
    if not frame.rotate then return pos,ang end
    local v,a=WorldToLocal(pos,ang,frame.origin,frame.source)
    return LocalToWorld(v,a,frame.origin,frame.target)
end
local function physicsBone(p,b)
    for _=1,8 do
        local phys=p:TranslateBoneToPhysBone(b)
        if phys and phys>=0 then return phys end
        b=p:GetBoneParent(b)
        if not b or b<0 then break end
    end
end
function H.Boxes(s)
    local p=s.p
    local tick=engine.TickCount()
    local old=s.axisBoxes
    local origin=p:GetPos()
    local set=p.GetHitboxSet and p:GetHitboxSet()
    if type(set)~='number' or set<0 then set=0 end
    if old and old.tick==tick and old.origin:DistToSqr(origin)<.0001 and old.set==set
        and old.model==p:GetModel() then return old end
    if p.InvalidateBoneCache then p:InvalidateBoneCache() end
    if p.SetupBones then p:SetupBones() end
    local frame=H.Frame(s)
    frame.set,frame.model,frame.tick,frame.boxes=set,p:GetModel(),tick,{}
    for i=0,(p:GetHitBoxCount(set) or 0)-1 do
        local b=p:GetHitBoxBone(i,set)
        local mat=b and b>=0 and p:GetBoneMatrix(b)
        local lo,hi=p:GetHitBoxBounds(i,set)
        if mat and lo and hi then
            local name=p:GetBoneName(b)
            local missing=hg.amputeetable and hg.amputeetable[name]
            local phys=physicsBone(p,b)
            local raw,angle=mat:GetTranslation(),mat:GetAngles()
            if phys and raw:DistToSqr(origin)<160^2 and not (missing and p.organism and p.organism[missing..'amputated']) then
                local pos,ang=H.Map(frame,raw,angle)
                local g=p.GetHitBoxHitGroup and p:GetHitBoxHitGroup(i,set)
                if not g or g==0 then g=hg.bonetohitgroup and hg.bonetohitgroup[name] or 0 end
                local center=LocalToWorld((lo+hi)*.5,angle_zero,pos,ang)
                local half=(hi-lo)*.5
                frame.boxes[#frame.boxes+1]={index=i,group=g,bone=b,phys=phys,raw=raw,angle=angle,
                    pos=pos,ang=ang,lo=lo,hi=hi,center=center,half=half,radius=half:Length()}
            end
        end
    end
    if #frame.boxes==0 then return end
    s.axisBoxes=frame
    return frame
end

-- Exact swept AABB vs bone OBB for pellets, fists and kicks. Testing only
-- the three box normals would give the shooter extra reach at corners.
local function sweep(start,delta,r,b)
    local u,v,w=b.ang:Forward(),b.ang:Right(),b.ang:Up()
    local offset=start-b.center
    local low,high,face=0,1,nil
    local function slab(k)
        local radius=support(r,k)+b.half.x*abs(dot(k,u))+b.half.y*abs(dot(k,v))+b.half.z*abs(dot(k,w))
        local d,a=dot(delta,k),dot(offset,k)
        if abs(d)<1e-8 then return abs(a)<=radius+.00001 end
        local i,j=(-radius-a)/d,(radius-a)/d
        if i>j then i,j=j,i end
        if i>low then low=i;face=d<0 and k or -k end
        high=min(high,j)
        return low<=high
    end
    if not slab(u) or not slab(v) or not slab(w) then return end
    for _,k in ipairs(axes) do
        if not slab(k) or not slab(k:Cross(u)) or not slab(k:Cross(v)) or not slab(k:Cross(w)) then return end
    end
    return low,face and face:GetNormalized() or -delta:GetNormalized()
end
local function near(v,start,delta,len2,r)
    local t=math.Clamp(dot(v-start,delta)/len2,0,1)
    return (start+delta*t):DistToSqr(v)<=r*r
end
local function allowed(q,p)
    local f=q.filter
    if f==p then return false end
    if type(f)=='function' then return f(p) end
    if type(f)=='table' then
        for _,ent in pairs(f) do if ent==p then return false end end
    end
    return true
end
local function retrace(fn,q,skip)
    local copy={}
    for k,v in pairs(q) do copy[k]=v end
    local f=q.filter
    if type(f)=='function' then
        copy.filter=function(e) return not skip[e] and f(e) end
    else
        local ignore={}
        if type(f)=='table' then
            for _,e in pairs(f) do ignore[#ignore+1]=e end
        elseif f then ignore[1]=f end
        for p in pairs(skip) do ignore[#ignore+1]=p end
        copy.filter=ignore
    end
    return fn(copy)
end
local flesh=util.GetSurfaceIndex and util.GetSurfaceIndex('flesh') or 0
local function result(start,delta,frac,normal,frame,b)
    return {Hit=true,HitNonWorld=true,HitWorld=false,HitSky=false,StartSolid=false,AllSolid=false,
        Fraction=frac,FractionLeftSolid=0,Entity=frame.p,StartPos=start,HitPos=start+delta*frac,
        Normal=delta:GetNormalized(),HitNormal=normal or -delta:GetNormalized(),HitGroup=b.group,HitBox=b.index,PhysicsBone=b.phys,
        SurfaceProps=flesh,MatType=MAT_FLESH,HitTexture='**studio**',
        Contents=bit.bor(CONTENTS_HITBOX,CONTENTS_MONSTER),SurfaceFlags=SURF_HITBOX or 0,DispFlags=0}
end

-- One query in, one trace result out. No second firing, DamageInfo or
-- DispatchTraceAttack. Source still owns the nearest wall and all other hits.
function H.Resolve(fn,q,raw,hull,shooter)
    local start,delta=q.start,q.endpos-q.start
    local len2=delta:LengthSqr()
    if len2<.000001 or (q.mask and bit.band(q.mask,bit.bor(CONTENTS_MONSTER,CONTENTS_HITBOX))==0) then return raw end
    local center,r=start,nil
    if hull and q.mins and q.maxs then
        center=start+(q.mins+q.maxs)*.5
        r=(q.maxs-q.mins)*.5
        if r:LengthSqr()<.000001 then r=nil end
    end
    local radius=r and r:Length() or 0
    local candidates,watch
    for p,s in pairs(H.targets) do
        if IsValid(p) and p:Alive() and p~=shooter
            and (raw.Entity==p or near(p:GetPos(),center,delta,len2,124+radius)) and allowed(q,p) then
            if H.Watching(p) then watch=p end
            local frame=A.Oriented(p) and H.Boxes(s)
            if frame and frame.up.z<.99999 then
                candidates=candidates or {}
                candidates[p]=frame
            end
        end
    end
    if not candidates then
        if watch then H.DrawShot(watch,start,raw,raw,nil) end
        return raw
    end
    local hit=raw
    if candidates[raw.Entity] then hit=retrace(fn,q,candidates) end
    local limit=hit.Hit and hit.Fraction or 1.00001
    if hit.StartSolid or hit.AllSolid or (hit.Hit and not hit.Fraction) then limit=0 end
    local best,bone,norm
    for _,frame in pairs(candidates) do
        for _,box in ipairs(frame.boxes) do
            if near(box.center,center,delta,len2,box.radius+radius) then
                local frac,normal
                if r then frac,normal=sweep(center,delta,r,box)
                else
                    local _,n,k=util.IntersectRayWithOBB(start,delta,box.pos,box.ang,box.lo,box.hi)
                    frac,normal=k,n
                end
                if frac and frac>=0 and frac<=1 and frac+1e-7<limit then
                    limit,best,bone,norm=frac,frame,box,normal
                end
            end
        end
    end
    if best then
        hit=result(start,delta,limit,norm,best,bone)
        local s=H.targets[best.p]
        s.contact={time=CurTime(),trace=hit,frame=best,shooter=shooter}
    end
    if watch then
        if best and H.Watching(best.p) then watch=best.p end
        H.DrawShot(watch,start,hit,raw,best and best.p==watch and bone.group)
    end
    return hit
end
