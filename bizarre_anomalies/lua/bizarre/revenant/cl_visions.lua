-- Only the addressed client receives either event. No server NPCs.
local R,S=BZ.Revenant,BZ.Schultz
local C=R.C
local id='BZ.Revenant.Vision'
local vision,channel
local warnings={}
local hooks=false
local up=Vector(0,0,1)
local red,black=Color(156,13,16),Color(5,3,4)
local function clear()
    if not vision then return end
    for _,m in pairs(vision.pool) do if IsValid(m) then m:Remove() end end
    vision=nil
    R.silenced=nil
    hook.Remove('PostDrawTranslucentRenderables',id)
end
local function reset()
    clear()
    warnings={}
    if channel then channel:Stop(); channel=nil end
    if not hooks then return end
    hooks=false
    for _,ev in ipairs({'Think','PreCleanupMap','OnReloaded','ShutDown'}) do hook.Remove(ev,id) end
end
R.ClearVisions=reset
local function drawVision(depth,sky)
    if depth or sky or not vision then return end
    local x=vision.actor
    if not x or CurTime()>=x.ends then return end
    if x.eye then
        local right=x.normal:Cross(up):GetNormalized()
        local pos=x.eye
        draw.NoTexture()
        render.SetColorMaterial()
        for sign=-1,1,2 do
            local pt=pos+right*sign*6
            render.DrawQuadEasy(pt,x.normal,12,5,black,sign*10)
            render.DrawQuadEasy(pt+x.normal*.1,x.normal,8,2,red,sign*10)
            render.DrawQuadEasy(pt+x.normal*.2,x.normal,1,3,black,0)
        end
    elseif IsValid(x.model) then
        render.SetBlend(math.Clamp((x.ends-CurTime())*5,0,1))
        render.SetColorModulation(.38,.37,.37)
        x.model:DrawModel()
        render.SetColorModulation(1,1,1)
        render.SetBlend(1)
    end
end
local function place(p,v,t)
    local src=p:EyePos()
    local theta=p:EyeAngles().y+math.Rand(23,65)*(math.random(2)==1 and 1 or -1)
    local dir=Angle(0,theta,0):Forward()
    local filter={p,BZ.Body(p)}
    local wall=util.TraceLine({start=src,endpos=src+dir*math.Rand(250,620),mask=MASK_VISIBLE,filter=filter})
    if wall.StartSolid or wall.HitSky or wall.HitPos:DistToSqr(src)<115^2 then return end
    if wall.Hit and math.abs(wall.HitNormal.z)<.35 and math.random(3)==1 and render.GetLightColor(wall.HitPos+wall.HitNormal):Length()<.65 then
        v.actor={eye=wall.HitPos+wall.HitNormal,normal=wall.HitNormal,ends=t+1.6}
        return
    end
    local pt=wall.HitPos-dir*28
    local floor=util.TraceHull({start=pt,endpos=pt-up*135,mins=Vector(-14,-14,0),maxs=Vector(14,14,68),mask=MASK_PLAYERSOLID,filter=filter})
    if not floor.Hit or floor.StartSolid or floor.HitNormal.z<.7 then return end
    local pos=floor.HitPos+up
    local tr=util.TraceLine({start=src,endpos=pos+up*60,filter=filter,mask=MASK_VISIBLE})
    if tr.Hit or tr.StartSolid then return end
    local k=math.random(2)
    local m=v.pool[k]
    if not IsValid(m) then
        local native=hg and hg.Appearance and hg.Appearance.PlayerModels and hg.Appearance.PlayerModels[1]
        local data=native and native[k==1 and 'Male 07' or 'Male 03']
        local model=data and data.mdl or p:GetModel()
        if not util.IsValidModel(model) then return end
        m=ClientsideModel(model,RENDERGROUP_OPAQUE)
        if not IsValid(m) then return end
        m:SetNoDraw(true); m:DrawShadow(false)
        v.pool[k]=m
    end
    m:SetPos(pos); m:SetAngles(Angle(0,theta+180,0))
    m:ResetSequence(math.max(0,m:LookupSequence('idle_all_01')))
    m:SetupBones()
    v.actor={model=m,ends=t+math.Rand(1.3,3),pos=pos+up*56}
    sound.Play(math.random(2)==1 and C.cues.step or C.cues.reload,pos,72,math.random(90,105),.6)
end
local function think()
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then return reset() end
    local t=CurTime()
    local earliest
    for uid,ends in pairs(warnings) do
        if t>=ends then warnings[uid]=nil
        elseif not earliest or earliest>ends then earliest=ends end
    end
    if earliest then
        if not channel then
            channel=CreateSound(p,C.cues.lock)
            if channel then channel:PlayEx(.1,75) end
        end
        if channel and t>=(R.nextPitch or 0) then
            R.nextPitch=t+.09
            local k=math.Clamp(1-(earliest-t)/C.lockTime,0,1)
            channel:ChangeVolume(.12+k*.54,.1); channel:ChangePitch(75+60*k,.1)
        end
    elseif channel then channel:Stop(); channel=nil end
    if vision and t>=vision.ends then clear() end
    if not vision then if not earliest then reset() end; return end
    local v=vision
    if t<v.next then return end
    v.next=t+.12
    local x=v.actor
    if x then
        local dot=p:GetAimVector():Dot(((x.eye or x.pos)-p:EyePos()):GetNormalized())
        if t>=x.ends or dot>.95 and x.left then v.actor=nil
        elseif dot>.95 then x.seen=true
        elseif dot<.65 and x.seen then x.left=true end
    elseif t>=v.spawn then
        v.spawn=t+math.Rand(2.6,4.4)
        place(p,v,t)
        if not v.actor then sound.Play(C.cues.whisper,p:EyePos()-p:GetAimVector()*85,58,87,.43) end
    end
end
local function enable()
    if hooks then return end
    hooks=true
    hook.Add('Think',id,think)
    for _,ev in ipairs({'PreCleanupMap','OnReloaded','ShutDown'}) do hook.Add(ev,id,reset) end
end
net.Receive('bz_rev_visions',function()
    local ends=net.ReadFloat()
    if ends<=CurTime() then clear(); return end
    vision=vision or {pool={},next=0,spawn=CurTime()+.3}
    vision.ends=ends
    R.silenced=true
    if S.Hawk then S.Hawk(false) end
    enable()
    hook.Add('PostDrawTranslucentRenderables',id,drawVision)
end)
net.Receive('bz_rev_warn',function()
    local uid,ends=net.ReadUInt(32),net.ReadFloat()
    if ends>CurTime() then warnings[uid]=ends; enable() else warnings[uid]=nil end
end)
