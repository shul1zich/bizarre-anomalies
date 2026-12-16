-- Only requested when the owner's client lacks a current weapon pose.
-- Never expand the PVS or transmit an off-screen player's transform.
local S=BZ.Schultz
local C=S.C
local probes={.999,.5,.25,.75,.125,.0625,.03125,.015625,.0078125,.875}
local function visiblePart(p,eye,src,dst)
    local axis=dst-src
    local lengthSq=axis:Dot(axis)
    local filter={p,BZ.Body(p)}
    local function clear(f)
        local tr=util.TraceLine({start=eye,endpos=src+axis*f,mask=MASK_VISIBLE,filter=filter})
        return not tr.Hit and not tr.StartSolid and not tr.AllSolid
    end
    -- First try the point nearest the viewer, then sample along the ray.
    local witness=math.Clamp((eye-src):Dot(axis)/lengthSq,0,1)
    if not clear(witness) then
        witness=nil
        for _,f in ipairs(probes) do
            if clear(f) then witness=f; break end
        end
        if not witness then return end
    end
    -- Trim both hidden ends. The depth buffer still clips interior occluders.
    local function edge(f)
        if clear(f) then return f end
        local inside=witness
        -- A long ray can cross a doorway narrower than 1/64 of its length.
        for _=1,12 do
            if (inside-f)^2*lengthSq<=1 then break end
            local mid=(inside+f)*.5
            if clear(mid) then inside=mid else f=mid end
        end
        return inside
    end
    local a,b=edge(0),edge(1)
    if b>a then return src+axis*a,src+axis*b end
end
local function segment(p,eye,q)
    if q==p or not S.Live(q) or S.Hidden(q) then return end
    local d=eye:DistToSqr(q:GetPos())
    if d>=C.eyeRange^2 then return end
    local w=q:GetActiveWeapon()
    if not IsValid(w) or w:GetOwner()~=q or not w.GetTrace or S.Kind(w)~='gun' then return end
    local src,tr=S.HawkRay(q,w)
    if not src then return end
    local a,b=visiblePart(p,eye,src,tr.HitPos)
    if a then return a,b,tr.Entity==p or tr.Entity==BZ.Body(p),math.Clamp(1-math.sqrt(d)/C.eyeRange,0,1)^.6 end
end
net.Receive('bz_schultz_hawk',function(bits,p)
    if BZ.Suppressed and BZ.Suppressed(p) then return end
    local s,t=S.owners[p],CurTime()
    if not s or not S.Live(p) or t<(s.eyeNext or 0) or bits<4 then return end
    local n=net.ReadUInt(4)
    if n<1 or n>C.eyeBatch or bits~=4+8*n then return end
    s.eyeNext=t+C.eyeSync*.8
    local eye,seen,results=p:EyePos(),{},{}
    for _=1,n do
        local id=net.ReadUInt(8)
        if id>0 and id<=game.MaxPlayers() and not seen[id] then
            seen[id]=true
            local a,b,danger,strength=segment(p,eye,Entity(id))
            if a then results[#results+1]={id,a,b,danger,strength} end
        end
    end
    if #results==0 then return end
    net.Start('bz_schultz_hawk',true)
    net.WriteUInt(#results,4)
    for _,r in ipairs(results) do
        net.WriteUInt(r[1],8)
        net.WriteVector(r[2])
        net.WriteVector(r[3])
        net.WriteBool(r[4])
        net.WriteFloat(r[5])
    end
    net.Send(p)
end)
