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
function Color(r,g,b,a) return {r,g,b,a or 255} end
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
local draws,alpha,plays,wires=0,0,0,0
local allocated,verts,filters,fades,lights=0,0,{},0,{}
local where=Vector(600,0,20)
function EyePos() return where end
function DynamicLight(i) lights[i]=lights[i] or {};return lights[i] end
function Material(path)
    if path=='concrete/concretewall001a' then
        return {IsError=no,GetTexture=function() return {IsError=no,GetName=function() return 'concrete' end} end}
    end
    return {IsError=yes}
end
function CreateMaterial(k,shader,f)
    if k:find('slab',1,true) then
        if k:find('cast') or k:find('screed') then check(f['$basetexture']=='concrete')
        else check(f['$basetexture']=='vgui/white') end
        check(f['$translucent']=='0' and f['$ignorez']=='0' and f['$nocull']=='1' and f['$vertexcolor']=='1')
    end
    return {name=k}
end
function Mesh()
    allocated=allocated+1
    return {
        BuildFromTriangles=function(self,t)
            assert(#t>0 and #t%6==0)
            for _,e in ipairs(t) do
                local n=e.normal
                assert(n.x^2+n.y^2+n.z^2==1 and e.color[4]==255 and e.u and e.v)
                filters[10*n.x+100*n.y+n.z]=true
            end
            for i=1,#t,3 do
                local a,b,c=t[i],t[i+1],t[i+2]
                local x,y,n=b.pos-a.pos,c.pos-a.pos,a.normal
                local dot=(x.y*y.z-x.z*y.y)*n.x+(x.z*y.x-x.x*y.z)*n.y+(x.x*y.y-x.y*y.x)*n.z
                assert(dot>0,'winding agrees with normal')
            end
            verts=verts+#t
        end,
        Draw=function(self) assert(not self.dead);draws=draws+1 end,
        Destroy=function(self) assert(not self.dead);self.dead=true;allocated=allocated-1 end
    }
end
local copies,rects=0,0
render={SetMaterial=noop,FogMode=noop,DrawWireframeBox=function() wires=wires+1 end,
    UpdateScreenEffectTexture=function() copies=copies+1 end}
surface={SetDrawColor=function(_,_,_,n) alpha=n end,DrawRect=noop,SetMaterial=noop,
    DrawTexturedRectUV=function(_,y,_,h,u,v,u2,v2)
        assert(y>=0 and h>0 and u>=0 and v>=0 and u2<=1 and v2<=1);rects=rects+1 end}
cam={Start2D=noop,End2D=noop}
sound={Play=function() plays=plays+1 end}
local prev=RunConsoleCommand
function RunConsoleCommand(k,...)
    if k~='soundfade' then return prev(k,...) end
    local level,hold,out,into=...
    check(tonumber(level)<100 and tonumber(hold)+tonumber(out)+tonumber(into)<2,'bounded volume')
    fades=fades+1
end
lp.IsPlayer=yes;lp.GetOwner=noop
local who={IsPlayer=yes,UserID=function() return 55 end,GetOwner=noop}
local other={IsPlayer=yes,UserID=function() return 8 end,GetOwner=noop}
dofile('lua/bizarre/dimension/sh_config.lua')
dofile('lua/bizarre/dimension/cl_room.lua')
dofile('lua/bizarre/dimension/cl_view.lua')
local D=BZ.Dimension
local function step(dt) clock=clock+dt;run('Think') end
local function frame()
    if D.view then run('PostDrawOpaqueRenderables',false,false) end
    run('RenderScreenspaceEffects')
    alpha=0
    run('PostRenderVGUI')
end
local function ack(n,code)
    local p=sent[#sent]
    check(p[1]=='bz_pd_ack' and p[2]==n and p[3]==code,'ACK '..code)
end
recv('occlude',4,55,true);recv('occlude',3,55,false)
check(run('PrePlayerDraw',who)==true and not run('PrePlayerDraw',other))
check(run('PlayerFootstep',who) and run('EntityEmitSound',{Entity=who})==false)
recv('occlude',4,55,false)
check(not next(hooks.PrePlayerDraw) and not next(hooks.EntityEmitSound))
for n=1,12 do
    local center=Vector(0,0,1500)
    local size=D.sizes[n%4+1]
    commands.bz_dimension_fake();check(requests==n-1)
    recv('live',n,0,center,size,8);frame()
    check(allocated==3 and alpha==0)
    ack(n,0)
    recv('live',n-1,1);check(not D.view)
    recv('live',n,4);step(.4);frame()
    check(alpha>0 and alpha<255);ack(n,0)
    step(.41);ack(n,0);frame();check(alpha==255)
    ack(n,4)
    recv('live',n,1);step(.18);frame()
    check(D.view and alpha==255,'old eye masked');ack(n,4)
    where=center+vector_up*64
    step(.1);run('PostRenderVGUI');check(alpha==255,'no opening before opaque draw')
    local rendered=draws
    frame();step(.4);frame()
    check(draws==rendered+6 and alpha>0 and alpha<255)
    step(.6);frame();check(alpha==0);ack(n,1)
    check(run('PrePlayerDraw',who) and not run('PrePlayerDraw',other))
    check(hooks.CalcView['homigrad-view']==oldView and hooks.RenderScene.jopa==oldScene and hooks.RenderScreenspaceEffects.homigrad==oldPost)
    commands.bz_dimension_fake();check(requests==n)
    recv('sfx',n-1,'a',where,60,100,100)
    recv('sfx',n,'a',where,60,100,100)
    check(plays==n)
    local v=verts
    for i=1,50 do step(.025);frame() end
    check(verts==v and allocated==3,'geometry cached')
    recv('live',n,2);step(.4);frame();ack(n,1)
    step(.4);frame();ack(n,2)
    recv('live',n,3);step(.15);frame()
    check(allocated==0 and alpha==255 and not D.view and not next(hooks.PrePlayerDraw))
    where=Vector();frame();step(.45);frame()
    check(alpha>0 and alpha<255)
    step(.52)
    check(not next(hooks.Think) and not next(hooks.PostRenderVGUI) and fades==n*2)
end
check(copies>0 and rects==copies*32)
check(filters[10] and filters[-10] and filters[100] and filters[-100] and filters[1] and filters[-1])
check(lights[32591].dietime<=clock and lights[32592].dietime<=clock)
recv('live',98,0,Vector(),384,8)
recv('live',98,4);step(6.1)
check(allocated==0 and not D.view and not next(hooks.Think),'blackout timeout')
recv('live',99,0,Vector(),384,8);recv('live',99,3)
check(allocated==0 and not next(hooks.PostRenderVGUI),'cancel before transfer')
recv('live',100,0,Vector(),384,8);step(10);check(not next(hooks.Think) and allocated==0)
recv('live',101,0,Vector(),384,8);recv('live',101,4);recv('live',101,1);run('PreCleanupMap')
check(not D.view and not next(hooks.PostDrawOpaqueRenderables) and allocated==0)
local name='BZ.Pocket.Room'
where=Vector(600,0,20)
draws=0
recv('room',true,Vector(),384,true)
local room=hooks.PostDrawOpaqueRenderables
local debugDraw=hooks.PostDrawTranslucentRenderables
room[name](true,false);room[name](false,true)
check(draws==0,'ignore sky and depth passes')
room[name](false,false);debugDraw[name](false,false)
check(draws==0 and wires==6,'admin sees diagnostic outline only')
recv('room',true,Vector(),384,false)
room[name](false,false)
check(draws==0 and not debugDraw[name],'ordinary viewer outside')
where=Vector(0,0,64)
room[name](false,false)
check(draws==3 and wires==6,'opaque inside')
recv('room',false)
check(room[name]==nil and allocated==0,'renderer detached')
local built=0
ENT={DrawShadow=noop,NetworkVar=noop,NetworkVarNotify=function(e,k,f) e.changed=f end,GetPanelHalf=function() return Vector() end}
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
