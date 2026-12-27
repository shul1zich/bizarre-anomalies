local A=BZ.Axis
local fx={}
local id='BZ.Axis.FX'
local palette={Color(184,164,255),Color(216,206,255),Color(240,237,231),Color(23,22,29),Color(198,74,88)}
A.palette=palette
local function shade(i,a)
    local c=palette[i]
    return Color(c.r,c.g,c.b,math.Clamp(a,0,255))
end
local cues={
    preview={'buttons/lightswitch2.wav',.12,125},
    confirm={'buttons/button14.wav',.19,92},
    shift={'bizarre_anomalies/timestop/slip.wav',.36,88},
    land={'physics/metal/metal_box_impact_soft1.wav',.32,72},
    reset={'bizarre_anomalies/erasure/end.wav',.23,112},
    blocked={'buttons/button10.wav',.16,84}
}
function A.Sound(name,pt,gain)
    local q=cues[name]
    if pt then sound.Play(q[1],pt,65,q[3],q[2]*(gain or 1))
    else LocalPlayer():EmitSound(q[1],0,q[3],q[2],CHAN_AUTO) end
end
local lens,dust
local function axes(n)
    local x=A.Flat(math.abs(n.z)<.95 and vector_up or Vector(1,0,0),n)
    return x,n:Cross(x)
end
local function radial(x,y,a)
    return x*math.cos(a)+y*math.sin(a)
end
local function strip(a,b,v,c)
    render.DrawQuad(a-v,b-v,b+v,a+v,c)
end
local tau=math.pi*2
local function arc(pos,x,y,r,w,a,span,count,c)
    local h=radial(x,y,a)
    for i=1,count do
        local k=radial(x,y,a+span*i/count)
        render.DrawQuad(pos+h*r,pos+h*(r+w),pos+k*(r+w),pos+k*r,c)
        h=k
    end
end
-- Oriented in the world. The long split needle is the new tangent heading,
-- the floating short chevrons above the contact point indicate down.
local function dial(point,n,heading,size,fade,bad,t)
    if size<.04 then return end
    local x=A.Flat(heading,n)
    local y=n:Cross(x)
    local pos=point+n*.55
    local c=shade(bad and 5 or 1,230*fade)
    local ink=shade(bad and 5 or 3,248*fade)
    local r=12*size
    render.SetColorMaterial()
    arc(pos,x,y,r,.24,0,tau,48,c)
    for i=0,2 do
        local a=t*.64+i*tau/3
        arc(pos,x,y,r+1.1,.48,a,.83,8,ink)
        local k=radial(x,y,a+.41)
        local side=n:Cross(k)
        local tip=pos+k*r*.67
        local edge=pos+k*r*.91
        render.DrawQuad(tip,edge-side*1.35,edge-k*.45,edge+side*1.35,c)
    end
    strip(pos+x*1.8,pos+x*(r+3),y*.16,ink)
    render.DrawQuad(pos+x*(r+4),pos+x*r-y*1.3,pos+x*(r+1),pos+x*r+y*1.3,ink)
    render.DrawQuad(pos-x*.8,pos-y*.8,pos+x*.8,pos+y*.8,ink)
    local height=size*(6+math.sin(t*4))
    local v=pos+n*height
    local side=A.Flat(EyeAngles():Right(),n)
    local front=n:Cross(side)
    if front:Dot(EyePos()-v)>0 then side=-side end
    strip(v,v+n*4,side*.17,c)
    render.DrawQuad(v-n*1.6,v+side*1.35+n,v,v-side*1.35+n,ink)
end
local function preview(s,t)
    local hit=s.hit
    if not s.preview or not hit or not hit.Hit or hit.HitSky or hit.StartSolid then
        s.marker=nil; return
    end
    local r=s.plan
    local target=r and r.target or hit.HitPos
    local normal=r and r.to or hit.HitNormal
    local m=s.marker
    if not m then m={n=normal,pos=target}; s.marker=m end
    local k=1-math.exp(-FrameTime()*28)
    local rot=A.Turn(m.n,normal,EyeAngles():Forward(),t)
    m.n=A.Rotate(m.n,rot.axis,math.rad(rot.angle)*k)
    m.pos=m.pos:DistToSqr(target)>48^2 and target or LerpVector(k,m.pos,target)
    local f=A.Flat(EyeAngles():Forward(),s.up)
    if r then f=A.Rotate(f,r.axis,math.rad(r.angle)) end
    dial(m.pos,m.n,f,1,1,not r,t)
end
local function debris(a,k)
    local alpha=(1-k)^1.55
    local x,y=axes(a.old)
    local gain=a.gain
    local c=shade(2,205*alpha*gain)
    local d=shade(3,155*alpha*gain)
    render.SetColorMaterial()
    for i=1,7 do
        local v=radial(x,y,i*2.39996)
        local side=a.old:Cross(v)
        local h=i%3
        local pos=a.start+v*(4+h*4+k*5)+a.old*(2+(h+1)*k*7)
            -a.n*(k*k*(28+7*i))
        local axis=A.Rotate(v,side,k*(3+h))
        local width=side*(.35+.09*h)
        strip(pos-axis*.85,pos+axis*(1.3+h),width,i%2==0 and c or d)
        render.DrawLine(pos+side*4,pos+side*4+a.n*(1+k*4),d,true)
    end
