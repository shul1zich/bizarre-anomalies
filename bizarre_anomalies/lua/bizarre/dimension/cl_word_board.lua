-- A two-sided cast-metal desk unit. Static parts are baked into the room
-- mesh. Each seat draws only the flap and glass on its own slanted face.
local D=BZ.Dimension
local K=D.WW
local Board={}
D.WordBoard=Board
local X,Y,Z=Vector(1,0,0),Vector(0,1,0),Vector(0,0,1)
local steel,iron,lip=Color(103,85,61),Color(42,35,27),Color(174,138,89)
local rubber=Color(12,10,8)
function Board.Build(s,q,t)
    local o=s.center+Z*D.RR.tableZ
    local function box(x,y,h,w,d,l,top,face)
        local p=o+Vector(x,y,h)
        q(t[4],p+Z*l,X,Y,Z,w,d,top)
        q(t[4],p,X,Z,-Y,w,l,face)
        q(t[4],p+X*w,Y,Z,X,d,l,face)
        q(t[4],p+X*w+Y*d,-X,Z,Y,w,l,face)
        q(t[4],p+Y*d,-Y,Z,-X,d,l,face)
    end
    -- Feet, rolled plinth, shadow, angled flanges and ribbed top.
    q(t[1],o-X*7.5-Y*16+Z*.025,X,Y,Z,15,32,Color(13,10,8))
    box(-7,-15.6,.05,14,31.2,.55,iron,rubber)
    box(-6.8,-15.2,.6,13.6,30.4,.65,steel,iron)
    box(-6.65,-14.95,1.25,13.3,29.9,.23,lip,steel)
    box(-2.9,-14.7,1.48,5.8,29.4,10.9,steel,iron)
    for _,side in ipairs({-1,1}) do
        local base=o+Vector(side*6.55,-side*14.7,1.48)
        local up=Vector(-side*.309017,0,.951057)
        local n=Vector(side*.951057,0,.309017)
        q(t[4],base,Y*side,up,n,29.4,11.45,iron,iron,steel,steel)
        for _,v in ipairs({-.04,29.1}) do
            q(t[4],base+Y*(v*side)+n*.04,Y*side,up,n,.34,11.53,steel,steel,lip,lip)
        end
        for j=0,5 do
            local h=j*1.8
            local extent=6.55-(h+1.8)*.325
            q(t[4],o+Vector(side*extent,side*14.74,1.48+h),X*(-side),Z,Y*side,extent*2,1.82,iron)
        end
    end
    box(-3.12,-15,12.38,6.24,30,.51,lip,iron)
    box(-3,-14.9,12.89,6,29.8,.26,steel,iron)
    for i=-9,9 do
        q(t[1],o+Vector(-1.6,i*.88,13.17),X,Y,Z,3.2,.36,rubber)
    end
    local side=s.yaw==0 and -1 or 1
    local angle=Angle(0,side*90,72)
    s.board={angle=angle,origin=o+Vector(side*4.86,0,6.94),
        sign=side,hinge=o+Vector(side*4.86,0,6.94)-angle:Forward()*6.28+angle:Up()*.08}
end

local created
local function fonts()
    if created then return end
    created=true
    surface.CreateFont('BZ.PD.Flaps',{font='Roboto',weight=1000,size=152,extended=true})
    surface.CreateFont('BZ.PD.Serial',{font='Roboto',weight=900,size=23,extended=true})
end
local function rect(c,x,y,w,h)
    surface.SetDrawColor(c)
    surface.DrawRect(x,y,w,h)
end
local milk=Color(242,222,174)
local patina=Color(126,108,80)
local dark=Color(24,21,17)
local face=Color(41,37,32)
local amber=Color(255,181,83)
local red=Color(243,87,57)
local off=Color(51,39,25)
local seg={{6,0,29,6},{35,5,6,28},{35,37,6,28},{6,64,29,6},
    {0,37,6,28},{0,5,6,28},{6,32,29,6}}
local numbers={'1111110','0110000','1101101','1111001','0110011','1011011','1011111','1110000','1111111','1111011'}
local function digit(x,n,c)
    local mask=numbers[n+1]
    for i,v in ipairs(seg) do
        rect(mask:sub(i,i)=='1' and c or off,x+v[1],-53+v[2],v[3],v[4])
    end
end
local function panel(g,time,on)
    rect(rubber,-300,-114,600,228)
    rect(patina,-298,-112,596,224)
    rect(dark,-295,-109,590,218)
    for _,x in ipairs({-281,281}) do
        for _,y in ipairs({-95,95}) do
            rect(patina,x-4,y-4,9,9);rect(rubber,x-3,y,7,2)
        end
    end
    rect(rubber,-268,-89,267,178)
    rect(rubber,20,-85,240,137)
    local left=on and math.max(0,g.untilTime-time) or 0
    local ticks=math.min(999,math.ceil(left*10))
    local c=not on and off or left<=3 and red or amber
    digit(55,math.floor(ticks/100),c)
    digit(105,math.floor(ticks/10)%10,c)
    rect(c,157,10,7,7)
    digit(177,ticks%10,c)
    for i=-1,1,2 do
        local x=i==1 and 41 or 161
        rect(rubber,x,62,100,21)
        rect(on and (g.mine==(i==1)) and amber or off,x+3,65,12,15)
        draw.SimpleText(BZ.L(i==1 and 'ww.you' or 'ww.other'),'BZ.PD.Serial',x+58,72,patina,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end
end
function Board.Draw(s)
    local g=s.words
    local b=s.board
    if not b then return end
    fonts()
    local t=CurTime()
    local on=g and not g.paused and not g.out and s.stage==1 and g.untilTime>t
    cam.Start3D2D(b.origin,b.angle,.047)
        panel(g,t,on)
    cam.End3D2D()
    if not on then return end
    -- Turn the vane around its axle. Never rotate the room camera.
    local k=math.Clamp((t-g.changed)/.26,0,1)
    local old=k<.5
    local lift=old and k*2 or (k-1)*2
    local f=math.abs(lift)
    local a=b.angle
    local pos=b.hinge
    if f>0 then
        a=Angle(0,b.sign*90,72+lift*77)
        pos=pos+b.angle:Up()*(3.8*math.abs(math.sin(math.rad(lift*77))))
    end
    cam.Start3D2D(pos,a,.047)
        rect(face,-127,-83,254,166)
        draw.SimpleText(old and (g.prev or '') or g.label=='' and '?' or g.label,'BZ.PD.Flaps',0,-3,milk,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        rect(rubber,-128,-2,256,4)
        rect(patina,-128,-7,7,14);rect(patina,121,-7,7,14)
    cam.End3D2D()
end
function Board.Light(s,t)
    local g=s.words
    if not g or not g.paused then return 1 end
    local dt=t-g.changed
    if dt>=.55 then return 1 end
    return 1-.38*math.sin(dt/.55*math.pi)^2
end
