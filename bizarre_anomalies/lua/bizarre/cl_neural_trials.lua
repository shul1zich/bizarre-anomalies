-- Full-screen trial renderer and input adapter. Owns only the transient trial's UI.
local G=BZ.NeuralGames
local C=G.Colors
local floor,min,max,abs,sin,cos,pi=math.floor,math.min,math.max,math.abs,math.sin,math.cos,math.pi
local function clamp(v,a,b) return max(a,min(b,v)) end
local dark=Color(15,27,23,232); local border=Color(106,139,123,110); local black=Color(8,10,12,240)
local dim=Color(110,120,128); local faint=Color(170,190,195,32)
local function txt(t,f,x,y,c,a) draw.SimpleTextOutlined(t,f,x,y,c or C.white,a or TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,black) end
local function rect(x,y,w,h,c) surface.SetDrawColor(c); surface.DrawRect(x,y,w,h) end
local function line(x,y,X,Y,c) surface.SetDrawColor(c); surface.DrawLine(x,y,X,Y) end
local function frame(x,y,w,h) rect(x,y,w,h,dark); surface.SetDrawColor(border); surface.DrawOutlinedRect(x,y,w,h) end
local circle,unit={},{}
for i=0,47 do local a=i*pi/24; unit[i+1]={cos(a),sin(a)}; circle[i+1]={x=0,y=0} end
local function disk(x,y,r,c)
    draw.NoTexture(); surface.SetDrawColor(c); for i,p in ipairs(circle) do local u=unit[i]; p.x=x+u[1]*r; p.y=y+u[2]*r end; surface.DrawPoly(circle)
end
local function bar(x,y,w,h,p,c) rect(x,y,w,h,C.track); rect(x,y,w*clamp(p,0,1),h,c or C.green) end
function G.Field()
    local h=min(ScrH()*0.61,ScrW()*0.86*9/16); local w=h*16/9
    return (ScrW()-w)/2,(ScrH()-h)/2+h*0.025,w,h
end
local function digits(kind)
    if kind==6 then return 9 elseif kind==7 then return 4 end; return 0
end
local function gridRect(i,x,y,w,h)
    local side=min(w/5,h/3.75); local gap=side*0.10; local px=x+w/2-(side*3+gap*2)/2; local py=y+h/2-(side*3+gap*2)/2
    return px+((i-1)%3)*(side+gap),py+floor((i-1)/3)*(side+gap),side,side
end
local function boardRect(i,n,x,y,w,h)
    local side=min(w/(n+2),h/(n+1.25)); local gap=side*0.075
    return x+w/2-(side*n+gap*(n-1))/2+((i-1)%n)*(side+gap), y+h/2-(side*n+gap*(n-1))/2+floor((i-1)/n)*(side+gap),side,side
end
local function hitCell(n,x,y,w,h)
    local mx,my=gui.MousePos(); for i=1,n*n do local px,py,pw,ph=boardRect(i,n,x,y,w,h)
        if mx>=px and mx<=px+pw and my>=py and my<=py+ph then return i end
    end
end
local function samplePos()
    local x,y,w,h=G.Field(); local mx,my=gui.MousePos()
    return floor(clamp((mx-x)/w,0,1)*4095+0.5),floor(clamp((my-y)/h,0,1)*4095+0.5),mx>=x and mx<=x+w and my>=y and my<=y+h
end
local mouseKinds={[5]=true,[6]=true,[9]=true,[10]=true,[11]=true,[12]=true,[13]=true,[14]=true}
function G.ReleaseInput(r)
    if not r then return end
    if IsValid(r.entry) then r.entry:Remove() end; r.entry=nil
    if r.cursor then if not r.previousCursor then gui.EnableScreenClicker(false) end; r.cursor=nil; r.previousCursor=nil end
    if r.voice then RunConsoleCommand('-voicerecord'); r.voice=nil end
