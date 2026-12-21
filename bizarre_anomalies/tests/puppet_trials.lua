-- Run from addon root with lua / texlua. No GMod APIs needed.
BZ={Config={HitArc=53,GreenFraction=1/3,YellowFraction=2/3,ZoneMinTravel=130,ZoneMaxTravel=220}}
dofile('tests/fixtures/locale.lua')
function include(name) return dofile('lua/'..name) end

dofile('lua/bizarre/sh_neural_games.lua'); dofile('lua/bizarre/sh_neural_trials.lua'); dofile('lua/bizarre/sh_neural_boards.lua')
local G=BZ.NeuralGames
local runs=0; local shapes={}; local scores={}; local samples={}
local function xy(x,y) return math.floor(x*4095+0.5),math.floor(y*4095+0.5) end
for seed=1,160 do
    local bag=G.Bag(seed*8719); local seen={}; assert(#bag==10)
    for _,v in ipairs(bag) do assert(not seen[v] and v>=1 and v<=G.Count); seen[v]=true end; assert(seen[1] and seen[2])
    for kind=1,G.Count do
        local s=G.Spec(kind,seed*123123,1+seed%10); assert(s.steps<4096)
        if not G.IsBoard(kind) then
            local pa,a
            if kind<=2 then pa,a=G.Replay(s,G.BotEdges(s,seed*3,0.24)) else pa,a=G.BotTrial(s,seed*3,0.24) end
            assert(pa and pa>=0 and pa<=100 and a, 'bot kind '..kind); runs=runs+1
            scores[kind]=(scores[kind] or 0)+pa; samples[kind]=(samples[kind] or 0)+1
            if kind==11 then
                local e={}; for k=0,1200,4 do local x,y=G.PathAt(s,s.length*k/1200); x,y=xy(x,y); e[#e+1]={k,5,x,y} end
                local score,sim=G.ReplayTrial(s,e); assert(score>=96 and sim.done, 'perfect SCALPEL '..seed..' '..score..' '..sim.pathProgress/s.length); shapes[s.shape]=true
                -- Jump to the far side after lifting must not advance.
                local sx,sy=xy(G.PathAt(s,0)); local ex,ey=xy(G.PathAt(s,s.length*0.5)); local _,cut=G.ReplayTrial(s,{{0,5,sx,sy},{4,6,0,0},{8,5,ex,ey},{12,5,ex,ey}}); assert(cut.pathProgress==0)
            elseif kind==13 then
                local e={}; for i,q in ipairs(s.questions) do e[i]={i*100,2,q.odd,0} end; local score,sim=G.ReplayTrial(s,e); assert(score>90 and sim.done)
            elseif kind==14 then
                local e={}; for i=1,25 do if s.pattern[i] then e[#e+1]={s.show+#e*20,2,i,0} end end; local score,sim=G.ReplayTrial(s,e); assert(score==100 and sim.done)

            end
        end
    end
end
for i=1,4 do assert(shapes[i]) end
for i=1,G.Count do if scores[i] then print(G.Names[i],string.format('bot mean %.1f',scores[i]/samples[i])) end end
print('Bot replays:',runs,'; plus 480 deterministic scenario checks')
-- Mine secrecy model, collision, ownership, no numbers on safe terrain; five-point control cap.
local m=G.BoardNew(9,1,0); assert(G.BoardMove(m,1,1,0)); assert(not G.BoardMove(m,1,2,0)); assert(G.BoardMove(m,2,1,0)); assert(m.placing and m.collision and not m.mines[1] and m.serial==2)
assert(G.BoardMove(m,1,1,1)); assert(G.BoardMove(m,2,16,1)); assert(not m.placing and not G.BoardLegal(m,1,1)); assert(not G.BoardMove(m,2,3,2)); assert(G.BoardMove(m,1,2,2)); assert(not G.BoardMove(m,2,2,2)); assert(G.BoardMove(m,2,1,3)); assert(m.done and m.loser==2); local a,b=G.BoardFinish(m,m.loser); assert(a==100 and b==0)
for r=1,10 do local c,_,d=G.Control(50,100,0,r,9); assert(c==55 and d==5) end
-- A closed area, diagonal-only touching forbidden, no stealing occupied cells, blocked turn handling.
local cells={[25]=2}; for _,i in ipairs({7,8,9,12,14,17,18,19}) do cells[i]=1 end; local fill=G.BoardFill(cells,1); assert(#fill==1 and cells[13]==1)
local edge={[25]=2,[2]=1,[6]=1}; assert(#G.BoardFill(edge,1)==1 and edge[1]==1)
local t=G.BoardNew(12,1,0); assert(not G.BoardLegal(t,1,7)); assert(G.BoardLegal(t,1,2)); assert(not G.BoardLegal(t,1,25)); assert(G.BoardMove(t,1,2,0)); assert(t.turn==2)
math.randomseed(8921)
local territoryTies=0
for kind=9,12,3 do
    for run=1,500 do
        local board=G.BoardNew(kind,1+run%2,0); local other=G.BoardNew(kind,1,0); local time=0
        for i=1,70 do
            if board.done then break end
            local role=board.placing and (board.mines[1] and 2 or 1) or board.turn; local choices=G.BoardChoices(board,role); assert(#choices>0)
            time=time+0.1; assert(G.BoardMove(board,role,choices[math.random(#choices)],time)); assert(board.serial<64)
        end
        assert(board.done and other.moves==0 and other.serial==1 and not other.mines[1]); local a,b=G.BoardFinish(board,board.loser); assert(a+b==100); if kind==12 then local n=0; for _ in pairs(board.cells) do n=n+1 end; assert(n==25 and board.moves<=23); if a==b then territoryTies=territoryTies+1 end end
    end
end
print('1000 board runs + isolation, collision, closure, legal moves, mine control cap: OK')

assert(territoryTies==0); print('Territory full-board draws:',territoryTies,'/ 500')
assert(G.Count==14 and not pcall(G.Spec,15,1,1))
for seed=1,40 do
    local s=G.Spec(10,seed,10); local e={}; for k=0,s.steps-1,2 do local x,y=G.Tracking(s,k); assert(G.TrackingInside(s,k,x,y)); assert(not G.TrackingInside(s,k,x+s.radius*9/16*1.01,y)); x,y=xy(x,y); e[#e+1]={k,5,x,y} end
    local score,sim=G.ReplayTrial(s,e); assert(score>=90 and sim.done)
    local a=G.New(s); G.Advance(a,s.steps); assert(a.score==0)
end
print('Tracking geometry, 50 Hz replay, no-input behavior: OK')
