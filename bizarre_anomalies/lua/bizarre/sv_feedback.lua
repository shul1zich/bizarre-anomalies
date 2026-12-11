-- All audio originates at the carrier, never a global surface sound.
local C=BZ.Config
local prefix='bizarre_anomalies/hip/'
local files={potnyi=prefix..'potnyi.wav',extreme=prefix..'extreme.wav',rebiata=prefix..'rebiata.wav',cartoon=prefix..'cartoon.wav'}
for _,path in pairs(files) do resource.AddFile('sound/'..path); util.PrecacheSound(path) end
util.AddNetworkString('bz_hip_notice')
function BZ.HipNotice(p,on)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_hip_notice'); net.WriteBool(on==true); net.Send(p)
end
-- A CSoundPatch is kept only for the current groan per carrier.
local playing={}; local bound=false
local function stopHooks()
    if not bound or next(playing) then return end
    bound=false; for _,ev in ipairs({'PlayerDisconnected','PlayerDeath','PreCleanupMap'}) do hook.Remove(ev,'BZ.Feedback.Sound') end
end
function BZ.StopHipGroan(p)
    local entry=playing[p]; if not entry then return end
    playing[p]=nil; entry.patch:Stop(); timer.Remove(entry.timer); stopHooks()
end
local serial=0
function BZ.HipSound(p,name)
    if not IsValid(p) or not files[name] then return end
    local body=BZ.Body(p); if not IsValid(body) then return end
    if name=='rebiata' then
        -- Start now on the actual carrier entity, not a fixed world position.
        body:EmitSound(files[name],C.HipSoundLevel,100,C.HipSoundVolume,CHAN_AUTO)
        return
    end
    if name~='potnyi' then
        -- Independent one-shots, so extreme never cuts off the final potnyi.
        sound.Play(files[name],body:WorldSpaceCenter(),C.HipSoundLevel,100,C.HipSoundVolume)
        return
    end
    BZ.StopHipGroan(p)
    local recipients=RecipientFilter(); recipients:AddAllPlayers()
    local patch=CreateSound(body,files[name],recipients); if not patch then return end
    patch:SetSoundLevel(C.HipSoundLevel); patch:PlayEx(C.HipSoundVolume,100)
    serial=serial+1; local id='BZ.Hip.Groan.'..serial
    local entry={patch=patch,timer=id}; playing[p]=entry
    if not bound then
        bound=true
        hook.Add('PlayerDisconnected','BZ.Feedback.Sound',BZ.StopHipGroan)
        hook.Add('PlayerDeath','BZ.Feedback.Sound',BZ.StopHipGroan)
        hook.Add('PreCleanupMap','BZ.Feedback.Sound',BZ.ResetHipSounds)
    end
    timer.Create(id,math.max(8.4,SoundDuration(files[name]) or 0)+0.15,1,function()
        if playing[p]==entry then playing[p]=nil; patch:Stop(); stopHooks() end
    end)
end
function BZ.ResetHipSounds()
    for p in pairs(playing) do BZ.StopHipGroan(p) end
end
