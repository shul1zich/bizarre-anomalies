-- Prediction, camera and the two independent fake states belong to Z-City.
-- Never attach another view entity or synthesize commands for a third body.
local D=BZ.Dimension
local id='BZ.Pocket'
local s,lens,focus
local hidden={}
local function muted(p)
    if not IsValid(p) or not p:IsPlayer() or p==LocalPlayer() then return false end
    local uid=p:UserID()
    return hidden[uid]~=nil or D.view and uid~=s.other
end
local function noPlayer(p) if muted(p) then return true end end
local function noSound(data)
    local e=data.Entity
    if IsValid(e) then
        if muted(e) or muted(e:GetOwner()) then return false end
        -- Ignore spatial sounds from outside. Leave HUD, voice and
        -- non-spatial UI sounds alone. Never mute a detached real ragdoll.
        if D.view and not e:IsWorld() and e~=LocalPlayer()
            and not D.Inside(s,data.Pos or e:GetPos(),32) then return false end
    end
end
local guarded=false
local function filters()
    local need=D.view or next(hidden)~=nil
    if need==guarded then return end
    guarded=need
    if need then
        hook.Add('PrePlayerDraw',id,noPlayer)
        hook.Add('PlayerFootstep',id,noPlayer)
        hook.Add('EntityEmitSound',id,noSound)
    else
        hook.Remove('PrePlayerDraw',id)
        hook.Remove('PlayerFootstep',id)
        hook.Remove('EntityEmitSound',id)
    end
end
-- Explicit roster covers stale player snapshots before PreventTransmit
-- takes effect. UserIDs also work if the entity has never been in PVS.
net.Receive('bz_pd_occlude',function()
    local n,uid=net.ReadUInt(32),net.ReadUInt(32)
    if net.ReadBool() then hidden[uid]=n
    elseif hidden[uid]==n then hidden[uid]=nil end
    filters()
end)
local function reset()
    if D.Cards then D.Cards.Close() end
    if D.Trial then D.Trial.Exit() end
    D.view=nil
    filters()
    D.FreeRoom(s)
    s=nil
    for _,event in ipairs({'Think','PostDrawOpaqueRenderables','RenderScreenspaceEffects','PostRenderVGUI','SetupWorldFog'}) do
        hook.Remove(event,id)
    end
end
local function cleanup()
    if D.Cards then D.Cards.Cleanup() end
    hidden={}
    reset()
end
D.Cleanup=cleanup
concommand.Add('bz_dimension_fake',function()
    if D.view and s.stage==1 and s.visible and not (D.Trial and D.Trial.locked) then RunConsoleCommand('fake') end
end)
local function ack()
    net.Start('bz_pd_ack')
    net.WriteUInt(s.id,32)
    net.WriteUInt(s.stage,3)
    net.SendToServer()
    -- Reliable net message. Stage 1 is final, even if rendering is paused.
    if s.stage~=1 then s.nextAck=RealTime()+1 end
end
local function drawRoom(depth,sky)
    if depth or sky or not D.view then return end
    if D.DrawRoom(s) then s.drawn=RealTime() end
end
local function fog()
    if D.view and D.Inside(s,EyePos(),12) then
        render.FogMode(MATERIAL_FOG_NONE)
        return true
    end
end
local function smooth(v)
    v=math.Clamp(v,0,1)
    return v*v*(3-2*v)
end
local function closing() return s.stage==4 or s.stage==2 end
local function roomReady(t)
    -- DrawRoom validates EyePos in the actual opaque pass. Outside a
    -- render hook it can still describe a weapon preview or a shadow view.
    return s.visible or s.drawn and t-s.drawn<.35
end
local function opacity(t)
    if s.stage==0 then return 0 end
    if closing() then
        return s.from+(1-s.from)*smooth((t-s.start)/D.closeTime)
    end
    -- Wait for the first opaque pass at the destination, not just receipt
    -- of the transfer message. A stale eye can still be in the other PVS.
    if s.stage==1 then
        if not roomReady(t) then return 1 end
    elseif t-s.start<1 and D.Inside(s,EyePos(),12) then return 1 end
    s.open=s.open or t+D.holdTime
    return 1-smooth((t-s.open)/(s.stage==1 and D.RR and D.RR.wake or D.openTime))
end
local function fade()
    local t=RealTime()
    local a=opacity(t)
    if a>0 then
        local w,h=ScrW(),ScrH()
        surface.SetDrawColor(0,0,0,255*a)
        surface.DrawRect(0,0,w,h)
        -- Soft closing lids. At the handoff the entire frame is opaque.
        if a<1 then
            local edge=h*.5*a*a
            surface.SetDrawColor(0,0,0,55*a)
            for i=0,5 do
                local y=edge*(1-i*.1)
                surface.DrawRect(0,0,w,y)
                surface.DrawRect(0,h-y,w,y)
            end
        end
    end
    if closing() and a>=1 and not s.dark then s.dark=true;ack() end
    if s.stage==1 and a==0 and not s.visible then s.visible=true;ack() end
