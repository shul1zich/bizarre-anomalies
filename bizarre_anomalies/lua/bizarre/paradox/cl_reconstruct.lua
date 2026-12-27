local P=BZ.Paradox
-- Seconds into rift.wav (JJBA 1). The attack, displaced registers and
-- closing transient are not uniformly spaced. Leave .40s of release.
local strikes={.275,.405,.500,.575,.675,.805}
local frame,budget
local z=Vector(0,0,1)
local function ease(t)
    t=math.Clamp(t,0,1)
    return t*t*(3-2*t)
end
local function drop(a)
    if IsValid(a.ghost) then a.ghost:Remove() end
    if IsValid(a.e) and a.e.ppBirth==a then a.e.ppBirth=nil end
    a.ghost=nil
end
P.DropImage=drop

-- A private skin, never a second networked actor. An outgoing actor may
-- already have left the PVS, in which case the packet carries its last pose.
function P.Image(a,src)
    local data=a.model
    src=IsValid(src) and src
    local path=data and data.path or src and src:GetModel()
    if not path or not util.IsValidModel(path) then return end
    local e=ClientsideModel(path,RENDERGROUP_TRANSLUCENT)
    if not IsValid(e) then return end
    a.ghost=e; e:SetNoDraw(true)
    if src and path==src:GetModel() then
        for _,v in ipairs(src:GetBodyGroups()) do e:SetBodygroup(v.id,src:GetBodygroup(v.id)) end
        for i=0,#src:GetMaterials()-1 do e:SetSubMaterial(i,src:GetSubMaterial(i)) end
        e:SetMaterial(src:GetMaterial())
        local color=src:IsPlayer() and src:GetPlayerColor() or src:GetNWVector('PlayerColor',Vector(1,1,1))
        e.GetPlayerColor=function() return color end
        a.scale=src:GetModelScale()
    end
    a.scale=a.scale or 1
    e:SetSkin(data and data.skin or src:GetSkin())
    e:SetAngles(Angle(0,data and data.yaw or src:GetAngles().y,0))
    e:ResetSequence(data and data.seq or src:GetSequence())
    e:SetCycle(data and data.cycle or src:GetCycle()); e:SetPlaybackRate(0)
end

function P.Reconstruct(a,age,ink)
    local e=a.ghost
    if not IsValid(e) then return end
    -- Reverse the register order at the three breaks in dissolve.wav.
    local t=age
    if a.dismiss then
        t=P.lockTime*(1-.22*ease((age-.04)/.61)-.33*ease((age-.65)/.30)-.30*ease((age-.95)/.23)-.15*ease((age-1.18)/.33))
    elseif not a.birth then
        t=P.lockTime*(1-ease(age/a.span))
    end
    if t<0 or a.birth and t>=P.lockTime then return end
    if frame~=FrameNumber() then budget=38; frame=FrameNumber() end
    local near=EyePos():DistToSqr(a.pos)<560^2
    local n=math.min(budget,near and 10 or 5)
    local src=a.e
    if a.birth and IsValid(src) then
        e:SetAngles(src:GetAngles())
        if src:GetSequence()~=e:GetSequence() then e:ResetSequence(src:GetSequence()) end
        e:SetCycle(src:GetCycle())
        for i=0,math.min(15,src:GetNumPoseParameters()-1) do
            local name=src:GetPoseParameterName(i)
            local lo,hi=src:GetPoseParameterRange(i)
            e:SetPoseParameter(name,lo+(hi-lo)*src:GetPoseParameter(name))
        end
    end
    local beat=0
    for _,s in ipairs(strikes) do beat=math.max(beat,ease(1-math.abs(t-s)/.047)) end
    local show=a.birth and .62+.38*ease(t/.26) or ease((t-.05)/.21)
    local lock=ease((t-.748)/.072)
    local slip=(1-.73*ease((t-.25)/.51))*(1-lock)
    local scale=a.scale*(.86+.14*ease((t-.18)/.58))
    local base=a.pos+z*(36*(a.scale-scale))
    if a.size~=scale then e:SetModelScale(scale,0); a.size=scale end
    local side=EyeAngles():Right()*scale
    local depth=EyeAngles():Forward()*scale
    local blend=render.GetBlend()
    local r,g,b=render.GetColorModulation()
    local function draw(pos,alpha,red,green,blue,flat)
        e:SetPos(pos); e:InvalidateBoneCache(); e:SetupBones()
        render.SetColorModulation(red,green,blue); render.SetBlend(alpha*blend)
        if flat then render.MaterialOverride(ink) end
        e:DrawModel()
        if flat then render.MaterialOverride() end
    end
    if n<3 then
        if t>.68 then draw(base,show,.8,.76,1,false) end
    else
        budget=budget-n
        local echo=ease((t-.22)/.23)*show*slip*(.42+.26*beat)
        if near and echo>.05 and budget>=2 then
            budget=budget-2
            draw(base-side*(6*slip+2*beat),echo,.24,.16,.41,true)
            draw(base+side*(4*slip+beat),echo*.68,.36,.54,.60,true)
        end
        local clip=render.EnableClipping(true)
        local bottom=base.z-8*scale
        for i=1,n do
            local seed=i*17.81+a.serial*2.73
            local delay=.5+.5*math.sin(seed)
            local finish=ease((t-.22-delay*.31)/.26)
            local cut=i==n and 1 or (i+.27*math.sin(seed*3))/n
            local top=base.z+(cut*96-8)*scale
            local shift=slip*(1-.67*finish)
            local amount=(math.sin(seed+t*4)*10+math.cos(seed*3)*beat*9)*shift
            local pos=base+side*amount+depth*(math.cos(seed)*shift*4)+z*(math.sin(seed*2)*shift*5)
            render.PushCustomClipPlane(z,bottom)
            render.PushCustomClipPlane(-z,-top+math.min(2.1*scale*shift,(top-bottom)*.45))
            local alpha=show*(.44+.56*finish)
            if a.birth then alpha=alpha*ease((t+.1-delay*.32)/.10) end
            if alpha>.005 then draw(pos,alpha,.44+.56*finish,.32+.68*finish,.74+.26*finish,finish<.21) end
            render.PopCustomClipPlane(); render.PopCustomClipPlane()
            bottom=top
        end
        render.EnableClipping(clip)
    end
    render.SetColorModulation(r,g,b); render.SetBlend(blend)
end

-- Expiry uses the actual articulated debris, so that break-up follows
-- the landing pose even on stairs. Do not move its physics objects.
function P.Unweave(a,rag)
    if a.bones[rag] then return end
    a.bones[rag]=rag:AddCallback('BuildBonePositions',function(b,n)
        local age=CurTime()-a.start
        if age<.48 or not a.center then return end
        local u=ease((age-.48)/1.32)
        local ripple=math.sin(math.pi*u)
        local side=EyeAngles():Right()
        local scale=1-.99*ease((age-1.08)/.71)
        for i=0,math.min(n or b:GetBoneCount(),144)-1 do
            local m=b:GetBoneMatrix(i)
            if m then
                local v=m:GetTranslation()
                local j=math.floor((v.z-a.center.z)/5)
                local slip=math.sin(j*31+a.serial+u*5)*ripple
                m:SetTranslation(LerpVector(1-scale,v,a.center)+side*(slip*10)+z*(ripple*9))
                m:Scale(Vector(scale,scale,scale))
                b:SetBoneMatrix(i,m)
            end
        end
    end)
    rag:InvalidateBoneCache()
end
