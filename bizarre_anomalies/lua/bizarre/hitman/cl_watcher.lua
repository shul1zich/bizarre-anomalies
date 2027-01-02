-- THE WATCHER. Two independent lid splines bound the visible eyeball.
-- All layers are unwrapped in eye space. No stencil, RT or full-screen pass.
local H=BZ.Hitman
local id=H.id..'.Watcher'
local sin,cos,pi,abs,floor=math.sin,math.cos,math.pi,math.abs,math.floor
local function layout(s)
    local k=math.Clamp(math.min(ScrH()/980,ScrW()/1550),.78,2)
    s.k=k
    for i,size in ipairs({15,13,22}) do
        surface.CreateFont(id..i,{font='Roboto',size=math.Round(k*size),weight=i==2 and 600 or 820,
            extended=true,antialias=true})
    end
end
local function vertex(v,x,y,u,t,c,g,b,a)
    v.x,v.y=x,y
    mesh.Position(v)
    mesh.TexCoord(0,u,t)
    mesh.Color(c,g,b,a)
    mesh.AdvanceVertex()
end
local function grid(n)
    local rows={n=n}
    for i=0,n do
        local u=i/n
        local shape=math.max(0,sin(u*pi))^.74
        rows[i]={u=u,shape=shape,slope=.027-.066*u+.012*sin(2*pi*u)}
    end
    return rows
end
local function eye(s,x,y,w,o,hot,alpha,small)
    if alpha<2 then return end
    local assets=s.art
    local rows=small and s.mini or s.grid
    local v=s.vertex
    local n=rows.n
    local t=CurTime()
    local shake=hot*.008
    local dx=s.look*.104+shake*sin(t*34)
    local dy=.008+s.lookY*.02+shake*cos(t*39)
    local diameter=.338-.038*o
    local a=math.min(255,alpha)
    surface.SetDrawColor(255,255,255,a)
    surface.SetMaterial(assets.skin)
    surface.DrawTexturedRect(x-.76*w,y-.435*w,w*1.52,w*.87)
    for i=0,n do
        local r=rows[i]
        local z=r.shape
        local crease=r.slope+(.064+.035*(1-o))*z
        r.x=x+(r.u-.5)*w
        r.top=crease-(.265+.024*r.u)*z*o
        r.bot=crease+(.091+.009*r.u)*z*o
        r.outer=.026+.14*z
    end
    local function slice(mat,layer,opacity)
        render.SetMaterial(mat)
        mesh.Begin(MATERIAL_QUADS,n)
        for i=1,n do
            local l,r=rows[i-1],rows[i]
            local u1,u2=l.u,r.u
            local t1,t2,b1,b2=l.top,r.top,l.bot,r.bot
            local v1,v2,v3,v4=t1*2+.5,t2*2+.5,b1*2+.5,b2*2+.5
            local top,btm,g,b=157,243,1,1
            if layer==1 then -- moving iris, clipped to the lids without stretching it
                u1=math.Clamp((u1-.5-dx)/diameter+.5,0,1)
                u2=math.Clamp((u2-.5-dx)/diameter+.5,0,1)
                t1,t2=math.max(t1,dy-diameter*.5),math.max(t2,dy-diameter*.5)
                b1,b2=math.min(b1,dy+diameter*.5),math.min(b2,dy+diameter*.5)
                v1,v2=(t1-dy)/diameter+.5,(t2-dy)/diameter+.5
                v3,v4=(b1-dy)/diameter+.5,(b2-dy)/diameter+.5
                top,btm=232,255
            elseif layer==2 then top,btm,g,b=191,229,.034,.078
            elseif layer==3 or layer==5 then
                b1,b2=t1+.005,t2+.005
                t1,t2=t1-l.outer,t2-r.outer
                v1,v2,v3,v4=1,1,0,0
                top,btm=191,248
            elseif layer==4 then
                t1,t2=b1-.005,b2-.005
                local rim=.22+.52*H.Smooth(o*2)
                b1,b2=b1+l.outer*rim,b2+r.outer*rim
                v1,v2,v3,v4=0,0,1,1
                top,btm=251,140
            end
            vertex(v,l.x,y+t1*w,u1,v1,top,top*g,top*b,opacity)
            vertex(v,r.x,y+t2*w,u2,v2,top,top*g,top*b,opacity)
            vertex(v,r.x,y+b2*w,u2,v4,btm,btm*g,btm*b,opacity)
            vertex(v,l.x,y+b1*w,u1,v3,btm,btm*g,btm*b,opacity)
        end
        mesh.End()
    end
    if o>.018 then
        slice(assets.sclera,0,a)
        if hot>.01 and not small then slice(assets.vessels,2,a*hot) end
        slice(assets.iris,1,a*H.Smooth((o-.05)/.19))
    end
    slice(assets.lid,4,a*(.48+.52*H.Smooth(o*2)))
    slice(assets.lid,3,a)
    if not small then slice(assets.lashes,5,a) end
end

