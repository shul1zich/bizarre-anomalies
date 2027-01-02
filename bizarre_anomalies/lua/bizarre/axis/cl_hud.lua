local A=BZ.Axis
local lavender,light,milk,ink,red=unpack(A.palette)
local graphite=Color(23,22,29,221)
local inlay=Color(42,38,57,240)
local tick=Color(156,147,189,191)
local low=Color(124,113,160,79)
local ghost=Color(216,206,255,129)
local fonts={'BZA.Micro','BZA.Title','BZA.Degree','BZA.State'}
local k,x,y,card,disc,marks
local function poly(points,c)
    surface.SetDrawColor(c); surface.DrawPoly(points)
end
local function pt(i,j) return {x=x+i*k,y=y+j*k} end
local function layout()
    k=math.Clamp(math.min(ScrH()/1020,ScrW()/1550),.78,1.8)
    x=math.floor(28*k)
    -- Z-City places zChatbox at 67% of screen height. Respect an
    -- earlier top edge on a scaled layout, with room for debug text.
    local top=ScrH()*.67
    local panel=hg and hg.chat
    if IsValid(panel) and panel.GetPos then
        local _,cy=panel:GetPos()
        if cy and cy>0 then top=math.min(top,cy) end
    end
    y=math.max(22,math.floor(top-148*k))
    for i,size in ipairs({14,19,32,17}) do
        surface.CreateFont(fonts[i],{font='Roboto',size=math.Round(k*size),weight=i==3 and 550 or 730,extended=true})
    end
    card={pt(0,0),pt(274,0),pt(291,17),pt(291,132),pt(14,132),pt(0,118)}
    disc={}; marks={}
    for i=0,71 do
        local a=math.rad(i*5)
        local m=i%18==0 and 8 or i%6==0 and 5 or 2
        local dx,dy=math.sin(a),math.cos(a)
        disc[i+1]=pt(57+dx*44,55-dy*44)
        marks[i+1]=pt(57+dx*(44-m),55-dy*(44-m))
    end
