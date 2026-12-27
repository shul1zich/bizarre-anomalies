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
    local span=y==75 and 111 or math.abs(x)==143 and 94 or y==36 and 210 or 342
    BZ.DrawLabel(span*k,str,font,px+x*k,py+y*k,c or cream,center,center,1,ink)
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
-- The existing owner deadline is stamped by the same server spawn.
local function remaining(s,t)
    return s.invasion-P.C.invasion.cd+P.C.invasion.delay-t
end
local function side(s,i,t,lang)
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
        picture('mirror',x,-65+10*(1-rise),scale,60+195*rise,i==1,
            selected and 255 or 217,selected and 235 or 187,255)
    end
    if a then
        local accent=a.inv and rose or col
        if a.pulse and t-a.pulse<.42 then
            local f=(t-a.pulse)/.42
            picture('dial',x,-65,104+36*f,200*(1-f),false,206,182,255)
        end
        local status=a.inv and lang.chase or lang['order'..a.order] or lang.idle
        if a.order==6 and a.mode~=P.standard then status=lang['mode'..a.mode] or status end
        if a.scout then status=lang.tracking end
        if a.frozen then status=lang.paused
        elseif a.inv and remaining(s,t)>0 then status=lang.waiting
        elseif a.diving then status=lang.diving
        elseif a.warn>t then status=a.inv and lang.fusion or lang.warning
        elseif a.blocked then status=lang.noPath
        elseif a.echo then status=lang.echo end
        text(a.inv and lang.immortal or a.hp..lang.health,label,-57,accent)
        line(label-42,-45,84,ink,4)
        line(label-42,-45,a.inv and 84 or 84*a.hp/P.C.double.hp,accent,3)
        text(status,label,-29,accent)
        local title=a.inv and '∞' or (s.focus==i and '◆  ' or '')..'0'..i
        if (a.grenade or 0)>0 then title=title..' · '..(a.grenade==1 and lang.frag or lang.flash) end
        text(title,label,-79,accent,(a.grenade or 0)>0 and 1 or 2)
    else
        text('0'..i,label,-70,faint)
        text(lang.free,label,-44,cream)
    end
end
function P.DrawHUD(s,lang,t)
    layout()
    if P.OrdersOpen() then return end
    local down=BZ.Body(LocalPlayer())~=LocalPlayer()
    local rescue=down and s.choice==3
    local spent=rescue and s.save>t or s.suppressed
    picture('dial',0,-76,164,spent and 56 or 205)
    side(s,1,t,lang)
    side(s,2,t,lang)
    picture('origin',0,-75,124,255,false,255,spent and 177 or 255,spent and 184 or 255)
    local hunter,alive,count=nil,false,0
    for j=1,2 do
        local x=s.slots[j]
        if not x then count=count+1 elseif x.inv then hunter=x else alive=true end
    end
    local cd=math.max(0,math.ceil(s.save-t))
    local chance=s.suppressed and lang.lock or cd>0 and string.format('%d:%02d',math.floor(cd/60),cd%60)
        or alive and lang.rescue or lang.empty
    if hunter then
        local fuse=hunter.warn-t
        local delay=remaining(s,t)
        local value=hunter.frozen and lang.paused or delay>0 and lang.waiting..'  '..time(delay)
            or fuse>0 and lang.fusion..'  '..time(fuse)
            or hunter.blocked and lang.noPath or lang.immortal
        text('INVASION    '..value,0,-195,fuse>0 and cream or rose,2)
    end
    draw.NoTexture()
    surface.SetDrawColor(ink)
    surface.DrawPoly(plate)
    line(-162,56,324,violet)
    local i=s.choice
    local rest=i==1 and s.invasion-t or i==3 and s.swap-t or 0
    local value=i==2 and (lang.free..'  '..count..' / 2') or i==1 and hunter and lang.recall
        or rest>0 and time(rest) or i==3 and not alive and lang.empty or i==1 and count==0 and lang.busy or lang.ready
    local flash=math.Clamp(1-(t-s.changed)/.18,0,1)
    if rescue then value=chance end
    text(rescue and 'LAST CHANCE' or P.names[i],0,6+flash*4,flash>.5 and rose or cream,3)
    text(s.suppressed and lang.lock or (s.untilMsg or 0)>t and lang[s.msg] or value,0,36,rose,2)
    if (s.untilMsg or 0)<=t then for j=1,3 do
        local hue=j==i and cream or faint
        line(-135+(j-1)*21,35,16,hue,j==i and 3 or 1)
        line(119-(j-1)*21,35,16,hue,j==i and 3 or 1)
    end end
    P.OrderHint(s,lang,k)
    local key=down and not rescue and 'E ×2' or 'E'
    text(lang.wheel,-131,75,cream)
    text(key..'  '..(i==1 and hunter and lang.recall or lang.use),-14,75,cream)
    text('ALT + '..(down and 'E ×2' or 'E')..'  '..lang.redirect,117,75,cream)
end
