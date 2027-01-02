-- A single low desk strip. Additional action cards unfold above the field
-- only on a long press. All coordinates below are local to the panel.
local D=BZ.Dimension
local K=D.WW
local H={}
D.WordHUD=H
local ink=Color(16,14,14,239)
local felt=Color(30,23,22,240)
local brass=Color(222,184,122)
local quiet=Color(172,159,141)
local paper=Color(246,235,214)
local warning=Color(238,100,85)
local ok=Color(173,199,167)
local sel=Color(119,69,47)
local thin=Color(167,133,84,96)
local black=Color(5,5,6,190)
local tip,body,key,number,letter='BZ.WW.Tip','BZ.WW.Body','BZ.WW.Key','BZ.WW.Time','BZ.WW.Letter'
local scale,gradient
local function setFonts(z)
    if scale==z then return end
    scale=z
    local function font(id,px,weight)
        surface.CreateFont(id,{font='Roboto',extended=true,size=math.max(12,math.floor(px*z)),weight=weight})
    end
    font(tip,15,600);font(body,19,600);font(key,26,700)
    font(number,37,800);font(letter,46,900)
    gradient=gradient or Material('vgui/gradient-u')
end
local function rect(c,x,y,w,h,a)
    surface.SetDrawColor(c.r,c.g,c.b,a or c.a)
    surface.DrawRect(x,y,w,h)
end
local function line(c,x,y,u,v)
    surface.SetDrawColor(c)
    surface.DrawLine(x,y,u,v)
