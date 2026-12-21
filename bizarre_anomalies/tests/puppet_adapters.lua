-- Mocked adapter tests. No real engine, GPU, network or Z-City runtime.
BZ={Config={HitArc=53,GreenFraction=1/3,YellowFraction=2/3,ZoneMinTravel=130,ZoneMaxTravel=220},Puppet={},PuppetConfig={Class='weapon_bz_puppet',FinalPause=3}}
dofile('tests/fixtures/locale.lua')
function include(name) return dofile('lua/'..name) end

dofile('lua/bizarre/sh_neural_games.lua'); dofile('lua/bizarre/sh_neural_trials.lua'); dofile('lua/bizarre/sh_neural_boards.lua')
local G=BZ.NeuralGames
local now=0; function CurTime() return now end; function SysTime() return now end; function IsValid(v) return type(v)=='table' and not v.invalid end
function math.Rand(a,b) return (a+b)/2 end; function math.Clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function noop() end
local receives,packets={},{}; local writing,reading,readAt
net={Receive=function(n,f) receives[n]=f end,Start=function(n) writing={name=n,fields={}} end,Send=function(p) writing.player=p; packets[#packets+1]=writing end,SendToServer=function() packets[#packets+1]=writing end}
function net.WriteUInt(v,b) assert(type(v)=='number' and v>=0 and v<2^b and v==math.floor(v)); writing.fields[#writing.fields+1]={v,b} end
function net.WriteBool(v) assert(type(v)=='boolean'); writing.fields[#writing.fields+1]={v,1} end
function net.WriteFloat(v) assert(type(v)=='number'); writing.fields[#writing.fields+1]={v,32} end
function net.ReadUInt(b) readAt=readAt+1; local v=reading[readAt]; assert(type(v)=='number' and v>=0 and v<2^b); return v end
util={AddNetworkString=noop}; hook={Add=noop}; concommand={Add=noop}
dofile('lua/bizarre/sv_puppet.lua')
local function up(f,n) for i=1,100 do local k,v=debug.getupvalue(f,i); if not k then break end; if k==n then return v end end; error('upvalue '..n) end
local receive=receives.bz_pm_board_move; local byPlayer=up(receive,'byPlayer'); local move=up(receive,'boardMove'); local boardSend=up(move,'boardSend')
local function player() return {IsPlayer=function() return true end,IsBot=function() return false end} end
local function session(id,kind) local a,b=player(),player(); local s={id=id,a=a,b=b,phase=1,round=1,spec={kind=kind},start=0,board=G.BoardNew(kind,1,0),results={}}; byPlayer[a]=s; byPlayer[b]=s; return s end
local a,b=session(1,9),session(2,12)
local function click(s,p,i,serial,id) reading={id or s.id,s.round,serial or s.board.serial,i}; readAt=0; receive(48,p) end
now=0.2; click(a,a.a,4); assert(a.board.mines[1]==4 and not a.board.mines[2]); assert(#packets==2)
-- Actual packet schema: only recipient's own mine at field 10. Opponent's hidden coordinate never enters the public cells.
assert(packets[1].fields[10][1]==4 and packets[2].fields[10][1]==0)
for i=13,#packets[1].fields do assert(packets[1].fields[i][1]==0 and packets[2].fields[i][1]==0) end
click(a,a.b,15); assert(not a.board.placing); assert(packets[#packets-1].fields[10][1]==4 and packets[#packets].fields[10][1]==15)
click(a,a.a,15,1); assert(not a.board.done); click(a,a.b,4); assert(not a.board.done); click(b,b.a,2); assert(b.board.cells[2]==1 and not a.board.cells[2]); click(a,a.a,15); assert(a.board.done and a.results[a.a]==0 and a.results[a.b]==100)
assert(not b.board.done and b.board.turn==2)
print('Server net adapter: recipient-specific mines, packet width, stale serial, turn, independent sessions, result: OK')
-- Mock client render and input. Validate finite geometry and all renderer branches.
local W,H=1920,1080; function ScrW() return W end; function ScrH() return H end
function Color(r,g,b,a) assert(r==r and g==g and b==b and (a==nil or a==a)); return {r=r,g=g,b=b,a=a or 255} end
local function finite(n) assert(type(n)=='number' and n==n and math.abs(n)<1e8) end
local function geom(...) for i=1,select('#',...) do finite(select(i,...)) end end
local texts={}; surface={SetDrawColor=noop,DrawRect=geom,DrawLine=geom,DrawOutlinedRect=geom,DrawPoly=function(t) for _,v in ipairs(t) do geom(v.x,v.y) end end,PlaySound=noop,SetFont=noop,GetTextSize=function(t) return #t*9,24 end}
draw={NoTexture=noop,RoundedBox=function(r,x,y,w,h,c) geom(r,x,y,w,h) end,SimpleTextOutlined=function(t,f,x,y,c) geom(x,y); texts[#texts+1]=t end,SimpleText=function(t,f,x,y,c) geom(x,y) end}
TEXT_ALIGN_CENTER=1; TEXT_ALIGN_LEFT=0
local mouseX,mouseY,mouseDown=0,0,false; local keys={}; local cursor=false
KEY_SPACE=1; KEY_1=10; KEY_PAD_1=30; KEY_A=50; KEY_D=51; MOUSE_LEFT=1
input={IsKeyDown=function(k) return keys[k] or false end,IsMouseDown=function() return mouseDown end}
gui={MousePos=function() return mouseX,mouseY end,EnableScreenClicker=function(v) cursor=v end}; vgui={CursorVisible=function() return cursor end}
dofile('lua/bizarre/cl_neural_games.lua'); dofile('lua/bizarre/cl_neural_trials.lua')
local function board(kind)
    local c={}; for i=1,G.BoardCount(kind) do c[i]=0 end
    if kind==12 then c[1]=1; c[G.BoardCount(kind)]=2 end
    return {serial=1,turn=1,deadline=10,done=false,loser=0,placing=kind==9,collision=false,own=0,last=0,moves=0,cells=c,animations={}}
end
local draws=0
for _,res in ipairs({{1920,1080},{1280,720},{1366,768},{800,600},{3440,1440},{2560,1080},{1024,768}}) do
    W,H=res[1],res[2]; local sc=math.min(H/1080,W/1280)
    for kind=1,G.Count do
        local sp=G.Spec(kind,56567,5); local r={role=1,session=10,number=1,sim=G.New(sp),start=1,events={},board=G.IsBoard(kind) and board(kind) or nil}
        local function render(t) now=t; if kind<=2 then G.Draw(r.sim,50,100,W*0.75,H*0.4,sc,'Test',t*100) else G.DrawTrial(r,'Test',sc) end; draws=draws+1 end
        render(0); render(1.2); render(3.2)
        if G.IsBoard(kind) then r.board.placing=false; r.board.own=kind==9 and 4 or 0; r.board.cells[5]=2; r.board.animations[5]=3; r.board.last=5; render(3.1); r.board.done=true; r.board.loser=kind==9 and 2 or 0; render(3.8)
        elseif kind>2 then local _,sim=G.BotTrial(sp,111,0.24); r.sim=sim; r.timedOut=not sim.done; render(1+sp.steps/100+0.2) end
    end
end
-- Blind phase output is static; no ticks, text countdown, or visible clock hand.
local r={role=1,sim=G.New(G.Spec(8,44,1)),start=0,events={}}; texts={}; now=3; G.DrawTrial(r,'Test',1); local first=table.concat(texts,'|'); texts={}; now=4.5; G.DrawTrial(r,'Test',1); assert(first==table.concat(texts,'|') and not first:find('3%.00') and not first:find('4%.50'))
-- A locally selected mine highlights immediately and sends the 48-bit round-tagged command.
W,H=1920,1080; now=1; r={role=1,session=10,number=1,sim=G.New(G.Spec(9,4,1)),start=0,events={},board=board(9)}; mouseDown=false; G.TickTrial(r,false); assert(cursor)
local x,y,w,h=G.Field(); local side=math.min(w/6,h/5.25); local gap=side*0.075; mouseX=x+w/2-(side*4+gap*3)/2+side/2; mouseY=y+h/2-(side*4+gap*3)/2+side/2; mouseDown=true; G.TickTrial(r,false); assert(r.localMine==1 and packets[#packets].name=='bz_pm_board_move'); local bits=0; for _,v in ipairs(packets[#packets].fields) do bits=bits+v[2] end; assert(bits==48)
G.ReleaseInput(r); assert(not cursor)
print('Client mocks:',draws,'renderer calls / 7 resolutions; static blind phase, local mine click and cursor cleanup: OK')
-- Run the real StartCommand handler at control thresholds. Fake body/weapon, no engine physics.
local command=up(up(BZ.Puppet.Begin,'startHooks'),'command')
function Angle(p,y,r) return {p=p,y=y,r=r} end
BZ.Body=function(p) return p end
local function actor() local p=player(); p.Alive=function() return true end; p.GetActiveWeapon=function() return nil end; return p end
IN_JUMP=2; IN_ATTACK=1
local cmd={ClearMovement=noop,ClearButtons=noop,SetImpulse=noop,SetViewAngles=function(self,ang) self.angle=ang end,SetForwardMove=noop,SetSideMove=noop,AddKey=noop}
local function chaos(power,final)
    local a,b=actor(),actor(); local s={a=a,b=b,phase=1,control=power,angle=Angle(0,0,0),chaosAt=0,finalWinner=final and 1 or nil,finalAt=final and 3 or nil}; byPlayer[a]=s; byPlayer[b]=s
    local maxdelta,travel,peak=0,0,0; local prev=s.angle.y
    math.randomseed(882)
    for i=0,(final and 197 or 300) do now=i/66; command(b,cmd)
        local diff=math.abs((cmd.angle.y-prev+180)%360-180); assert(s.chaos.snap==(final==true)); maxdelta=math.max(maxdelta,diff); travel=travel+diff; prev=cmd.angle.y; peak=math.max(peak,math.abs(prev))
        assert(cmd.angle.p>=-(final and 87 or 72) and cmd.angle.p<=(final and 87 or 72))
    end
    return maxdelta,travel,peak
end
local ld,lt,lp=chaos(20); local md,mt,mp=chaos(50); local hd,ht,hp=chaos(75); local fd,ft,fp=chaos(100,true); local nd,nt,np=chaos(100,false)
assert(ld<2 and md<3 and hd<3 and fd>100 and lt<mt and mt<ht and ht<ft and lp<mp and mp<hp and hp<fp and nd<4 and np<fp)
print('Camera max yaw per command / total travel / peak:',ld,lt,lp,md,mt,mp,hd,ht,hp,fd,ft,fp)
-- Actual client receiver round-tag checks and decoding of a packet emitted above.
function CreateClientConVar() return {GetFloat=function() return 1 end} end
function net.ReadBool() readAt=readAt+1; assert(type(reading[readAt])=='boolean'); return reading[readAt] end
function net.ReadFloat() readAt=readAt+1; return reading[readAt] end
dofile('lua/bizarre/cl_puppet.lua')
local function setUp(f,n,value) for i=1,100 do local k=debug.getupvalue(f,i); if not k then break end; if k==n then debug.setupvalue(f,i,value); return end end; error('upvalue '..n) end
local client=receives.bz_pm_board_state; local round={role=1,number=1,sim=G.New(G.Spec(9,4,1)),start=0,events={}}
setUp(client,'state',{id=1}); setUp(client,'round',round)
local function decode(packet) reading={}; for _,field in ipairs(packet.fields) do reading[#reading+1]=field[1] end; readAt=0; client() end
decode(packets[1]); assert(round.board.own==4 and round.board.placing and readAt==#reading)
decode(packets[3]); assert(round.board.own==4 and not round.board.placing and round.board.cells[15]==0)
local old=round.board; decode(packets[5]); assert(round.board==old) -- unrelated session
print('Client real board receiver: own-only state, placement transition, unrelated session ignored: OK')

-- Live tracking cursor feedback follows current GUI position even between recorded samples.
local sounds=0; surface.PlaySound=function() sounds=sounds+1 end
local originalLine=surface.DrawLine; local lines={}; surface.DrawLine=function(...) originalLine(...); lines[#lines+1]={...} end
local sp=G.Spec(10,1234,10); r={role=1,sim=G.New(sp),start=0,events={}}; now=1; local X,Y=G.Tracking(sp,100); x,y,w,h=G.Field(); mouseX=x+X*w; mouseY=y+Y*h; G.TickTrial(r,false); G.DrawTrial(r,'Test',1)
local function hasMark() local px,py=x+X*w,y+Y*h; for _,l in ipairs(lines) do if math.abs(l[1]-(px-5))<0.0001 and math.abs(l[2]-py)<0.0001 and math.abs(l[3]-(px-1))<0.0001 then return true end end return false end
assert(hasMark() and sounds==0); mouseX=x+(X+sp.radius*9/16*1.2)*w; lines={}; G.DrawTrial(r,'Test',1); assert(not hasMark() and sounds==0); mouseX=x+X*w; lines={}; G.DrawTrial(r,'Test',1); assert(hasMark() and sounds==0); G.ReleaseInput(r)
print('Tracking live cursor vs stale recorded sample, immediate marker and silence: OK')

-- Territory uses the same board size on server and client; verify real packet decoding.
setUp(client,'state',{id=2}); local territory={role=1,number=1,sim=G.New(G.Spec(12,4,1)),start=0,events={}}; setUp(client,'round',territory)
local packet; for _,p in ipairs(packets) do if p.name=='bz_pm_board_state' and p.fields[1][1]==2 and p.player==b.a then packet=p end end
assert(packet and #packet.fields==12+25); decode(packet); assert(#territory.board.cells==25 and territory.board.cells[25]==2 and territory.board.cells[2]==1 and readAt==#reading)
print('Territory server/client 25-cell packet: OK')

-- Target hit produces the check at the click, not a whole-panel flash; it expires.
sp=G.Spec(5,44,1); r={role=1,sim=G.New(sp),start=0,events={}}; now=1; mouseDown=false; G.TickTrial(r,false)
x,y,w,h=G.Field(); local target=sp.coords[1]; mouseX=x+target[1]*w; mouseY=y+target[2]*h; now=1.1; mouseDown=true; G.TickTrial(r,false); assert(r.sim.correct==1 and #r.fx==1 and r.fx[1].ok)
lines={}; G.DrawTrial(r,'Test',1); local fx=r.fx[1]; local px,py=x+fx.x*w,y+fx.y*h; local mark=false; for _,l in ipairs(lines) do if math.abs(l[1]-(px-6))<0.0001 and math.abs(l[2]-py)<0.0001 and math.abs(l[3]-(px-1))<0.0001 then mark=true end end; assert(mark)
now=1.6; G.DrawTrial(r,'Test',1); assert(#r.fx==0); G.ReleaseInput(r); print('Target hit check at click, next target immediate, FX expiry: OK')

-- The first actually drawn lights-out frame, not the predicted tick, starts the clock.
local reactionSpec=G.Spec(4,777,1)
local goAt=reactionSpec.go/100
local function reactionRound() return {sim=G.New(reactionSpec),start=0,events={}} end
local r1=reactionRound(); now=goAt+0.037; G.DrawTrial(r1,'Test',1); assert(r1.goShownAt==now)
now=now+0.237; assert(G.PressReaction(r1,false)); assert(r1.sim.reactionMs==237 and #r1.events==1)
assert(not G.PressReaction(r1,false)); local score,replay=G.ReplayTrial(reactionSpec,r1.events); assert(score and replay.reactionMs==237)
local r2=reactionRound(); now=goAt+0.041; G.DrawTrial(r2,'Test',1); now=now+0.243; assert(G.PressReaction(r2,false)); assert(r2.sim.reactionMs==243)
local pa,pb=G.Compare(reactionSpec,score,G.Percent(r2.sim),replay,r2.sim); assert(pa>pb)
local r3=reactionRound(); now=goAt+0.001; assert(G.PressReaction(r3,false)); assert(r3.sim.reactionMs==-1 and G.Percent(r3.sim)==0)
print('FALSE START: rendered GO timestamp, 237 vs 243 ms, replay, pre-render false start: OK')
