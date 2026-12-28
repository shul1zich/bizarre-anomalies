local D=BZ.Diver
local id='BZ.Diver'
include('bizarre/diver/cl_refraction.lua')
local active,hint
local function sample(q)
    local k=D.Progress(q,q.p:GetPos())
    local d=k*q.length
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
local function muffle(sound)
    local q=current()
    if not q or sound.Channel==CHAN_VOICE or (sound.SoundLevel or 0)<=0 then return end
    local _,level=sample(q)
    if level>.01 then
        sound.Volume=(sound.Volume or 1)*(1-.58*level)
        return true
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
    set('EntityEmitSound',muffle)
end
local function close()
    if active then D.Assign(active.p,nil); active=nil end
    cameraHooks(false)
    hint=nil
    hook.Remove('HUDPaint',id)
end
function D.Reset()
    close()
    D.ClearWaves()
end
local chalk,sea,clay,ink=Color(231,241,242),Color(139,224,219),Color(213,176,154),Color(11,20,28,205)
local scale
local function fonts()
    scale=math.Clamp(math.min(ScrH()/1000,ScrW()/1500),.8,1.65)
    surface.CreateFont('BZD.Title',{font='Roboto',weight=850,size=math.Round(14*scale),extended=true})
    surface.CreateFont('BZD.Info',{font='Roboto',weight=550,size=math.Round(14*scale),extended=true})
end
hook.Add('OnScreenSizeChanged',id,function() scale=nil end)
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
    if code==3 then
        local a,b=vec(),vec()
        local delta=Vector(b.x-a.x,b.y-a.y,0)
        active={p=p,a=a,b=b,length=delta:Length(),dir=delta:GetNormalized(),
            near=net.ReadFloat(),far=net.ReadFloat()}
        D.Assign(p,active)
        cameraHooks(true)
    end
    hint=code
    hook.Add('HUDPaint',id,hud)
end)
for _,event in ipairs({'PreCleanupMap','ShutDown','OnReloaded','ZB_EndRound','ZB_PreRoundStart'}) do
    hook.Add(event,id,D.Reset)
end
hook.Add('EntityRemoved',id,function(e)
    if active and e==active.p then close() end
end)
