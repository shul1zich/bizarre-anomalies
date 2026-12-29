-- Keep LocalPlayer, native view entity and the real client organism intact.
-- The room is a separate, live render of the two server-simulated players.
local D=BZ.Dimension
local id='BZ.Pocket'
local s,rendering,relaying
local originals,events={},{}
local function add(k,fn)
    events[k]=true
    hook.Add(k,id,fn)
end
local function wrap(event,name,fn)
    local old=(hook.GetTable()[event] or {})[name]
    local function replacement(...)
        if s and s.active then
            local out=fn(...)
            if out~=nil then return out end
        end
        if old then return old(...) end
    end
    originals[event]={name=name,old=old,fn=replacement}
    hook.Add(event,name,replacement)
end
local function reply(ok)
    net.Start('bz_pd_ready')
    net.WriteUInt(s.id,32)
    net.WriteBool(ok)
    net.WriteBool(s.lastView~=nil)
    if s.lastView then net.WriteVector(s.lastView.origin) end
    net.SendToServer()
end
local function reset()
    s=nil
    D.view=nil
    rendering,relaying=nil,nil
    for event,item in pairs(originals) do
        if (hook.GetTable()[event] or {})[item.name]==item.fn then
            if item.old then hook.Add(event,item.name,item.old) else hook.Remove(event,item.name) end
        end
    end
    for k in pairs(events) do hook.Remove(k,id) end
    originals,events={},{}
end
function D.Cleanup()
    if s then reply(false) end
    reset()
end
local function resolve(ref)
    local b=Entity(ref.index)
    if IsValid(b) and b:IsPlayer() and b:UserID()==ref.uid and not b:IsDormant() then return b end
end
local function camera(fov)
    if not s.inside then return end
    local b=resolve(s.me)
    if not b then return s.lastView end
    local r=BZ.Body(b)
    local origin=r==b and b:EyePos() or r:WorldSpaceCenter()+vector_up*9
    if not D.Inside(s,origin,12) then return s.lastView end
    local a=s.angle
    -- Short chase camera. Clip to the six real planes analytically, since
    -- invisible server panels are not predicted client props.
    local v=origin-a:Forward()*77+a:Up()*13+a:Right()*12-s.center
    local bound=s.size*.5-5
    local pos=s.center+Vector(math.Clamp(v.x,-bound,bound),math.Clamp(v.y,-bound,bound),math.Clamp(v.z,5,D.heights[s.size]-5))
    s.clip=pos:DistToSqr(origin)<25^2
    local view=s.lastView or {drawviewer=true,znear=2,drawviewmodel=false,
        drawmonitors=false,drawhud=false,dopostprocess=false}
    view.origin=pos
    view.angles=a
    view.fov=fov or 90
    view.x,view.y,view.w,view.h=0,0,ScrW(),ScrH()
    s.lastView=view
    return view
end
local tint={Color(132,139,145),Color(225,227,229),Color(175,183,190),
    Color(175,183,190),Color(157,167,175),Color(157,167,175)}
local function drawRoom(depth,sky)
    if not rendering or depth or sky or not s then return end
    render.SetColorMaterial()
    for i,box in ipairs(s.panels) do
        render.DrawBox(box[1],angle_zero,-box[2],box[2],tint[i])
    end
end
local function scene(_,_,fov)
    if rendering then return true end
    local view=camera(fov)
    if not view then return end
    local light=DynamicLight(s.me.index+32600)
    if light then
        light.pos=s.lamp
        light.r,light.g,light.b=245,246,255
        light.brightness=3
        light.decay=0
        light.size=s.size*.94
        light.dietime=CurTime()+.2
    end
    rendering=true
    local ok,err=pcall(render.RenderView,view)
    rendering=false
    if not ok then
        ErrorNoHalt('[POCKET] '..tostring(err)..'\n')
        D.Cleanup()
        return
    end
    if s then s.lastRender=RealTime() end
    return true
end
local function ease(x)
    x=math.Clamp(x,0,1)
    return x*x*(3-2*x)
end
local function fade()
    if not s or not s.active then return end
    local t=RealTime()
    local alpha
    if s.left then alpha=1-ease((t-s.left)/D.fade)
    elseif s.ending then alpha=ease((t-s.ending)/D.fade)
    elseif not s.inside then alpha=ease((t-s.active)/D.fade)
    else alpha=math.max(1-ease((t-s.inside)/D.fade),s.blackout) end
    if alpha>0 then
        surface.SetDrawColor(0,0,0,255*alpha)
        surface.DrawRect(0,0,ScrW(),ScrH())
    end
end
local function move(cmd)
    if not s or not s.active or s.left or cmd:CommandNumber()==0 then return end
    local buttons=bit.band(cmd:GetButtons(),D.mask)
    local focus=gui.IsGameUIVisible() or vgui.CursorVisible() or LocalPlayer():IsTyping()
    -- Integrate raw HG mouse deltas once, independent of fakeCameraAngles.
    local v=s.angle
    if not focus and not s.out and not s.ending then
        v.y=math.NormalizeAngle(v.y-cmd:GetMouseX()/50)
        v.p=math.Clamp(v.p+cmd:GetMouseY()/50,-89,89)
    end
    if not s.inside or s.ending or s.out or focus then
        buttons=0
        cmd:ClearMovement()
    end
    local t=RealTime()
    if s.inside and not s.ending and (buttons~=s.buttons or t>=s.nextInput) then
        s.nextInput=t+1/40
        s.seq=(s.seq+1)%65536
        -- Reliable button edges, bounded unreliable samples between them.
        net.Start('bz_pd_input',buttons==s.buttons)
        net.WriteUInt(s.id,32)
        net.WriteUInt(s.seq,16)
        net.WriteInt(math.Round(v.p*100),16)
        net.WriteInt(math.Round(v.y*100),16)
        net.WriteInt(math.Clamp(math.Round(cmd:GetForwardMove()),-10000,10000),16)
        net.WriteInt(math.Clamp(math.Round(cmd:GetSideMove()),-10000,10000),16)
        net.WriteUInt(buttons,32)
        net.SendToServer()
        s.buttons=buttons
    end
    cmd:ClearButtons()
    cmd:ClearMovement()
    cmd:SetImpulse(0)
