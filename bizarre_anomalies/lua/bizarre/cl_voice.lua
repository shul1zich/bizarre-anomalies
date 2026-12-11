-- Local microphone sampler. Only enabled while the server grants Blood Voice.
local V=BZ.VoiceConfig
local ID='BZ.Voice.Client'
local token=0
local level,peak,low,count,lastSent=0,0,1,0,false
local meter=CreateClientConVar('bz_voice_meter','0',false,false,'Show local Blood Voice microphone level')
local function send(maximum,minimum)
    net.Start('bz_voice_level'); net.WriteUInt(token,32)
    net.WriteUInt(math.floor(maximum*255+0.5),8); net.WriteUInt(math.floor(minimum*255+0.5),8); net.SendToServer()
end
local function sample()
    local p=LocalPlayer()
    if token==0 or not IsValid(p) or not p:Alive() then return end
    -- VoiceVolume is the engine's audio amplitude, not a keyboard key state.
    level=math.Clamp(p:VoiceVolume() or 0,0,1)
    peak=math.max(peak,level); low=math.min(low,level); count=count+1
    if count<2 then return end
    local audible=peak>=V.SpeechThreshold
    if audible or lastSent then send(peak,low) end
    lastSent=audible; peak=0; low=1; count=0
end
local function drawMeter()
    local w,h=280,12; local x,y=(ScrW()-w)/2,ScrH()*0.16
    draw.RoundedBox(4,x-10,y-32,w+20,62,Color(10,10,12,215))
    draw.SimpleText(string.format('BLOOD VOICE  %.2f / %.2f',level,V.ScreamThreshold),'DermaDefaultBold',x+w/2,y-14,color_white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    surface.SetDrawColor(45,45,48,255); surface.DrawRect(x,y,w,h)
    surface.SetDrawColor(level>=V.ScreamThreshold and Color(210,55,50) or Color(100,190,130)); surface.DrawRect(x,y,w*level,h)
    surface.SetDrawColor(255,255,255,220); surface.DrawRect(x+w*V.ScreamThreshold-1,y,2,h)
end
local function refreshMeter()
    hook.Remove('HUDPaint',ID)
    if token~=0 and meter:GetBool() then hook.Add('HUDPaint',ID,drawMeter) end
end
cvars.AddChangeCallback('bz_voice_meter',refreshMeter,ID)
net.Receive('bz_voice_state',function()
    token=net.ReadUInt(32)
    timer.Remove(ID); level=0; peak=0; low=1; count=0; lastSent=false
    if token~=0 then timer.Create(ID,V.ReportInterval/2,0,sample) end
    refreshMeter()
end)
