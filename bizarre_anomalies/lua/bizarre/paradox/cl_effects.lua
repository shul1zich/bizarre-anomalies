include('bizarre/paradox/cl_fold.lua')
include('bizarre/paradox/cl_reconstruct.lua')
local P=BZ.Paradox
local id='BZ.Parallel.FX'
local fx={}
local up=Vector(0,0,35)
local spans={1.22,P.C.fall,P.C.double.warning,P.C.invasion.fusion,.74,.32,.93,1.8}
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
    if a.fusion then
        local pending=false
        for _,v in ipairs(fx) do if v.fusion then pending=true; break end end
        if not pending then hook.Remove('SetupMove',id) end
    end
    if a.patch then a.patch:Stop() end
    P.DropImage(a)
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
        local fold=smooth((t-.05)/.70)
        local close=smooth((t-.64)/.35)
        for i=0,math.min(n or b:GetBoneCount(),144)-1 do
            local c=chain[i]
            local m=c and b:GetBoneMatrix(i)
            if m then
                local v=m:GetTranslation()
                local theta=(v.z-a.center.z)*.064+side*(5.6*fold+c.phase*c.lead*4)
                local k=smooth((t*(1+c.lead)-.035)/.90)
                -- Wind opposite halves around the body-to-body axis.
                -- Phase varies continuously from ankles to shoulders.
                local r=side*(6+c.lead*21)*fold*(1-close)
                local drift=a.across*(math.cos(theta)*r)+a.rise*(math.sin(theta)*r)
                local bend=math.sin(k*math.pi)*side
                m:SetTranslation(LerpVector(k,v,a.center)+drift+a.axis*(bend*c.phase*c.lead*11))
                local size=1-.994*close
                local shear=math.sin(theta)*fold*(1-close)
                m:Scale(Vector(size*(1+shear*.21),size*(1-k*c.lead),size*(1-shear*.24)))
                b:SetBoneMatrix(i,m)
            end
        end
    end)
    ent:InvalidateBoneCache()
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
        if a.birth then
            if a.e and not IsValid(a.e) then done=true
            elseif IsValid(a.e) then
                local pos=a.e:GetPos()
                if a.pos:DistToSqr(pos)>64^2 or IsValid(a.e:GetNWEntity('BZ.PP.Dive'))
                    or EF_NOINTERP and a.e:IsEffectActive(EF_NOINTERP) then
                    done=true
                else a.pos=pos end
            end
            if age>=P.lockTime and a.ghost then P.DropImage(a) end
        elseif a.fall and IsValid(a.body) and a.body:IsRagdoll() and a.body:GetNWFloat('BZ.PP.Fall',0)>0 then
            a.center=a.body:WorldSpaceCenter()
            if age>=.45 then P.Unweave(a,a.body) end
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
        elseif not a.tried and (IsValid(a.e) or IsValid(a.body) and age>.09 or a.model) then
            a.tried=true
            if not a.birth or age<P.lockTime then P.Image(a,IsValid(a.e) and a.e or a.body) end
        end
        if not done and a.birth and IsValid(a.ghost) and IsValid(a.e) then
            a.e.ppBirth=a
            if not a.prepared and a.e:GetNWBool('BZ.PP.Immortal') then
                a.prepared=true
                if EyePos():DistToSqr(a.pos)<720^2 then P.PrepareFold() end
            end
        end
    end
    unbind()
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
    -- The two reflection bands cross at the .325s accent in fusion.wav.
    -- Clip to each actual animated body, including articulated ragdolls.
    local clip=render.EnableClipping(true)
    local normal=a.rise*.8+a.across*.6
    local middle=normal:Dot(a.center)
    local reach=(1-smooth((k-.6)/.34))
    local offset=(.465-k)*82*reach
    for ent in pairs(a.bones) do
        if IsValid(ent) and (ent~=LocalPlayer() or ent:ShouldDrawLocalPlayer()) then
            render.SetColorModulation(.09,.025,.16); render.SetBlend(.83*gain*old)
            ent:DrawModel()
            if reach>.05 and EyePos():DistToSqr(a.center)<620^2 then
                local h=middle+(ent==a.e and offset or -offset)
                render.PushCustomClipPlane(normal,h-1.4*reach)
                render.PushCustomClipPlane(-normal,-h-1.4*reach)
                render.SetColorModulation(ent==a.e and .71 or .36,.38,.95)
                render.SetBlend(.66*gain*old)
                ent:DrawModel()
                render.PopCustomClipPlane(); render.PopCustomClipPlane()
            end
        end
    end
    render.EnableClipping(clip)
    render.SetColorModulation(r,g,b)
    render.MaterialOverride(); render.SetBlend(old)
end
local function renderFX(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local t=CurTime()
    local updated=false
    for _,a in ipairs(fx) do
        if not a.warning and EyePos():DistToSqr(a.pos)<2400^2 then
            local age=t-a.start
            local k=math.Clamp(age/a.span,0,a.fusion and .999 or 1)
            local origin=a.center or a.pos+up
            if k<1 and (origin-EyePos()):Dot(EyeAngles():Forward())>-85 then
                if not updated then render.UpdateRefractTexture(); updated=true end
                local w=math.sin(math.pi*k)
                if a.merge then w=(1-k)^3
                elseif a.fusion then w=smooth(k/.64)*(1-smooth((k-.83)/.17))
                elseif a.fall then w=w*smooth((age-.45)/.6) end
                render.SetMaterial(lens)
                render.DrawSprite(origin,43*w,95*w,Color(255,255,255,170*w))
                if a.merge then
                    -- collapse.wav: vacuum snap at +25ms, then a low tail.
                    local pulse=smooth(1-math.abs(age-.025)/.088)
                    if pulse>0 then
                        render.SetMaterial(light)
                        local white=Color(255,250,246,250*pulse)
                        render.DrawSprite(origin,52*pulse,52*pulse,white)
                        render.DrawSprite(origin,121*pulse,5*pulse,white)
                    end
                    seam(origin,k,true)
                elseif a.fusion then
                    shade(a,k)
                    P.Fold(origin,k,a.serial,light,a)
                    seam(origin,k,false)
                elseif not a.fall then
                    P.Reconstruct(a,age,ink)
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
    a.dismiss=kind==events.dismiss
    a.tried=a.warning or a.fall or a.merge or a.fusion
    local cue=P.sounds[kind]
    local e=Entity(index)
    if IsValid(e) and e:GetClass()==P.class and e:GetNWInt('BZ.PP.Serial')==serial then
        a.e=e
        if a.birth then
            P.Image(a,e)
            a.tried=true
            if a.ghost then e.ppBirth=a end
        end
    end
    if cue then
        local path='bizarre_anomalies/paradox/'..cue..'.wav'
        if (a.tied or a.birth) and a.e then
            a.patch=CreateSound(e,path)
        end
        if a.patch then a.patch:PlayEx(.76,100) else sound.Play(path,pos+up,78,100,.66) end
    end
    if a.fusion then hook.Add('SetupMove',id,predict) end
    if #fx==0 then
        hook.Add('Think',id,finish)
        hook.Add('RenderScreenspaceEffects',id,function() P.ScreenFold(fx) end)
        hook.Add('PostDrawTranslucentRenderables',id,renderFX)
    end
    fx[#fx+1]=a
end
