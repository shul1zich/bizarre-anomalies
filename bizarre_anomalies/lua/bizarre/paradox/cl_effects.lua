include('bizarre/paradox/cl_fold.lua')
local P=BZ.Paradox
local id='BZ.Parallel.FX'
local fx={}
local up=Vector(0,0,35)
local spans={.65,P.C.fall,P.C.double.warning,P.C.invasion.fusion,.59,.32,.93,.8}
local lens,ink,light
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
        hook.Remove('RenderScreenspaceEffects',id)
        hook.Remove('PostDrawTranslucentRenderables',id)
        hook.Remove('SetupMove',id)
        hook.Remove('Think',id)
    end
end
function P.ClearFX(owner)
    if not owner then P.FreeFold() end
    for i=#fx,1,-1 do
        if not owner or fx[i].owner==owner then free(table.remove(fx,i)) end
    end
    unbind()
end
-- Distal bones wind inward first. Both meshes use the same moving centre,
-- with opposing handedness and different phases along each articulated chain.
local function bend(a,ent,side)
    if not IsValid(ent) or a.bones[ent] then return end
    local count=math.min(ent:GetBoneCount() or 0,144)
    if count==0 then return end
    local chain={}
    for i=0,count-1 do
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
                local theta=(v.z-a.center.z)*.064+side*(5.6*fold+c.phase*c.lead*4)
                local k=smooth((t*(1+c.lead)-.06)/.92)
                -- Wind opposite halves around the body-to-body axis.
                -- Phase varies continuously from ankles to shoulders.
                local r=side*(3+c.lead*18)*fold*(1-close)
                local drift=a.across*(math.cos(theta)*r)+a.rise*(math.sin(theta)*r)
                local bend=math.sin(k*math.pi)*side
                m:SetTranslation(LerpVector(k,v,a.center)+drift+a.axis*(bend*c.phase*c.lead*11))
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
        -- Keep the compressed bones until the authoritative merge packet
        -- (one scheduler step plus replication), never predict a death.
        local grace=a.fusion and .16 or 0
        local done=age>=a.span+grace or IsValid(a.owner) and not a.owner:Alive()
        if not a.e then
            local e=Entity(a.index)
            if IsValid(e) and e:GetClass()==P.class and e:GetNWInt('BZ.PP.Serial')==a.serial then a.e=e end
        end
        if not a.body and a.bodyIndex>0 then
            local b=Entity(a.bodyIndex)
            if IsValid(b) and (b:IsPlayer() or b:IsRagdoll()) then a.body=b end
        end
        if a.birth and IsValid(a.e) then
            local pos=a.e:GetPos()
            if a.pos:DistToSqr(pos)>64^2 then done=true else a.pos=pos end
        end
        if a.tied then
            local e=a.e
            if IsValid(e) and e:GetNWFloat('BZ.PP.Fuse',0)>0 then
                if not a.locked then a.start=e:GetNWFloat('BZ.PP.Fuse')-a.span; a.locked=true end
                a.pos=e:GetPos()
                if a.fusion and IsValid(a.body) then
                    local left,right=e:WorldSpaceCenter(),a.body:WorldSpaceCenter()
                    a.center=(left+right)*.5
                    if not a.axis then
                        -- Anchor the frame once. When the two hulls overlap,
                        -- normalising their separation each frame would flip it.
                        local delta=right-left
                        a.axis=delta:Length()>1 and delta:GetNormalized() or Vector(1,0,0)
                        local pole=math.abs(a.axis.z)>.94 and Vector(0,1,0) or Vector(0,0,1)
                        a.across=Vector(a.axis.y*pole.z-a.axis.z*pole.y,-a.axis.x*pole.z,a.axis.x*pole.y):GetNormalized()
                        a.rise=pole-a.axis*a.axis:Dot(pole)
                        a.rise=a.rise:GetNormalized()
                        a.width=math.Clamp(delta:Length()*.5,12,34)
                    end
                    bend(a,e,1); bend(a,a.body,-1)
                end
            elseif age>.18 or a.center then done=true end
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
    local dispersal=a.birth and (1-smooth(k)) or a.fusion and math.sin(math.pi*k) or smooth(k)
    local strength=math.sin(math.pi*k)
    local base=a.fusion and a.center and a.center-up or a.pos
    local dir=EyeAngles():Right()
    local collapse=a.fusion and smooth((k-.43)/.5) or 0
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
-- Two opposed folds thread the meshes together. Their projected widths
-- die out at each end. The afterimage is only a thinning crease in space.
local ivory=Color(175,106,244)
local function seam(origin,k,after)
    local axis=EyeAngles():Right()
    local rise=after and (1-k)^2 or smooth((k-.09)/.73)
    local aperture=after and (.06+.28*math.sin(math.pi*smooth(k*1.6)))*(1-k) or 1-smooth((k-.44)/.56)
    if rise<=0 then return end
    local width=after and 1.8 or 4.5
    local near=EyePos():DistToSqr(origin)<660^2
    local n=near and 18 or 9
    render.SetMaterial(light)
    for side=-1,1,2 do
        render.StartBeam(n+1)
        for i=0,n do
            local u=i/n
            local f=math.sin(u*math.pi)
            local curl=math.sin(5.3*u+side*.51+k*3.1)
            local offset=side*aperture*f*(13+5*curl)
            local v=origin+up*((u-.5)*(2.25*aperture+.09))+axis*(offset+(u-.5)*aperture*17)
            ivory.a=180*rise*f
            render.AddBeam(v,.12+width*f*rise,u,ivory)
        end
        render.EndBeam()
    end
    -- Anamorphic glint at the intersection. No world light or screen flash.
    ivory.a=206*rise
    render.DrawSprite(origin,(after and 78 or 43)*rise+5,4*rise+1,ivory)
    render.DrawSprite(origin,8*rise+1,18+84*aperture,ivory)