end
hook.Add('OnScreenSizeChanged','BZ.Axis',function() card=nil end)
local function text(i,l,str,f,c,w,align)
    BZ.DrawLabel(w*k,str,fonts[f],x+i*k,y+l*k,c,align or TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
end
local function line(i,j,u,v,c)
    surface.SetDrawColor(c)
    surface.DrawLine(x+k*i,y+k*j,x+k*u,y+k*v)
end
local function needle(a,c,outline)
    local dx,dy=math.sin(a),math.cos(a)
    local function polar(h,w) return pt(57+dx*h+dy*w,55+dy*h-dx*w) end
    local points={polar(42,0),polar(28,-5),polar(28,5)}
    if outline then
        surface.SetDrawColor(c)
        for i,p in ipairs(points) do
            local q=points[i%3+1]
            surface.DrawLine(p.x,p.y,q.x,q.y)
        end
    else
        local start=polar(6,0)
        surface.SetDrawColor(c)
        surface.DrawLine(start.x,start.y,points[1].x,points[1].y)
        poly(points,c)
    end
end
-- Project world down into the body frame. When facing straight along
-- the slope, use the tilt magnitude on the last known side.
local function bank(s,n,right)
    local horiz=-right.z
    local side=math.abs(horiz)<.025 and (s.bank and math.sin(s.bank)<0 and -1 or 1)
        or (horiz<0 and -1 or 1)
    local projected=math.atan2(math.abs(horiz),n.z)
    if math.abs(horiz)<.2 then
        local tilt=math.acos(math.Clamp(n.z,-1,1))
        projected=tilt+(projected-tilt)*A.Smooth(math.abs(horiz)*5)
    end
    return side*projected
end
local function gauge(s,n,t,accent,phase,power)
    poly(disc,inlay)
    for i,a in ipairs(disc) do
        local b,c=disc[i%72+1],marks[i]
        surface.SetDrawColor(tick)
        surface.DrawLine(a.x,a.y,b.x,b.y)
        surface.SetDrawColor((i-1)%6==0 and milk or tick)
        surface.DrawLine(a.x,a.y,c.x,c.y)
    end
    if power>0 then
        -- A single travelling highlight on the existing rim.
        local head=math.floor(phase*72)
        for i=0,11 do
            local a,b=disc[(head-i)%72+1],disc[(head-i+1)%72+1]
            surface.SetDrawColor(229,219,255,power*(250-20*i))
            surface.DrawLine(a.x,a.y,b.x,b.y)
        end
    end
    local f=A.Flat(EyeAngles():Forward(),n)
    local right=f:Cross(n)
    local target=bank(s,n,right)
    local kappa=1-math.exp(-FrameTime()*28)
    s.bank=s.bank and s.bank+math.rad(math.AngleDifference(math.deg(target),math.deg(s.bank)))*kappa or target
    local dx,dy=math.sin(s.bank),math.cos(s.bank)
    for _,sign in ipairs({-1,1}) do
        local u,v=dy*sign,-dx*sign
        line(57+u*7,55+v*7,57+u*33,55+v*33,light)
        line(57+u*18,55+v*18,57+u*18+dx*3,55+v*18+dy*3,lavender)
    end
    local function dot(a,b,r,c)
        poly({pt(a,b-r),pt(a+r,b),pt(a,b+r),pt(a-r,b)},c)
    end
    dot(57,55,3.2,milk)
    if math.abs(f.z)>.1 then dot(57,55+f.z*19,1.8,light) end
    local r=s.turn
    if r then
        local left=(r.reverse and 0 or 1)-A.Phase(r,s.paused or t)
        local nextRight=A.Rotate(right,r.axis,math.rad(r.angle)*left)
        needle(bank(s,r.reverse and r.from or r.to,nextRight),ghost,true)
    end
    needle(s.bank,accent)
end
local function state(s,n,t)
    if (s.block or 0)>t then return 'axis.blocked',red end
    if not s.active then return 'axis.standby',light end
    if IsValid(s.p.FakeRagdoll) then return 'axis.rag',light end
    if s.turn then return 'axis.shift',milk end
    if not s.p:OnGround() then return 'axis.air',light end
    if n.z>.998 then return 'axis.ground',lavender end
    if n.z<-.998 then return 'axis.ceiling',lavender end
    if math.abs(n.z)<.02 then return 'axis.wall',lavender end
    return 'axis.slope',lavender
end
A.OnWalker('HUDPaint','BZ.Axis',function()
    local p=LocalPlayer()
    local s=A.owners[p]
    if not s or not p:Alive() or GetViewEntity()~=p or p.organism and p.organism.otrub then return end
    local t=CurTime()
    if not card then layout() end
    local n=A.Up(s,t)
    local power,phase=A.ScreenPulse(s,t,n)
    local old=surface.GetAlphaMultiplier()
    local status,accent=state(s,n,t)
    local lit=s.active and not (s.turn and s.turn.free)
    local target=lit and (status=='axis.air' and .54 or 1) or 0
    local blend=1-math.exp(-FrameTime()*14)
    s.light=(s.light or 0)+(target-(s.light or 0))*blend
    if s.active then s.degrees=A.Angle(n,vector_up) else s.degrees=(s.degrees or 0)*(1-blend) end
    local alpha=.78+.22*s.light
    surface.SetAlphaMultiplier(old*alpha)
    draw.NoTexture()
    poly(card,graphite)
    poly({pt(117,16),pt(122,16),pt(118,28),pt(113,28)},accent)
    poly({pt(125,16),pt(130,16),pt(126,28),pt(121,28)},milk)
    surface.SetAlphaMultiplier(old*(.48+.52*s.light))
    gauge(s,n,t,lit and lavender or light,phase,power)
    surface.SetAlphaMultiplier(old*alpha)
    text(138,22,'OFF AXIS',2,milk,124)
    text(114,45,'GRAVITY WALK',1,light,159)
    line(114,57,272,57,low)
    text(114,79,math.Round(s.degrees)..'°',3,milk,64)
    text(274,80,BZ.L(status),4,accent,92,TEXT_ALIGN_RIGHT)
    line(15,105,275,105,low)
    if power>0 then
        local cursor=15+260*phase
        for i=0,8 do
            local a=math.max(15,cursor-i*7)
            line(math.max(15,a-7),105,a,105,Color(232,222,255,power*(248-i*28)))
        end
    end
    local action=s.active and BZ.L('axis.toggle') or BZ.L('axis.activate')
    text(17,118,A.Key()..'  '..action,1,milk,115)
    text(274,118,BZ.L('axis.auto'),1,lavender,138,TEXT_ALIGN_RIGHT)
    surface.SetAlphaMultiplier(old)
    if A.debug then
        local msg=string.format('n %.2f %.2f %.2f   v %.0f   %s',n.x,n.y,n.z,p:GetVelocity():Length(),s.reason or 'OK')
        draw.SimpleTextOutlined(msg,'DermaDefaultBold',x,y-18,milk,0,0,1,ink)
    end
end)
