local D=BZ.Diver
local id='BZ.Diver'
include('bizarre/diver/cl_refraction.lua')
local active,hint,warning

-- CreateMove precedes HG's crouch filters and already reflects +duck
-- bindings. Only send the second distinct press, never a held or replayed cmd.
local firstDuck,heldDuck,lastCmd
local function resetDuck()
    firstDuck=nil; heldDuck=nil; lastCmd=nil
end
hook.Add('CreateMove',id..'.Duck',function(cmd)
    local num=cmd:CommandNumber()
    if num<=0 or num==lastCmd then return end
    local down=cmd:KeyDown(IN_DUCK)
    local pressed=down and not heldDuck
    heldDuck=down; lastCmd=num
    if active then firstDuck=nil; return end
    if not (pressed or firstDuck) then return end
    local p=LocalPlayer()
    if not IsValid(p) or not p:GetNWBool('BZ.Anomaly.diver_down',false)
        or not p:Alive() or not p:OnGround() or IsValid(p.FakeRagdoll)
        or cmd:KeyDown(IN_JUMP) or cmd:KeyDown(IN_ATTACK) or cmd:KeyDown(IN_ATTACK2) or cmd:KeyDown(IN_USE) then
        firstDuck=nil; return
    end
    if firstDuck and (num-firstDuck)*engine.TickInterval()>D.config.doubleTap+.0001 then firstDuck=nil end
    if not pressed then return end
    if not firstDuck then firstDuck=num; return end
    if num-firstDuck>=2 then
        net.Start('bz_diver_duck')
        net.WriteUInt(firstDuck,32); net.WriteUInt(num,32)
        net.SendToServer()
    end
    firstDuck=nil
end)

local function sample(q)
    local k=D.Progress(q,q.p:GetPos())
    local d=k*q.length
    if q.vertical then
        local eye=q.p:GetViewOffset().z
        local f=math.Clamp(math.min(d/math.max(1,eye-10),(q.length-d)/math.max(1,q.length-q.far-eye-4)),0,1)
        return k,f*f*(3-2*f)
    end
    -- Keep a readable fade on deep walls even after the safe camera
    -- reaches its stop. Both anchors are fully covered at the handoff.
    local fade=q.length*.085
    local f=math.Clamp(math.min(d/math.max(fade,q.near-5),(q.length-d)/math.max(fade,q.length-q.far-5)),0,1)
    return k,f*f*(3-2*f)
end
local function current()
    if active and IsValid(active.p) and active.p:Alive() and not IsValid(active.p.FakeRagdoll)
        and GetViewEntity()==active.p then return active end
end
-- The native HG camera clips from the eye bone, which can be inside BSP.
-- Keep the render origin on the exposed side even with the HUD disabled.
-- Switch between the two anchors under full cover. Never move the player.
local function camera(p,view)
    local q=current()
    if not q or p~=q.p then return end
    local k,level=sample(q)
    local d=k*q.length
    if q.vertical then
        -- Feet enter first. Keep the eye on the near side until the
        -- mineral layer is opaque, then emerge below the actual slab.
        local eye=p:GetViewOffset().z-d
        local z=eye > -q.far*.5 and math.max(eye,6) or math.min(eye,-q.far-6)
        local anchor=q.a+vector_up*z
        local offset=view.origin-(p:GetPos()+p:GetViewOffset())
        if offset:LengthSqr()>16 then offset=offset:GetNormalized()*4 end
        view.origin=anchor+offset*(1-level)
        view.znear=1
        return
    end
    local last=d>(q.near+q.far)*.5
    local origin=last and q.b or q.a
    local delta=last and math.max(d,q.far+6)-q.length or math.min(d,q.near-6)
    local safe=origin+p:GetViewOffset()+q.dir*delta
    local shift=view.origin-(p:GetPos()+p:GetViewOffset())
    if shift:LengthSqr()>16 then shift=shift:GetNormalized()*4 end
    local adjusted=safe+shift*(1-level)
    local along=(adjusted-q.a):Dot(q.dir)
    local clip=last and math.max(along,q.far+5) or math.min(along,q.near-5)
    view.origin=adjusted+q.dir*(clip-along)
    view.znear=1
end
local function background()
    local q=current()
    if q then
        local k,level=sample(q)
        D.Matter(q,level,k)
    end
end
local function weapon()
    if current() then return true end
end
local function cameraHooks(on)
    local function set(event,fn)
        if on then hook.Add(event,id,fn) else hook.Remove(event,id) end
    end
    set('PostHGCalcView',camera)
    set('PostPostHGCalcView',camera)
    set('HUDPaintBackground',background)
    set('PreDrawViewModel',weapon)
