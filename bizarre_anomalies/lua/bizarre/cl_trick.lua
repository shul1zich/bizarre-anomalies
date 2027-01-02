local T=BZ.Trick
local id='BZ.CheapTrick'
local root='bizarre_anomalies/trick/'
local carrier,vision
local clamp,round=math.Clamp,math.Round

-- The game mode forwards these two camera offsets to other clients but
-- does not store them on the server. Report only changes and short leases.
local function sample()
    local p=LocalPlayer()
    if not IsValid(p) then return end
    local blind=(amtflashed or 0)>=.8 or p.suiciding==true
    local x=round(clamp(LookX or 0,-55,55)*4)
    local y=round(clamp(LookY or 0,-45,45)*4)
    local t=CurTime()
    if blind==vision.blind and x==vision.x and y==vision.y
        and (not blind and x==0 and y==0 or t<vision.next) then return end
    vision.blind,vision.x,vision.y,vision.next=blind,x,y,t+.65
    net.Start('bz_trick_view')
    net.WriteBool(blind)
    net.WriteInt(x,9)
    net.WriteInt(y,9)
    net.SendToServer()
end

local function silence(s)
    if IsValid(s.channel) then s.channel:Stop() end
    s.channel,s.sound=nil,nil
end
local function behind(side)
    local a=EyeAngles()
    return EyePos()-a:Forward()*24+a:Right()*side
end
local function play(s,name,volume)
    silence(s)
    local token={}
    s.sound,s.side=token,math.Rand(-10,10)
    sound.PlayFile('sound/'..root..name..'.wav','3d mono noplay',function(ch)
        if not IsValid(ch) then return end
        if carrier~=s or s.sound~=token then ch:Stop(); return end
        s.channel=ch
        ch:Set3DFadeDistance(48,180)
        ch:SetVolume(volume)
        ch:SetPos(behind(s.side))
        ch:Play()
    end)
end
local function clear()
    if not carrier then return end
    silence(carrier)
    carrier=nil
    hook.Remove('HUDPaint',id)
    hook.Remove('Think',id)
end
local function shutdown()
    clear()
    timer.Remove(id)
    vision=nil
    for _,event in ipairs({'ShutDown','OnReloaded','PreCleanupMap'}) do hook.Remove(event,id) end
end
local cues={'breath','whisper','creep'}
local function think()
    local s=carrier
    local t=CurTime()
    if s.dead then
        if t>=s.dead then clear(); return end
    else
        local watched=s.start and math.max(0,t-s.start) or 0
        local target=s.start and .17+.83*clamp(watched/T.hold,0,1) or 0
        s.danger=Lerp(1-math.exp(-FrameTime()*16),s.danger,target)
        if watched>=.62 then
            if not s.rising then
                play(s,'creep',.13)
                s.rising=true
            end
            if IsValid(s.channel) then s.channel:SetVolume(.13+.55*clamp((watched-.62)/.88,0,1)) end
        elseif s.rising then
            silence(s)
            s.rising=false
            s.next=t+math.Rand(8,15)
        elseif not s.start and t>s.next then
            s.cue=(s.cue+math.random(1,2)-1)%3+1
            play(s,cues[s.cue],math.Rand(.14,.23))
            s.next=t+math.Rand(15,31)
        end
    end
    if IsValid(s.channel) then
        if s.channel:GetState()==GMOD_CHANNEL_STOPPED then silence(s)
        else s.channel:SetPos(behind(s.side)) end
    end
end

local function stamp(mat,x,y,w,r,g,b,a)
    surface.SetMaterial(mat)
    surface.SetDrawColor(r,g,b,a)
    surface.DrawTexturedRect(x,y,w,w)
end
local function paint()
    local s=carrier
    if s.dead then return end
    local t=CurTime()
    local d=s.danger
    local k=clamp(math.min(ScrH()/960,ScrW()/1440),.78,1.65)
    local size=round(58*k)
    local top=ScrH()*.67
    if hg and IsValid(hg.chat) and hg.chat.GetPos then
        local _,y=hg.chat:GetPos()
        if y and y>0 then top=math.min(top,y) end
    end
    local x,y=round(34*k),round(top-size-42*k)
    if BZ.AnomalyActive(LocalPlayer(),'off_axis') then y=y-round(146*k) end
    y=math.max(y,8)
    local critical=clamp((d-.58)*2.5,0,1)
    local pulse=critical*(.5+.5*math.sin(17*t))
    local shake=clamp((d-.33)*3,0,2)*k
    x=x+round(shake*math.sin(60*t))
    y=y+round(shake*math.sin(43*t))
    stamp(s.back,x-1,y-1,size+3,10,6,9,180)
    stamp(s.back,x,y,size,240,238-154*pulse,230-155*pulse,215+40*d)
    if d>.005 then
        stamp(s.edge,x,y,size,255,36,44,clamp(d*810,0,255))
        local pad=round(k*(1+3*d+2*pulse))
        stamp(s.edge,x-pad,y-pad,size+pad*2,255,19,32,175*d)
    end
    if t<s.safe then
        local remaining=s.safe-t
        surface.SetDrawColor(11,9,12,175)
        surface.DrawRect(x,y+size+4,size,3)
        surface.SetDrawColor(230,232,240,220)
        surface.DrawRect(x,y+size+4,round(size*clamp(remaining/T.grace,0,1)),2)
        BZ.DrawLabel(118*k,BZ.L('ct.safe',remaining),'DermaDefaultBold',x+size*.5,y+size+10,
            color_white,TEXT_ALIGN_CENTER,TEXT_ALIGN_TOP,1,color_black)
    end
    if t<s.warn then
        local alpha=clamp(math.min(s.warn-t,(t-s.warn+4)*4)*1.6,0,1)
        BZ.DrawLabel(ScrW()*.88,BZ.L('ct.warning'),'BZ.Trick.Warning',ScrW()*.5,ScrH()*.34,
            Color(252,239,227,255*alpha),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,2,Color(15,4,8,212*alpha))
    end
end
local function equip(op,safe)
    clear()
    local t=CurTime()
    local s={safe=safe,next=t+math.Rand(13,22),danger=0,cue=2,warn=0,
        back=Material(root..'back.png','smooth'),edge=Material(root..'edge.png','smooth')}
    carrier=s
    hook.Add('Think',id,think)
    hook.Add('HUDPaint',id,paint)
    if op==T.GAIN then
        s.warn=t+4
        play(s,'whisper',.68)
    end
end
local fontReady=false
net.Receive('bz_trick',function()
    local op=net.ReadUInt(3)
    if op==T.ON then
        if vision then return end
        vision={x=0,y=0,blind=false}
        timer.Create(id,.1,0,sample)
        for _,event in ipairs({'ShutDown','OnReloaded','PreCleanupMap'}) do hook.Add(event,id,shutdown) end
        sample()
    elseif op==T.OFF then shutdown()
    elseif op==T.GAIN or op==T.RESUME then
        if not fontReady then
            surface.CreateFont('BZ.Trick.Warning',{font='Roboto',size=30,weight=830,extended=true})
            fontReady=true
        end
        equip(op,net.ReadFloat())
    elseif op==T.CLEAR then clear()
    elseif carrier and op==T.WATCH then
        local start=net.ReadFloat()
        carrier.start=start>=0 and start or nil
    elseif carrier and op==T.TEAR then
        carrier.dead=CurTime()+1.05
        hook.Remove('HUDPaint',id)
        play(carrier,'tear',.83)
    end
end)