end
local function text(str,font,x,y,c,limit)
    if limit then
        surface.SetFont(font)
        if surface.GetTextSize(str)>limit then
            font=tip;surface.SetFont(tip)
            while surface.GetTextSize(str)>limit do
                local shorter=str:gsub('…$',''):gsub('[%z\1-\127\194-\244][\128-\191]*$','')
                if shorter=='' then return end
                str=shorter..'…'
            end
        end
    end
    draw.SimpleText(str,font,math.floor(x),math.floor(y),c,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
end
local function plate(c,x,y,w,h,alpha)
    rect(black,x+2,y+3,w,h)
    rect(ink,x,y,w,h)
    surface.SetMaterial(gradient)
    surface.SetDrawColor(c.r,c.g,c.b,alpha)
    surface.DrawTexturedRect(x,y,w,h)
    surface.SetDrawColor(c.r,c.g,c.b,70+alpha)
    surface.DrawOutlinedRect(x,y,w,h)
end

-- Clock and hooked return arrow share the other cards' brass engraving.
local function icon(time,x,y,r,c)
    for i=0,1 do
        if time then
            surface.DrawCircle(x,y,r-i,c)
            line(c,x+i,y,x+i,y-r*.58)
            line(c,x,y+i,x+r*.48,y+r*.22+i)
        else
            line(c,x-r,y-r*.25+i,x+r*.47,y-r*.25+i)
            line(c,x-r+i,y-r*.25,x-r*.34+i,y-r*.87)
            line(c,x-r+i,y-r*.25,x-r*.34+i,y+r*.37)
            for j=1,10 do
                local a=(j-1)*math.pi*.1-math.pi*.5
                local b=a+math.pi*.1
                local u,d=x+r*.47,r*.49-i
                line(c,u+math.cos(a)*d,y+r*.24+math.sin(a)*d,u+math.cos(b)*d,y+r*.24+math.sin(b)*d)
            end
            line(c,x-r*.35,y+r*.73-i,x+r*.47,y+r*.73-i)
        end
    end
end
function H.Action(g,p,w,h)
    p.hot=math.Approach(p.hot or 0,p:IsHovered() and 1 or 0,RealFrameTime()*9)
    local more=p.code==K.extend
    local c=p.hot>.35 and paper or brass
    local z=scale
    local count=more and ('  ×'..g.extensions) or ''
    plate(brass,0,0,w,h,18+p.hot*47)
    if g.menu then
        icon(more,34*z,h*.5,15*z,c)
        text(BZ.L(more and 'ww.extend' or 'ww.pass')..count,body,w*.59,h*.37,c,w-62*z)
        text(BZ.L(more and 'ww.seconds' or g.two and 'ww.passLetter' or 'ww.passOne'),tip,w*.59,h*.68,quiet,w-62*z)
    else
        icon(more,19*z,h*.5,9*z,c)
        text(BZ.L(more and 'ww.seconds' or 'ww.pass')..count,tip,w*.57,h*.5,c,w-33*z)
    end
end
function H.Field(g,entry,w,h)
    rect(black,0,0,w,h)
    local c=g.error and warning or brass
    if g.error then rect(warning,0,0,w,h,math.floor((g.errorGlow or 1)*24)) end
    rect(c,0,h-2,w,2,g.error and 100+120*(g.errorGlow or 1) or 101)
    if entry:GetText()=='' then
        text(BZ.L(g.label=='' and 'ww.any' or 'ww.input'),body,w*.5,h*.5,quiet,w-10)
    end
    entry:DrawTextEntryText(paper,sel,c)
end
local function position(p,x,y,w,h)
    p:SetPos(math.floor(x),math.floor(y))
    p:SetSize(math.floor(w),math.floor(h))
end
function H.Layout(g)
    local x,y=ScrW(),ScrH()
    local z=math.Clamp(math.min(x/1440,y/850),.72,1.8)
    local w=math.min(770*z,x*.95)
    local h=268*z
    g.width,g.height,g.z=x,y,z
    setFonts(z)
    position(g.root,(x-w)/2,y-h-math.max(14,y*.035),w,h)
    g.entry:SetFont(key)
    surface.SetFont(key)
    g.gutter=g.label~='' and math.ceil(surface.GetTextSize(g.label)+14*z) or 0
    g.fieldX=135*z+g.gutter
    position(g.entry,g.fieldX,h-116*z,w-270*z-g.gutter,48*z)
    local n=(g.extensions>0 and 1 or 0)+(g.skip and 1 or 0)
    local i=0
    local input=g.mine and not g.paused and not g.out and not g.voice
    g.entry:SetVisible(input)
    for _,p in ipairs(g.cards) do
        local shown=input and g.bonus and (p.code==K.extend and g.extensions>0 or p.code==K.skip and g.skip)
        p:SetVisible(shown)
        if shown then
            local cw=(g.menu and 245 or 150)*z
            local left=w*.5-(cw+10*z)*n*.5+i*(cw+10*z)+5*z
            position(p,left,g.menu and 11*z or h-37*z,cw,g.menu and 77*z or 34*z)
            i=i+1
        end
    end
end
local function intermission(g,w,h,t)
    local k=math.Clamp((t-g.changed)/K.intermission,0,1)
    local a=D.RR.Ease(k*6)*D.RR.Ease((1-k)*6)
    surface.SetAlphaMultiplier(a)
    local y=h*.55+(1-a)*13*scale
    plate(brass,w*.17,y-50*scale,w*.66,100*scale,24)
    text('ROUND II — DOUBLE LETTER',key,w/2,y-11*scale,paper,w*.62)
    text(BZ.L('ww.round'),body,w/2,y+20*scale,brass,w*.62)
    surface.SetAlphaMultiplier(1)
end
local function seat(name,x,y,width,active,pulse,z)
    local c=active and brass or quiet
    text(name,tip,x,y,c,width-6*z)
    if active then
        local half=width*(.43-pulse*.24)
        rect(c,x-half,y+11*z,half*2,2*z,180+pulse*75)
    end
end
function H.Paint(g,w,h)
    local t,z=CurTime(),g.z
    if g.paused then intermission(g,w,h,t);return end
    local accent=g.mine and brass or quiet
    local left=math.max(0,g.untilTime-t)
    local pulse=math.max(0,1-(t-g.changed)*2.8)^2
    local y=h-154*z
    local c=left<=3 and warning or accent
    plate(accent,0,y,w,110*z,13+pulse*28)
    rect(thin,118*z,y+14*z,1,80*z)
    rect(thin,w-119*z,y+14*z,1,80*z)
    text(g.label=='' and '?' or g.label,letter,59*z,y+(54+4*pulse)*z,brass,110*z)
    text(string.format('%.1f',math.ceil(left*10)*.1),number,w-59*z,y+52*z,c,110*z)
    local part=math.Clamp(left/g.maxTime,0,1)
    rect(c,0,y+108*z,w*part,2*z,200)
    local title=BZ.L(g.out and 'ww.out' or g.mine and 'pd.mine' or 'pd.theirs')
    local mid=w/2
    local room=w-268*z
    local titleWidth=math.min(178*z,room*.42)
    local seatWidth=(room-titleWidth)*.5
    seat(g.home or BZ.L('ww.you'),mid-(seatWidth+titleWidth)*.5,y+19*z,seatWidth,g.mine and not g.out,pulse,z)
    seat(g.away or BZ.L('ww.other'),mid+(seatWidth+titleWidth)*.5,y+19*z,seatWidth,not g.mine and not g.out,pulse,z)
    text(title,body,mid,y+19*z,g.out and warning or paper,titleWidth-6*z)
    if g.voice or not g.mine or g.out then
        local message=BZ.L(g.voice and 'ww.voice' or g.out and 'ww.out' or 'ww.wait')
        if not g.voice and not g.out and g.opponent then
            message=message..'   /   '..BZ.L('ww.opponent')..'  '..g.opponent
        end
        text(message,body,mid,y+60*z,paper,room-6*z)
    elseif g.gutter>0 then
        -- A single visual field. Its left portion is outside selection,
        -- deletion and scroll bounds, even with a long pasted continuation.
        local x=135*z+(g.shake or 0)
        rect(black,x,y+38*z,g.gutter,48*z)
        rect(brass,x,y+38*z,g.gutter,48*z,32+pulse*52)
        rect(brass,x,y+84*z,g.gutter,2,215)
        text(g.label,key,x+g.gutter*.5,y+62*z,brass)
    end
    if g.error then
        local age=RealTime()-g.errTime
        g.errorGlow=1-D.RR.Ease((age-1.15)*2)
        surface.SetAlphaMultiplier(g.errorGlow)
        text(BZ.L(g.error,g.label),tip,mid,y+(96+3*math.max(0,1-age*6))*z,warning,room-6*z)
        surface.SetAlphaMultiplier(1)
    elseif #g.history>0 then
        local step=room/3
        local fresh=1-D.RR.Ease((t-(g.accepted or 0))/.52)
        for i,str in ipairs(g.history) do
            local latest=i==#g.history
            local x=mid+step*(i-(#g.history+1)/2)+fresh*7*z
            local base=y+96*z
            if latest then
                local half=step*.44*(1-fresh)
                rect(ok,x-half,base+9*z,half*2,1,190*fresh)
            end
            text(str,tip,x,base+(latest and 4*fresh or 0)*z,latest and (fresh>.04 and ok or paper) or quiet,step-8)
        end
    end
    if g.mine and not g.voice and not g.out then
        rect(ink,0,h-40*z,118*z,34*z)
        rect(ink,w-118*z,h-40*z,118*z,34*z)
        text(BZ.L('ww.typing'),tip,59*z,h-23*z,quiet,110*z)
        text(BZ.L('ww.enter'),tip,w-59*z,h-23*z,brass,110*z)
        if g.bonus and (g.extensions>0 or g.skip) and not g.menu then
            local dx=(g.extensions>0 and g.skip) and 211 or 140
            rect(ink,w/2-dx*z-51*z,h-37*z,102*z,34*z)
            text(BZ.L('ww.cards'),tip,w/2-dx*z,h-20*z,brass,108*z)
        end
    end
    if g.notice and not g.menu then
        local age=RealTime()-g.noticeTime
        local a=1-D.RR.Ease((age-.85)*2)
        if age<1.35 then
            surface.SetAlphaMultiplier(a)
            local v=y-(31+age*4)*z
            plate(brass,w*.29,v-17*z,w*.42,34*z,18)
            text(BZ.L(g.notice),body,w*.5,v,ok,w*.40)
            surface.SetAlphaMultiplier(1)
        end
    end
end
return H