end
-- Keep a single BASS channel across direction changes and short pauses.
-- A new entry during release catches the tail without restarting the loop.
local loop
local function silence()
    if not loop then return end
    hook.Remove('Think',id..'.Sound')
    BZ.Audio.Stop('diver')
    loop=nil
end
local function volume()
    local t=CurTime()
    if loop.release then
        local k=math.min(1,(t-loop.release)/.4)
        if k>=1 then silence();return end
        loop.gain=loop.tail*(1-k*k*(3-2*k))
    else
        local target=(active.force or active.sign) == 0 and .21 or .32
        local step=math.max(0,t-loop.last)*.95
        loop.gain=loop.gain+math.Clamp(target-loop.gain,-step,step)
    end
    loop.last=t
    BZ.Audio.Volume('diver',loop.gain)
end
local function enterSound()
    if loop then loop.release=nil; loop.last=CurTime(); return end
    loop={gain=0,last=CurTime()}
    BZ.Audio.Play('diver','diver/passage.wav',0,true)
    hook.Add('Think',id..'.Sound',volume)
end
local function close()
    if loop and not loop.release then loop.release=CurTime(); loop.tail=loop.gain end
    if active then D.Assign(active.p,nil); active=nil end
    cameraHooks(false)
    hint=nil; warning=nil
    hook.Remove('HUDPaint',id)
end
local chalk,sea,clay,ink=Color(231,241,242),Color(139,224,219),Color(213,176,154),Color(11,20,28,205)
local scale
local function fonts()
    scale=math.Clamp(math.min(ScrH()/1000,ScrW()/1500),.8,1.65)
    surface.CreateFont('BZD.Title',{font='Roboto',weight=850,size=math.Round(14*scale),extended=true})
    surface.CreateFont('BZD.Info',{font='Roboto',weight=550,size=math.Round(14*scale),extended=true})
end
hook.Add('OnScreenSizeChanged',id,function() scale=nil end)
-- Only the player who enabled diagnostics receives these points. They
-- are existing probe results, never a client-side search for a way out.
local debugID=id..'.Diagnostic'
local diag
local function debugClear()
    diag=nil
    hook.Remove('HUDPaint',debugID)
    hook.Remove('PostDrawTranslucentRenderables',debugID)
