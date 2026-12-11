-- Engine-independent trial registry. Every score is reconstructed from bounded input events.
local G=BZ.NeuralGames
local floor,min,max,abs,sqrt,sin,cos,pi=math.floor,math.min,math.max,math.abs,math.sqrt,math.sin,math.cos,math.pi
local function clamp(v,a,b) return max(a,min(b,v)) end
local function pct(v) return floor(clamp(v,0,100)+0.5) end
local function dist(x,y,X,Y) return sqrt(((x-X)*16/9)^2+(y-Y)^2) end
G.MaxEvents=1100; G.TickBits=12; G.EventBits=40
G.Phrases={
'Чужие воспоминания растворяются в глубинах человеческого сознания.',
'Каждый случайный взгляд оставляет едва заметный след в нашей памяти.',
'За закрытыми глазами скрывается мир, который невозможно объяснить.',
'Тишина становится громче, когда человек перестает доверять самому себе.',
'Невидимая граница между сном и реальностью постепенно исчезает.',
'Память обманывает даже тогда, когда мы совершенно уверены в себе.',
'Осколки прошлого складываются в картину, которой никогда не существовало.',
'Холодное прикосновение заставило его на мгновение забыть собственное имя.',
'В глубине сознания прячутся ответы на вопросы, которые никто не задавал.',
'Собственный голос показался незнакомым, словно прозвучал из другой комнаты.',
'Ни одно воспоминание не остается прежним после долгих лет молчания.',
'Человек способен заметить детали, но потерять смысл происходящего.',
'Странное чувство тревоги возникло задолго до первого необъяснимого события.',
'Мысли рассыпались, будто страницы книги под порывами холодного ветра.',
'Иногда достаточно одного слова, чтобы разрушить привычную картину мира.',
'Свет в конце коридора постепенно исчезал, оставляя только смутные очертания.',
'Незнакомый силуэт повторял движения человека с почти незаметной задержкой.',
'Сознание пытается отличить настоящие события от искусственных иллюзий.',
'Тонкая нить связывает человеческие ощущения с воспоминаниями о прошлом.',
'Невозможно понять природу страха, если никогда не сомневаться в реальности.'}
-- UTF-8 codepoints restricted to ASCII punctuation/Latin and Cyrillic. No dependency on GLua utf8.
function G.Chars(s)
    local t={}; local i=1
    while i<=#s do
        local b=s:byte(i); local n=b
        if b>=194 and b<=223 and i<#s then local c=s:byte(i+1); if c<128 or c>191 then return nil end; n=(b-192)*64+c-128; i=i+1
        elseif b>=128 then return nil end
        if not (n>=32 and n<=126 or n>=1024 and n<=1279) then return nil end
        t[#t+1]=n; i=i+1
    end
    return t
end
function G.Char(n) if n<128 then return string.char(n) end; return string.char(192+floor(n/64),128+n%64) end
function G.Text(t) local s={}; for i,n in ipairs(t) do s[i]=G.Char(n) end; return table.concat(s) end
local baseSpec,baseNew,basePercent=G.Spec,G.New,G.Percent
G.Instructions={ 'ПРОБЕЛ • ПОПАДИ В ЗОНУ','ПРОБЕЛ • УДЕРЖИВАЙ / ОТПУСКАЙ','ПЕРЕПИШИ ФРАЗУ • BACKSPACE — ИСПРАВИТЬ','ПРОБЕЛ • ТОЛЬКО ПОСЛЕ СИГНАЛА','ЛКМ • ВОСЕМЬ ЦЕЛЕЙ','ЗАПОМНИ • ВВЕДИ 1–9 ИЛИ НАЖМИ КНОПКИ','1–4 • СЛЕДУЙ УКАЗАННОМУ ПРАВИЛУ','ПРОБЕЛ • ОСТАНОВИ НА 5.00','ЛКМ • СПРЯЧЬ МИНУ, ЗАТЕМ ОТКРЫВАЙ КЛЕТКИ','МЫШЬ • УДЕРЖИВАЙ КУРСОР В КРУГЕ','ЛКМ • ВЫРЕЖИ ФИГУРУ ПО КОНТУРУ','ЛКМ • РАСШИРЯЙ СВОЮ ТЕРРИТОРИЮ','ЛКМ • НАЙДИ ОТЛИЧАЮЩИЙСЯ СИМВОЛ','ЛКМ • ВОССТАНОВИ РИСУНОК' }
function G.Spec(kind,seed,round)
    local s=baseSpec(kind,seed,round); local r=G.Rng(seed+173); local d=s.d
    s.steps=({500,500,3500,850,1800,2000,1600,800,4000,1600,1500,4050,1400,1200})[kind]
    if kind==3 then s.phrase=G.Phrases[1+floor(r()*#G.Phrases)]; s.chars=G.Chars(s.phrase)
    elseif kind==4 then s.go=350+floor(r()*220); s.steps=s.go+200
    elseif kind==5 then
        s.radius=0.030-0.012*d; s.coords={}; local x,y=0.5,0.5
        for i=1,8 do local X,Y; for j=1,40 do X,Y=0.10+r()*0.8,0.12+r()*0.76; if dist(x,y,X,Y)>0.26+0.10*d then break end end; s.coords[i]={X,Y}; x,y=X,Y end
    elseif kind==6 then
        s.count=6+floor(d*4+0.5); s.flash=floor(69-23*d); s.show=100+s.count*s.flash; s.steps=s.show+1000; s.seq={}
        for i=1,s.count do local n=1+floor(r()*9); if i>1 and n==s.seq[i-1] then n=n%9+1 end; s.seq[i]=n end
    elseif kind==7 then
        s.questions={}; s.count=8+floor(4*d); s.steps=1800
        for i=1,s.count do local word=1+floor(r()*4); local color=1+floor(r()*4); if color==word then color=color%4+1 end; local rule=d>0.35 and r()>0.5; s.questions[i]={word=word,color=color,meaning=rule,answer=rule and word or color} end
    elseif kind==8 then s.hide=floor(185-65*d)
    elseif kind==9 or kind==12 then -- server-authoritative alternating turns
    elseif kind==10 then s.radius=0.085-0.031*d; s.goal=600+floor(150*d)
    elseif kind==11 then
        -- Closed paper/candy shapes, expressed in screen-height units (16:9 metric).
        s.radius=0.018-0.004*d; s.path={}; s.shape=1+floor(r()*4)
        local count=({10,48,3,12})[s.shape]
        for i=0,count do
            local angle=-pi/2+2*pi*i/count; local rad=0.34
            if s.shape==1 and i%2==1 then rad=0.17 elseif s.shape==4 then rad=i%2==1 and 0.25 or 0.34 end
            s.path[#s.path+1]={0.5+cos(angle)*rad*9/16,0.5+sin(angle)*rad}
        end
        s.length=0; s.segments={}
        for i=1,#s.path-1 do local p,q=s.path[i],s.path[i+1]; local len=dist(p[1],p[2],q[1],q[2]); s.segments[i]={start=s.length,len=len}; s.length=s.length+len end
    elseif kind==13 then
        s.count=5; s.questions={}; for i=1,s.count do local side=i<=2 and 4 or i<=4 and 5 or 6; s.questions[i]={side=side,odd=1+floor(r()*side*side),rotation=floor(r()*4),symbol=1+floor(r()*3)} end
    elseif kind==14 then
        s.count=6+floor(d*2); s.show=250; s.pattern={}; local n=0
        while n<s.count do local i=1+floor(r()*25); if not s.pattern[i] then s.pattern[i]=true; n=n+1 end end

    end
    return s
end
function G.New(s)
    local a=baseNew(s); a.events={}; a.typed={}; a.errors=0; a.presses=0; a.index=1; a.mx=0.5; a.my=0.5; a.x=0; a.vel=0; a.tilt=0; a.pathProgress=0; a.cutError=0; a.cutLength=0; a.trace={}; a.selected={}; a.done=false; a.correct=0; a.wrong=0; a.finish=nil; a.lastGradeTick=-100
    return a
end
function G.Tracking(s,k)
    local t=k/100; local v=1+s.d*0.65
    return 0.5+0.29*sin(t*v*1.23+s.phase)+0.10*sin(t*v*2.7+s.phase2),0.5+0.26*sin(t*v*1.8+s.phase2)+0.10*sin(t*v*3.1+s.phase)
end
-- Shared geometry: renderer and deterministic score use the same normalized circle.
function G.TrackingInside(s,k,mx,my)
    local x,y=G.Tracking(s,k); return dist(mx,my,x,y)<=s.radius
end
function G.SampleInterval(kind) return kind==10 and 2 or 4 end
function G.PathAt(s,t)
    t=clamp(t,0,s.length)
    for i,v in ipairs(s.segments) do if t<=v.start+v.len or i==#s.segments then local p,q=s.path[i],s.path[i+1]; local f=clamp((t-v.start)/v.len,0,1); return p[1]+(q[1]-p[1])*f,p[2]+(q[2]-p[2])*f end end
end
local function finish(a,k) a.done=true; a.finish=k end
local function feedback(a,k,ok) a.lastGrade=ok and 3 or 0; a.lastGradeTick=k end
-- op 1 space/click, 2 choice, 3 character, 4 backspace, 5 cursor sample, 6 release blade.
function G.Event(a,e)
    local k,op,x,y=e[1],e[2],e[3],e[4]; local s=a.spec
    if a.done then return end
    if op==5 then
        a.mx=x/4095; a.my=y/4095
        if s.kind==10 then a.trackingSample=k end
        if s.kind==11 then
            local X,Y=a.mx,a.my; local prev=a.trace[#a.trace]
            -- Follow the contour in order. Progress is arc length, not cursor speed or FPS.
            if not a.started then
                if dist(X,Y,s.path[1][1],s.path[1][2])>s.radius*2 then return end
                a.started=true; a.lifted=false; a.trace[1]={X,Y,false}; return
            end
            if a.lifted then
                if dist(X,Y,prev[1],prev[2])>s.radius*2 then return end
                a.trace[#a.trace+1]={X,Y,true}; a.lifted=false; return
            end
            local travel=dist(X,Y,prev[1],prev[2]); local n=max(1,math.ceil(travel/0.008))
            for j=1,n do
                local px=prev[1]+(X-prev[1])*j/n; local py=prev[2]+(Y-prev[2])*j/n
                local near,best=math.huge,a.pathProgress
                for i,v in ipairs(s.segments) do
                    if v.start+v.len>=a.pathProgress-0.04 and v.start<=a.pathProgress+0.065 then
                        local p,q=s.path[i],s.path[i+1]; local dx,dy=(q[1]-p[1])*16/9,q[2]-p[2]
                        local t=clamp(((px-p[1])*16/9*dx+(py-p[2])*dy)/(dx*dx+dy*dy),0,1)
                        local D=dist(px,py,p[1]+(q[1]-p[1])*t,p[2]+(q[2]-p[2])*t)
                        if D<near then near=D; best=v.start+t*v.len end
                    end
                end
                local advance=max(0,best-a.pathProgress)
                if near<=s.radius*3 and advance>0 then a.pathProgress=best end
                a.cutLength=a.cutLength+travel/n; a.cutError=a.cutError+min(1,near/(s.radius*2))*travel/n
            end
            a.trace[#a.trace+1]={X,Y,false}
            if a.pathProgress>=s.length-0.012 and dist(X,Y,s.path[1][1],s.path[1][2])<=s.radius*2 then a.pathProgress=s.length; finish(a,k) end
        end
        return
    elseif op==6 and s.kind==11 then a.lifted=true; return end
    if s.kind==3 then
        if op==4 then if #a.typed>0 then table.remove(a.typed) end
        elseif op==3 and #a.typed<#s.chars then a.presses=a.presses+1; a.typed[#a.typed+1]=x; if x~=s.chars[#a.typed] then a.errors=a.errors+1 end end
        if #a.typed==#s.chars then local ok=true; for i,c in ipairs(s.chars) do if a.typed[i]~=c then ok=false; break end end; if ok then finish(a,k) end end
    elseif s.kind==4 and op==1 then
        -- Human clients encode elapsed milliseconds from the first rendered GO frame.
        -- x=0,y=1 is a false start; legacy/bot events use the simulation tick.
        a.reactionMs=y==1 and (x==0 and -1 or x-1) or (k-s.go)*10
        a.reaction=a.reactionMs/10; finish(a,k)
    elseif s.kind==5 and op==1 then
        local q=s.coords[a.index]; if not q then return end
        local ok=dist(x/4095,y/4095,q[1],q[2])<=s.radius
        if ok then a.correct=a.correct+1; a.index=a.index+1; if a.index>8 then finish(a,k) end else a.wrong=a.wrong+1 end; feedback(a,k,ok)
    elseif s.kind==6 and op==2 and k>=s.show then
        a.lastKey=x; local ok=x==s.seq[a.index]; if ok then a.correct=a.correct+1 else a.wrong=a.wrong+1 end; a.index=a.index+1; feedback(a,k,ok); if a.index>s.count then finish(a,k) end
    elseif s.kind==7 and op==2 then
        local q=s.questions[a.index]; if not q then return end; local ok=x==q.answer; if ok then a.correct=a.correct+1 else a.wrong=a.wrong+1 end; a.index=a.index+1; feedback(a,k,ok); if a.index>s.count then finish(a,k) end
    elseif s.kind==8 and op==1 then a.error=abs(k-500); finish(a,k)
    elseif s.kind==13 and op==2 then
        local q=s.questions[a.index]; if not q or x>q.side*q.side then return end
        local ok=x==q.odd; if ok then a.correct=a.correct+1; a.index=a.index+1; if a.index>s.count then finish(a,k) end else a.wrong=a.wrong+1 end; feedback(a,k,ok)
    elseif s.kind==14 and op==2 and k>=s.show and not a.selected[x] then
        a.selected[x]=true; a.index=a.index+1; if s.pattern[x] then a.correct=a.correct+1 else a.wrong=a.wrong+1 end; feedback(a,k,s.pattern[x]); if a.index>s.count then finish(a,k) end
    end
end
function G.Advance(a,to)
    local s=a.spec; to=min(s.steps,max(a.k,to))
    if a.done or s.kind~=10 then a.k=to; return end
    while a.k<to do
        local k=a.k
        if not a.done and a.trackingSample and k-a.trackingSample<10 and G.TrackingInside(s,k,a.mx,a.my) then
            a.score=a.score+1; if a.score>=s.goal then finish(a,k) end
        end
        a.k=k+1
    end
end
function G.Percent(a)
    local s=a.spec; local kind=s.kind; local t=a.finish or s.steps
    if kind<=2 then return basePercent(a) end
    if kind==3 then
        local correct=0; for i,c in ipairs(a.typed) do if c==s.chars[i] then correct=correct+1 end end
        local completion=correct/#s.chars; local accuracy=correct/max(1,#a.typed); local history=1-a.errors/max(1,a.presses)
        local score=pct(100*(0.82*completion+0.10*completion*accuracy+0.08*completion*history)); return a.errors>0 and min(99,score) or score
    elseif kind==4 then return a.reaction and a.reaction>=0 and pct(100*(1-clamp((a.reaction-10)/125,0,1))) or 0
    elseif kind==5 then return pct(85*a.correct/8+(a.done and 15*(1-t/s.steps) or 0)-a.wrong*2)
    elseif kind==6 then return pct(100*a.correct/s.count)
    elseif kind==7 then return pct(85*a.correct/s.count+15*a.correct/s.count*(1-t/s.steps))
    elseif kind==8 then return a.error and pct(100*(1-a.error/220)) or 0
    elseif kind==10 then return pct(85*min(1,a.score/s.goal)+(a.done and 15*(1-t/s.steps) or 0))
    elseif kind==11 then local score=pct(100*a.pathProgress/s.length*(1-0.8*clamp(a.cutError/max(0.001,a.cutLength),0,1))); return a.done and score or min(99,score)
    elseif kind==13 then return pct(85*a.correct/s.count+(a.done and 15*(1-t/s.steps) or 0)-a.wrong*3)
    elseif kind==14 then return pct(100*a.correct/s.count)
    end
    return 0
end
function G.ValidEvents(s,events)
    if type(events)~='table' or #events>G.MaxEvents then return false end
    local last=-1; local prevSample=-100; local perTick=0
    for _,e in ipairs(events) do
        local k,op,x,y=e[1],e[2],e[3],e[4]; if type(k)~='number' or k~=floor(k) or k<last or k<0 or k>=s.steps then return false end
        perTick=k==last and perTick+1 or 1; last=k; if perTick>3 then return false end
        if type(x)~='number' or type(y)~='number' or x<0 or x>4095 or y<0 or y>4095 or x~=floor(x) or y~=floor(y) then return false end
        local kind=s.kind; local ok=(kind==3 and (op==4 or op==3 and (x>=32 and x<=126 or x>=1024 and x<=1279))) or ((kind==4 or kind==5 or kind==8  ) and op==1) or ((kind==6 or kind==7) and op==2 and x>=1 and x<=(kind==6 and 9 or 4)) or ((kind==10 or kind==11) and op==5) or (kind==11 and op==6) or ((kind==13 or kind==14) and op==2 and x>=1 and x<=(kind==13 and 36 or 25))
        if not ok then return false end
        if kind==4 and not ((y==0 and x==0) or (y==1 and x<=2001)) then return false end
        if op==5 then if k-prevSample<G.SampleInterval(kind) then return false end; prevSample=k end
    end
    return true
end
function G.ReplayTrial(s,events)
    if not G.ValidEvents(s,events) then return nil end
    local a=G.New(s); for _,e in ipairs(events) do G.Advance(a,e[1]); G.Event(a,e) end; G.Advance(a,s.steps); return G.Percent(a),a
end
function G.BotTrial(s,seed,skill)
    local r=G.Rng(seed); r(); r(); r(); local events={}; local function ev(k,op,x,y) if k<s.steps then events[#events+1]={floor(k),op,x or 0,y or 0} end end
    local kind=s.kind; local a=G.New(s); local ability=clamp(skill or 0.24,0,1)
    if kind==3 then local k=80; for _,c in ipairs(s.chars) do k=k+floor(25+r()*28); if r()>ability+0.50 then ev(k,3,1072) else ev(k,3,c) end end
    elseif kind==4 then ev(r()<0.12 and s.go-40 or s.go+floor(38+r()*60),1)
    elseif kind==5 then local k=100; for _,q in ipairs(s.coords) do k=k+floor(130+r()*170); if r()<0.38 then ev(k,1,floor(clamp(q[1]+0.09,0,1)*4095),floor(q[2]*4095)); k=k+90 end; ev(k,1,floor(q[1]*4095),floor(q[2]*4095)) end
    elseif kind==6 then for i,n in ipairs(s.seq) do ev(s.show+i*55,2,r()<0.45+ability and n or n%9+1) end
    elseif kind==7 then for i,q in ipairs(s.questions) do ev(i*110,2,r()<0.45+ability and q.answer or q.answer%4+1) end
    elseif kind==8 then ev(500+floor((r()-0.5)*250),1)
    elseif kind==10 or kind==11 then
        for k=0,s.steps-1,G.SampleInterval(kind) do G.Advance(a,k); local x,y
            if kind==10 then x,y=G.Tracking(s,max(0,k-30)); x=x+(r()-0.5)*0.09; y=y+(r()-0.5)*0.11
            else x,y=G.PathAt(s,min(s.length,k/1250*s.length)); if k>0 then x=x+(r()-0.5)*0.02*(1-ability); y=y+(r()-0.5)*0.035*(1-ability) end end
            local e={k,5,floor(clamp(x,0,1)*4095+0.5),floor(clamp(y,0,1)*4095+0.5)}; events[#events+1]=e; G.Event(a,e); if a.done then break end
        end
    elseif kind==13 then local k=50; for _,q in ipairs(s.questions) do k=k+floor(90+r()*140); if r()>ability+0.5 then ev(k,2,q.odd% (q.side*q.side)+1); k=k+40 end; ev(k,2,q.odd) end
    elseif kind==14 then local selected={}; for i=1,s.count do local candidates={}; for j=1,25 do if not selected[j] then candidates[#candidates+1]=j end end; local j=candidates[1+floor(r()*#candidates)]; if r()<0.45+ability then for n=1,25 do if s.pattern[n] and not selected[n] then j=n; break end end end; selected[j]=true; ev(s.show+i*60,2,j) end
    end
    return G.ReplayTrial(s,events)
end
-- Exact timing breaks rounded score ties where speed is explicitly the task. Memory stays tieable.
function G.Compare(s,pa,pb,a,b)
    if not a or not b then return pa,pb end
    if s.kind==4 then
        local A=a.reaction and a.reaction>=0; local B=b.reaction and b.reaction>=0
        if A and not B then return 100,0 elseif B and not A then return 0,100 end
        if A and B and a.reaction~=b.reaction then if a.reaction<b.reaction then return 100,min(99,pb) else return min(99,pa),100 end end
    end
    if s.kind==3 and pa==pb then
        if a.errors~=b.errors and #a.typed==#b.typed then if a.errors<b.errors then if pa<100 then pa=pa+1 else pb=pb-1 end else if pb<100 then pb=pb+1 else pa=pa-1 end end; return pa,pb end
    end
    if pa==pb and (s.kind==3 or s.kind==5 or s.kind==7 or s.kind==10 or s.kind==11 or s.kind==13) and a.finish and b.finish and a.finish~=b.finish and (s.kind~=7 or a.correct==b.correct) then
        if a.finish<b.finish then if pa<100 then pa=pa+1 else pb=pb-1 end else if pb<100 then pb=pb+1 else pa=pa-1 end end
    elseif pa==pb and s.kind==8 and a.error and b.error and a.error~=b.error then if a.error<b.error then pa=min(100,pa+1); if pa==pb then pb=pb-1 end else pb=min(100,pb+1); if pa==pb then pa=pa-1 end end end
    return pa,pb
end
