-- Simulated client clocks, hook replacement, entity replication and packets.
-- Deliberately no assertion about what Source renders or mixes.
CLIENT=true; BZ={}
local checks,clock=0,30
local function check(ok,msg) checks=checks+1;assert(ok,msg) end
local function no() return false end
local function noop() end
local function yes() return true end
function RealTime() return clock end
CurTime=RealTime
function RealFrameTime() return 1/60 end
function ScrW() return 1920 end
function ScrH() return 1080 end
function Color(...) return {...} end
function DynamicLight() return {} end
function IsValid(e) return e~=nil end
function ErrorNoHalt(e) error(e) end
math.Round=function(x) return math.floor(x+.5) end
math.Clamp=function(x,l,h) return math.min(h,math.max(l,x)) end
math.NormalizeAngle=function(a) return (a+180)%360-180 end
math.Approach=function(x,t,d) return x+math.Clamp(t-x,-d,d) end
bit={bor=function(...) local r=0;for _,k in ipairs({...}) do r=r|k end;return r end,band=function(a,b) return a&b end}
for i,k in ipairs({'IN_ATTACK','IN_ATTACK2','IN_RELOAD','IN_USE','IN_DUCK','IN_JUMP','IN_FORWARD','IN_BACK','IN_MOVELEFT',
    'IN_MOVERIGHT','IN_SPEED','IN_WALK'}) do _G[k]=1<<i end
local V={};V.__index=V
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__mul(a,n) return Vector(a.x*n,a.y*n,a.z*n) end
function V.__unm(a) return a*(-1) end
function V:DistToSqr(b) local v=self-b;return v.x^2+v.y^2+v.z^2 end
vector_up=Vector(0,0,1)
function Angle(p,y,r)
    return {p=p,y=y,r=r,Forward=function(self) return Vector(math.cos(math.rad(self.y)),math.sin(math.rad(self.y))) end,
        Up=function() return vector_up end,Right=function() return Vector(0,-1,0) end}
end
angle_zero=Angle(0,0,0)
local oldScene,oldPost,oldView=function() return 'world' end,function() return 'effects' end,function() return 'camera' end
local commands={}
concommand={Add=function(k,fn) commands[k]=fn end}
local hooks={RenderScene={jopa=oldScene},RenderScreenspaceEffects={homigrad=oldPost},CalcView={['homigrad-view']=oldView}}
hook={GetTable=function() return hooks end,Add=function(k,n,f) hooks[k]=hooks[k] or {};hooks[k][n]=f end,
    Remove=function(k,n) hooks[k][n]=nil end}
