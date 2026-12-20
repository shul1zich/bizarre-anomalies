local P=BZ.Paradox
local id='BZ.Parallel.FX'
local fx={}
local up=Vector(0,0,35)
local spans={.46,.39,P.C.double.warning,P.C.invasion.fusion,.29,.26,.45,.36}
local lens,ink
local events=P.events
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
        hook.Remove('Think',id)
    end
end
function P.ClearFX(owner)
    for i=#fx,1,-1 do
        if not owner or fx[i].owner==owner then free(table.remove(fx,i)) end
    end
    unbind()
end
-- Transform this render pass only. Never write networked scale, hitboxes,
-- physics bones, ManipulateBonePosition or the player's actual origin.
local function bend(a,ent)
    if not IsValid(ent) or a.bones[ent] then return end
    a.bones[ent]=ent:AddCallback('BuildBonePositions',function(b,n)
        local k=math.Clamp((CurTime()-a.start)/a.span,0,1)
        if k<=0 or k>=1 or not IsValid(a.e) or not IsValid(a.body) then return end
        local center=(a.e:WorldSpaceCenter()+a.body:WorldSpaceCenter())*.5
        local f=k*k*.84
        for i=0,math.min(n or b:GetBoneCount(),100)-1 do
            local m=b:GetBoneMatrix(i)
            if m then
                local v=m:GetTranslation()
                local angle=(v.z-center.z)*.052+4*k
                local spiral=Vector(math.cos(angle),math.sin(angle),0)*f*5
                m:SetTranslation(LerpVector(f,v,center)+spiral)
                b:SetBoneMatrix(i,m)
            end
        end
    end)
end
local function snapshot(a,model)
    if not IsValid(model) or not model:GetModel() then return end
    local e=ClientsideModel(model:GetModel(),RENDERGROUP_TRANSLUCENT)
    if not IsValid(e) then return end
    e:SetNoDraw(true)
    e:SetSkin(model:GetSkin())
    for _,v in ipairs(model:GetBodyGroups()) do e:SetBodygroup(v.id,model:GetBodygroup(v.id)) end
    e:SetAngles(Angle(0,model:GetAngles().y,0))
    e:ResetSequence(model:GetSequence()); e:SetCycle(model:GetCycle()); e:SetPlaybackRate(0)
    a.ghost=e
end
local function finish()
    local t=CurTime()
    for i=#fx,1,-1 do
        local a=fx[i]
        local done=t>=a.start+a.span or IsValid(a.owner) and not a.owner:Alive()
        if a.tied then
            done=done or not IsValid(a.e) or a.e:GetNWFloat('BZ.PP.Fuse',0)<=0 and t>a.start+.1
            if a.fusion and not IsValid(a.body) then done=true end
        end
        if done then free(table.remove(fx,i))
        elseif not a.tried and (IsValid(a.e) or t>a.start+.08) then
            a.tried=true
            snapshot(a,IsValid(a.e) and a.e or a.body)
        end
    end
    unbind()
end
local function drawSplit(a,pos,k)
    local dir=EyeAngles():Right()
    local w=math.sin(math.pi*k)
    render.SetMaterial(lens)
    render.DrawSprite(pos+up,65*w,102*w,Color(255,255,255,190*w))
    local e=a.ghost
    if not IsValid(e) then return end
    render.MaterialOverride(ink)
    render.SetBlend(.24*w)
    for j=-1,1,2 do
        render.SetColorModulation(j==1 and 1 or .59,.39,j==1 and .62 or .95)
        e:SetPos(pos+dir*j*(a.birth and (1-k)^2*24 or k*19))
        e:SetupBones(); e:DrawModel()
    end
    render.SetBlend(1)
    render.SetColorModulation(1,1,1)
    render.MaterialOverride()
end
local function renderFX(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local t=CurTime()
    local updated=false
    for _,a in ipairs(fx) do
        if not a.warning then
            local k=math.Clamp((t-a.start)/a.span,0,1)
            if not updated then render.UpdateRefractTexture(); updated=true end
            drawSplit(a,a.pos,k)
            if a.from then drawSplit(a,a.from,k) end
        end
    end
end
function P.Effect(kind,owner,e,body,pos,from)
    local span=spans[kind]
    if not span then return end
    local shift=kind==events.swap or kind==events.save
    if EyePos():DistToSqr(pos)>2400^2 and (not shift or EyePos():DistToSqr(from)>2400^2) then return end
    if #fx>=12 then free(table.remove(fx,1)) end
    lens=lens or Material('sprites/heatwave')
    ink=ink or Material('models/debug/debugwhite')
    local a={e=e,owner=owner,body=body,pos=pos,from=shift and from or nil,span=span,
        start=CurTime(),bones={},birth=kind==events.birth,warning=kind==events.warning,fusion=kind==events.fusion}
    a.tied=a.warning or a.fusion
    a.tried=a.tied or kind==events.explode or kind==events.breakup or kind==events.merge
    if a.fusion then bend(a,e); bend(a,body) end
    local cue=P.sounds[kind]
    if cue then
        local path='bizarre_anomalies/paradox/'..cue..'.wav'
        if a.tied and IsValid(e) then a.patch=CreateSound(e,path) end
        if a.patch then a.patch:PlayEx(.76,100)
        else
            sound.Play(path,pos+up,78,100,.66)
            if shift and pos:DistToSqr(from)>320^2 then sound.Play(path,from+up,78,100,.66) end
        end
    end
    if #fx==0 then
        hook.Add('Think',id,finish)
        hook.Add('PostDrawTranslucentRenderables',id,renderFX)
    end
    fx[#fx+1]=a
end
