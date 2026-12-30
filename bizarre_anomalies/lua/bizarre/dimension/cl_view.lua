-- The eye, input, prediction and HUD all belong to the actual LocalPlayer.
-- Keep only the existing room walls, lamp, private sounds and transition.
local D=BZ.Dimension
local id='BZ.Pocket'
local s
local tint={Color(132,139,145),Color(225,227,229),Color(175,183,190),
    Color(175,183,190),Color(157,167,175),Color(157,167,175)}
local function reset()
    D.view=nil
    s=nil
    for _,event in ipairs({'Think','PostDrawOpaqueRenderables','PostRenderVGUI'}) do hook.Remove(event,id) end
end
D.Cleanup=reset
-- Preserve the test bind, but let HG validate and toggle the real player.
concommand.Add('bz_dimension_fake',function()
    if D.view and s and not s.ending then RunConsoleCommand('fake') end
end)
local function ack()
    net.Start('bz_pd_ack')
    net.WriteUInt(s.id,32)
    net.SendToServer()
    s.nextAck=RealTime()+1
end
local function drawRoom(depth,sky)
    if depth or sky or not s or not s.inside or s.left then return end
    render.SetColorMaterial()
    for i,box in ipairs(s.panels) do render.DrawBox(box[1],angle_zero,-box[2],box[2],tint[i]) end
end
local function fade()
    if not s then return end
    local elapsed=RealTime()-(s.left or s.inside or s.start)
    local x=math.Clamp(elapsed/D.fade,0,1)
    local alpha=x*x*(3-2*x)
    if s.left or s.inside then alpha=1-alpha end
    if alpha>0 then
        surface.SetDrawColor(0,0,0,255*alpha)
        surface.DrawRect(0,0,ScrW(),ScrH())
    end
end
local function think()
    local t=RealTime()
    if s.left then
        if t-s.left>=D.fade then reset() end
        return
    end
    if not s.inside and t-s.start>9 then reset();return end
    if t>=s.nextAck then ack() end
    if s.inside then
        local light=DynamicLight(LocalPlayer():EntIndex()+32600)
        if light then
            light.pos=s.lamp
            light.r,light.g,light.b=245,246,255
            light.brightness=3;light.decay=0;light.size=s.size*.94;light.dietime=CurTime()+.2
        end
    end
end
net.Receive('bz_pd_live',function()
    local n,stage=net.ReadUInt(32),net.ReadUInt(2)
    if stage==0 then
        reset()
        local center,size=net.ReadVector(),net.ReadUInt(12)
        s={id=n,center=center,size=size,panels=D.Panels(center,size),
            lamp=center+vector_up*(D.heights[size]*.8),start=RealTime()}
        hook.Add('Think',id,think)
        hook.Add('PostDrawOpaqueRenderables',id,drawRoom)
        hook.Add('PostRenderVGUI',id,fade)
        ack()
    elseif s and n==s.id then
        if stage==1 then
            s.inside=RealTime()
            D.view=true
        elseif stage==2 then s.ending=true
        elseif stage==3 then
            D.view=nil
            if s.inside then s.left=RealTime() else reset() end
        end
    end
end)
net.Receive('bz_pd_sfx',function()
    if not s or s.id~=net.ReadUInt(32) or not s.inside or s.left then return end
    local name,pos=net.ReadString(),net.ReadVector()
    local level,pitch,volume=net.ReadUInt(8),net.ReadUInt(8),net.ReadUInt(8)/255
    sound.Play(name,pos,level,pitch,volume)
end)
hook.Add('PreCleanupMap',id,reset)
hook.Add('OnReloaded',id,reset)
hook.Add('ShutDown',id,reset)
