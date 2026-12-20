-- Same instrument is rendered by GMod and by the offline Lua preview.
local T=BZ.TimeStop
local ivory,brass,red,patina='fff0cf','efbb64','ff8962','584736'
local ranks={'I','II','III','IV','V'}
local function clamp(v) return math.max(0,math.min(1,v)) end
local function ease(x) x=clamp(x); return x*x*(3-2*x) end
function T.Dial(api,s,t,lang)
    local c=T.C
    local level=T.Level(s.score)
    local seconds=c.duration[level]
    local progress=T.Progress(s.score)
    local txt=T.locales[lang] or T.locales.en
    local label,value,color=txt.ready,seconds..(lang=='ru' and ' с' or ' s'),ivory
    local glow=clamp(1-(t-(s.raised or -10))/1.2)
    local clock=t*6
    local angle=clock%360
    local hand=level*30
    local pulse=0
    local key=s.key or 'J'
    local q=s.q
    if q and q.prep then
        local u=ease((t-q.start)/c.preparation)
        label,value,color=txt.wind,('%.1f'):format(math.max(0,q.ends-t)),brass
        angle=q.start*6%360*(1-u)+360*u
        hand=hand+360*u
        pulse=u
    elseif q then
        local remaining=q.ends-t
        local free=math.min(q.ends,q.free or q.ends)
        if free<=t and free<q.ends then
            label,value,color=txt.lock,('%.1f'):format(math.max(0,remaining)),red
            angle=0
        else
            local left=math.max(0,free-t)
            label,value,color=txt.stop,('%.1f'):format(left),left<=1 and red or brass
            angle=360*clamp(left/math.max(.01,free-q.start))
            if left<=1 then pulse=.42+.32*math.cos(left*math.pi*4) end
        end
    elseif s.ready>t then
        local failed=(s.failed or 0)>0
        local cd=s.ready-t
        local broken=failed and t-s.failed<1.6
        label,value,color=broken and txt.broken or txt.cool,('%.1f'):format(cd),broken and red or brass
        angle=-360*clamp(cd/(failed and c.penalty or c.cooldown[level]))
        if broken then angle=angle+math.sin(26*(t-s.failed))*math.exp(-5*(t-s.failed))*32 end
    elseif glow>0 then
        angle=angle+360*ease(1-glow)
    end
    local img=api.image
    local text=api.text
    img('rail',178,0,480,172,0,'ffffff',255)
    local size=224+10*pulse+12*glow
    img('horloge',0,0,size,size,0,'ffffff',255)
    img('spade',0,0,32,196,hand,'ffffff',255)
    img('needle',0,0,24,196,angle,'ffffff',255)
    text(key,128,18,24,brass)
    text(label,238,18,23,color)
    text(value,355,18,27,ivory)
    for i=1,5 do
        local offset=glow>0 and i==level and 12*math.sin(math.pi*glow) or 0
        img('jewel',124+i*18,53,18+offset,22+offset,0,i<=level and 'ffffff' or '776658',255)
    end
    text(ranks[level],119,53,20,ivory)
    api.bar(235,50,145,5,patina)
    api.bar(235,50,145*progress,5,glow>0 and ivory or brass)
end