end
local function wave(a,k)
    local pos=a.x+a.n*.66
    local x,y=axes(a.n)
    local r=2+(1-(1-k)^3)*(11+a.gain*26)
    local c=shade(2,(1-k)^2*225*a.gain)
    render.SetColorMaterial()
    for i=0,5 do
        local angle=i*tau/6
        arc(pos,x,y,r,.38,angle+.04,.93,6,c)
        local v=radial(x,y,angle)
        strip(pos+v*(r*.69),pos+v*(r*1.13),a.n:Cross(v)*.11,c)
    end
    if a.dust then
        render.SetMaterial(dust)
        local gray=a.dust
        local cloud=Color(gray,gray*.95,gray*.93,75*a.gain*(1-k)^2)
        for i=1,5 do
            local v=radial(x,y,i*2.4)
            render.DrawSprite(pos+v*r*.63+a.n*(4+k*(4+i)),6+k*19,5+k*10,cloud)
        end
    end
end
local function update()
    local t=CurTime()
    for p,a in pairs(fx) do
        if not IsValid(p) or t>a.at+a.span then fx[p]=nil end
    end
    if not next(fx) then hook.Remove('Think',id) end
end
function A.ClearFX(p)
    fx[p]=nil
    if not next(fx) then hook.Remove('Think',id) end
end
net.Receive('bz_axis_effect',function()
    local p=net.ReadEntity()
    local kind=net.ReadUInt(3)
    local s=A.owners[p]
    if not s then return end
    if kind==0 then
        A.ClearFX(p); s.block=CurTime()+.56
        if CurTime()>(s.mute or 0) then A.Sound('blocked'); s.mute=CurTime()+.45 end
        return
    end
    s.block=nil
    if kind==3 then A.ClearFX(p); A.Sound('reset'); return end
    local pt,n,value,t=net.ReadVector(),net.ReadNormal(),net.ReadFloat(),net.ReadFloat()
    local shift=kind==1
    local r=s.turn
    local angle=r and r.angle or 0
    local gain=math.Clamp(angle/165+(shift and .24 or value/540),.23,1)
    local a={x=pt,n=n,at=t,span=shift and value or .36,shift=shift,
        old=r and r.from or s.up,start=p:GetPos(),gain=gain}
    if not shift then
        local mat=util.TraceLine({start=pt+n*3,endpos=pt-n*4,filter=p}).MatType
        if mat==MAT_DIRT or mat==MAT_SAND then a.dust=164
        elseif mat==MAT_CONCRETE or mat==MAT_WOOD or mat==MAT_TILE then a.dust=115 end
    elseif p==LocalPlayer() then
        A.Sound('confirm')
        s.preview=nil; s.marker=nil
    end
    lens=lens or Material('sprites/heatwave')
    dust=dust or Material('particle/particle_smokegrenade')
    fx[p]=a
    hook.Add('Think',id,update)
    A.Sound(shift and 'shift' or 'land',shift and a.start or pt,gain)
end)
hook.Add('PostDrawTranslucentRenderables',id,function(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local me=LocalPlayer()
    local s=A.owners[me]
    if s then
        preview(s,CurTime())
        if A.debug then
            local n=A.Up(s,CurTime())
            local e,c=A.Box(s,n,s.duck)
            render.DrawWireframeBox(me:GetPos()+c,angle_zero,-e,e,palette[1],true)
            if s.plan then
                local r=s.plan
                local last=r.origin
                for i=1,10 do
                    local x,ext=A.Path(r,r.start+r.travel*i/10)
                    render.DrawLine(last,x,palette[3],true)
                    if i%2==0 then render.DrawWireframeBox(x,angle_zero,-ext,ext,palette[2],true) end
                    last=x
                end
            end
        end
    end
    local updated=false
    for p,a in pairs(fx) do
        if IsValid(p) and EyePos():DistToSqr(a.x)<1800^2 then
            local age=CurTime()-a.at
            local k=math.Clamp(age/a.span,0,1)
            if a.shift then
                if me==p then dial(a.x,a.n,EyeAngles():Forward(),1-A.Smooth(age/.145),1-k,false,CurTime()) end
                debris(a,k)
                if p~=me and k<.9 and not lens:IsError() then
                    if not updated then render.UpdateRefractTexture(); updated=true end
                    local f=math.sin(math.pi*k/.9)*a.gain
                    render.SetMaterial(lens)
                    render.DrawSprite(p:WorldSpaceCenter(),30+20*f,49+22*f,Color(255,255,255,115*f))
                end
            else wave(a,k) end
        end
    end
end)
