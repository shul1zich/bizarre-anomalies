-- Only the owner installs these hooks. Prefer fresh local weapon transforms.
local S=BZ.Schultz
local C=S.C
local beams,material
local nextPass,cursor,nextRequest,remoteCursor=0,0,0,0
local missing
local name='BZ.Schultz.Hawk'
local function eligible(p,q,w)
    return q~=p and IsValid(q) and q:Alive() and not q:IsDormant() and not S.Hidden(q)
        and IsValid(w) and not w:IsDormant() and w:GetOwner()==q and q:GetActiveWeapon()==w and w.GetTrace and S.Kind(w)=='gun'
end
-- A culled Z-City world model can retain the previous rendered pose.
local function stale(w)
    return (w.ishgwep or w.ishgweapon) and w.WorldModel_Transform and (not w.desiredPos or not w.desiredAng
        or (w.last_transform and SysTime()-w.last_transform>.22))
end
local function sample(p,c,t)
    local q,w=c.q,c.w
    local src,tr=S.HawkRay(q,w)
    if not src then return src end
    local b=beams[q]
    if not b or b.w~=w then b={w=w,born=t}; beams[q]=b end
    -- Never interpolate a long segment through a newly encountered obstruction.
    local smooth=b.src and b.src:DistToSqr(src)<24^2 and b.dst:DistToSqr(tr.HitPos)<96^2
        and b.hit==tr.Entity and b.surface==tr.Hit and (not tr.Hit or
        (b.normal:Dot(tr.HitNormal)>.995 and math.abs((b.dst-tr.HitPos):Dot(tr.HitNormal))<1))
    b.prev=smooth and b.src or src
    b.last=smooth and b.dst or tr.HitPos
    b.src,b.dst,b.hit,b.normal,b.surface=src,tr.HitPos,tr.Entity,tr.HitNormal,tr.Hit
    b.danger=tr.Entity==p or tr.Entity==BZ.Body(p)
    b.strength=math.Clamp(1-math.sqrt(c.d)/C.eyeRange,0,1)^.6
    b.at=t
    return true
end
-- A dormant entity's last position and active weapon can both be stale.
-- Request slots only, never a client-supplied direction or trace.
local function request(ids,t)
    if #ids==0 or t<nextRequest then return end
    nextRequest=t+C.eyeSync
    local n=math.min(#ids,C.eyeBatch)
    net.Start('bz_schultz_hawk',true)
    net.WriteUInt(n,4)
    for _=1,n do
        remoteCursor=remoteCursor%#ids+1
        net.WriteUInt(ids[remoteCursor],8)
    end
    net.SendToServer()
end
net.Receive('bz_schultz_hawk',function()
    if not beams then return end
    local t=CurTime()
    for _=1,net.ReadUInt(4) do
        local id=net.ReadUInt(8)
        local src,dst=net.ReadVector(),net.ReadVector()
        local danger,strength=net.ReadBool(),net.ReadFloat()
        if missing[id] then
            local old=beams[id]
            -- Never interpolate a clipped endpoint back behind cover.
            beams[id]={src=src,prev=src,dst=dst,last=dst,danger=danger,
                strength=strength,born=old and old.born or t,at=t}
        end
    end
end)
local function current(p,q,b)
    if type(q)=='number' then return missing[q] end
    return eligible(p,q,b.w) and not missing[q:EntIndex()]
end
local function update()
    local t=CurTime()
    if t<nextPass then return end
    nextPass=t+C.eyeInterval
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then S.Hawk(false); return end
    local eye=p:EyePos()
    local list,ids,all={},{},player.GetAll()
    local function need(id)
        ids[#ids+1]=id
        missing[id]=true
    end
    missing={}
    for _,q in ipairs(all) do
        if q~=p then
            if q:IsDormant() then
                need(q:EntIndex())
            elseif q:Alive() and not S.Hidden(q) then
                local d=eye:DistToSqr(q:GetPos())
                if d<C.eyeRange^2 then
                    local w=q:GetActiveWeapon()
                    if not IsValid(w) or w:IsDormant() then
                        need(q:EntIndex())
                    elseif eligible(p,q,w) then
                        if stale(w) then need(q:EntIndex())
                        else list[#list+1]={q=q,w=w,d=d} end
                    end
                end
            end
        end
    end
    -- A slot outside PVS since joining may not have a client entity yet.
    if player.GetCount()>#all then
        for id=1,game.MaxPlayers() do
            if not IsValid(Entity(id)) then need(id) end
        end
    end
    for i=1,math.min(#list,C.eyeBudget) do
        cursor=cursor%#list+1
        local c=list[cursor]
        local ok=sample(p,c,t)
        if not ok then beams[c.q]=nil end
        if ok==nil then need(c.q:EntIndex()) end
    end
    request(ids,t)
    for q,b in pairs(beams) do
        if not current(p,q,b) or t-b.at>.22 then beams[q]=nil end
    end
end
local function drawBeams(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local p,t=LocalPlayer(),CurTime()
    if not IsValid(p) or not p:Alive() or GetViewEntity()~=p then return end
    for q,b in pairs(beams) do
        local age=t-b.at
        if age<.22 and current(p,q,b) then
            local f=math.Clamp(age/C.eyeInterval,0,1)
            local src=LerpVector(f,b.prev,b.src)
            local dst=LerpVector(f,b.last,b.dst)
            local alpha=b.strength*math.Clamp((t-b.born)/.12,0,1)*math.Clamp((.22-age)/.1,0,1)
            local g,blue=b.danger and 96 or 186,b.danger and 68 or 94
            render.SetMaterial(material)
            render.DrawBeam(src,dst,1.55,0,1,Color(232,g,blue,28*alpha))
            render.DrawBeam(src,dst,.39,0,1,Color(255,g,blue,(b.danger and 182 or 132)*alpha))
        end
    end
end
function S.Hawk(enable)
    if not enable then
        hook.Remove('Think',name)
        hook.Remove('PostDrawTranslucentRenderables',name)
        beams,missing=nil,nil
    elseif not beams then
        material=material or CreateMaterial('bz_schultz_hawk_132','UnlitGeneric',{
            ['$basetexture']='sprites/laserbeam',['$vertexalpha']='1',['$vertexcolor']='1',
            ['$additive']='1',['$ignorez']='0',['$translucent']='1'
        })
        beams,missing={},{}
        nextPass,cursor,nextRequest,remoteCursor=0,0,0,0
        hook.Add('Think',name,update)
        hook.Add('PostDrawTranslucentRenderables',name,drawBeams)
    end
end
