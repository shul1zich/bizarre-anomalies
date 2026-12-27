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
local dust,screen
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
local function wave(a,k)
    local pos=a.x+a.n*.66
    local x,y=axes(a.n)
    local r=2+(1-(1-k)^3)*(11+a.gain*26)
    local c=shade(2,(1-k)^2*225*a.gain)
    render.SetColorMaterial()
    if not a.shift then
        for i=0,5 do
            local angle=i*tau/6
            arc(pos,x,y,r,.38,angle+.04,.93,6,c)
            local v=radial(x,y,angle)
            strip(pos+v*(r*.69),pos+v*(r*1.13),a.n:Cross(v)*.11,c)
        end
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
    if p==LocalPlayer() then hook.Remove('RenderScreenspaceEffects',id) end
    if not next(fx) then hook.Remove('Think',id) end
end

-- Short, tapered directional marks at the edges only. The tiny radial
-- optical pulse never changes the centre point or the player's aim.
local function awaken()
    local born=CurTime()
    hook.Add('RenderScreenspaceEffects',id,function()
        local p=LocalPlayer()
        local k=(CurTime()-born)/.34
        if k>=1 or not A.Active(p) or not p:Alive() then
            hook.Remove('RenderScreenspaceEffects',id)
            return
        end
        local w,h=ScrW(),ScrH()
        local pulse=math.sin(math.pi*k)^2
        render.UpdateScreenEffectTexture()
        screen=screen or CreateMaterial('bz_axis_lens','UnlitGeneric',{
            ['$basetexture']=render.GetScreenEffectTexture():GetName(),['$ignorez']='1'})
        render.SetMaterial(screen)
        local zoom=1+.009*pulse
        render.DrawScreenQuadEx(w*(1-zoom)*.5,h*(1-zoom)*.5,w*zoom,h*zoom)
        cam.Start2D()
        draw.NoTexture()
        for dir=-1,1,2 do
            for i=-3,3 do
                local x=w*(.5+dir*(.41+.09*k-.008*(i%3)))
                local y=h*(.5+i*(.113+.014*k))
                surface.SetDrawColor(216,206,255,110*pulse*(.45+.16*math.abs(i)))
                surface.DrawLine(x,y,x+dir*w*.033*pulse,y+i*h*.011*pulse)
            end
        end
        cam.End2D()
    end)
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
    if kind==4 then A.Sound('shift'); awaken(); return end
    local pt,n,value,t=net.ReadVector(),net.ReadNormal(),net.ReadFloat(),net.ReadFloat()
    local shift=kind==1
    local gain=math.Clamp(shift and value/105 or value/540,.16,1)
    if not s.active or EyePos():DistToSqr(pt)>1800^2 then return end
    local mat=util.TraceLine({start=pt+n*3,endpos=pt-n*4,filter=p}).MatType
    local shadeValue=mat==MAT_DIRT or mat==MAT_SAND
    local a={x=pt,n=n,at=t,span=shift and .27 or .36,shift=shift,
        gain=gain,dust=shadeValue and 164 or 115}
    dust=dust or Material('particle/particle_smokegrenade')
    fx[p]=a
    hook.Add('Think',id,update)
    if not shift then A.Sound('land',pt,gain) end
end)
hook.Add('PostDrawTranslucentRenderables',id,function(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    for p,a in pairs(fx) do
        if IsValid(p) and EyePos():DistToSqr(a.x)<1800^2 then
            wave(a,math.Clamp((CurTime()-a.at)/a.span,0,1))
        end
    end
end)