end
local function shade(a,k)
    if not a.center then return end
    local gain=smooth((k-.23)/.6)*(1-smooth((k-.91)/.09))
    if gain<=0 then return end
    local old=render.GetBlend()
    render.MaterialOverride(ink)
    local r,g,b=render.GetColorModulation()
    render.SetColorModulation(.11,.027,.21)
    render.SetBlend(.91*gain)
    for ent in pairs(a.bones) do
        if IsValid(ent) and (ent~=LocalPlayer() or ent:ShouldDrawLocalPlayer()) then ent:DrawModel() end
    end
    render.SetColorModulation(r,g,b)
    render.MaterialOverride(); render.SetBlend(old)
end
local function renderFX(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local t=CurTime()
    local updated=false
    for _,a in ipairs(fx) do
        if not a.warning and EyePos():DistToSqr(a.pos)<2400^2 then
            local k=math.Clamp((t-a.start)/a.span,0,a.fusion and .999 or 1)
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
                elseif a.merge then
                    P.Fold(origin,k,a.serial,true,light)
                    seam(origin,k,true)
                elseif a.fusion then
                    if k<.92 then split(a,k) end
                    shade(a,k)
                    P.Fold(origin,k,a.serial,false,light,a)
                    seam(origin,k,false)
                else
                    split(a,k)
                end
            end
        end
    end
end
function P.Effect(kind,owner,index,body,pos,model,serial)
    local span=spans[kind]
    if not span or EyePos():DistToSqr(pos)>2400^2 then return end
    -- Retire the matching birth or pull immediately, including when a
    -- reused entity index already belongs to a different generation.
    for i=#fx,1,-1 do
        local old=fx[i]
        if old.index==index and old.serial==serial and (old.tied or old.birth) then
            free(table.remove(fx,i))
        end
    end
    if #fx>=10 then
        local oldest=1
        for i,v in ipairs(fx) do if not v.fusion then oldest=i; break end end
        free(table.remove(fx,oldest))
    end
    lens=lens or Material('sprites/heatwave')
    ink=ink or Material('models/debug/debugwhite')
    if not light then
        local base=Material('sprites/light_glow02_add'):GetTexture('$basetexture')
        light=CreateMaterial('bz_parallel_seam','UnlitGeneric',{
            ['$basetexture']=base and base:GetName() or 'sprites/physbeam',['$additive']='1',
            ['$vertexalpha']='1',['$vertexcolor']='1',['$ignorez']='0',['$nocull']='1'
        })
    end
    local a={owner=owner,index=index,serial=serial,bodyIndex=body,pos=pos,span=span,model=model,
        start=CurTime(),bones={},birth=kind==events.birth,warning=kind==events.warning,
        fusion=kind==events.fusion,merge=kind==events.merge,fall=kind==events.fall}
    a.tied=a.warning or a.fusion
    a.tried=a.warning or a.fall or a.merge
    local cue=P.sounds[kind]
    local e=Entity(index)
    if cue then
        local path='bizarre_anomalies/paradox/'..cue..'.wav'
        if a.tied and IsValid(e) and e:GetClass()==P.class and e:GetNWInt('BZ.PP.Serial')==serial then
            a.patch=CreateSound(e,path)
        end
        if a.patch then a.patch:PlayEx(.76,100) else sound.Play(path,pos+up,78,100,.66) end
    end
    if #fx==0 then
        hook.Add('Think',id,finish)
        hook.Add('SetupMove',id,predict)
        hook.Add('RenderScreenspaceEffects',id,function() P.ScreenFold(fx) end)
        hook.Add('PostDrawTranslucentRenderables',id,renderFX)
    end
    fx[#fx+1]=a
end
