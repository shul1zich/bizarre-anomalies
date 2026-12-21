local P=BZ.Paradox
local id='BZ.Parallel.FX'
local fx={}
local up=Vector(0,0,35)
local spans={.65,P.C.fall,P.C.double.warning,P.C.invasion.fusion,.59,.32,.38}
local lens,ink
local events=P.events
local function smooth(v)
    v=math.Clamp(v,0,1)
    return v*v*(3-2*v)
end
local function free(a)
    for ent,key in pairs(a.bones) do
        if IsValid(ent) then
            ent:RemoveCallback('BuildBonePositions',key)
            ent:InvalidateBoneCache()
        end
    end
    if a.patch then a.patch:Stop() end
    if IsValid(a.ghost) then a.ghost:Remove() end
end
local function unbind()
    if #fx==0 then
        hook.Remove('PostDrawTranslucentRenderables',id)
        hook.Remove('SetupMove',id)
        hook.Remove('Think',id)
    end
end
function P.ClearFX(owner)
    for i=#fx,1,-1 do
        if not owner or fx[i].owner==owner then free(table.remove(fx,i)) end
    end
    unbind()
end
-- Distal bones wind inward first. Both meshes use the same moving centre,
-- with opposing handedness and different phases along each articulated chain.
local function bend(a,ent,side)
    if not IsValid(ent) or a.bones[ent] then return end
    local chain={}
    for i=0,math.min(ent:GetBoneCount(),144)-1 do
        local name=ent:GetBoneName(i) or ''
        local distal=name:find('Hand') or name:find('Finger') or name:find('Foot') or name:find('Toe')
        local joint=name:find('Arm') or name:find('Calf') or name:find('Thigh')
        chain[i]={lead=distal and .32 or joint and .17 or 0,phase=name:find('_L_') and 1 or -1}
    end
    a.bones[ent]=ent:AddCallback('BuildBonePositions',function(b,n)
        if not a.center then return end
        local t=math.Clamp((CurTime()-a.start)/a.span,0,1)
        local fold=smooth((t-.05)/.7)
        local close=smooth((t-.61)/.39)
        for i=0,math.min(n or b:GetBoneCount(),144)-1 do
            local c=chain[i]
            local m=c and b:GetBoneMatrix(i)
            if m then
                local v=m:GetTranslation()
                local theta=(v.z-a.center.z)*.083+side*(4.9*t+c.phase*c.lead*4)
                local k=smooth(t*(1+c.lead))
                local r=side*(4+c.lead*19)*fold*(1-close)
                local drift=Vector(math.cos(theta)*r,math.sin(theta)*r,math.sin(theta*2)*r*.58)
                m:SetTranslation(LerpVector(k,v,a.center)+drift)
                local size=1-.96*close
                m:Scale(Vector(size,size*(1-k*c.lead),size))
                b:SetBoneMatrix(i,m)
            end
        end
    end)
end
local function snapshot(a,model)
    local data=a.model
    local src=IsValid(model) and model
    local path=data and data.path or src and src:GetModel()
    if not path or not util.IsValidModel(path) then return end
    local e=ClientsideModel(path,RENDERGROUP_TRANSLUCENT)
    if not IsValid(e) then return end
    a.ghost=e; e:SetNoDraw(true)
    if src and path==src:GetModel() then
        for _,v in ipairs(src:GetBodyGroups()) do e:SetBodygroup(v.id,src:GetBodygroup(v.id)) end
        for i=0,#src:GetMaterials()-1 do e:SetSubMaterial(i,src:GetSubMaterial(i)) end
        e:SetMaterial(src:GetMaterial())
    end
    e:SetSkin(data and data.skin or src:GetSkin())
    e:SetAngles(Angle(0,data and data.yaw or src:GetAngles().y,0))
    e:ResetSequence(data and data.seq or src:GetSequence())
    e:SetCycle(data and data.cycle or src:GetCycle()); e:SetPlaybackRate(0)
end
local function predict(p,mv)
    if p~=LocalPlayer() or BZ.Body(p)~=p then return end
    for _,a in ipairs(fx) do
        if a.fusion and a.body==p and IsValid(a.e) and CurTime()<a.start+a.span then
            P.PullMove(mv,a.e:GetPos())
            return
        end
    end
end
local function finish()
    local t=CurTime()
    for i=#fx,1,-1 do
        local a=fx[i]
        local age=t-a.start
        local done=age>=a.span or IsValid(a.owner) and not a.owner:Alive()
        if not a.e then
            local e=Entity(a.index)
            if IsValid(e) and e:GetClass()==P.class then a.e=e end
        end
        if not a.body then
            local b=Entity(a.bodyIndex)
            if IsValid(b) then a.body=b end
        end
        if a.tied then
            local e=a.e
            if IsValid(e) and e:GetNWFloat('BZ.PP.Fuse',0)>0 then
                a.start=e:GetNWFloat('BZ.PP.Fuse')-a.span
                a.pos=e:GetPos()
                if a.fusion and IsValid(a.body) then
                    a.center=(e:WorldSpaceCenter()+a.body:WorldSpaceCenter())*.5
                    bend(a,e,1); bend(a,a.body,-1)
                end
            elseif age>.1 then done=true end
        end
        if done then free(table.remove(fx,i))
        elseif not a.tried and (IsValid(a.e) or age>.09 or a.model) then
            a.tried=true; snapshot(a,IsValid(a.e) and a.e or a.body)
        end
    end
    unbind()
