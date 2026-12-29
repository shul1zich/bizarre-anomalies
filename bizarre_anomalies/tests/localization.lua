-- Run from the addon directory with texlua tests/localization.lua.
BZ={Config={HitArc=53,GreenFraction=1/3,YellowFraction=2/3,ZoneMinTravel=130,ZoneMaxTravel=220}}
local env=dofile('tests/fixtures/locale.lua')
local en,ru=env.include('bizarre/locale/en.lua'),env.include('bizarre/locale/ru.lua')
local count=0
local function signature(s)
    local result={}
    for spec in s:gmatch('%%[+%-0-9.]*[sdf]') do result[#result+1]=spec end
    return table.concat(result,' ')
end
for k,t in pairs(en) do
    assert(k:match('^%w+%.[%w_]+$') and type(t)=='string' and t:find('%S'),k)
    assert(type(ru[k])=='string' and ru[k]:find('%S'),'missing RU '..k)
    assert(signature(t)==signature(ru[k]),'format arguments: '..k)
    count=count+1
end
for k in pairs(ru) do assert(en[k],'missing EN '..k) end
for i=1,14 do assert(en['instruction.'..i] and en['trialName.'..i]) end
for i=1,6 do assert(en['pp.order'..i] and en['pp.help'..i]) end
print('BZR dictionary pairs and format signatures:',count)
local function lang(code) assert(BZ.Language()==code and BZ.L('menu.title')==(code=='ru' and ru or en)['menu.title']) end
lang('ru')
env.gameLanguage(nil); lang('en')
for _,game in ipairs({'','invalid','uk','fr','zh-CN','en','russian',false}) do env.gameLanguage(game); lang('en') end
env.gameLanguage('RU'); lang('ru')
local cell={SetText=function(self,text) self.value=text end}
local group=BZ.Words('pp')
BZ.BindText(cell,'SetText','doors.started',7,38)
local sw={BZInstructions='weapon.wou',InfoMarkup='old'}
local live={BZInstructions='weapon.mirror',InfoMarkup='old'}
local tuning={BZInstructions='weapon.inverse',InfoMarkup='old'}
env.stored={weapon_bz_wou=sw,weapon_bz_inverse=tuning}; env.live={live}
BZ.SetLanguage('en'); lang('en')
assert(cell.value==en['doors.started']:format(7,38) and group.immortal=='Immortal')
assert(sw.Instructions==en['weapon.wou'] and live.Instructions==en['weapon.mirror'] and not sw.InfoMarkup and not live.InfoMarkup)
assert(tuning.Instructions==en['weapon.inverse'] and not tuning.InfoMarkup)
env.gameLanguage('ru'); lang('en')
env.load(); lang('en')
env.manualChoice('ru'); env.gameLanguage('es'); lang('ru')
BZ.SetLanguage('auto'); lang('en')
env.manualChoice('bad'); lang('en')
env.gameLanguage('ru'); lang('ru')
assert(env.writes==0)
-- Temporarily drop a Russian entry in a private loader to exercise real fallback.
local main=assert(loadfile('lua/bizarre/locale/cl_main.lua','t',setmetatable({
    include=function(file)
        local d=env.include(file)
        if file:match('/ru%.lua$') then d['menu.title']=nil; d['pp.lock']=nil end
        return d
    end, BZ={},CreateClientConVar=function() return {GetString=function() return 'ru' end} end,
    GetConVar=function() end, cvars={AddChangeCallback=function() end},hook={Add=function() end},net={Receive=function() end}
},{__index=_G})))
local _,fallback=debug.getupvalue(main,1)
main()
assert(fallback.BZ.L('menu.title')==en['menu.title'] and fallback.BZ.Words('pp').lock==en['pp.lock'])
local player={IsBot=function() return false end}
for _,code in ipairs({'en','ru'}) do
    BZ.SetLanguage(code)
    local d=code=='en' and en or ru
    BZ.Notify(player,'mirror.established','Пётр 100%')
    assert(env.lines[#env.lines]==d['mirror.established']:format('Пётр 100%'))
    BZ.Console(player,'woud.armed','misfire',{key='woud.fire'},3.5)
    assert(env.lines[#env.lines]==d['woud.armed']:format('misfire',d['woud.fire'],3.5))
    BZ.Console(player,'woud.armedThird','friendly_fire',23,2.1)
    assert(env.lines[#env.lines]==d['woud.armedThird']:format('friendly_fire',23,2.1))
end
assert(env.writes==6)
print('Automatic language, preferences, fallback, live weapon descriptions and event packets OK')
include=env.include
Color=function(...) return {...} end
include('bizarre/sh_neural_games.lua')
include('bizarre/sh_neural_trials.lua')
local G=BZ.NeuralGames
G.Colors={}
include('bizarre/cl_neural_trials.lua')
local seen,n={},0
for seed=1,250000,239 do
    local spec=G.Spec(3,seed,1)
    local id=spec.phraseID
    if not seen[id] then
        seen[id]=true; n=n+1
        local key='typing.'..id
        local a,b=G.Chars(en[key]),G.Chars(ru[key])
        assert(a and b and #a==#b and #b==#spec.chars and ru[key]==spec.phrase,key)
        for _,mode in ipairs({'en','ru','mixed'}) do
            local events={}
            BZ.SetLanguage(mode=='ru' and 'ru' or 'en')
            for i=1,#a do
                if mode=='mixed' and i==15 then BZ.SetLanguage('ru') end
                local encoded=G.TranslateKey(spec,i,BZ.Language()=='ru' and b[i] or a[i])
                assert(encoded==b[i] and G.TranslateKey(spec,i,encoded)==(BZ.Language()=='ru' and b[i] or a[i]))
                if a[i]~=b[i] and BZ.Language()=='en' then assert(G.TranslateKey(spec,i,b[i])~=b[i]) end
                events[i]={i*9,3,encoded,0}
            end
            local score,result=G.ReplayTrial(G.Spec(3,seed,1),events)
            assert(score==100 and result.done and result.errors==0,key)
            table.insert(events,1,{2,4,0,0}); table.insert(events,1,{1,3,33,0})
            local _,fixed=G.ReplayTrial(spec,events)
            assert(fixed.done and fixed.errors==1)
        end
    end
end
assert(n==20)
print('TYPE RACE: all 20 prompts, EN, RU and mid-round switch, correct and corrected replay OK')

-- Fitting should preserve the screen-space anchor and leave the matrix stack empty.
local draws=0
draw={SimpleText=function(_,_,x,y)
    assert(x==71 and y==91)
    draws=draws+1
end}
env.width=function() return 300 end
BZ.DrawLabel(90,BZ.L('menu.title'),'Roboto',71,91,{})
assert(env.scale==.3 and not env.pushed)
env.width=function() return 70 end
BZ.DrawLabel(90,BZ.L('menu.title'),'Roboto',71,91,{})
assert(draws==2 and not env.pushed)
print('HUD fitting and anchor OK')
