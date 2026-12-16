-- OOSD doesn't retain Play's returned handles in Event. Observe only calls
-- made by the union scripts while a concrete ritual exists. Never mute a bus.
local R=BZ.Revenant
local eventKey=SERVER and 'Event' or 'CEvent'
local recorded=setmetatable({},{__mode='k'})
local id='BZ.Revenant.UnionAudio'
local stop='bz_rev_ritual_stop'
local api,play,watch
function R.UnwatchUnion()
    if api and api.Play==watch then api.Play=play end
    api,play,watch=nil,nil,nil
    hook.Remove('InitPostEntity',id)
end
function R.WatchUnion()
    local audio=OOSDSound
    if not audio or not audio.Play or not audio.Stop or not debug or not debug.getinfo then return end
    if audio==api and api.Play==watch then return end
    R.UnwatchUnion()
    local native=audio.Play
    watch=function(...)
        local e=OOSDUnion and OOSDUnion[eventKey]
        if not e then return native(...) end
        local caller=debug.getinfo(2,'S')
        if not caller or not (caller.source or ''):find('oosd_union/[%a]+_union%.lua$') then return native(...) end
        local handle=native(...)
        if handle then
            local sounds=recorded[e] or {}
            recorded[e]=sounds
            sounds[handle]=audio
        end
        return handle
    end
    api,play=audio,native
    audio.Play=watch
end
local function silence(event)
    local sounds=recorded[event]
    recorded[event]=nil
    for handle,audio in pairs(sounds or {}) do
        if audio==OOSDSound and audio.Stop then pcall(audio.Stop,handle) end
    end
end
if SERVER then
    util.AddNetworkString(stop)
    function R.EndRitual(event)
        silence(event)
        net.Start(stop)
        net.WriteEntity(IsValid(event.val) and event.val or NULL)
        net.WriteEntity(IsValid(event.vih) and event.vih or NULL)
        net.Broadcast()
    end
else
    net.Receive(stop,function()
        local val,vih=net.ReadEntity(),net.ReadEntity()
        local e=OOSDUnion and OOSDUnion.CEvent
        if not e or e.val~=val or e.vih~=vih then return end
        OOSDUnion.CEvent=nil
        silence(e)
    end)
end
R.WatchUnion()
hook.Add('InitPostEntity',id,function()
    hook.Remove('InitPostEntity',id)
    R.WatchUnion()
end)
