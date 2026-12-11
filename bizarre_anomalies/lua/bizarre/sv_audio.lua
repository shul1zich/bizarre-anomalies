-- Event-only audio routing; no periodic scanning or global playback.
local root='bizarre_anomalies/'
for _,path in ipairs({'common/ready.wav','debt/clock.mp3','debt/transfer.wav','mirror/arrival.wav','rage/charge.mp3','rage/overdrive.mp3'}) do
    resource.AddFile('sound/'..root..path)
end
util.AddNetworkString('bz_audio_cue'); util.AddNetworkString('bz_mirror_arrival')
function BZ.AudioCue(p,id)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_audio_cue'); net.WriteUInt(id,3); net.Send(p)
end
function BZ.MirrorArrival(p,q)
    local b=BZ.Body(q); if not IsValid(b) then return end
    local recipients=RecipientFilter(); recipients:AddPVS(b:GetPos()); recipients:AddPlayer(p); recipients:AddPlayer(q)
    net.Start('bz_mirror_arrival'); net.WriteEntity(q); net.WriteFloat(CurTime()); net.Send(recipients)
    -- Sound is private to the linked players; observers get only the halo.
    BZ.AudioCue(p,5); if q~=p then BZ.AudioCue(q,5) end
end
