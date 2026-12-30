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
local requests=0
function RunConsoleCommand(k) assert(k=='fake');requests=requests+1 end
concommand={Add=function(k,fn) commands[k]=fn end}
local hooks={RenderScene={jopa=oldScene},RenderScreenspaceEffects={homigrad=oldPost},CalcView={['homigrad-view']=oldView}}
hook={GetTable=function() return hooks end,Add=function(k,n,f) hooks[k]=hooks[k] or {};hooks[k][n]=f end,
    Remove=function(k,n) if hooks[k] then hooks[k][n]=nil end end}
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
function lp:EntIndex() return 3 end
local boxes,alpha,plays=0,0,0
render={SetColorMaterial=noop,DrawBox=function() boxes=boxes+1 end}
surface={SetDrawColor=function(_,_,_,n) alpha=n end,DrawRect=noop}
sound={Play=function() plays=plays+1 end}
dofile('lua/bizarre/dimension/sh_config.lua')
dofile('lua/bizarre/dimension/cl_view.lua')
local D=BZ.Dimension
local function step(dt) clock=clock+dt;run('Think') end
for n=1,12 do
    commands.bz_dimension_fake();check(requests==n-1)
    recv('live',n,0,Vector(0,0,1500),1000)
    check(sent[#sent][1]=='bz_pd_ack' and sent[#sent][2]==n)
    recv('live',n-1,1);check(not D.view)
    recv('live',n,1);step(.16);run('PostRenderVGUI');check(alpha>120 and alpha<135)
    check(D.view and not hooks.CreateMove and not hooks.PlayerBindPress)
    commands.bz_dimension_fake();check(requests==n)
    check(hooks.CalcView['homigrad-view']==oldView and hooks.RenderScene.jopa==oldScene)
    check(hooks.RenderScreenspaceEffects.homigrad==oldPost)
    local old=boxes;run('PostDrawOpaqueRenderables',false,false);check(boxes-old==6)
    recv('sfx',n,'impact.wav',Vector(),75,100,255);recv('sfx',n-1,'old.wav',Vector(),75,100,255)
    check(plays==n)
    local count=#sent;step(1.2);check(#sent==count+1)
    recv('live',n,2);recv('live',n,3);step(.4)
    check(not D.view and not next(hooks.Think) and not next(hooks.PostRenderVGUI))
end
recv('live',100,0,Vector(),384);step(10);check(not next(hooks.Think))
recv('live',101,0,Vector(),384);recv('live',101,1);run('PreCleanupMap')
check(not D.view and not next(hooks.PostDrawOpaqueRenderables))
local wires,where=0,Vector(600,0,20)
function EyePos() return where end
render.DrawWireframeBox=function() wires=wires+1 end
dofile('lua/bizarre/dimension/cl_room.lua')
local name='BZ.Pocket.Room'
boxes=0
recv('room',true,Vector(),384,true)
local room=hooks.PostDrawTranslucentRenderables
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