end
local function tick(r) return clamp(floor((CurTime()-r.start)*G.Hz),0,r.sim.spec.steps) end
local function emit(r,op,x,y)
    local a=r.sim; local k=tick(r); if r.sent or a.done or CurTime()<r.start or k>=a.spec.steps or #r.events>=G.MaxEvents then return false end
    -- Preserve exact event ordering. Advance only through previous ticks before a new action.
    k=max(k,a.k); if k>=a.spec.steps then return false end
    local last=r.events[#r.events]; if last and last[1]==k then
        local n=0; for i=#r.events,1,-1 do if r.events[i][1]~=k then break end; n=n+1 end; if n>=3 then return false end
    end
    local e={k,op,x or 0,y or 0}; G.Advance(a,k); r.events[#r.events+1]=e
    local kind=a.spec.kind; local before=a.correct; G.Event(a,e)
    if kind==6 and op==2 and k>=a.spec.show then surface.PlaySound(a.lastGrade==3 and 'buttons/button15.wav' or 'buttons/button10.wav')
    elseif (kind==5 and op==1) or ((kind==13 or kind==14) and op==2 and a.lastGradeTick==k) then
        local ok=a.correct>before; surface.PlaySound(ok and 'buttons/button15.wav' or 'buttons/button10.wav')
        if kind==5 then
            r.fx=r.fx or {}; r.fx[#r.fx+1]={at=CurTime(),x=x/4095,y=y/4095,ok=ok}; if #r.fx>8 then table.remove(r.fx,1) end
        elseif kind==13 then r.choiceFX={at=CurTime(),cell=x,ok=ok,index=a.index} end
    elseif kind==4 and op==1 then surface.PlaySound(a.reaction>=0 and 'buttons/button15.wav' or 'buttons/button10.wav')
    elseif kind==8 and op==1 then surface.PlaySound('buttons/lightswitch2.wav') end
    return true
end
-- SysTime is monotonic wall time, independent of simulation timescale and frame rounding.
function G.PressReaction(r,blocked)
    if not r or blocked or r.sent or r.sim.spec.kind~=4 or r.sim.done or CurTime()<r.start then return false end
    local ms=r.goShownAt and floor(max(0,SysTime()-r.goShownAt)*1000+0.5)
    return emit(r,1,ms and min(2000,ms)+1 or 0,1)
end
-- A reversible swap per position preserves correct AND incorrect inputs.
-- Both peers replay the same canonical stream, even after a language change.
local function visibleChars(spec)
    local phrase=BZ.L('typing.'..spec.phraseID)
    if spec.display~=phrase then
        spec.display=phrase
        spec.localized=G.Chars(phrase)
        if not spec.localized or #spec.localized~=#spec.chars then spec.localized=spec.chars end
    end
    return spec.localized
end
function G.TranslateKey(spec,index,code)
    local from,to=spec.chars[index],visibleChars(spec)[index]
    if code==from then return to end
    if code==to then return from end
    return code
end
local function textInput(r)
    if IsValid(r.entry) then return end
    local entry=vgui.Create('DTextEntry'); r.entry=entry; entry:SetSize(1,1); entry:SetPos(0,0); entry:SetAlpha(0); entry:SetMultiline(false); entry:SetUpdateOnType(true); entry:SetMouseInputEnabled(false); entry:SetKeyboardInputEnabled(true); entry:MakePopup(); entry:SetMouseInputEnabled(false); entry:RequestFocus()
    entry.OnTextChanged=function(self)
        if r.resetEntry then return end; local value=self:GetValue(); local chars=G.Chars(value)
        if chars and #chars==1 then emit(r,3,G.TranslateKey(r.sim.spec,#r.sim.typed+1,chars[1])) end
        r.resetEntry=true; self:SetText(''); r.resetEntry=false
    end
    entry.OnKeyCodeTyped=function(self,key)
        if key==KEY_BACKSPACE then emit(r,4) end
        -- Ctrl+V/insert may reach OnTextChanged; multi-character changes are rejected.
    end
end
function G.TickTrial(r,blocked)
    local a=r.sim; local s=a.spec; local k=tick(r)
    if not r.inputReady then
        r.inputReady=true; r.keys={}; r.lastSample=-100; r.mouseDown=input.IsMouseDown(MOUSE_LEFT); r.spaceDown=input.IsKeyDown(KEY_SPACE)
        for i=1,9 do r.keys[i]=input.IsKeyDown(KEY_1+i-1) or input.IsKeyDown(KEY_PAD_1+i-1) end
    end
    if CurTime()<r.start then
        r.spaceDown=input.IsKeyDown(KEY_SPACE); r.mouseDown=input.IsMouseDown(MOUSE_LEFT)
        for i=1,9 do r.keys[i]=input.IsKeyDown(KEY_1+i-1) or input.IsKeyDown(KEY_PAD_1+i-1) end
        return false
    end
    if G.IsBoard(s.kind) then
        local m=r.board
        if not blocked and m and not m.done and not r.cursor then r.previousCursor=vgui.CursorVisible(); gui.EnableScreenClicker(true); r.cursor=true end
        local raw=input.IsMouseDown(MOUSE_LEFT)
        if not blocked and m and not m.done and (m.placing and m.own==0 or not m.placing and m.turn==r.role) and CurTime()<m.deadline and raw and not r.mouseDown and r.boardPending~=m.serial then
            local x,y,w,h=G.Field(); local i=hitCell(G.BoardSize(s.kind),x,y,w,h)
            if i then
                local legal=m.placing or m.cells[i]==0 and (s.kind==9 and i~=m.own)
                if s.kind==12 and m.cells[i]==0 then for _,j in ipairs(G.BoardNeighbors(i,G.BoardSize(s.kind))) do if m.cells[j]==r.role then legal=true; break end end end
                if legal then
                    r.boardPending=m.serial; if m.placing then r.localMine=i end
                    net.Start('bz_pm_board_move'); net.WriteUInt(r.session,32); net.WriteUInt(r.number,4); net.WriteUInt(m.serial,6); net.WriteUInt(i,6); net.SendToServer()
                end
            end
        end
        r.mouseDown=raw; if m and m.done then G.ReleaseInput(r) end
        return false
    end
    if k>=s.steps then G.Advance(a,s.steps); r.timedOut=not a.done; G.ReleaseInput(r); return true end
    if not blocked and not a.done then
        if mouseKinds[s.kind] and not r.cursor then r.previousCursor=vgui.CursorVisible(); gui.EnableScreenClicker(true); r.cursor=true end
        if s.kind==3 then textInput(r)
        elseif s.kind==4 or s.kind==8 then
            local raw=input.IsKeyDown(KEY_SPACE)
            if raw and not r.spaceDown then
                if s.kind==4 then G.PressReaction(r,false) else emit(r,1) end
            end
            r.spaceDown=raw
        elseif s.kind==5 or s.kind==6 or s.kind==13 or s.kind==14 then
            local raw=input.IsMouseDown(MOUSE_LEFT); if raw and not r.mouseDown then
                local X,Y,inside=samplePos(); if s.kind==5 and inside then emit(r,1,X,Y)
                elseif s.kind==13 or s.kind==14 then local q=s.questions and s.questions[a.index]; local x,y,w,h=G.Field(); local i=hitCell(q and q.side or 5,x,y,w,h); if i and (s.kind~=14 or k>=s.show and not a.selected[i]) then emit(r,2,i) end
                elseif s.kind==6 then local x,y,w,h=G.Field(); local mx,my=gui.MousePos(); for i=1,9 do local px,py,pw,ph=gridRect(i,x,y,w,h); if mx>=px and mx<=px+pw and my>=py and my<=py+ph then emit(r,2,i); break end end end
            end; r.mouseDown=raw
        elseif s.kind==10 or s.kind==11 then
            local raw=input.IsMouseDown(MOUSE_LEFT)
            if s.kind==11 and not raw and r.mouseDown then emit(r,6) end
            if (s.kind==10 or raw) and k-r.lastSample>=G.SampleInterval(s.kind) then local X,Y=samplePos(); if emit(r,5,X,Y) then r.lastSample=k end end
            r.mouseDown=raw

        end
        for i=1,digits(s.kind) do local raw=input.IsKeyDown(KEY_1+i-1) or input.IsKeyDown(KEY_PAD_1+i-1); if raw and not r.keys[i] then emit(r,2,i) end; r.keys[i]=raw end
    else
        -- Consume held keys while menus are open; do not score a phantom press on return.
        if s.kind==11 and r.mouseDown and not a.lifted then emit(r,6) end
        r.spaceDown=input.IsKeyDown(KEY_SPACE); r.mouseDown=input.IsMouseDown(MOUSE_LEFT)
        for i=1,9 do r.keys[i]=input.IsKeyDown(KEY_1+i-1) or input.IsKeyDown(KEY_PAD_1+i-1) end
    end
    if not blocked and s.kind==3 and IsValid(r.entry) and not a.done then
        if not r.entry:HasFocus() then r.entry:RequestFocus() end
    end
    G.Advance(a,k)
    if a.done then G.ReleaseInput(r); return true end
    return false
end
local colorNames={'trial.red','trial.blue','trial.green','trial.yellow'}
local colors={Color(231,91,100),Color(106,166,242),Color(108,222,158),Color(239,192,113)}
local function typing(a,x,y,w,h,f,s)
    local spec=a.spec; local limit=w-70*s; local chars=visibleChars(spec)
    if not a.layout or a.layout.w~=w or a.layout.s~=s or a.layout.chars~=chars then
    local lines={{}}; surface.SetFont(f..'Type')
    -- Wrap once per viewport, not every frame.
    local widths={}; local current=lines[1]; local currentWidth=0
    local i=1; while i<=#chars do
        local j=i; local wordWidth=0
        repeat local c=chars[j]; local cw=surface.GetTextSize(G.Char(c)); widths[j]=cw; wordWidth=wordWidth+cw; j=j+1 until j>#chars or chars[j-1]==32
        if currentWidth+wordWidth>limit and #current>0 then current={}; lines[#lines+1]=current; currentWidth=0 end
        for n=i,j-1 do current[#current+1]=n; currentWidth=currentWidth+widths[n] end; i=j
    end
    a.layout={chars=chars,w=w,s=s,lines=lines,widths=widths}
    end
    local lines,widths=a.layout.lines,a.layout.widths
    local yy=y+h*0.35-(#lines-1)*23*s
    for _,row in ipairs(lines) do local rw=0; for _,n in ipairs(row) do rw=rw+widths[n] end; local xx=x+(w-rw)/2
        for _,n in ipairs(row) do local c=chars[n]; local typed=a.typed[n] and G.TranslateKey(spec,n,a.typed[n]); local text=G.Char(typed or c); local col=typed and (typed==c and C.green or C.red) or C.white
            if typed and typed~=c then rect(xx,yy-20*s,widths[n],40*s,Color(130,35,49,150)) end
            if n==#a.typed+1 then rect(xx,yy+22*s,max(2,widths[n]),3*s,C.gold) end
            txt(text,f..'Type',xx,yy,col,TEXT_ALIGN_LEFT); xx=xx+widths[n]
        end; yy=yy+46*s end
    local good=0; for i,c in ipairs(a.typed) do if c==spec.chars[i] then good=good+1 end end
    txt(good..' / '..#spec.chars..BZ.L('trial.errors')..a.errors,f..'Small',x+w/2,y+h*0.70,C.gold)
    bar(x+w*0.18,y+h*0.80,w*0.64,5*s,good/#spec.chars,C.green)
    txt(floor(#a.typed/max(1,a.k/100)*60)..BZ.L('trial.cpm'),f..'Label',x+w/2,y+h*0.89,C.muted)
end
local ink=Color(41,49,43); local paper=Color(226,216,190); local cut=Color(152,72,48)
local gold=Color(212,177,106); local moss=Color(75,107,79); local clay=Color(185,118,92); local blue=Color(104,151,178)
local function outline(x,y,w,h,c) surface.SetDrawColor(c); surface.DrawOutlinedRect(x,y,w,h) end
local function mix(a,b,t) return Color(a.r+(b.r-a.r)*t,a.g+(b.g-a.g)*t,a.b+(b.b-a.b)*t,a.a+(b.a-a.a)*t) end
local function ease(t) t=clamp(t,0,1); return t*t*(3-2*t) end
local function bomb(cx,cy,r,c)
    disk(cx,cy,r,c); line(cx+r*0.45,cy-r*0.7,cx+r*1.1,cy-r*1.35,c); line(cx+r*1.1,cy-r*1.35,cx+r*1.6,cy-r*1.15,c)
end
local function boardDraw(r,f,s,x,y,w,h)
    local m=r.board; local mid=x+w/2; local cy=y+h/2; local now=CurTime(); local mine=r.sim.spec.kind==9; local n=G.BoardSize(r.sim.spec.kind)
    if not m then txt(BZ.L('trial.sync'),f..'Title',mid,cy,C.gold); return end
    local own=m.turn==r.role; local active=not m.done and (m.placing and m.own==0 or not m.placing and own)
    local msg
    if m.done then
        if mine then msg=m.loser==0 and BZ.L('trial.draw') or m.loser==r.role and BZ.L('trial.mineLoss') or BZ.L('trial.mineWin')
        else local a,b=0,0; for _,v in ipairs(m.cells) do if v==r.role then a=a+1 elseif v==3-r.role then b=b+1 end end; msg=a==b and BZ.L('trial.draw') or a>b and BZ.L('trial.won') or BZ.L('trial.lost') end
    elseif m.placing then msg=m.own>0 and BZ.L('trial.planted') or m.collision and BZ.L('trial.same') or BZ.L('trial.hide')
    else msg=own and BZ.L('trial.turn') or BZ.L('trial.wait') end
    txt(msg,f..'Title',mid,y+h*0.015,active and C.green or C.white)
    local hover=active and hitCell(n,x,y,w,h); local counts={0,0}; local ownMine=m.own>0 and m.own or (m.placing and r.boardPending==m.serial and r.localMine or 0)
    for i=1,n*n do
        local px,py,pw,ph=boardRect(i,n,x,y,w,h); local v=m.cells[i]; local legal=m.placing or mine and v==0 and i~=ownMine
        if not mine and v==0 then for _,j in ipairs(G.BoardNeighbors(i,n)) do if m.cells[j]==r.role then legal=true; break end end end
        local t=m.animations[i] and ease((now-m.animations[i])/0.25) or 1
        if mine then
            local base=Color(66,88,60); local opened=Color(104,89,65)
            rect(px,py,pw,ph,base); rect(px+2*s,py+2*s,pw-4*s,ph-4*s,Color(74,99,66))
            if v>0 then
                rect(px,py,pw,ph,mix(base,v==3 and Color(128,58,43) or opened,t))
                if v==3 then bomb(px+pw/2,py+ph/2,pw*0.15,Color(246,192,137))
                else
                    for j=1,5 do local X=px+pw*(0.12+((i*17+j*31)%71)/100); local Y=py+ph*(0.15+((i*11+j*19)%66)/100); line(X,Y,X+pw*0.065,Y-ph*0.035,Color(139,118,86)) end
                end
            else
                for j=1,5 do local X=px+pw*(0.13+((i*19+j*23)%67)/100); local Y=py+ph*(0.23+((i*13+j*29)%61)/100); line(X,Y,X-pw*0.025,Y-ph*0.08,moss); line(X,Y,X+pw*0.045,Y-ph*0.065,Color(110,135,86)) end
                if i==ownMine then outline(px,py,pw,ph,gold); bomb(px+pw/2,py+ph/2,pw*0.13,gold) end
            end
            if hover==i and legal then outline(px,py,pw,ph,C.white) end
        else
            local neutral=Color(38,51,46); local c=v==1 and clay or blue
            rect(px,py,pw,ph,neutral)
            if v>0 then counts[v]=counts[v]+1; local scale=0.25+0.75*t; rect(px+pw*(1-scale)/2,py+ph*(1-scale)/2,pw*scale,ph*scale,mix(neutral,c,t))
            elseif active and legal then disk(px+pw/2,py+ph/2,2.4*s,r.role==1 and clay or blue) end
            if hover==i and legal then outline(px,py,pw,ph,C.white) elseif m.last==i then outline(px,py,pw,ph,Color(230,220,195)) end
        end
    end
    if not mine then txt(BZ.L('trial.territory')..counts[r.role]..'    /    '..counts[3-r.role]..BZ.L('trial.opponent'),f..'Small',mid,y+h+14*s,C.white) end
    if not m.done then bar(x+w*0.29,y+h+32*s,w*0.42,4*s,(m.deadline-now)/(m.placing and 5 or 1.6),active and C.green or C.gold) end
end
local symbols={{{-0.7,-0.65},{0.6,-0.65},{0.6,0.2},{-0.1,0.2},{-0.1,0.7}},{{-0.7,0.65},{0,-0.7},{0.7,0.65},{-0.3,0.15}},{{-0.65,-0.65},{0.65,-0.65},{-0.65,0.65},{0.65,0.65},{0.65,0.2}}}
local function drawSymbol(x,y,size,rot,kind,col)
    local co,si=cos(rot),sin(rot); local shape=symbols[kind]
    for i=1,#shape-1 do local p,q=shape[i],shape[i+1]; local X,Y=x+(p[1]*co-p[2]*si)*size,y+(p[1]*si+p[2]*co)*size; local U,V=x+(q[1]*co-q[2]*si)*size,y+(q[1]*si+q[2]*co)*size; line(X,Y,U,V,col); line(X+1,Y,U+1,V,col) end
end
function G.DrawTrial(r,f,s)
    local a=r.sim; local sp=a.spec; local kind=sp.kind; local k=a.finish or clamp(floor((CurTime()-r.start)*100),0,sp.steps); local x,y,w,h=G.Field(); local mid=x+w/2; local cy=y+h/2
    local start=k==0 and CurTime()<r.start
    if start then txt(BZ.L('trial.prepare'),f..'Large',mid,cy,C.gold); return end
    if kind==3 then frame(x,y+h*0.10,w,h*0.80); typing(a,x,y,w,h,f,s)
    elseif kind==4 then
        local go=k>=sp.go; local lit=go and 0 or min(5,1+floor(k/55)); local cc=a.done and (a.reaction>=0 and C.green or C.red) or go and C.green or C.white
        local bw=min(w*0.72,h*1.15); local bh=h*0.42; local left=mid-bw/2; local top=cy-bh*0.68; local gap=bw*0.018; local sw=(bw-gap*6)/5
        draw.RoundedBox(8*s,left,top,bw,bh,Color(23,29,27)); outline(left,top,bw,bh,Color(79,92,84))
        for i=1,5 do local X=left+gap+i*sw-sw/2+(i-1)*gap; local on=i<=lit
            draw.RoundedBox(5*s,X-sw/2,top+gap,sw,bh-gap*2,Color(10,15,13))
            for j=1,2 do local Y=top+bh*(j==1 and 0.31 or 0.69); local R=min(sw*0.35,bh*0.16); disk(X,Y,R+2*s,Color(57,62,55)); disk(X,Y,R,on and Color(212,45,43) or Color(46,27,27)); if on then disk(X,Y-R*0.14,R*0.7,Color(235,67,61)) end end
        end
        if go and not a.done and not r.goShownAt then r.goShownAt=SysTime() end
        local msg=a.done and (a.reaction<0 and BZ.L('trial.falseStart') or string.format(BZ.L('trial.ms'),a.reactionMs or math.floor(a.reaction*10+0.5))) or (go and BZ.L('trial.start') or BZ.L('trial.signal'))
        txt(msg,f..'Large',mid,cy+bh*0.48,cc); txt(a.done and BZ.L('trial.recorded') or BZ.L('trial.lights'),f..'Small',mid,cy+bh*0.82,C.white)
    elseif kind==5 then
        frame(x,y,w,h); local q=sp.coords[a.index]; if q then local px,py=x+q[1]*w,y+q[2]*h; disk(px,py,sp.radius*h+2*s,Color(191,224,202)); disk(px,py,max(1,sp.radius*h-1*s),Color(76,132,103)); disk(px,py,min(2*s,sp.radius*h*0.25),C.white) end
        for i=#(r.fx or {}),1,-1 do local fx=r.fx[i]; local t=(CurTime()-fx.at)/0.42
            if t>=1 then table.remove(r.fx,i) else
                local X,Y=x+fx.x*w,y+fx.y*h; local fade=(1-t)^1.5
                local cc=fx.ok and Color(186,232,198,255*fade) or Color(226,114,104,255*fade)
                if fx.ok then
                    local R=sp.radius*h*(0.9+0.45*ease(t)); local wave=Color(163,224,183,120*fade)
                    for j=0,31 do local a1=j*pi/16; local a2=(j+1)*pi/16; line(X+cos(a1)*R,Y+sin(a1)*R,X+cos(a2)*R,Y+sin(a2)*R,wave) end
                    for j=0,1 do line(X-6*s,Y+j*s,X-1*s,Y+5*s+j*s,cc); line(X-1*s,Y+5*s+j*s,X+9*s,Y-7*s+j*s,cc) end
                else line(X-5*s,Y-5*s,X+5*s,Y+5*s,cc); line(X+5*s,Y-5*s,X-5*s,Y+5*s,cc) end
            end
        end
        txt(a.correct..BZ.L('trial.misses')..a.wrong,f..'Small',mid,y+h+24*s,C.white)
    elseif kind==6 then
        local showing=k<sp.show; local ix=floor((k-100)/sp.flash)+1; local flash=showing and k>=100 and ((k-100)%sp.flash)<sp.flash*0.73 and sp.seq[ix]
        if flash and r.lastSimonFlash~=ix then r.lastSimonFlash=ix; surface.PlaySound('buttons/blip1.wav') end
        for i=1,9 do local px,py,pw,ph=gridRect(i,x,y,w,h); frame(px,py,pw,ph)
            local pressed=not showing and a.lastKey==i and (CurTime()-r.start)*G.Hz-a.lastGradeTick<25
            local cc=flash==i and C.green or pressed and (a.lastGrade==3 and C.green or C.red)
            if cc then rect(px,py,pw,ph,cc) end
            txt(tostring(i),f..'Large',px+pw/2,py+ph/2,cc and black or C.white)
        end
        txt(showing and BZ.L('trial.memorize')..max(0,min(sp.count,ix))..' / '..sp.count or BZ.L('trial.entered')..min(a.index-1,sp.count)..' / '..sp.count,f..'Small',mid,y-20*s,C.gold)
    elseif kind==7 then
        local q=sp.questions[a.index]
        if q then txt(q.meaning and BZ.L('trial.word') or BZ.L('trial.ink'),f..'Title',mid,y+h*0.20,C.white); txt(BZ.L(colorNames[q.word]),f..'Huge',mid,cy,colors[q.color]) end
        for i=1,4 do local px=mid+(i-2.5)*w*0.18; frame(px-w*0.08,y+h*0.72,w*0.16,h*0.14); BZ.DrawLabel(w*.15,i..' • '..BZ.L(colorNames[i]),f..'Label',px,y+h*0.79,colors[i],TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,black) end
        txt(min(a.index-1,sp.count)..' / '..sp.count,f..'Small',mid,y+h*0.94,C.muted)
    elseif kind==8 then
        local R=h*0.31; local visible=a.done or k<sp.hide; local alpha=a.done and 1 or clamp((sp.hide-k)/35,0,1)
        draw.RoundedBox(4*s,mid-R*0.15,cy-R-18*s,R*0.30,20*s,Color(97,112,101)); disk(mid,cy,R+5*s,Color(120,134,121)); disk(mid,cy,R,Color(24,36,29));
        if visible then
            for i=0,59 do local a1=i*pi/30; local size=i%5==0 and 0.82 or 0.91; local cc=Color(194,207,193,(i%5==0 and 240 or 110)*alpha); line(mid+sin(a1)*R*size,cy-cos(a1)*R*size,mid+sin(a1)*R*0.96,cy-cos(a1)*R*0.96,cc) end
            local a1=k/100*pi/5; line(mid,cy,mid+sin(a1)*R*0.72,cy-cos(a1)*R*0.72,Color(213,180,111,255*alpha)); disk(mid,cy,4*s,Color(213,180,111,255*alpha))
            txt(string.format('%.2f',k/100),f..'Large',mid,cy+R*0.40,Color(235,239,229,255*alpha))
        else txt('• • •',f..'Title',mid,cy,Color(156,174,157)) end
        local result=r.timedOut and BZ.L('trial.timeout') or a.done and string.format(BZ.L('trial.distance'),(a.finish-500)*10,a.error<=10 and BZ.L('trial.great') or a.finish<500 and BZ.L('trial.early') or BZ.L('trial.late')) or BZ.L('trial.stop')
        txt(result,f..'Title',mid,cy+R+29*s,a.done and (a.error<=10 and C.green or C.gold) or C.white)
    elseif G.IsBoard(kind) then boardDraw(r,f,s,x,y,w,h)
    elseif kind==10 then
        frame(x,y,w,h); local X,Y=G.Tracking(sp,k); local px,py=x+X*w,y+Y*h; local R=sp.radius*h
        -- Read the real cursor in this same render pass, not the last score sample.
        local mx,my=gui.MousePos(); local nx,ny=(mx-x)/w,(my-y)/h
        if a.done or r.timedOut then nx,ny=a.mx,a.my end
        local inside=G.TrackingInside(sp,k,nx,ny)
        local now=CurTime(); local dt=clamp(now-(r.trackDrawAt or now),0,0.1); r.trackDrawAt=now
        local blend=r.trackBlend or 0; blend=blend+((inside and 1 or 0)-blend)*(1-math.exp(-dt*20)); r.trackBlend=blend
        local cc=mix(Color(162,171,153),Color(151,218,172),blend)
        disk(px,py,R,cc); disk(px,py,max(1,R-2*s),mix(Color(48,58,50),Color(67,117,82),blend))
        -- The inside marker is immediate; only the secondary fill changes smoothly.
        if inside then
            local mark=Color(199,235,204); line(px-5*s,py,px-1*s,py+4*s,mark); line(px-1*s,py+4*s,px+6*s,py-5*s,mark)
        else line(px-3*s,py,px+3*s,py,cc); line(px,py-3*s,px,py+3*s,cc) end
        txt(string.format(BZ.L('trial.onTarget'),min(100,floor(a.score/sp.goal*100))),f..'Title',mid,y+h+13*s,cc); bar(x,y+h+32*s,w,5*s,a.score/sp.goal,cc)
    elseif kind==11 then
        -- Candy/wafer plate and actual cut. Geometry is precomputed once for this viewport.
        local cx,cy=mid,y+h/2; local shift=a.done and ease((CurTime()-r.start-a.finish/100)/0.45)*8*s or 0
        disk(cx,cy,h*0.425,Color(72,92,75)); disk(cx,cy,h*0.412,Color(195,181,141)); disk(cx,cy,h*0.395,Color(223,192,139));
        if not a.candy or a.candy.w~=w or a.candy.h~=h or a.candy.x~=x or a.candy.y~=y then
            local geo={w=w,h=h,x=x,y=y,triangles={},raised={},points={}}; for i,q in ipairs(sp.path) do geo.points[i]={x=x+q[1]*w,y=y+q[2]*h} end
            for i=1,#geo.points-1 do geo.triangles[i]={{x=cx,y=cy},geo.points[i],geo.points[i+1]}; geo.raised[i]={{x=0,y=0},{x=0,y=0},{x=0,y=0}} end; a.candy=geo
        end
        local geo=a.candy; draw.NoTexture(); surface.SetDrawColor(a.done and Color(133,95,55) or Color(233,203,150)); for _,poly in ipairs(geo.triangles) do surface.DrawPoly(poly) end
        if a.done then
            surface.SetDrawColor(Color(238,207,153)); for i,poly in ipairs(geo.triangles) do local raised=geo.raised[i]; for j=1,3 do raised[j].x=poly[j].x+shift*0.35; raised[j].y=poly[j].y-shift end; surface.DrawPoly(raised) end
        end
        for i=1,#geo.points-1 do local q,p=geo.points[i],geo.points[i+1]; line(q.x,q.y,p.x,p.y,Color(130,93,53)); line(q.x+1,q.y+1,p.x+1,p.y+1,Color(241,218,170)) end
        for i=2,#a.trace do local q,p=a.trace[i-1],a.trace[i]; if not p[3] then line(x+q[1]*w+shift*0.35,y+q[2]*h-shift,x+p[1]*w+shift*0.35,y+p[2]*h-shift,cut) end end
        local q=sp.path[1]; if not a.started then disk(x+q[1]*w,y+q[2]*h,5*s,C.green) end
        if not a.done and not r.timedOut and a.started then local X,Y=x+a.mx*w,y+a.my*h; line(X,Y,X+15*s,Y-21*s,Color(108,105,95)); line(X+1,Y,X+16*s,Y-21*s,Color(235,232,218)) end
        txt((a.done or r.timedOut) and (BZ.L('trial.result')..G.Percent(a)..'%') or a.lifted and BZ.L('trial.blade') or BZ.L('trial.trace'),f..'Small',mid,y+h+24*s,C.white); bar(x+w*0.2,y+h+7*s,w*0.6,4*s,a.pathProgress/sp.length,C.green)
    elseif kind==13 then
        local q=sp.questions[a.index]
        if q then
            local hovered=hitCell(q.side,x,y,w,h)
            for i=1,q.side*q.side do local px,py,pw,ph=boardRect(i,q.side,x,y,w,h); local hover=hovered==i; rect(px,py,pw,ph,hover and Color(56,76,65) or Color(29,43,36)); outline(px,py,pw,ph,Color(71,92,78)); drawSymbol(px+pw/2,py+ph/2,pw*0.27,(q.rotation+(i==q.odd and 1 or 0))*pi/2,q.symbol,C.white)
                if r.choiceFX and not r.choiceFX.ok and r.choiceFX.index==a.index and r.choiceFX.cell==i and CurTime()-r.choiceFX.at<0.25 then outline(px,py,pw,ph,C.red) end
            end
        end
        txt(BZ.L('trial.found')..a.correct..' / '..sp.count..BZ.L('trial.mistakes')..a.wrong,f..'Small',mid,y+h+20*s,C.white)
    elseif kind==14 then
        local showing=k<sp.show; local hover=not showing and hitCell(5,x,y,w,h)
        for i=1,25 do local px,py,pw,ph=boardRect(i,5,x,y,w,h); local c=Color(35,51,41); if showing and sp.pattern[i] then c=Color(133,184,147) elseif a.selected[i] then c=sp.pattern[i] and Color(95,150,108) or Color(156,90,77) elseif hover==i then c=Color(53,76,59) end; rect(px,py,pw,ph,c); outline(px,py,pw,ph,Color(78,100,84)) end
        txt(showing and BZ.L('trial.pattern') or BZ.L('trial.restore')..min(a.index-1,sp.count)..' / '..sp.count,f..'Title',mid,y+h*0.015,C.white)

    end
    if a.done and kind~=4 and kind~=8 and not G.IsBoard(kind) then txt(BZ.L('trial.saved'),f..'Small',mid,y+h+50*s,C.green) end
end
