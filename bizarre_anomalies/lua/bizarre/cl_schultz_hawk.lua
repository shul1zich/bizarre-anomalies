-- Only the owner installs these hooks. No remote aim snapshots or target list.
local S=BZ.Schultz
local C=S.C
local beams,material
local nextPass,cursor=0,0
local name='BZ.Schultz.Hawk'
local function eligible(p,q,w)
    return q~=p and IsValid(q) and q:Alive() and not q:IsDormant() and not S.Hidden(q)
        and IsValid(w) and w:GetOwner()==q and q:GetActiveWeapon()==w and w.GetTrace and S.Kind(w)=='gun'
end
local function clear(src,dst,filter)
    local tr=util.TraceLine({start=src,endpos=dst,filter=filter,mask=MASK_SHOT})
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end
local function sample(p,c,eye,t)
    local q,w=c.q,c.w
    local body=BZ.Body(q)
    local filter={p,q,w,body}
    -- Do not infer visibility from a protruding muzzle alone.
    if not clear(eye,body:WorldSpaceCenter(),filter) and
        not clear(eye,body==q and q:EyePos() or body:GetPos(),filter) then return end
    -- The NoTrace branch returns TWO values. It includes the client world
    -- model transform, fake-model correction and the native muzzle offsets.
    local ok,src,ang=pcall(w.GetTrace,w,true,nil,nil,true)
    if not ok or not isvector(src) or not isangle(ang) or src:DistToSqr(body:WorldSpaceCenter())>160^2 then return end
    local gun=w.GetWeaponEntity and w:GetWeaponEntity()
    if IsValid(gun) then filter[#filter+1]=gun end
    if not clear(eye,src,filter) then return end
    filter[1]=w -- the local player must stop the beam too
    local tr=util.TraceLine({start=src,endpos=src+ang:Forward()*C.eyeLength,filter=filter,mask=MASK_SHOT})
    if tr.StartSolid or tr.AllSolid or tr.HitPos:DistToSqr(src)<1 then return end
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
local function update()
    local t=CurTime()
    if t<nextPass then return end
    nextPass=t+C.eyeInterval
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then S.Hawk(false); return end
    local eye=p:EyePos()
    local list={}
    for _,q in ipairs(player.GetAll()) do
        local d=eye:DistToSqr(q:GetPos())
        if q~=p and d<C.eyeRange^2 then
            local w=q:GetActiveWeapon()
            if eligible(p,q,w) then list[#list+1]={q=q,w=w,d=d} end
        end
    end
    for i=1,math.min(#list,C.eyeBudget) do
        cursor=cursor%#list+1
        local c=list[cursor]
        if not sample(p,c,eye,t) then beams[c.q]=nil end
    end
    for q,b in pairs(beams) do
        if not eligible(p,q,b.w) or t-b.at>.22 then beams[q]=nil end
    end
end
local function drawBeams(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local p,t=LocalPlayer(),CurTime()
    if not IsValid(p) or not p:Alive() or GetViewEntity()~=p then return end
    for q,b in pairs(beams) do
        local age=t-b.at
        if age<.22 and eligible(p,q,b.w) then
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
        beams=nil
    elseif not beams then
        material=material or CreateMaterial('bz_schultz_hawk_132','UnlitGeneric',{
            ['$basetexture']='sprites/laserbeam',['$vertexalpha']='1',['$vertexcolor']='1',
            ['$additive']='1',['$ignorez']='0',['$translucent']='1'
        })
        beams={}; nextPass=0; cursor=0
        hook.Add('Think',name,update)
        hook.Add('PostDrawTranslucentRenderables',name,drawBeams)
    end
end