end
local function action(kind)
    if not s or not s.inside or s.ending or s.out then return end
    net.Start('bz_pd_action')
    net.WriteUInt(s.id,32)
    net.WriteUInt(kind,2)
    net.SendToServer()
end
-- Explicit alternatives for command menus that bypass PlayerBindPress.
concommand.Add('bz_dimension_kick',function() action(1) end)
concommand.Add('bz_dimension_fake',function() action(2) end)
local function bind(_,bind,pressed)
    if not s or not s.active or s.left then return end
    local cmd=string.lower(bind):match('^%s*([^%s;]+)')
    local kind=cmd=='hg_kick' and 1 or cmd=='fake' and 2
    if kind then
        if pressed then action(kind) end
        return true
    end
    if cmd and (cmd:match('^slot%d+$') or cmd:match('^inv') or cmd=='drop' or cmd=='lastinv') then return true end
end
local function think()
    local t=RealTime()
    if s.left then
        if t>=s.left+D.fade then reset() end
        return
    end
    if not IsValid(LocalPlayer()) or not LocalPlayer():Alive() then D.Cleanup(); return end
    if s.ending then
        if t-s.ending>1.5 then reset() end
        return
    end
    if t>s.nextCheck then
        s.nextCheck=t+.12
        local me,other=resolve(s.me),resolve(s.other)
        if me and other and D.Inside(s,BZ.Body(me):WorldSpaceCenter(),12)
            and D.Inside(s,BZ.Body(other):WorldSpaceCenter(),12) then
            s.seen=t
            if t>s.nextAck then reply(true);s.nextAck=t+1 end
        end
        -- A replaced RenderScene hook can leave Think and the network
        -- healthy while no view reaches the player. Release both ends.
        if (s.inside and t-(s.lastRender or s.inside)>2)
            or t-s.seen>4 or t-s.lastPulse>(s.active and 4 or 9) then D.Cleanup();return end
    end
    if not s.active then return end
    if not s.inside and t-s.active>=D.fade then
        s.inside=t
        LocalPlayer():SetDSP(0)
        LocalPlayer():ConCommand('soundfade 0 0.1')
    end
    s.blackout=math.Approach(s.blackout,s.out and 1 or 0,RealFrameTime()*4)
end
local function install()
    D.view=true
    add('CreateMove',move)
    add('PlayerBindPress',bind)
    add('PostDrawOpaqueRenderables',drawRoom)
    add('PrePlayerDraw',function(p)
        if rendering and s.clip and p:EntIndex()==s.me.index then return true end
    end)
    add('EntityEmitSound',function(data)
        if s and s.inside and not relaying then
            local e=data.Entity
            local pos=data.Pos or (IsValid(e) and not e:IsWorld() and e:GetPos())
            if pos and not D.Inside(s,pos,12) then return false end
        end
    end)
    wrap('CalcView','homigrad-view',function(_,_,_,fov) return camera(fov) end)
    wrap('RenderScene','jopa',scene)
    -- HG reads the sleeping organism here and otherwise reapplies a black
    -- screen, DSP 17 and a 25-second mute every frame, even in a remote view.
    wrap('RenderScreenspaceEffects','homigrad',function() return true end)
end
net.Receive('bz_pd_state',function()
    local n,stage=net.ReadUInt(32),net.ReadUInt(2)
    local now=RealTime()
    if stage==0 then
        reset()
        local center,size,first=net.ReadVector(),net.ReadUInt(12),net.ReadBool()
        local function ref() return {index=net.ReadUInt(16),uid=net.ReadUInt(32)} end
        local a,b=ref(),ref()
        s={id=n,center=center,size=size,panels=D.Panels(center,size),lamp=center+vector_up*(D.heights[size]*.8),
            me=first and a or b,other=first and b or a,angle=Angle(0,first and 0 or 180,0),
            lastPulse=now,seen=now,nextCheck=0,nextInput=0,nextAck=0,seq=0,blackout=0}
        add('Think',think)
        add('PostRenderVGUI',fade)
        return
    end
    if not s or s.id~=n then return end
    if stage==1 and not s.active then s.active=now;install()
    elseif stage==2 then s.ending=now
    elseif stage==3 then
        local fadeBack=s.active and s.ending
        reset()
        if fadeBack then
            s={id=n,active=now,left=now}
            add('Think',think)
            add('PostRenderVGUI',fade)
        end
    end
end)
net.Receive('bz_pd_pulse',function()
    if not s or s.id~=net.ReadUInt(32) then return end
    s.out=net.ReadBool()
    s.lastPulse=RealTime()
end)
net.Receive('bz_pd_sfx',function()
    if not s or s.id~=net.ReadUInt(32) or not s.inside then return end
    local name,pos=net.ReadString(),net.ReadVector()
    local level,pitch,volume=net.ReadUInt(8),net.ReadUInt(8),net.ReadUInt(8)/255
    relaying=true
    sound.Play(name,pos,level,pitch,volume)
    relaying=false
end)
hook.Add('PreCleanupMap',id,D.Cleanup)
hook.Add('OnReloaded',id,D.Cleanup)
hook.Add('ShutDown',id,reset)
