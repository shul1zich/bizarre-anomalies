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
    ReadUInt=read,ReadAngle=read,ReadVector=read,ReadBool=read,ReadString=read}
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
        if k:find('cast') or k:find('screed') or k:find('aggregate') then check(f['$basetexture']=='concrete')
        else check(f['$basetexture']=='vgui/white') end
        check(f['$translucent']=='0' and f['$ignorez']=='0' and f['$nocull']=='1' and f['$vertexcolor']=='1')
    end
    return {name=k}
end
function Mesh()
    allocated=allocated+1
    local index=allocated
    return {
        BuildFromTriangles=function(self,t)
            assert(#t>0 and #t%6==0)
            for _,e in ipairs(t) do
                local n=e.normal
                assert(math.abs(n.x^2+n.y^2+n.z^2-1)<.00001 and e.u and e.v)
                assert(index==6 and e.color[4]<=6 or index~=6 and e.color[4]==255)
                filters[10*n.x+100*n.y+n.z]=true
            end
            for i=1,#t,3 do
                local a,b,c=t[i],t[i+1],t[i+2]
                local x,y,n=b.pos-a.pos,c.pos-a.pos,a.normal
                local dot=(x.y*y.z-x.z*y.y)*n.x+(x.z*y.x-x.x*y.z)*n.y+(x.x*y.y-x.y*y.x)*n.z
                if index<5 then assert(dot>0,'winding agrees with normal') end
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
-- Actual game renderer, transition and control hooks. Model the engine
-- object lifecycle, without assuming these tests certify visual quality.
do
    local id='BZ.Pocket.Roulette'
    local bound='PlayerBindPressExample2huy'
    local inside='BZ.Pocket.Pendant'
    local stack,patches,spots,motes,text=0,0,0,0,{}
    local function remove(p) p.dead=true end
    function IsValid(p) return p and not p.dead end
    function V:Angle() return Angle(90,0,0) end
    function Matrix() return {SetTranslation=noop,SetAngles=noop} end
    function ProjectedTexture()
        spots=spots+1
        return {SetTexture=noop,SetColor=noop,SetBrightness=noop,SetFOV=noop,SetNearZ=noop,
            SetFarZ=noop,SetEnableShadows=noop,SetPos=noop,SetAngles=noop,Update=noop,
            Remove=function(p) check(not p.dead);remove(p);spots=spots-1 end}
    end
    function CreateSound(p,k)
        check(p==lp)
        patches=patches+1
        return {SetSoundLevel=noop,PlayEx=noop,ChangeVolume=noop,
            Stop=function(self) check(not self.dead);remove(self);patches=patches-1 end}
    end
    file={Exists=no}
    local before=Material
    function Material(path)
        if path=='pp/blurscreen' then return {SetFloat=noop,Recompute=noop} end
        return before(path)
    end
    cam.PushModelMatrix=function() stack=stack+1 end
    cam.PopModelMatrix=function() stack=stack-1 end
    surface.DrawTexturedRect=noop;surface.DrawCircle=noop;surface.DrawLine=noop
    render.DrawSprite=function() motes=motes+1 end
    net.ReadFloat=read
    function lp:UserID() return 7 end
    hooks.PlayerBindPress={[bound]=oldScene}
    input={SetCursorPos=noop,LookupBinding=function() return 'v' end}
    vgui={CursorVisible=no};gui={IsGameUIVisible=no}
    function BZ.L(key,...) return key end
    draw={SimpleText=function(s) text[#text+1]=s end}
    hg={CreateRadialMenu=function(options)
        hg.radialOptions=options
        MENUPANELHUYHUY={Remove=remove}
    end,PressRadialMenu=function(b) hg.radialOptions[1][1](b) end}
    dofile('lua/bizarre/dimension/sh_gamble.lua')
    dofile('lua/bizarre/dimension/cl_gamble_scene.lua')
    dofile('lua/bizarre/dimension/cl_cards.lua')
    dofile('lua/bizarre/dimension/cl_gamble.lua')
    local R=D.RR
    -- Exercise the same native model through the three ownership states.
    -- The stand-ins verify continuity and cleanup, not Source bone offsets.
    SWEP={Primary={}}
    dofile('lua/weapons/weapon_bz_gamble/shared.lua')
    local gun=SWEP
    local bone={}
    local md={SetRenderOrigin=noop,SetRenderAngles=noop,SetupBones=noop,DrawModel=noop,
        SetPos=function(self,pos) self.at=pos end,SetAngles=function(self,ang) self.angle=ang end,
        ManipulateBoneScale=function(_,i,v) bone[i]=v end,GetBoneCount=function() return 109 end,
        ManipulateBoneAngles=function(_,i,v) bone[i]=v end}
    vector_origin=Vector()
    gun.worldModel=md
    gun:ModelCreated(md)
    for i=96,108 do check(bone[i]==vector_origin) end
    local state,side,t0
    gun.GetOwner=noop
    gun.GetNWVector=function() return Vector() end
    gun.GetPos=gun.GetNWVector
    gun.GetNWInt=function(_,k) return k=='pdPose' and state or side end
    gun.GetNWFloat=function() return t0 end
    gun.GetNWBool=no
    gun.FakePos=Vector();gun.FakeAng=angle_zero
    function LocalToWorld(pos,ang,origin,rot) return origin+pos,rot end
    local function slide(which,sign,t)
        state,side,t0=which,sign,CurTime()-t
        gun:DrawWorldModel()
        return md.at,md.angle
    end
    local function animate(dt)
        step(dt);frame()
        if hooks.Think[id] then hooks.Think[id]() end
        if hooks.PostDrawTranslucentRenderables[inside] then hooks.PostDrawTranslucentRenderables[inside]() end
        check(stack==0)
    end
    local function turn(seq,pose,owner,spin,card)
        recv('turn',200,seq,pose,owner,spin or false,false,CurTime(),card or false)
    end
    local function move(down)
        local cmd={KeyDown=function() return down end,ClearButtons=function(self) self.empty=true end,ClearMovement=noop,
            SetImpulse=noop,GetViewAngles=function() return Angle(0,175,0) end,SetViewAngles=function(self,v) self.view=v end}
        hooks.CreateMove[id](cmd)
        check(cmd.empty)
        return cmd.view
    end
    local function open()
        local key=hooks.PlayerBindPress[bound]
        check(key(lp,'+menu',true))
        local p=MENUPANELHUYHUY
        check(IsValid(p))
        p:PaintOver(ScrW(),ScrH())
        return hg.radialOptions
    end
    local function start(wordwar,first)
        where=Vector(-500,0,42)
        recv('live',200,0,Vector(),384,8,not first,wordwar)
        check(allocated==5)
        recv('live',200,4);animate(.89);ack(200,4)
        local parked={EntIndex=function() return 72 end}
        lp.gettingup,lp.prevragdoll_index,lp.OldRagdoll,follow=clock,72,parked,parked
        lp.fakeangles,realangle,realanglelerp=Angle(88,30,172),Angle(88,30,172),Angle(88,30,172)
        local yaw=first and 0 or 180
        recv('live',200,1,first and 72 or 71,first and 71 or 72);animate(.1)
        check(not follow and not lp.gettingup and not lp.OldRagdoll and not lp.prevragdoll_index)
        check(realangle.r==0 and realanglelerp.y==yaw and lp.fakeangles.p==R.pitch)
        check(alpha==255 and spots==0 and move(false).y==yaw)
        where=Vector(first and -55 or 55,0,64)
        animate(.01);animate(.13)
        check(spots==1 and patches==2 and move(false).p==R.pitch)
        animate(1.7)
        local pitch=move(false).p
        check(alpha>15 and alpha<40 and pitch>1 and pitch<16)
        animate(1.9);check(alpha==0 and move(false).p==0 and motes>0)
        ack(200,1)
        local before=#sent
        step(6)
        run('PostRenderVGUI')
        check(alpha==0 and #sent==before,'a skipped opaque pass cannot close awake eyes')
        check(not D.Trial.locked or hooks.PlayerBindPress[bound](lp,'fake',true)==true)
        check(hooks.PlayerBindPress[bound](lp,'+voicerecord',true)=='world')
    end
    local function clean()
        check(allocated==0 and patches==0 and spots==0 and not D.view and not IsValid(MENUPANELHUYHUY))
        check(hooks.PlayerBindPress[bound]==oldScene and not hooks.Think[id] and not hooks.CreateMove[id])
        check(not (hooks.HUDPaint or {})[id] and not hooks.PostDrawTranslucentRenderables[inside])
    end
    start()
    local left,grip=slide(R.table,-1,.56)
    local down,contact=slide(R.pass,-1,R.setDown)
    check(left:DistToSqr(down)<.00001 and math.abs(grip.y-contact.y)<.00001)
    local right,otherGrip=slide(R.pass,-1,1.25)
    local pickup,otherContact=slide(R.pass,1,R.setDown)
    check(pickup:DistToSqr(right)<.00001 and math.abs(otherGrip.y-otherContact.y)<.00001 and right.x==-left.x)
    -- MR-96 hand frame versus the offset mesh pivot on the wood.
    do
        local native=LocalToWorld
        local function transform(v,a,o,b)
            local yaw,roll=math.rad(b.y),math.rad(b.r)
            local y,z=v.y*math.cos(roll)-v.z*math.sin(roll),v.z*math.cos(roll)+v.y*math.sin(roll)
            local h=Angle(0,b.y+a.y,b.r+a.r)
            function h:RotateAroundAxis(_,r) self.r=self.r+r end
            return o+Vector(v.x*math.cos(yaw)-y*math.sin(yaw),v.x*math.sin(yaw)+y*math.cos(yaw),z),h
        end
        LocalToWorld=transform
        gun.WorldPos,gun.FakePos=Vector(-1,-.6,0),Vector(-8,2.82,5.4)
        weapons={GetStored=function() return {PosAngChanges=function(_,_,at,facing) return at,facing end} end}
        LerpVector=function(k,v,w) return v+(w-v)*k end
        LerpAngle=function(k,v,w) return Angle(0,v.y+(w.y-v.y)*k,v.r+(w.r-v.r)*k) end
        local angle=Angle
        function Angle(...)
            local a=angle(...)
            function a:RotateAroundAxis(_,r) self.r=self.r+r end
            return a
        end
        for sign=-1,1,2 do
            local wood=slide(R.table,sign,R.duration[R.table])
            local actor={EyeAngles=function() return Angle(0,sign==-1 and 0 or 180,0) end,
                GetPos=function() return Vector(sign*R.distance,0,0) end}
            for _,which in ipairs({R.take,R.pass}) do
                state=which;t0=CurTime()-(which==R.take and 0 or R.setDown)
                local hand,grip=gun:PosAngChanges(actor,Vector(),angle_zero)
                local pivot,rot=transform(gun.WorldPos,angle_zero,hand,grip)
                rot.r=rot.r+180
                local at=transform(gun.FakePos,gun.FakeAng,pivot,rot)
                check(at:DistToSqr(wood)<.00001,'MR-96 mesh jumped at handoff')
            end
        end
        LocalToWorld,Angle=native,angle
        gun.FakePos=Vector()
    end
    local spinning=slide(R.spin,1,.5)
    check(bone[94].p<0 and spinning.x==0)
    turn(1,R.table,8);turn(2,R.take,8);turn(3,R.ready,8)
    local n=#sent
    move(true);move(false)
    hooks.HUDPaint[id]()
    check(#sent==n and text[1]=='pd.theirs')
    turn(4,R.ready,7)
    hooks.HUDPaint[id]()
    check(text[2]=='pd.mine' and text[3]=='pd.controls')
    local opts=open()
    check(opts[1][2]=='pd.spin' and opts[2][2]=='pd.self')
    hooks.PlayerBindPress[bound](lp,'+menu',false)
    opts[2][1](1)
    check(#sent==n+1 and sent[#sent][4]==R.turn)
    turn(5,R.spin,7,true)
    animate(.91)
    check(not IsValid(MENUPANELHUYHUY))
    turn(6,R.ready,7,true)
    local count=#sent
    opts[1][1](1)
    opts=open()
    opts[1][1](1)
    check(opts[1][2]=='pd.used' and #sent==count)
    opts[2][1](1)
    check(#sent==count+1 and sent[#sent][4]==R.inward)
    turn(7,R.self,7,true);turn(8,R.dry,7,true);turn(9,R.ready,7,true)
    count=#sent
    move(true);move(true);move(true)
    check(#sent==count+1 and sent[#sent][4]==R.shot and sent[#sent][3]==9)
    turn(10,R.pass,7);animate(.4)
    check(patches==3)
    turn(11,R.take,8);turn(12,R.ready,8)
    check(patches==2)
    turn(13,R.live,8)
    local played=plays
    turn(13,R.live,8);turn(3,R.ready,7)
    check(played==plays and patches==3)
    recv('live',200,2);animate(.87);ack(200,2)
    local resets=0
    function lp:SetEyeAngles(v) resets=resets+1;self.eye=v end
    check(move(false)==nil,'input released before returning')
    recv('live',200,3,true,Angle(-22,91,170))
    check(resets==1 and lp.eye.r==0 and lp.eye.y==91 and realangle.p==-22 and realanglelerp.y==91)
    check(lp.fakeangles.r==0)
    where=Vector(1000,0,0)
    animate(.3);step(1.1);clean();check(resets==1)
    start()
    turn(1,R.ready,7,false,true)
    local o=open()
    check(#o==3 and o[3][2]=='pd.double')
    local before=#sent
    o[3][1](1);o[3][1](1)
    check(#sent==before+1 and sent[#sent][4]==R.double)
    local noise=plays
    turn(2,R.aim,7);turn(3,R.dry,7)
    o[3][1](1)
    turn(4,R.aim,7);turn(5,R.dry,7)
    check(#sent==before+1 and plays==noise+2)
    turn(6,R.ready,7)
    check(#open()==2)
    run('ShutDown')
    clean()
    dofile('lua/bizarre/dimension/cl_word_board.lua')
    local seat
    D.WordUI={Enter=function(s) seat=s end,Close=function() seat.words=nil end,Exit=function() seat=nil end,Bind=no,Tick=noop}
    local slabs=0
    cam.Start3D2D=function(o,a,z) check(z>0 and o.z>37 and o.z<51);stack=stack+1;slabs=slabs+1 end
    cam.End3D2D=function() stack=stack-1 end
    surface.CreateFont=noop
    for _,yaw in ipairs({0,180}) do
        start(true,yaw==0)
        check(seat and seat.wordwar and seat.board and slabs>0 and not hooks.HUDPaint[id])
        check(seat.board.angle.y==yaw-90)
        seat.words={label='РА',mine=yaw==0,untilTime=clock+15,changed=clock}
        local at=slabs
        animate(.1);animate(.1);animate(.3)
        check(slabs==at+6)
        seat.words.paused=true;seat.words.changed=clock
        animate(.25)
        check(slabs==at+7 and D.WordBoard.Light(seat,clock)<.7)
        animate(.5);check(D.WordBoard.Light(seat,clock)==1)
        recv('live',200,2);animate(.87);ack(200,2)
        recv('live',200,3,true,Angle(5,12,0))
        where=Vector(1000,0,0)
        animate(.3);step(1.1);clean()
        check(not seat and lp.eye.y==12 and not D.view)
    end
end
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