local function run(k,...) return hooks[k]['BZ.Pocket'](...) end
local readers,inbox,packet,sent={},{},nil,{}
local function read() return table.remove(inbox,1) end
local function write(x) packet[#packet+1]=x end
net={Receive=function(k,f) readers[k]=f end,Start=function(k,lossy) packet={k,lossy=lossy} end,
    SendToServer=function() sent[#sent+1]=packet end,WriteUInt=write,WriteInt=write,WriteBool=write,WriteVector=write,
    ReadUInt=read,ReadVector=read,ReadBool=read,ReadString=read}
local function recv(k,...) inbox={...};readers['bz_pd_'..k]() end
local lp={Alive=yes,IsTyping=no,SetDSP=noop,ConCommand=noop}
function LocalPlayer() return lp end
local entities={}
function Entity(i) return entities[i] end
local function actor(uid,x)
    return {uid=uid,pos=Vector(x,0,1504),IsPlayer=yes,IsDormant=function(b) return b.dormant end,UserID=function(b) return b.uid end,
        EyePos=function(b) return b.pos+vector_up*64 end,WorldSpaceCenter=function(b) return b.pos+vector_up*36 end}
end
function BZ.Body(b) return b.rag or b end
local a,b=actor(553,-250),actor(880,250)
entities[3],entities[4]=a,b
local view,boxes,alpha,plays=nil,0,0,0
gui={IsGameUIVisible=no};vgui={CursorVisible=no}
render={SetColorMaterial=noop,DrawBox=function() boxes=boxes+1 end,
    RenderView=function(v) view=v;run('PostDrawOpaqueRenderables',false,false) end}
surface={SetDrawColor=function(_,_,_,n) alpha=n end,DrawRect=noop}
sound={Play=function() plays=plays+1 end}
dofile('lua/bizarre/dimension/sh_config.lua')
dofile('lua/bizarre/dimension/cl_view.lua')
local D=BZ.Dimension
local function step(dt) clock=clock+dt;run('Think') end
local function invite(n,first)
    recv('state',n,0,Vector(0,0,1500),1000,first,3,553,4,880)
end
local function enter(n)
    recv('state',n,1)
    recv('pulse',n,false)
    step(.16);run('PostRenderVGUI');check(alpha>120 and alpha<135)
    step(.18);check(D.view and hooks.RenderScene.jopa(nil,nil,88)==true)
    check(view.drawhud==false and view.dopostprocess==false and view.fov==88)
    check(hooks.RenderScreenspaceEffects.homigrad()==true)
end
local function clear()
    check(not D.view and not next(hooks.Think) and not next(hooks.PostRenderVGUI))
    check(not next(hooks.CreateMove) and not next(hooks.PlayerBindPress) and not next(hooks.PostDrawOpaqueRenderables))
    check(hooks.CalcView['homigrad-view']==oldView and hooks.RenderScreenspaceEffects.homigrad==oldPost)
end
invite(11,true)
b.dormant=true;step(.2);check(#sent==0)
b.dormant=false;b.uid=123;step(.2);check(#sent==0)
b.uid=880;b.pos.z=4;step(.2);check(#sent==0)
b.pos.z=1504;step(.2);check(#sent==1 and sent[1][3] and sent[1][2]==11 and not D.view)
enter(11)
check(boxes==6 and view.origin.x==-327 and view.origin.z==1581)
a.pos.x=-480;hooks.RenderScene.jopa();check(view.origin.x==-495,'wall clipping')
a.rag=actor(0,-180);hooks.RenderScene.jopa();check(view.origin.x==-257 and view.origin.z==1562)
a.rag=nil;a.pos.x=-250
step(1.05);check(sent[#sent][4] and sent[#sent][5]==view.origin)
local cmd={keys=IN_ATTACK|IN_JUMP,move=340,GetButtons=function(c) return c.keys end,GetMouseX=function() return 50 end,
    GetMouseY=function() return 100 end,GetForwardMove=function(c) return c.move end,GetSideMove=function() return 5 end,
    ClearButtons=function(c) c.keys=0 end,ClearMovement=function(c) c.move=0 end,SetImpulse=noop,CommandNumber=function() return 19 end}
run('CreateMove',cmd)
local pkt=sent[#sent]
check(pkt[1]=='bz_pd_input' and not pkt.lossy and pkt[3]==1 and pkt[4]==200 and pkt[5]==-100 and pkt[6]==340)
check(pkt[8]==IN_ATTACK|IN_JUMP and cmd.move==0 and cmd.keys==0)
run('CreateMove',cmd);check(sent[#sent][8]==0 and not sent[#sent].lossy)
step(.04);run('CreateMove',cmd);check(sent[#sent].lossy)
local sentBefore=#sent
check(run('PlayerBindPress',lp,'hg_kick',true) and #sent==sentBefore)
check(run('PlayerBindPress',lp,'fake',true) and sent[#sent][3]==2)
check(not commands.bz_dimension_kick)
commands.bz_dimension_fake();check(sent[#sent][3]==2)
check(run('EntityEmitSound',{Pos=Vector()})==false)
recv('sfx',11,'impact.wav',a.pos,75,100,255);recv('sfx',12,'other.wav',a.pos,75,100,255)
check(plays==1)
recv('pulse',11,true);cmd.keys=IN_ATTACK;cmd.move=520;step(.04);run('CreateMove',cmd)
check(sent[#sent][8]==0 and sent[#sent][6]==0)
recv('state',10,3);check(D.view)
recv('state',11,2);step(.33);run('PostRenderVGUI');check(alpha==255)
recv('state',11,3);step(.35);clear();check(hooks.RenderScene.jopa==oldScene)
invite(12,false);step(.2);enter(12);check(view.origin.x==327)
step(4.5);clear();check(sent[#sent][1]=='bz_pd_ready' and sent[#sent][3]==false)
invite(13,true);step(.2);enter(13);run('PreCleanupMap');clear()
-- Use the server's actual spacing and all four negotiated dimensions.
for i,side in ipairs({1000,768,512,384}) do
    local h=D.heights[side]
    b.pos.x=math.min(250,side/2-64);a.pos.x=-b.pos.x
    local count=boxes
    recv('state',20+i,0,Vector(0,0,1500),side,true,3,553,4,880)
    step(.2);check(sent[#sent][3] and sent[#sent][2]==20+i)
    enter(20+i)
    check(boxes==count+6 and view.origin.x==math.max(a.pos.x-77,5-side/2))
    a.pos.z=1500+h-66
    hooks.RenderScene.jopa()
    check(view.origin.z==1500+h-5,'ceiling clip')
    a.pos.z=1504
    recv('state',20+i,2);step(.33);recv('state',20+i,3);step(.35);clear()
end
a.pos.x=-250;b.pos.x=250
invite(14,true);step(.2);enter(14)
local newer=function() end
hook.Add('RenderScene','jopa',newer)
step(2.1);clear();check(hooks.RenderScene.jopa==newer,'preserve later wrapper')
invite(15,true);step(.2);enter(15);lp.Alive=no;step(.1);clear()
-- A test room doesn't take over the fight camera. A viewer outside the PVS
-- can inspect all faces, including when a panel's DT arrives late.
hooks.PostDrawTranslucentRenderables=hooks.PostDrawTranslucentRenderables or {}
local wires,where=0,Vector(600,0,20)
function EyePos() return where end
render.DrawWireframeBox=function() wires=wires+1 end
dofile('lua/bizarre/dimension/cl_room.lua')
local room=hooks.PostDrawTranslucentRenderables
local name='BZ.Pocket.Room'
boxes=0
recv('room',true,Vector(),384,true)
room[name](true,false);room[name](false,true)
check(boxes==0,'ignore sky and depth passes')
room[name](false,false)
check(boxes==6 and wires==6,'admin sees all six faces outside')
recv('room',true,Vector(),384,false)
room[name](false,false)
check(boxes==6,'ordinary viewer outside')
where=Vector(0,0,64)
room[name](false,false)
check(boxes==12 and wires==6,'solid interior without debug')
recv('room',false)
check(room[name]==nil,'renderer detached')
local built=0
ENT={NetworkVar=noop,NetworkVarNotify=function(e,k,f) e.changed=f end,GetPanelHalf=function() return Vector() end}
function include(k) dofile('lua/entities/bz_dimension_panel/'..k) end
dofile('lua/entities/bz_dimension_panel/cl_init.lua')
ENT.SetMoveType=noop;ENT.SetSolid=noop;ENT.SetCollisionGroup=noop
function ENT:SetCollisionBounds(lo,hi) assert(lo.x==-hi.x);built=built+1 end
function ENT:PhysicsInitBox() error('client should not create VPhysics objects') end
ENT:SetupDataTables()
local half=Vector(200,200,8)
ENT:Initialize()
ENT:changed('PanelHalf',Vector(),half)
ENT:changed('PanelHalf',Vector(),half)
check(built==1 and ENT.builtHalf==half,'delayed DT uses replicated bounds once')
local initial=setmetatable({GetPanelHalf=function() return half end},{__index=ENT})
initial.readyForBounds=false;initial.builtHalf=false
initial:SetupDataTables()
initial:changed('PanelHalf',Vector(),half)
initial:Initialize()
check(built==2 and initial.builtHalf==half,'initial DT before Initialize')
print('POCKET DIMENSION client',checks,'checks (mock camera, hooks, input and transport)')
