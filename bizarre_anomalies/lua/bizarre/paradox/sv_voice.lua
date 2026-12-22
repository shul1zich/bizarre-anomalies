-- PCM lengths in seconds. Use the existing actor scheduler, never a timer
-- per line. A new copy shares its owner's quiet window.
local P=BZ.Paradox
local clips={
    kick={1.64,1.68,1.93,1.78},
    laugh={4.14,4.20,1.99,2.20},
    hunt={.97,4.10,4.24,3.33,3.51,1.20}
}
local active={}
function P.Quiet(x)
    local line=active[x]
    if not line then return end
    active[x]=nil
    if IsValid(x.e) then x.e:StopSound(line.file) end
end
function P.Voice(x,kind,t)
    if x.inv or x.frozen or x.dead or x.dive or not IsValid(x.e) then return end
    local kick=kind=='kick'
    if kick and not x.laugh then return end
    if kind=='hunt' and (not x.target or x.order~=P.O.HUNT) then return end
    if not kick and t<(x.s.quietUntil or 0) then return end
    for other,line in pairs(active) do
        if t>=line.ends or not IsValid(other.e) then active[other]=nil
        elseif other~=x and (other.s==x.s or other.e:GetPos():DistToSqr(x.e:GetPos())<760^2) then return
        elseif other==x and not kick then return end
    end
    P.Quiet(x)
    local bank=clips[kind]
    local index=math.random(#bank)
    if x.s.lastLine==kind..index then index=index%#bank+1 end
    x.s.lastLine=kind..index
    local pitch=100
    if kick and x.laugh.animated then
        pitch=math.Clamp(math.floor(bank[index]*100/math.max(.5,x.laugh.ends-t)+.5),89,115)
    end
    local file='bizarre_anomalies/paradox/'..kind..'_'..index..'.wav'
    active[x]={file=file,ends=t+bank[index]*100/pitch}
    x.s.quietUntil=active[x].ends+math.Rand(8,13)
    x.e:EmitSound(file,kind=='hunt' and 74 or 69,pitch,.78,CHAN_VOICE)
end
function P.Chatter(x,t)
    if x.inv then return end
    if active[x] and t>=active[x].ends then active[x]=nil end
    local hunt=x.order==P.O.HUNT
    if not x.talkAt then x.talkAt=t+(hunt and math.Rand(2,5) or math.Rand(38,75)) end
    if t<x.talkAt or x.kick or x.laugh or x.identity or x.entry or x.yielding then return end
    x.talkAt=t+(hunt and math.Rand(18,30) or math.Rand(45,85))
    if hunt and not x.drive then return end
    P.Voice(x,hunt and 'hunt' or 'laugh',t)
end
