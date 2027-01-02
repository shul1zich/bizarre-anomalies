-- From bizarre_anomalies/ with LuaJIT, Lua or texlua. No Python dependencies.
function include(k) return dofile('lua/'..k) end
local loads,size=0
file={Read=function(path,realm)
    assert(realm=='LUA')
    loads=loads+1
    local f=assert(io.open('lua/'..path,'rb'))
    local data=f:read('*a')
    f:close()
    size=#data
    return data
end}
local L=include('bizarre/dimension/sv_lexicon.lua')
local A=L.alphabet
assert(L.Users()==0 and loads==0)
collectgarbage('collect')
local base=collectgarbage('count')
local started=os.clock()
local b=L.Acquire()
local b2=L.Acquire()
assert(b==b2 and L.Users()==2)
local slices,worst=0,0
while b.loading do
    local at=os.clock()
    slices=slices+1
    L.Step(b,slices)
    local rows=b.total
    L.Step(b2,slices)
    assert(rows==b2.total)
    worst=math.max(worst,os.clock()-at)
end
local duration=os.clock()-started
local peak=collectgarbage('count')-base
collectgarbage('collect')
local live=collectgarbage('count')-base
assert(b.total>=50000 and loads==1)
local n=0
local tally={}
for prefix,bucket in pairs(b.words) do
for w in pairs(bucket) do
    assert(A.Normalize(w)==w,w)
    n=n+1
    local a,t=A.Head(w)
    assert(a==prefix)
    tally[a]=(tally[a] or 0)+1
    if t then tally[t]=(tally[t] or 0)+1 end
end
end
assert(n==b.total)
for p,c in pairs(tally) do assert(b.count[p]==c,p) end
for p,c in pairs(b.count) do assert(tally[p]==c,p) end
local function listed(words,isWord)
    for word in words:gmatch('%S+') do
        local w=A.Normalize(word)
        local bucket=b.words[A.Head(w)]
        assert((bucket and bucket[w] or false)==isWord,w)
    end
end
listed('стол автомобиль дверь человек оружие здоровье бежать стрелять улыбаться смеяться прыгать нести беречь автомат танцевать телефон ночь читать трава арбуз звонить огонь кровь герой ружьё игра работа танец цена народ одежда змея тарелка камень машина найти вода далёкий слово воздух красивый большой красный опасный деревянный я ты он она оно мы вы они кто что этот тот такой мой твой наш ваш свой себя счастье печь мёд лёд ёж ёлка пила уж',true)
listed('нелюдь еботина щекотка лёжа асимптота аспирант Иван Саша Анна хорошо быстро вчера Ввод нейросеть ебать',true)
listed('столы стола столом столу дверями машины детей кошки говоришь смеялся бежал прыгала пойдём будут больший красивее красивыми красивая красные деревянному руками тебя нас читал Москва Россия Париж ассимптота США СССР НЛО фшрпвмщ',false)
assert(A.Normalize('  ЁжИК  ')=='ежик' and A.Normalize(' Я ')=='я')
for _,raw in ipairs({'','a','ы','ю','Ё','т ест','Дом.','69','пoле','кто-то','123дом','дом\0','\194','\222\223','\255','е\128',string.rep('ю',33)}) do
    assert(A.Normalize(raw)==nil,raw)
end
assert(A.Layout('ghbdtn')=='привет' and A.Layout('VJQ')=='МОЙ')
assert(A.Layout('qjuehn')=='йогурт' and A.Layout('ёж')=='ёж' and A.Layout('vtlm')=='медь')
local g={lexicon=b,answers=0,used={},spent={}}
for w,c in pairs({['Огонь']='н',['Бежать']='т',['Кровь']='в',['Герой']='о',['Ружьё']='е',['Смеяться']='я',['Беречь']='ч',['боксъ']='с',['крысы']='с',['я']='я'}) do
    assert(L.Next(g,A.Normalize(w))==c,w)
end
local function accept(word)
    local result,err=L.Accept(g,word)
    assert(result,word..' '..tostring(err))
    g.prefix=L.Next(g,result)
end
local open={prefix='',used={},answers=0,spent={},lexicon=b}
assert(not L.Accept(open,'ассимптота') and open.answers==0)
assert(L.Accept(open,' Лёжа ')=='лежа')
open.prefix='а'
assert(L.Accept(open,'ааспирант')=='аспирант')
local duplicate,code=L.Accept(open,'аспирант')
assert(not duplicate and code==2)
open.prefix='в'
assert(L.Accept(open,'ввод')=='ввод')
open.prefix='ра'
assert(L.Accept(open,'раработа')=='работа')
g.prefix='а'
for _,w in ipairs({'АВТОМАТ','ТАНЦЕВАТЬ','ТЕЛЕФОН','НОЧЬ','ЧИТАТЬ','ТРАВА','АРБУЗ','ЗВОНИТЬ'}) do accept(w) end
assert(g.prefix=='т' and g.answers==8)
local _,why=L.Accept(g,'телефон')
assert(why==2)
g.prefix='е';accept('Еж')
assert(select(2,L.Accept(g,'ЁЖ'))==2)
g.answers=20
for w,p in pairs({['игра']='ра',['работа']='та',['тарелка']='ка',['машина']='на',['вода']='да',['слово']='во',['танец']='ц',['цена']='на',['народ']='од',['смеяться']='я'}) do
    assert(L.Next(g,w)==p,w)
end
assert(select(2,A.Tail('герой'))=='ро' and select(2,A.Tail('платье'))==nil)
g.spent['ра']=b.count['ра']-15
assert(L.Next(g,'игра')=='ра')
g.prefix='ра';accept('работа')
assert(L.Next(g,'игра')=='а')
g.spent['а']=b.count['а']
local new=L.Next(g,'игра')
assert(new~='а' and L.Unused(g,new)>0)
g.prefix='во'
assert(select(2,L.Accept(g,'вода-воздух'))==1)
assert(select(2,L.Accept(g,'стол'))==3)
assert(select(2,L.Accept(g,'воздухы'))==4)
local rounds=100000
local bench={lexicon=b,answers=0,used={},spent={},prefix='во'}
started=os.clock()
for i=1,rounds do
    local w=assert(L.Accept(bench,'  Воздух '))
    assert(L.Next(bench,w))
    bench.used[w],bench.spent['в'],bench.spent['во'],bench.answers=nil,nil,nil,0
end
local usec=(os.clock()-started)*1e6/rounds
print(('WORD WAR %d words, %d bytes, %.2f ms CPU (%d slices, max %.2f ms), %.0f KiB before GC, %.0f KiB retained, %.2f us per accepted answer + next prefix (%d iterations)'):format(n,size,duration*1000,slices,worst*1000,peak,live,usec,rounds))
L.Release(b)
assert(L.Users()==1 and b2.words['с']['стол'])
L.Release(b2)
assert(L.Users()==0)
local reload=L.Acquire()
assert(reload~=b)
L.Step(reload,1)
L.Release(reload)
assert(L.Users()==0 and loads==2)