local function arc(s,x,y,r,f,alpha)
    draw.NoTexture()
    local a=s.arc
    local p=s.quad
    for i=1,64 do
        local v,b=a[i-1],a[i]
        local white=i<=f*64
        local q=r+(white and 2 or .7)*s.k
        p[1].x,p[1].y=x+v[1]*r,y+v[2]*r
        p[2].x,p[2].y=x+v[1]*q,y+v[2]*q
        p[3].x,p[3].y=x+b[1]*q,y+b[2]*q
        p[4].x,p[4].y=x+b[1]*r,y+b[2]*r
        surface.SetDrawColor(224,225,222,alpha*(white and 224 or 49))
        surface.DrawPoly(p)
    end
end
local function label(s,str,face,x,y,color)
    draw.SimpleTextOutlined(str,id..face,floor(x+.5),floor(y+.5),color,
        TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,math.max(1,floor(s.k)),s.shadow)
end
local function follow(a,b,n,dt)
    return a+(b-a)*(1-math.exp(-dt*n))
end
local function audio(s,t)
    local hot=H.Smooth((s.level-68)/29)
    local strain=H.Smooth(s.level/84)
    s.duck=hot*.52
    if strain>.002 and t>=s.nextBeat then
        if s.pulse:IsPlaying() then s.pulse:Stop() end
        s.pulse:PlayEx(.09+strain*.52,88+strain*37)
        s.nextBeat=t+1.12-.66*strain
    end
    if hot>.01 then
        if not s.drone:IsPlaying() then s.drone:PlayEx(0,100) end
        if t>=(s.mixAt or 0) and hot~=s.mix then
            s.drone:ChangeVolume(hot*.37,.12)
            s.mix,s.mixAt=hot,t+.08
        end
    elseif s.drone:IsPlaying() then s.drone:Stop(); s.mix=nil end
end
-- Mirrored facets leave genuine gaps for the eye slits. Reuse the
-- watcher's quad and separate each facet briefly when the cover breaks.
local facets={
    {0,-23,18,-20,23,-9,1,-6,247},
    {1,-6,23,-9,19,-3,6,0,208},
    {0,-6,6,0,3,10,0,8,232},
    {3,5,16,2,20,-1,15,12,215},
    {3,5,15,12,8,21,0,17,192},
    {0,17,8,21,4,24,0,24,228}
}
local function mask(s,x,y,t)
    local f=s.broke and H.Smooth((t-s.broke)/.38) or 0
    if f>=1 then s.broke=nil; return end
    local alpha=s.broke and 1-f or H.Smooth((s.closed-.26)/.74)
    if alpha<.01 then return end
    draw.NoTexture()
    for side=-1,1,2 do
        for i,q in ipairs(facets) do
            local dx=x+side*(.4+f*(7+4*(i%3)))*s.k
            local dy=y+f*(i*6-18+f*10)*s.k
            for j=1,4 do
                local v=s.quad[side>0 and j or 5-j]
                v.x=dx+side*q[j*2-1]*s.k
                v.y=dy+q[j*2]*s.k
            end
            local c=q[9]-(side==1 and 28 or 0)
            surface.SetDrawColor(c,c-7,c-14,alpha*246)
            surface.DrawPoly(s.quad)
        end
    end
end
local function prompt(s,t,x,y)
    local w=s.p:GetActiveWeapon()
    if s.vanish or s.mask or not IsValid(w) or not w.BZHitmanControl then
        s.copy,s.probeAt=nil,nil
        return
    end
    if t>=(s.probeAt or 0) then
        s.copy=H.Corpse(s.p)
        s.probeAt=t+.12
    end
    if IsValid(s.copy) then label(s,BZ.L('hit.copy'),1,x,y+21*s.k,s.white) end
