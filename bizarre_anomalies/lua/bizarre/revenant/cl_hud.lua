-- Opaque cut plates, five recessed sockets, engraved rim and independent
-- selector. Geometry is rebuilt only on a resolution change.
local R,S=BZ.Revenant,BZ.Schultz
local C=R.C
local black,shade,steel,light,bone,red,wine=Color(7,7,9),Color(33,34,37),Color(103,106,108),
    Color(174,172,165),Color(241,235,216),Color(227,44,47),Color(116,17,30)
local cache
local function shape(...)
    local poly={}
    for i=1,select('#',...),2 do poly[#poly+1]={x=select(i,...),y=select(i+1,...)} end
    return poly
end
local function circle(n)
    local p={}
    for i=1,n do
        local a=i*math.pi*2/n
        p[i]={x=0,y=0,u=math.sin(a),v=math.cos(a)}
    end
    return p
end
local function create()
    local w,h=ScrW(),ScrH()
    local k=math.min(w/1150,h/950,1.38)
    local l={w=w,h=h,k=k,x=16*k,y=h*.04+130*k,disk=circle(40),socket=circle(20),drum={},marks={},fonts={}}
    for f,size in pairs({brand=25,num=48,sub=15,skill=22,small=16,subnum=23,cap=37}) do
        l.fonts[f]='BZ.Rev.'..f
        surface.CreateFont(l.fonts[f],{font=(f=='num' or f=='cap' or f=='skill') and 'Impact' or 'Roboto Condensed',
            size=math.max(9,math.Round(size*k)),weight=900,italic=f=='skill' or f=='num',antialias=true})
    end
    local function plate(color,...)
        local p=shape(...)
        for _,v in ipairs(p) do v.x=l.x+v.x*k; v.y=l.y+v.y*k end
        p.tint=color
        return p
    end
    l.id=plate(black,0,9,231,9,212,44,0,44)
    l.tag=plate(bone,204,46,355,46,348,64,195,64)
    l.idBar=plate(wine,235,9,250,9,231,44,216,44)
    l.prev=plate(shade,177,73,407,73,392,99,163,99)
    l.next=plate(shade,155,181,395,181,383,204,143,204)
    l.trim=plate(red,136,104,161,104,126,177,99,177)
    l.sel=plate(black,163,104,506,104,466,177,128,177)
    l.num=plate(bone,163,104,238,104,205,177,128,177)
    l.count=plate(black,143,213,352,213,320,273,120,273)
    l.countTag=plate(steel,147,275,311,275,303,293,137,293)
    l.time=plate(black,0,155,533,155,481,246,0,246)
    l.skull=plate(black,0,-126,295,-126,278,-10,0,-10)
    l.info=plate(black,330,238,505,238,488,268,316,268)
    for i=1,50 do
        local a=i*math.pi/25
        local r=i%5==0 and 74 or 77
        l.marks[i]=plate(i%5==0 and bone or steel,
            84+math.sin(a)*r,189-math.cos(a)*r,84+math.sin(a+.024)*r,189-math.cos(a+.024)*r,
            84+math.sin(a+.024)*80,189-math.cos(a+.024)*80,84+math.sin(a)*80,189-math.cos(a)*80)
    end
    for i=1,5 do l.drum[i]={angle=(i-1)*math.pi*.4} end
    cache=l
    return l
end
local function plate(p,delta)
    delta=delta or 0
    local dx=delta-(p.delta or 0)
    if dx~=0 then for _,v in ipairs(p) do v.x=v.x+dx end; p.delta=delta end
    surface.SetDrawColor(p.tint); surface.DrawPoly(p)
end
local function rect(x,y,w,h,c)
    local l=cache
    surface.SetDrawColor(c)
    surface.DrawRect(l.x+x*l.k,l.y+y*l.k,w*l.k,math.max(1,h*l.k))
end
local function label(s,f,x,y,c)
    local l=cache
    draw.SimpleText(s,l.fonts[f],l.x+x*l.k,l.y+y*l.k,c,TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
end
local function disk(x,y,r,c)
    local l=cache
    local p=r>30 and l.disk or l.socket
    for _,v in ipairs(p) do v.x=l.x+(x+r*v.u)*l.k; v.y=l.y+(y-r*v.v)*l.k end
    surface.SetDrawColor(c); surface.DrawPoly(p)
end
local function cylinder(l,s,t)
    disk(84,189,84,black); disk(84,189,81,light); disk(84,189,80,black)
    for i=1,50 do plate(l.marks[i]) end
    disk(84,189,72,steel); disk(84,189,70,black); disk(84,189,68,shade)
    local shift=math.max(0,1-(t-s.spin)/.18)^3*s.turns*math.pi*.4
    for i=1,5 do
        local a=l.drum[i].angle+shift
        local x,y=84+45*math.sin(a),189-45*math.cos(a)
        local d=s.drum[i]
        local charged=S.Charged(s.mask,i) and d==1
        disk(x,y+1,22,light); disk(x,y,22,black)
        if d~=0 then
            disk(x,y,18,charged and red or d==1 and bone or steel)
            disk(x,y,15,charged and wine or d==1 and light or shade)
            disk(x,y,11,charged and red or d==1 and bone or black)
            disk(x,y,6,charged and black or steel)
            disk(x,y,4,charged and bone or d==1 and black or shade)
            if d==-1 then rect(x-8,y-1,16,2,steel) end
        else disk(x,y,15,shade); disk(x,y,14,black) end
    end
    disk(84,189,18,black); disk(84,189,14,steel); disk(84,189,12,shade)
    rect(82,179,4,20,bone); rect(78,185,12,3,bone)
    rect(81,103,6,9,red)
end
local zones={{201,-81},{253,-81},{215,-31},{239,-31},{227,-108}}
local function lock(l,s,t)
    plate(l.skull)
    label('FIVE SOULS','skill',12,-102,bone)
    local progress=math.Clamp(1-(s.lockEnd-t)/C.lockTime,0,1)
    for i=1,5 do
        rect(i*30-18,-79,23,26,i<s.shot and wine or progress*5>=i and red or steel)
        rect(i*30-15,-76,17,20,black)
        rect(i*30-10,-72,7,12,bone)
    end
    rect(12,-44,153,3,steel); rect(12,-44,153*progress,3,red)
    label(s.shot>0 and 'EXECUTION' or ('LOCK   %03d%%'):format(math.floor(progress*100)),'sub',12,-26,bone)
    disk(227,-108,10,light); rect(213,-96,28,40,light)
    rect(201,-94,52,10,light); rect(197,-90,9,29,light); rect(249,-90,9,29,light)
    rect(210,-55,12,37,light); rect(232,-55,12,37,light)
    for i,v in ipairs(zones) do disk(v[1],v[2],6,black); disk(v[1],v[2],4,i<s.shot and steel or red) end
end
function R.HUD(s)
    local p=LocalPlayer()
    if not s or not IsValid(p) then return end
    local l=cache and cache.w==ScrW() and cache.h==ScrH() and cache or create()
    local t=CurTime()
    draw.NoTexture()
    if s.dead then
        local left=math.max(0,s.ends-t)
        plate(l.time)
        label('REINCARNATION','cap',14,199,bone)
        label(('%.1f'):format(left),'num',364,198,red)
        rect(0,247,477*math.min(1,left/C.respawn),5,red)
        return
    end
    if not p:Alive() then return end
    local i=s.choice
    local key=C.order[i]
    local rem=(s.cd[key] or 0)-t
    local prone=BZ.Body(p)~=p
    local status=key=='quick' and (prone and 'RAGDOLL LOCKED' or s.quick and 'ACTIVE' or 'INACTIVE')
        or rem>0 and ('%.1f s'):format(rem) or key=='ricochet' and s.mask~=0 and 'CHARGED'
        or key=='souls' and S.Count(s.drum)<5 and 'FULL DRUM REQUIRED' or 'READY'
    local dx=48+math.max(0,1-(t-s.slide)/.11)^2*21
    plate(l.id); plate(l.idBar); plate(l.tag)
    label('SCHULTZ / II','brand',9,26,bone)
    label('THE REVENANT','sub',213,55,black)
    plate(l.prev); plate(l.next,34*l.k)
    label(C.names[C.order[(i-2)%#C.order+1]],'sub',236,84,light)
    label(C.names[C.order[i%#C.order+1]],'sub',248,195,light)
    plate(l.trim,dx*l.k); plate(l.sel,dx*l.k); plate(l.num,dx*l.k)
    label(('0%d'):format(i),'num',153+dx,139,black)
    label(C.names[key],'skill',245+dx,127,bone)
    label(status,'small',237+dx,158,rem>0 and light or bone)
    rect(222+dx,151,5,14,rem>0 and wine or red)
    plate(l.count,36*l.k); plate(l.countTag,36*l.k)
    label(('0%d'):format(S.Count(s.drum)),'num',212,242,bone)
    label('/ 05','subnum',296,252,light)
    label('REQUIEM','sub',218,284,black)
    cylinder(l,s,t)
    label('ALT + ↕    /    '..(prone and 'E ×2' or 'E')..(key=='souls' and '  УДЕРЖАТЬ' or '  ПРИМЕНИТЬ'),'small',8,309,bone)
    if s.cloneEnd>t then plate(l.info,45*l.k); label(('COPY   %.1f s'):format(s.cloneEnd-t),'sub',392,253,bone) end
    if s.lockEnd>0 then lock(l,s,t) end
end