end
-- Oblique slices of the actual skinned model. Each sliver displaces along
-- its own tangent. Depth testing remains on, including through doorways.
local normal=Vector(.31,-.21,.927):GetNormalized()
local function split(a,k)
    local e=a.ghost
    if not IsValid(e) then return end
    local dispersal=a.birth and 1-k or a.fusion and math.sin(math.pi*k) or k
    local strength=math.sin(math.pi*k)
    local base=a.fusion and a.center and a.center-up or a.pos
    local dir=EyeAngles():Right()
    local collapse=a.merge and (.74+.26*smooth(k)) or a.fusion and smooth((k-.55)/.45) or 0
    if collapse>0 then e:SetModelScale(math.max(.05,1-collapse),0) end
    local clipping=render.EnableClipping(true)
    local count=EyePos():DistToSqr(base)<520^2 and 8 or 4
    local width=90/count*(1-collapse)
    local blend=render.GetBlend()
    local red,green,blue=render.GetColorModulation()
    for i=1,count do
        local side=i%2==0 and 1 or -1
        local wave=math.sin(i*17+2*k)
        local origin=base+up*collapse+dir*((side*11+wave*8)*dispersal*(1-collapse))
        local low=normal:Dot(origin)-7+(i-1)*width
        render.PushCustomClipPlane(normal,low)
        render.PushCustomClipPlane(-normal,-low-width*(1-.28*dispersal))
        e:SetPos(origin); e:SetupBones()
        render.SetBlend(strength*(a.fusion and .39 or .69))
        render.SetColorModulation(side==1 and 1 or .59,.49,side==1 and .71 or 1)
        if i%3==0 then render.MaterialOverride(ink) end
        e:DrawModel()
        if i%3==0 then render.MaterialOverride() end
        render.PopCustomClipPlane(); render.PopCustomClipPlane()
    end
    render.SetColorModulation(red,green,blue); render.SetBlend(blend)
    render.EnableClipping(clipping)
end
local function renderFX(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local t=CurTime()
    local updated=false
    for _,a in ipairs(fx) do
        if not a.warning and EyePos():DistToSqr(a.pos)<2400^2 then
            local k=math.Clamp((t-a.start)/a.span,0,1)
            if a.fall then k=smooth((k-.38)/.62) end
            local origin=a.fall and IsValid(a.body) and a.body:WorldSpaceCenter() or a.center or a.pos+up
            if k>0 and k<1 and (origin-EyePos()):Dot(EyeAngles():Forward())>-85 then
                if not updated then render.UpdateRefractTexture(); updated=true end
                local w=math.sin(math.pi*k)
                render.SetMaterial(lens)
                render.DrawSprite(origin,43*w,95*w,Color(255,255,255,180*w))
                if a.fall and IsValid(a.body) and a.body:IsRagdoll() and a.body:GetNWFloat('BZ.PP.Fall',0)>0 then
                    local rag=a.body
                    local at=normal:Dot(origin)-39+78*k
                    local old=render.EnableClipping(true)
                    render.PushCustomClipPlane(normal,at)
                    render.PushCustomClipPlane(-normal,-at-4)
                    local blend=render.GetBlend()
                    render.SetBlend(w*.72); render.MaterialOverride(ink)
                    rag:DrawModel()
                    render.MaterialOverride(); render.SetBlend(blend)
                    render.PopCustomClipPlane(); render.PopCustomClipPlane(); render.EnableClipping(old)
                else split(a,k) end
            end
        end
    end
end
function P.Effect(kind,owner,index,body,pos,model)
    local span=spans[kind]
    if not span or EyePos():DistToSqr(pos)>2400^2 then return end
    if #fx>=10 then free(table.remove(fx,1)) end
    lens=lens or Material('sprites/heatwave')
    ink=ink or Material('models/debug/debugwhite')
    local a={owner=owner,index=index,bodyIndex=body,pos=pos,span=span,model=model,
        start=CurTime(),bones={},birth=kind==events.birth,warning=kind==events.warning,
        fusion=kind==events.fusion,merge=kind==events.merge,fall=kind==events.fall}
    a.tied=a.warning or a.fusion
    a.tried=a.warning or a.fall
    local cue=P.sounds[kind]
    local e=Entity(index)
    if cue then
        local path='bizarre_anomalies/paradox/'..cue..'.wav'
        if a.tied and IsValid(e) and e:GetClass()==P.class then a.patch=CreateSound(e,path) end
        if a.patch then a.patch:PlayEx(.76,100) else sound.Play(path,pos+up,78,100,.66) end
    end
    if #fx==0 then
        hook.Add('Think',id,finish)
        hook.Add('SetupMove',id,predict)
        hook.Add('PostDrawTranslucentRenderables',id,renderFX)
    end
    fx[#fx+1]=a
end