end
local function drawWatcher(s)
    local t,dt,k=CurTime(),math.min(.15,FrameTime()),s.k
    local top=ScrH()*.67
    if hg and IsValid(hg.chat) and hg.chat.GetPos then
        local _,pos=hg.chat:GetPos()
        if pos and pos>0 then top=math.min(top,pos) end
    end
    local x=151*k
    local y=math.max(117*k,top-(BZ.AnomalyActive(s.p,'off_axis') and 275 or 123)*k)
    s.closed=follow(s.closed or 0,s.mask and 1 or 0,11,dt)
    s.level=follow(s.level,s.mask and 0 or s.x,13,dt)
    s.fold=follow(s.fold,s.vanish and 1 or 0,s.vanish and 17 or 7,dt)
    s.alert=follow(s.alert,not s.mask and s.count>0 and 1 or 0,7,dt)
    local danger=s.level/100
    local red=H.Smooth((danger-.72)/.18)
    local hot=H.Smooth((danger-.83)/.17)
    local beat=.5+.5*sin(t*9)
    local angle=s.dir*pi/4
    s.look=follow(s.look,-sin(angle)*s.alert,6,dt)
    s.lookY=follow(s.lookY,-cos(angle)*s.alert,6,dt)
    local f=s.fold
    local open=math.min(1,danger*1.19+.037*s.alert+.12*H.Smooth((danger-.4)/.24))*(1-H.Smooth(f*2))
    local width=(123+49*H.Smooth(danger*2)+hot*4*beat)*k
    local alpha=(1-H.Smooth((s.closed-.32)/.68))*(1-H.Smooth((f-.44)/.56))*(219+36*danger)
    local text=s.white
    local tint=red*(.74+.26*beat)
    text.g,text.b=235-153*tint,235-143*tint
    for j=1,3 do
        local weight=follow(s.others[j],not s.mask and s.count>j and 1 or 0,6,dt)
        s.others[j]=weight
        if weight>.015 then
            local off=j==1 and -72 or j==2 and 72 or 0
            eye(s,x+off*k,y-(j==3 and 81 or 61)*k,(38+6*weight)*k,
                (.65+.29*sin(t*1.7+j))*weight,0,alpha*weight*.86,true)
        end
    end
    eye(s,x,y,width,open,red,alpha,false)
    if s.mask or s.broke then mask(s,x,y,t) end
    if s.mask then
        label(s,BZ.L('hit.disguised'),1,x,y+41*k,s.gray)
        BZ.DrawLabel(252*k,s.mask,id..'3',x,y+64*k,text,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        return
    end
    if s.alert>.03 and f<.5 then
        local dx,dy=-sin(angle),-cos(angle)
        local cx,cy=x+dx*width*.61,y+dy*width*(.23+.058*open)
        surface.SetDrawColor(244,235-115*red,229-105*red,s.alert*231)
        for sign=-1,1,2 do
            surface.DrawLine(cx,cy,cx+(sign*dy*5-dx*5)*k,cy+(-sign*dx*5-dy*5)*k)
        end
    end
    local status=s.x>=80 and 'hit.critical' or s.count>0 and 'hit.seen' or s.x>0 and 'hit.clearing' or 'hit.unseen'
    local cd=math.max(0,s.ready-t)
    local wait=math.ceil(math.max(0,s.due-t))
    if f>.02 then arc(s,x,y,40*k,math.Clamp(((s.vanish or t)-t)/H.duration,0,1),f) end
    if s.vanish then
        if f>.67 then label(s,tostring(math.ceil(math.max(0,s.vanish-t))),3,x,y,text) end
        label(s,'VANISH',1,x,y+55*k,text)
    else
        local desc=BZ.L(status)
        if s.level>.5 then desc=desc..'  '..math.Round(s.level)..'%' end
        label(s,desc,1,x,y+(41+21*H.Smooth(danger*2))*k,text)
    end
    local bottom=y+(s.vanish and 76 or 62+21*H.Smooth(danger*2))*k
    local ready=cd>0 and BZ.L('hit.seconds',math.ceil(cd)) or BZ.L('hit.ready')
    local stock=BZ.L('hit.flash',s.stock)
    if s.stock<2 then stock=stock..'  +'..BZ.L('hit.seconds',wait) end
    label(s,(s.vanish and '' or 'VANISH  '..ready..'     /     ')..stock,2,x,bottom,s.gray)
    prompt(s,t,x,bottom)
    audio(s,t)
end
function H.OpenWatcher(s)
    layout(s)
    s.vertex=Vector()
    s.white,s.gray,s.shadow=Color(242,235,235),Color(206,205,202),Color(9,8,10,242)
    s.art={}
    for _,key in ipairs({'skin','lid','lashes','iris','sclera','vessels'}) do
        s.art[key]=Material('bizarre_anomalies/hitman/'..key..'.png','smooth mips')
    end
    s.grid,s.mini=grid(32),grid(14)
    s.arc,s.quad={},{{},{},{},{}}
    for i=0,64 do
        local a=i*pi/32
        s.arc[i]={sin(a),-cos(a)}
    end
    s.level,s.alert,s.look,s.lookY,s.fold,s.duck,s.nextBeat=0,0,0,0,0,0,0
    s.others={0,0,0}
    s.pulse=CreateSound(s.p,H.sounds.pulse)
    s.drone=CreateSound(s.p,H.sounds.pressure)
    s.notice=CreateSound(s.p,H.sounds.notice)
    hook.Add('HUDPaint',id,function() drawWatcher(s) end)
    hook.Add('OnScreenSizeChanged',id,function() layout(s) end)
    hook.Add('EntityEmitSound',id,function(d)
        if s.duck<.01 or d.Channel==CHAN_VOICE or (d.SoundName or ''):find('bizarre_anomalies/hitman/',1,true) then return end
        if H.MuteObserverSound(d)==false then return false end
        d.Volume=(d.Volume or 1)*(1-s.duck)
        return true
    end)
end
function H.Feedback(s)
    if s.mask then
        s.duck,s.mix,s.noticed=0,nil,false
        s.pulse:Stop(); s.drone:Stop(); s.notice:Stop()
        return
    end
    if s.count>0 and not s.noticed and CurTime()>=(s.alertAt or 0) then
        s.notice:PlayEx(.52,100)
        s.alertAt=CurTime()+4
    end
    s.noticed=s.count>0
end
function H.CloseWatcher(s)
    s.pulse:Stop(); s.drone:Stop(); s.notice:Stop()
    hook.Remove('HUDPaint',id)
    hook.Remove('OnScreenSizeChanged',id)
    hook.Remove('EntityEmitSound',id)
end