end
local function distort()
    if s.stage==0 or s.visible or s.dark then return end
    local a=opacity(RealTime())
    if a<=0 or a>=1 then return end
    if s.stage==1 and D.RR and a>.2 then
        focus=focus or Material('pp/blurscreen')
        focus:SetFloat('$blur',4*(a-.2))
        focus:Recompute()
        render.UpdateScreenEffectTexture()
        cam.Start2D()
        surface.SetMaterial(focus)
        surface.SetDrawColor(255,255,255,255)
        surface.DrawTexturedRect(0,0,ScrW(),ScrH())
        cam.End2D()
    end
    if not lens then
        lens=CreateMaterial('bz_pd_transfer','UnlitGeneric',{
            ['$basetexture']='_rt_FullFrameFB',['$ignorez']='1',['$translucent']='0'
        })
    end
    render.UpdateScreenEffectTexture()
    local w,h=ScrW(),ScrH()
    local zoom=a*(1-a)*.042
    cam.Start2D()
    surface.SetMaterial(lens)
    surface.SetDrawColor(255,255,255,255)
    local y=0
    for i=1,32 do
        local bottom=math.floor(h*i/32)
        local k=zoom*(1.55-((i-16.5)/16)^2)
        surface.DrawTexturedRectUV(0,y,w,bottom-y,k,zoom+(1-2*zoom)*y/h,1-k,zoom+(1-2*zoom)*bottom/h)
        y=bottom
    end
    cam.End2D()
end
local function think()
    local t=RealTime()
    if s.stage==3 then
        if s.open and t>=s.open+D.openTime or t-s.start>2 then reset() end
        return
    end
    if s.stage==0 and t-s.start>9 or closing() and t-s.start>6 then reset();return end
    if D.view then D.LightRoom(s) end
    if s.nextAck and t>=s.nextAck then ack() end
end
local function close(stage)
    if D.Cards then D.Cards.Close() end
    local t=RealTime()
    s.from=opacity(t)
    if stage==2 and D.Trial then D.Trial.Close() end
    s.stage,s.start,s.nextAck=stage,t,nil
    s.visible,s.open,s.dark=nil,nil,nil
    -- Finite envelope only. Do not write volume/DSP or undo native death audio.
    if s.from<.95 and LocalPlayer():Alive() then
        RunConsoleCommand('soundfade','82','0.40','0.60','0.68')
    end
end
-- Detaching a live original isn't an HG get-up. Don't interpolate
-- the temporary skeleton from a still valid rag across the map.
local function detach(p,index)
    if not index or not IsValid(p) then return end
    local function original(r) return IsValid(r) and r:EntIndex()==index end
    if p.prevragdoll_index==index then p.prevragdoll_index=nil end
    if original(p.OldRagdoll) then p.OldRagdoll,p.gettingup=nil,nil end
    if original(p.FakeRagdollOld) then p.FakeRagdollOld=nil end
    if p==LocalPlayer() and original(follow) then follow=nil end
end
local function orient(p,a)
    -- Clear only HG's view interpolation at a handoff, never in CalcView.
    local function copy() return Angle(a.p,a.y,0) end
    if realangle then realangle=copy() end
    if realanglelerp then realanglelerp=copy() end
    if p.fakeangles then p.fakeangles=copy() end
end
net.Receive('bz_pd_live',function()
    local n,stage=net.ReadUInt(32),net.ReadUInt(3)
    if stage==0 then
        reset()
        if D.Cards then D.Cards.Untrack() end
        local center,size,other=net.ReadVector(),net.ReadUInt(12),net.ReadUInt(32)
        if not D.heights[size] then return end
        s={id=n,stage=0,center=center,size=size,other=other,yaw=net.ReadBool() and 180 or 0,wordwar=net.ReadBool(),start=RealTime()}
        if not D.BuildRoom(s) then reset();return end
        hook.Add('Think',id,think)
        hook.Add('PostDrawOpaqueRenderables',id,drawRoom)
        hook.Add('SetupWorldFog',id,fog)
        hook.Add('RenderScreenspaceEffects',id,distort)
        hook.Add('PostRenderVGUI',id,fade)
        ack()
    elseif s and n==s.id then
        if stage==4 and s.stage==0 then close(4)
        elseif stage==1 and s.stage==4 then
            s.stage,s.dark,s.start,s.nextAck=1,nil,RealTime(),nil
            local a,b=net.ReadUInt(16),net.ReadUInt(16)
            local p=LocalPlayer()
            detach(p,s.yaw==0 and a or b)
            if Player then detach(Player(s.other),s.yaw==0 and b or a) end
            if D.RR then orient(p,Angle(D.RR.pitch,s.yaw,0)) end
            D.view=true
            if D.Cards then D.Cards.Enter(s) end
            if D.Trial then D.Trial.Enter(s) end
            filters()
        elseif stage==2 and s.stage~=0 and s.stage~=3 and s.stage~=2 then
            close(2)
        elseif stage==3 then
            if s.stage==0 then reset();return end
            if D.Cards then D.Cards.Close() end
            if D.Trial then D.Trial.Exit() end
            local p=LocalPlayer()
            if net.ReadBool() and p:Alive() then
                local a=net.ReadAngle()
                a.p=math.Clamp(math.NormalizeAngle(a.p),-89,89)
                a.y=math.NormalizeAngle(a.y)
                a.r=0
                orient(p,a)
                p:SetEyeAngles(a)
            end
            D.view=nil
            filters()
            s.stage,s.start,s.open,s.dark,s.nextAck=3,RealTime(),nil,nil,nil
            D.FreeRoom(s)
        end
    end
end)
net.Receive('bz_pd_sfx',function()
    if not D.view or s.id~=net.ReadUInt(32) or s.stage~=1 then return end
    local name,pos=net.ReadString(),net.ReadVector()
    local level,pitch,volume=net.ReadUInt(8),net.ReadUInt(8),net.ReadUInt(8)/255
    sound.Play(name,pos,level,pitch,volume)
end)
hook.Add('PreCleanupMap',id,cleanup)
hook.Add('OnReloaded',id,cleanup)
hook.Add('ShutDown',id,cleanup)
