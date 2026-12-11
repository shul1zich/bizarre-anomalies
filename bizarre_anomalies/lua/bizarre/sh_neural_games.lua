-- Reusable deterministic one-button games and common duel rules. No engine state or hooks.
BZ = BZ or {}
local G={Hz=100,Steps=500,EdgeBits=9,MaxEdges=128,MaxRounds=10,Count=14,Names={'SKILL CHECK','SIGNAL LOCK','TYPE RACE','FALSE START','TARGET ACQUISITION','SIMON','STROOP','INTERNAL CLOCK','MINEFIELD','TRACKING','SCALPEL','TERRITORY','IMPOSTOR','BLACKOUT'}}
BZ.NeuralGames=G
local floor,min,max,abs,sin,pi=math.floor,math.min,math.max,math.abs,math.sin,math.pi
local function clamp(v,a,b) return max(a,min(b,v)) end
local function rng(seed)
    local n=floor(seed)%2147483647; if n<=0 then n=1 end
    return function() n=(n*48271)%2147483647; return n/2147483647 end
end
-- One shuffle per duel: both legacy games guaranteed, no repeats.
function G.Bag(seed,last)
    local r=rng(seed); local t={}; for i=3,G.Count do t[#t+1]=i end
    for i=#t,2,-1 do local j=1+floor(r()*i); t[i],t[j]=t[j],t[i] end
    while #t>G.MaxRounds-2 do table.remove(t) end
    t[#t+1]=1; t[#t+1]=2
    for i=#t,2,-1 do local j=1+floor(r()*i); t[i],t[j]=t[j],t[i] end
    return t
end
G.Rng=rng
function G.Spec(kind,seed,round)
    assert(kind>=1 and kind<=G.Count and kind==floor(kind),"Unknown neural game")
    local d=clamp((round-1)/(G.MaxRounds-1),0,1); local r=rng(seed)
    local s={kind=kind,round=round,d=d,phase=r()*2*pi,phase2=r()*2*pi,
        speed=0.75+0.15*d,arc=BZ.Config.HitArc*(1-0.18*d),
        width=0.32-0.16*d,zones={}}
    for i=1,5 do
        r() -- preserve legacy random stream and geometry
        s.zones[i]=BZ.Config.ZoneMinTravel+floor(r()*(BZ.Config.ZoneMaxTravel-BZ.Config.ZoneMinTravel+1))
    end
    return s
end
-- Same travel, fixed sector, tier scoring and reversal as THICC ASS.
function G.Orbit(a,k)
    local s=a.spec; local distance=s.zones[a.index] or 0
    local travel=max(0,k-a.checkStart)/G.Hz*s.speed*360
    return (a.origin+a.direction*distance)%360,(a.origin+a.direction*travel)%360,travel
end
function G.Signal(s,k)
    local t=k/G.Hz; local d=s.d
    local envelope=min(1,t/0.8)
    return 0.5+envelope*((0.17+0.045*d)*sin(t*(1.55+0.85*d)+s.phase)+(0.035+0.02*d)*sin(t*(3.0+0.55*d)+s.phase2))
end
function G.New(spec)
    return {spec=spec,k=0,held=false,score=0,attempted={},outcomes={},hits=0,points=0,index=1,origin=0,direction=1,checkStart=0,pos=0.5,vel=0,lastGrade=nil,lastGradeTick=-100,penalty=0,accuracy={}}
end
local function grade(a,value,k)
    a.attempted[a.index]=true; a.outcomes[a.index]=value; a.lastGrade=value; a.lastGradeTick=k
    a.index=a.index+1
end
function G.Step(a,held)
    if a.k>=G.Steps then return end
    local s,k=a.spec,a.k; local edge=held and not a.held
    if s.kind==1 then
        if a.index<=5 then
            local _,angle,travel=G.Orbit(a,k); local distance=s.zones[a.index]
            if edge or travel>distance+s.arc*0.5 then
                local err=abs(travel-distance)/(s.arc*0.5)
                local hit=err<=1 and 1 or 0; local points=hit==0 and 0 or err<=BZ.Config.GreenFraction and 3 or err<=BZ.Config.YellowFraction and 2 or 1
                a.hits=a.hits+hit; a.points=a.points+points; a.score=a.hits*16+a.points
                grade(a,points,k); a.origin=angle; a.checkStart=k+1
                if hit==1 then a.direction=-a.direction end
            end
        end
    elseif s.kind==2 then
        -- Stable acceleration towards a bounded velocity. No random jumps or FPS dependence.
        local goal=held and (0.85+0.10*s.d) or -(0.85+0.10*s.d)
        local dv=clamp(goal-a.vel,-5.5/G.Hz,5.5/G.Hz)
        a.vel=a.vel+dv; a.pos=clamp(a.pos+a.vel/G.Hz,s.width/2,1-s.width/2)
        if (a.pos<=s.width/2 and a.vel<0) or (a.pos>=1-s.width/2 and a.vel>0) then a.vel=0 end
        if abs(a.pos-G.Signal(s,k))<=s.width/2 then a.score=a.score+1 end
    end
    a.held=held; a.k=k+1
end
function G.Percent(a)
    local maxScore=a.spec.kind==1 and 95 or G.Steps
    return clamp(floor((a.score-a.penalty)/maxScore*100+0.5),0,100)
end
function G.ValidEdges(edges)
    if type(edges)~='table' or #edges>G.MaxEdges then return false end
    local last=-1
    for i=1,#edges do local k=edges[i]; if type(k)~='number' or k~=floor(k) or k<=last or k>=G.Steps then return false end; last=k end
    return true
end
function G.Replay(spec,edges)
    if not G.ValidEdges(edges) then return nil end
    local a=G.New(spec); local held,i=false,1
    while a.k<G.Steps do if edges[i]==a.k then held=not held; i=i+1 end; G.Step(a,held) end
    return G.Percent(a),a
end
function G.BotEdges(spec,seed,skill)
    local r=rng(seed); local a=G.New(spec); local edges={}; local held=false; skill=clamp(skill or 0.32,0,1)
    local reaction=floor(12+28*(1-skill)); local decision=floor(12+20*(1-skill))
    local jitter,skip={},{}
    for i=1,5 do
        jitter[i]=floor((r()-0.5)*2*(3+15*(1-skill)+4*spec.d)+0.5)
        skip[i]=r()<(1-skill)*0.32
    end
    while a.k<G.Steps do
        local k=a.k; local want=false
        if spec.kind==1 then
            local due=a.index<=5 and not skip[a.index] and a.checkStart+floor(spec.zones[a.index]/(spec.speed*360)*G.Hz+0.5)+jitter[a.index]
            want=due and k==due and not held or false
        elseif spec.kind==2 then
            if k%decision==0 then
                local goal=G.Signal(spec,max(0,k-reaction))+(r()-0.5)*(0.18+0.48*(1-skill))
                want=a.pos+a.vel*0.06<goal
            else want=held end
        end
        if want~=held then
            if #edges>=G.MaxEdges then want=held else edges[#edges+1]=k; held=want end
        end
        G.Step(a,held)
    end
    return edges
end
-- Exact score gap determines the transfer. Later rounds have greater weight.
-- At round 10 the accumulated lead decides, not a random roll or the last round alone.
function G.Control(control,attack,defend,round,kind)
    local diff=attack-defend; local weight=0.20+0.35*clamp((round-1)/(G.MaxRounds-1),0,1)
    if kind==9 then weight=0.05 end
    local delta=diff==0 and 0 or max(1,floor(abs(diff)*weight+0.5))
    local nextControl=clamp(control+(diff<0 and -delta or delta),0,100)
    local winner=nextControl==100 and 1 or nextControl==0 and 2 or nil
    if not winner and round>=G.MaxRounds then winner=nextControl>50 and 1 or 2 end
    return nextControl,winner,nextControl-control
end
