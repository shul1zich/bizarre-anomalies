-- A negative phase is the audible approach. Zero is the start of the
-- server latch. A failed approach can unwind without ever predicting a kill.
local P=BZ.Paradox
local sin,cos,pi=math.sin,math.cos,math.pi
local up=Vector(0,0,1)
local function ease(t)
    t=math.Clamp(t,0,1)
    return t*t*(3-2*t)
end
function P.Phase(a,age)
    if a.fracture then
        return math.Clamp(age/a.span-1,-1,0),ease(age/.48)*(1-ease((age-a.span)/.28))
    end
    return math.Clamp(age/a.span,0,1),a.primed and 1 or ease(age/.117)
end

-- Two copies of each animated pose share one private skin. No material,
-- scale or render-origin override is left on the real characters.
local function distort(a,ent,sign)
    if a.rigs[ent] or (ent:GetBoneCount() or 0)==0 then return end
    local rig={sign=sign,source=ent,joints={}}
    a.rigs[ent]=rig
    for i=0,math.min(ent:GetBoneCount(),144)-1 do
        local name=ent:GetBoneName(i) or ''
        local tip=name:find('Hand') or name:find('Finger') or name:find('Foot') or name:find('Toe')
        local limb=name:find('Arm') or name:find('Calf') or name:find('Thigh')
        rig.joints[i]={lead=tip and .28 or limb and .14 or 0,side=name:find('_L_') and 1 or -1}
    end
    -- Don't displace the bones from which Z-City builds the victim's camera.
    if a.first and ent==a.body then return end
    a.bones[ent]=ent:AddCallback('BuildBonePositions',function(b,n)
        if not a.center then return end
        local t=math.Clamp((CurTime()-a.start)/a.span,0,1)
        local meet=ease((t-.09)/.66)
        local snap=ease((t-.76)/.23)
        local twist=sin(pi*meet)*.76+meet*.24
        for i=0,math.min(n or b:GetBoneCount(),144)-1 do
            local c=rig.joints[i]
            local m=c and b:GetBoneMatrix(i)
            if m then
                local v=m:GetTranslation()
                c.pos=v; c.angle=m:GetAngles()
                local height=(v.z-a.center.z)*.053
                local phase=sign*(height+meet*4.7+c.side*c.lead*3)
                local radius=(4+17*c.lead)*twist
                local drift=a.across*(cos(phase)*radius)+a.rise*(sin(phase)*radius)
                -- First translate whole bodies. Keep two readable heads
                -- and torsos until the last transient folds the long axis.
                local pull=ease((t-.14+c.lead*.34)/.74)
                local axis=a.axis*(a.center-v):Dot(a.axis)*(meet*.67)
                local pos=LerpVector(pull*(.39+c.lead),v+axis,a.center)+drift
                m:SetTranslation(LerpVector(snap,pos,a.center))
                local scale=1-.995*snap
                local ribbon=sin(phase)*twist*.2
                m:Scale(Vector(scale*(1+ribbon),scale*(1-ribbon),scale*(1-.27*pull)))
                b:SetBoneMatrix(i,m)
            end
        end
    end)
    ent:InvalidateBoneCache()
end
function P.Anchor(a)
    local left,right=a.e:WorldSpaceCenter(),a.body:WorldSpaceCenter()
    local delta=right-left
    a.center=(left+right)*.5
    a.width=math.Clamp(delta:Length()*.5,7,130)
    -- Keep the basis stable once the two hulls start crossing.
    if not a.axis or a.fracture then
        a.axis=delta:Length()>1 and delta:GetNormalized() or Vector(1,0,0)
        local pole=math.abs(a.axis.z)>.94 and Vector(0,1,0) or up
        a.across=Vector(a.axis.y*pole.z-a.axis.z*pole.y,-a.axis.x*pole.z,a.axis.x*pole.y):GetNormalized()
        a.rise=(pole-a.axis*a.axis:Dot(pole)):GetNormalized()
    end
    if a.fusion then
        distort(a,a.e,1)
        distort(a,a.body,-1)
    end
end

-- The victim can be facing away, or looking up from a ragdoll. Project
-- the second sheet of space in front of that view, never move the camera.
function P.Inside(a,center)
    return a.first and EyePos():DistToSqr(center)<115^2