end
local function debugHUD()
    if not diag then return end
    if not scale then fonts() end
    local x,y=16,ScrH()*.135
    local w=math.min(940*scale,ScrW()-32)
    local function coordinates(v)
        return v and ('%.1f  %.1f  %.1f'):format(v.x,v.y,v.z) or '—'
    end
    local step=18*scale
    draw.RoundedBox(4,x,y,w,step*(diag.back and 6 or diag.front and 5 or 4)+10,ink)
    local floor=diag.floor==0 and '?' or diag.floor==1 and '+' or '−'
    local function line(i,t,c)
        BZ.DrawLabel(w-16,t,'BZD.Info',x+8,y+5+step*(i-.5),c,TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
    end
    line(1,'DIVER DOWN    '..BZ.L('diver.floor')..'  '..floor..'     '..diag.title,chalk)
    line(2,diag.values,chalk)
    line(3,BZ.L('diver.entry')..'   '..coordinates(diag.entry),sea)
    line(4,BZ.L('diver.exit')..'   '..coordinates(diag.exit),clay)
    if diag.front then line(5,diag.front,chalk) end
    if diag.back then line(6,diag.back,chalk) end
end
local function debugWorld(depth,sky,sky3d)
    if depth or sky or sky3d or not diag or not diag.entry then return end
    render.DrawWireframeSphere(diag.entry,2,8,6,sea,true)
    if diag.exit then
        render.DrawWireframeSphere(diag.exit,3,8,6,clay,true)
        render.DrawLine(diag.entry,diag.exit,chalk,true)
    end
end
net.Receive('bz_diver_diag',function()
    if net.ReadUInt(1)==0 then debugClear(); return end
    local text=net.ReadString()
    local prefix,traces=text:match('^(.-)\n(.+)$')
    text=prefix or text
    local i=text:find('  depth=',1,true)
    diag={title=i and text:sub(1,i-1) or text,values=i and text:sub(i+2) or '',floor=net.ReadUInt(2)}
    if traces then
        diag.front,diag.back=traces:match('^([^|]+)| (.+)$')
        diag.front=diag.front or traces
    end
    local points=net.ReadUInt(2)
    if points>=1 then diag.entry=net.ReadVector() end
    if points==2 then diag.exit=net.ReadVector() end
    hook.Add('HUDPaint',debugID,debugHUD)
    hook.Add('PostDrawTranslucentRenderables',debugID,debugWorld)
end)
function D.Reset()
    resetDuck()
    close()
    silence()
    D.ClearProps(LocalPlayer())
    debugClear()
    D.ClearWaves()
end
local function hud()
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then close();return end
    if GetViewEntity()~=p or IsValid(p.FakeRagdoll) then return end
    if not scale then fonts() end
    local q=active
    local k=q and D.Progress(q,p:GetPos()) or 0
    local sign=q and (q.force or q.sign)
    if q and not sign then
        local v=p:GetVelocity():Dot(q.dir)
        sign=math.abs(v)<.5 and 0 or v>0 and 1 or -1
    end
    sign=sign or 0
    local text
    if q then
        text=sign<0 and 'diver.back' or sign==0 and 'diver.pause' or 'diver.forward'
    else text=hint==1 and 'diver.ready' or 'diver.blocked' end
    local s=scale
    local width=(q and 218 or 146)*s
    local x,y=math.floor((ScrW()-width)*.5),math.floor(ScrH()*.667)
    local color=hint==2 and clay or sea
    local cancel=q and q.vertical and sign>=0
    local drop=warning and sign>=0
    if cancel or drop then
        local msg=drop and BZ.L('diver.drop',warning) or ''
        if cancel then msg=msg..(drop and '   /   ' or '')..BZ.L('diver.cancel') end
        local w=math.max(width,(cancel and drop and 294 or 166)*s)
        local left=x+(width-w)*.5
        draw.RoundedBox(4*s,left,y-23*s,w,20*s,ink)
        BZ.DrawLabel(w-12*s,msg,'BZD.Info',left+w*.5,y-13*s,drop and clay or chalk,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end
    draw.RoundedBox(5*s,x,y,width,(q and 35 or 27)*s,ink)
    surface.SetDrawColor(color)
    local skew=sign<0 and -5 or 5
    for i=0,1 do
        local a=x+(13+i*5)*s
        surface.DrawLine(a+skew*.5*s,y+8*s,a-skew*.5*s,y+19*s)
    end
    if q then
        BZ.DrawLabel(92*s,'DIVER DOWN','BZD.Title',x+31*s,y+13*s,chalk,TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        local left,right=x+11*s,x+width-11*s
        local tip=left+(right-left)*k
        surface.SetDrawColor(71,95,107,220)
        surface.DrawRect(left,y+26*s,right-left,2*s)
        surface.SetDrawColor(color)
        surface.DrawRect(left,y+26*s,tip-left,2*s)
        surface.SetDrawColor(chalk)
        surface.DrawRect(tip-s,y+24*s,2*s,6*s)
    end
    BZ.DrawLabel(width-(q and 136 or 42)*s,BZ.L(text),'BZD.Info',x+width-12*s,y+13*s,
        q and color or chalk,TEXT_ALIGN_RIGHT,TEXT_ALIGN_CENTER)
end
local function vec() return Vector(net.ReadFloat(),net.ReadFloat(),net.ReadFloat()) end
net.Receive('bz_diver_state',function()
    local code=net.ReadUInt(3)
    if code==0 then close();return end
    if code==4 or code==5 then
        if active then active.force=code==4 and -1 or 1 end
        return
    end
    local p=LocalPlayer()
    if not IsValid(p) then return end
    warning=nil
    if code==7 then warning=math.floor(net.ReadFloat()+.5); code=1 end
    if code==3 or code==6 then
        local a,b=vec(),vec()
        local delta=code==6 and (b-a) or Vector(b.x-a.x,b.y-a.y,0)
        active={p=p,a=a,b=b,vertical=code==6,length=delta:Length(),dir=delta:GetNormalized(),
            near=net.ReadFloat(),far=net.ReadFloat()}
        local drop=net.ReadFloat()
        if drop>D.config.drop then warning=math.floor(drop+.5) end
        D.Assign(p,active)
        cameraHooks(true)
        enterSound()
    end
    hint=code
    hook.Add('HUDPaint',id,hud)
end)
for _,event in ipairs({'PreCleanupMap','ShutDown','OnReloaded','ZB_EndRound','ZB_PreRoundStart'}) do
    hook.Add(event,id,D.Reset)
end
hook.Add('EntityRemoved',id,function(e)
    if active and e==active.p then close() end
    D.ClearProps(e)
end)
