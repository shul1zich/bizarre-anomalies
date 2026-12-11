-- Private audio, created only on an actual ability event. No global Think loop.
BZ.Audio=BZ.Audio or {}
local A=BZ.Audio
local root='bizarre_anomalies/'
local slots={}
function A.Stop(slot)
    local s=slots[slot]; if not s then return end
    slots[slot]=nil
    if IsValid(s.channel) then s.channel:Stop() end
end
function A.Play(slot,path,volume,loop)
    A.Stop(slot)
    local s={volume=volume}; slots[slot]=s
    sound.PlayFile('sound/'..root..path,'noplay noblock',function(ch,err,name)
        if slots[slot]~=s then if IsValid(ch) then ch:Stop() end; return end
        if not IsValid(ch) then slots[slot]=nil; return end
        s.channel=ch; ch:SetVolume(s.volume); ch:EnableLooping(loop==true); ch:Play()
    end)
end
function A.Volume(slot,volume)
    local s=slots[slot]; if not s then return end
    volume=math.max(0,math.min(1,volume))
    if math.abs(volume-s.volume)<0.008 then return end
    s.volume=volume; if IsValid(s.channel) then s.channel:SetVolume(volume) end
end
function A.Time(slot)
    local s=slots[slot]; local ch=s and s.channel
    if IsValid(ch) and ch:GetState()==GMOD_CHANNEL_PLAYING then return ch:GetTime() end
end
function A.RageBeat()
    local t=A.Time('rage'); local beats=BZ.RageBeats
    if not t or not beats then return 0 end
    -- Binary search on the audio playback clock, including after a loop.
    local lo,hi=1,#beats
    while lo<=hi do local m=math.floor((lo+hi)/2); if beats[m]<=t then lo=m+1 else hi=m-1 end end
    if hi==0 then return 0 end
    local age=t-beats[hi]
    return age<0.19 and math.exp(-age*22) or 0
end
net.Receive('bz_audio_cue',function()
    local cue=net.ReadUInt(3)
    if cue==0 then surface.PlaySound(root..'common/ready.wav')
    elseif cue==1 then A.Play('debt','debt/clock.mp3',0.65,false)
    elseif cue==2 then A.Stop('debt')
    elseif cue==3 then A.Stop('debt'); surface.PlaySound(root..'debt/transfer.wav')
    elseif cue==4 then surface.PlaySound(root..'debt/transfer.wav')
    elseif cue==5 then surface.PlaySound(root..'mirror/arrival.wav') end
end)
-- A short, visible-only halo; does not permanently mark a mirror or expose it through walls.
local ID='BZ.Mirror.Arrival'; local pulses={}
net.Receive('bz_mirror_arrival',function()
    local target,started=net.ReadEntity(),net.ReadFloat()
    if not IsValid(target) then return end
    pulses[target]=started
    hook.Add('PreDrawHalos',ID,function()
        local now=CurTime()
        for p,t in pairs(pulses) do
            local age=now-t
            if not IsValid(p) or not p:Alive() or age>=2.61 then pulses[p]=nil
            elseif age>=0 and IsValid(p:GetNWEntity('BZ.Mirror.Partner')) then
                -- The supplied sound's 25ms RMS maximum is 0.475s.
                local a=math.exp(-((age-0.475)/0.24)^2)*0.82 + math.exp(-math.max(0,age-0.475)*3.7)*math.min(age/0.475,1)*0.18
                local b=BZ.Body(p)
                if IsValid(b) and a>0.025 then halo.Add({b},Color(105*a,42*a,205*a),1+2*a,1+2*a,1,true,false) end
            end
        end
        if not next(pulses) then hook.Remove('PreDrawHalos',ID) end
    end)
end)
