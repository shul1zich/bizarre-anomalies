local P=BZ.Paradox
local ink,cream,violet,rose=Color(26,17,38,235),Color(255,235,202),Color(204,172,255),Color(246,164,188)
local faint=Color(127,106,144)
local center=TEXT_ALIGN_CENTER
local fonts={'PP.Text','PP.Value','PP.Title'}
local materials={}
local k,px,py,plate
local function layout()
    local old,x,y=k,px,py
    k=math.Clamp(math.min(ScrH()/1070,ScrW()/1500),.66,1.65)
    px=math.floor(ScrW()-216*k)
    py=math.floor(ScrH()*.43)
    if old==k and x==px and y==py then return end
    for i,size in ipairs({15,18,24}) do
        surface.CreateFont(fonts[i],{font='Roboto',size=math.Round(k*size),weight=i==3 and 900 or 650,extended=true})
    end
    for _,name in ipairs({'origin','mirror','dial'}) do
        materials[name]=Material('bizarre_anomalies/paradox/'..name..'.png','smooth mips')
    end
    plate={}
    for i,p in ipairs({{-190,14},{-173,-13},{0,-20},{173,-13},{190,14},{166,57},{-166,57}}) do
        plate[i]={x=px+p[1]*k,y=py+p[2]*k}
    end
end
local function text(str,x,y,c,index)
    local font=fonts[index or 1]
    draw.SimpleTextOutlined(str,font,px+x*k,py+y*k,c or cream,center,center,1,ink)
end
local function picture(m,x,y,size,alpha,flip,r,g,b)
    surface.SetMaterial(materials[m])
    surface.SetDrawColor(r or 255,g or 255,b or 255,alpha)
    surface.DrawTexturedRectUV(px+(x-size*.4)*k,py+(y-size*.5)*k,size*.8*k,size*k,flip and 1 or 0,0,flip and 0 or 1,1)
end
local function shatter(x,y,dt,flip)
    surface.SetMaterial(materials.mirror)
    surface.SetDrawColor(255,182,196,215*(1-dt))
    for j=0,11 do
        local shift=math.sin(j*342)*dt*59
        local drop=dt*(dt*67-math.cos(j*372)*26)
        surface.DrawTexturedRectUV(px+(x-40+shift)*k,py+(y-50+drop+j*100/12)*k,80*k,8*k,
            flip and 1 or 0,j/12,flip and 0 or 1,(j+1)/12)
    end
end
local function line(x,y,w,c,h)
    surface.SetDrawColor(c)
    surface.DrawRect(px+x*k,py+y*k,k*w,math.max(1,(h or 1)*k))
end
local function time(d) return string.format('%.1f',math.max(0,d)) end
local function side(s,i,t,lang,travel,arc)
    local sign=i==1 and -1 or 1
    local x=sign*65
    local label=sign*143
    local a=s.slots[i]
    local selected=s.aim==i
    local col=selected and cream or s.focus==i and rose or violet
    local boom=s.broken[i]
    if boom and t-boom<.44 then shatter(x,-66,(t-boom)/.44,i==1)
    else
        local rise=a and math.Clamp((t-a.start)/.24,0,1) or 0
        local scale=selected and 109 or 99
        if selected then picture('dial',x,-69,130,155) end
        picture('mirror',x*(1-travel),-65+arc+10*(1-rise),scale,60+195*rise,i==1,
            selected and 255 or 217,selected and 235 or 187,255)
    end
    if a then
        local left=a.left or a.ends-t
        text(time(left)..'  ·  '..a.hp..' HP',label,-57,col)
        line(label-42,-45,84,ink,4)
        line(label-42,-45,84*a.hp/P.C.double.hp,col,3)
        text(a.frozen and lang.paused or a.warn>t and lang.warning or a.target and lang.chase or lang.idle,label,-29,col)
        if s.focus==i then text('◆',label,-77,rose) end
    else
        local cd=s.charges[i]-t
        text(cd>0 and time(cd) or lang.ready,label,-43,cd>0 and violet or cream)
    end
end
function P.DrawHUD(s,lang,t)
    layout()
    local elapsed=math.Clamp((t-(s.swapped or -1))/.56,0,1)
    local travel=math.sin(math.pi*elapsed)
    local arc=math.sin(2*math.pi*elapsed)*18
    local shift=s.shift or 1
    local spent=s.spent or not s.enabled
    picture('dial',0,-76,164,spent and 56 or 205)
    side(s,1,t,lang,shift==1 and travel or 0,shift==1 and arc or 0)
    side(s,2,t,lang,shift==2 and travel or 0,shift==2 and arc or 0)
    picture('origin',(shift==1 and -65 or 65)*travel,-75-arc,124,255,false,255,spent and 177 or 255,spent and 184 or 255)
    local alive=s.slots[1] or s.slots[2]
    local chance=not s.enabled and lang.none or s.spent and lang.spent or alive and lang.ready or lang.empty
    text('SECOND CHANCE  ·  '..chance,0,-169,spent and rose or alive and cream or violet)
    local a=s.slots[3]
    if a then
        local fuse=a.warn-t
        local value=a.frozen and lang.paused or fuse>0 and lang.fusion..'  '..time(fuse) or time(a.ends-t)..'  ·  '..a.hp..' HP'
        text('INVASION    '..value,0,-195,fuse>0 and cream or rose,2)
    end
    draw.NoTexture()
    surface.SetDrawColor(ink)
    surface.DrawPoly(plate)
    line(-162,56,324,violet)
    local i=s.choice
    local rest=i==1 and s.invasion-t or i==3 and s.swap-t or 0
    local count=0
    for j=1,2 do if not s.slots[j] and s.charges[j]<=t then count=count+1 end end
    local value=i==2 and (count..' / 2') or rest>0 and time(rest) or lang.ready
    local flash=math.Clamp(1-(t-s.changed)/.18,0,1)
    text(P.names[i],0,6+flash*4,flash>.5 and rose or cream,3)
    text(s.suppressed and lang.lock or (s.untilMsg or 0)>t and lang[s.msg] or value,0,36,rose,2)
    for j=1,3 do
        local hue=j==i and cream or faint
        line(-135+(j-1)*21,35,16,hue,j==i and 3 or 1)
        line(119-(j-1)*21,35,16,hue,j==i and 3 or 1)
    end
    local key=BZ.Body(LocalPlayer())==LocalPlayer() and 'E' or 'E ×2'
    text('ALT + ↕  '..lang.wheel,-131,75,cream)
    text(key..'  '..lang.use,-14,75,cream)
    text('ALT + '..key..'  '..lang.redirect,117,75,cream)
end
