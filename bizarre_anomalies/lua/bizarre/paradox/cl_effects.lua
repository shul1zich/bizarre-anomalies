include('bizarre/paradox/cl_fold.lua')
include('bizarre/paradox/cl_reconstruct.lua')
include('bizarre/paradox/cl_collision.lua')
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
    P.FreeReflections(a)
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
local function predict(p,mv)
    if p~=LocalPlayer() or BZ.Body(p)~=p then return end
    for _,a in ipairs(fx) do
        if a.fusion and a.body==p and IsValid(a.e) and CurTime()<(a.deadline or a.start+a.span) then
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
        local grace=a.fusion and .16 or a.fracture and .28 or 0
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
                    or EF_NOINTERP and a.e:IsEffectActive(EF_NOINTERP) and not P.Assembling(a.e,t) then
                    done=true
                else a.pos=pos end
            end
            if age>=P.lockTime and a.ghost then P.DropImage(a) end
        elseif a.fall and IsValid(a.body) and a.body:IsRagdoll() and a.body:GetNWFloat('BZ.PP.Fall',0)>0 then
            a.center=a.body:WorldSpaceCenter()
            if age>=.45 then P.Unweave(a,a.body) end
        end
        if a.fracture then
            if IsValid(a.e) and IsValid(a.body) then
                P.Anchor(a)
                a.pos=a.center-up
                if a.width>=130 then done=true end
            elseif age>.14 then done=true end
        elseif a.tied then
            local e=a.e
            local finishTime=IsValid(e) and e:GetNWFloat('BZ.PP.Fuse',0) or 0
            -- An event can arrive a snapshot before its NWFloat. Start
            -- from the packet and use the replicated latch to detect abort.
            if finishTime>0 or a.deadline and not a.locked and IsValid(e) and t<a.deadline then
                if finishTime>0 then a.locked=true end
                if a.fusion and IsValid(a.body) then
                    P.Anchor(a)
                    a.pos=a.center-up
                end
            elseif age>.18 or a.center then done=true end
        end
        if done then free(table.remove(fx,i))
        elseif not a.tried and t>=(a.retryImage or 0) and (IsValid(a.e) or IsValid(a.body) and age>.09 or a.model) then
            if not a.birth or age<P.lockTime then P.Image(a,IsValid(a.e) and a.e or a.body) end
            -- A new entity can be networked one snapshot before its model.
            a.tried=not a.birth or age>=P.lockTime or IsValid(a.ghost)
            if not a.tried then a.retryImage=t+.05 end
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
    if not a.center or a.first then return end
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
            local plane=a
            local gain=1
            if a.fusion or a.fracture then k,gain=P.Phase(a,age) end
            if a.fusion or a.fracture or a.merge then
                origin,plane=P.ViewPlane(a,origin,k)
            end
            if k<1 and (origin-EyePos()):Dot(EyeAngles():Forward())>-85 then
                if not updated then render.UpdateRefractTexture(); updated=true end
                local w=math.sin(math.pi*k)
                if a.merge then w=(1-k)^3
                elseif a.fracture then w=.58*gain
                elseif a.fusion then w=(.58+.42*smooth(k/.64))*(1-smooth((k-.83)/.17))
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
                elseif a.fusion or a.fracture then
                    if a.fusion then
                        shade(a,k)
                        P.Reflections(a,origin,plane,k,ink)
                        seam(origin,k,false)
                    end
                    P.Fold(origin,k,a.serial,light,plane,gain)
                elseif not a.fall then
                    P.Reconstruct(a,age,ink)
                end
            end
        end
    end
end
function P.Effect(kind,owner,index,body,pos,model,serial,subject,deadline,born)
    if born and CurTime()-born>=P.lockTime then return end
    local arrival=kind==events.arrival
    if arrival then kind=events.birth end
    local fracture=kind==events.fracture
    local span=fracture and P.C.invasion.approach or spans[kind]
    local primed=false
    if not span or EyePos():DistToSqr(pos)>2400^2 then return end
    -- Retire the matching birth or pull immediately, including when a
    -- reused entity index already belongs to a different generation.
    for i=#fx,1,-1 do
        local old=fx[i]
        if old.index==index and old.serial==serial and old.owner==owner and (old.tied or old.birth or old.fracture) then
            if old.fracture then primed=true end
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
        first=subject and IsValid(LocalPlayer()) and subject==LocalPlayer():EntIndex(),rigs={},fracture=fracture,primed=primed,deadline=deadline,
        start=born and math.min(born,CurTime()) or CurTime(),bones={},birth=kind==events.birth,warning=kind==events.warning,
        fusion=kind==events.fusion,merge=kind==events.merge,fall=kind==events.fall}
    if a.fusion and deadline then
        a.start=a.start-math.Clamp(a.start+a.span-deadline,0,.09)
    end
    a.tied=a.warning or a.fusion
    a.dismiss=kind==events.dismiss
    a.tried=a.warning or a.fall or a.merge or a.fusion or a.fracture
    local cue=P.sounds[kind]
    local e=Entity(index)
    if IsValid(e) and e:GetClass()==P.class and e:GetNWInt('BZ.PP.Serial')==serial then
        a.e=e
        if a.birth then
            P.Image(a,e)
            a.tried=IsValid(a.ghost)
            if a.tried then e.ppBirth=a end
        end
    end
    if cue then
        local path='bizarre_anomalies/paradox/'..cue..'.wav'
        -- The birth packet often beats the NextBot into the PAS. Give
        -- the stationary hunter a positional cue even without an entity.
        if not arrival and (a.tied or a.birth or a.fracture) and a.e then
            a.patch=CreateSound(e,path)
        end
        if a.patch then a.patch:PlayEx(a.fusion and .94 or .76,100)
        elseif a.merge then sound.Play(path,pos+up,87,100,.94)
        elseif arrival then sound.Play(path,pos+up,90,100,.93)
        else sound.Play(path,pos+up,78,100,.66) end
    end
    if a.fusion then hook.Add('SetupMove',id,predict) end
    if #fx==0 then
        hook.Add('Think',id,finish)
        hook.Add('RenderScreenspaceEffects',id,function() P.ScreenFold(fx) end)
        hook.Add('PostDrawTranslucentRenderables',id,renderFX)
    end
    fx[#fx+1]=a
end