end
function P.ViewPlane(a,center,t)
    if not P.Inside(a,center) then return center,a end
    local view=EyeAngles()
    local right,forward=view:Right(),view:Forward()
    local f=a.plane or {}
    a.plane=f
    f.axis=right*.927+forward*.375
    f.across=right*.375-forward*.927
    f.rise=view:Up()
    f.width=16
    f.pov=true
    return EyePos()+forward*(46+11*ease(t)),f
end
local function imprint(rig,e,n)
    local f=rig.frame
    if not f then return end
    local sign=rig.sign
    local fold=rig.fold
    local push=rig.layer*sign
    for i=0,math.min(n or e:GetBoneCount(),144)-1 do
        local c=rig.joints[i]
        local m=c and e:GetBoneMatrix(i)
        if m then
            local p=m:GetTranslation()
            if not f.pov and c.pos then
                p=c.pos
                m:SetAngles(c.angle)
            end
            local v=p-rig.base
            local phase=v.z*.058+rig.time*4+push*.52
            local skew=sin(phase)*rig.tension
            local offset=rig.shift+f.across*(skew*4)+f.rise*(cos(phase)*rig.tension*3)
            local k=fold*(f.pov and .66 or 1)
            m:SetTranslation(rig.center+(v+offset)*k)
            m:Scale(Vector(k*(1+skew*.13),k,k*(1-skew*.18)))
            e:SetBoneMatrix(i,m)
        end
    end
end
local frame,budget
function P.Reflections(a,center,f,t,ink)
    if not f.axis or t<.09 or t>=.995 then return end
    if frame~=FrameNumber() then frame=FrameNumber(); budget=12 end
    local close=EyePos():DistToSqr(center)<580^2
    local tension=ease((t-.09)/.34)
    local fold=1-ease((t-.74)/.25)
    local view=EyeAngles()
    local r,g,b=render.GetColorModulation()
    local blend=render.GetBlend()
    for src,rig in pairs(a.rigs) do
        if budget>0 and IsValid(src) and (close or EyePos():DistToSqr(center)<890^2) then
            if not rig.attempted then
                rig.attempted=true
                P.Image(rig,src)
                if IsValid(rig.ghost) then
                    rig.key=rig.ghost:AddCallback('BuildBonePositions',function(e,n) imprint(rig,e,n) end)
                end
            end
            local e=rig.ghost
            if IsValid(e) then
                rig.time=t; rig.frame=f; rig.center=center; rig.tension=tension; rig.fold=fold
                rig.base=f.pov and center or src:WorldSpaceCenter()
                e:SetPos(f.pov and center-up*35 or src:GetPos())
                e:SetAngles(f.pov and Angle(0,view.y+180+rig.sign*22,0) or src:GetAngles())
                if e:GetSequence()~=src:GetSequence() then e:ResetSequence(src:GetSequence()) end
                e:SetCycle(src:GetCycle())
                for layer=math.min(close and 2 or 1,budget),1,-1 do
                    local sign=rig.sign
                    local stride=layer==2 and 23 or 11
                    local offset=(stride+6*sin(pi*tension))*(1-.41*tension)
                    rig.layer=layer
                    rig.shift=view:Right()*(sign*offset)+f.rise*((layer-1.36)*7)
                        +f.axis*(-sign*f.width*(1-.84*tension))
                    e:InvalidateBoneCache(); e:SetupBones()
                    local flat=layer==2
                    if flat then render.MaterialOverride(ink) end
                    if flat then render.SetColorModulation(.32,.16,.53)
                    else render.SetColorModulation(sign==1 and .65 or 1.32,.78,1.44) end
                    render.SetBlend(blend*tension*(flat and .33 or .61))
                    e:DrawModel()
                    if flat then render.MaterialOverride() end
                    budget=budget-1
                end
            end
        end
    end
    render.SetColorModulation(r,g,b); render.SetBlend(blend)
end
function P.FreeReflections(a)
    for _,rig in pairs(a.rigs) do
        if rig.key and IsValid(rig.ghost) then rig.ghost:RemoveCallback('BuildBonePositions',rig.key) end
        P.DropImage(rig)
    end
end
