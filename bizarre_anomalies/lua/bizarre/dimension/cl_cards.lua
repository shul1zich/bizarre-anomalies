-- Only the equipped challenge weapon, a seated player, or a timed
-- consequence can own a UI here. No idle HUD, player search or materials.
local D=BZ.Dimension
local C={}
D.Cards=C
local ease=D.RR.Ease
local ink=Color(22,18,19,244)
local paper=Color(242,231,211)
local brass=Color(207,170,112)
local ash=Color(170,161,152)
local suit={Color(185,198,193),Color(219,192,137),Color(219,150,99),Color(217,107,80),Color(218,74,71)}
local names={'DISARM','CONFUSION','BLOOD PRICE','BANKRUPTCY','DEATH SENTENCE'}
local descriptions={'pd.disarm','pd.confusion','pd.price','pd.bankrupt','pd.sentence'}
local numbers={'I','II','III','IV','V'}
local label='BZ.PD.Tag'
local title='BZ.PD.Title'
local small='BZ.PD.Small'
local atlas,fade,scale
local function styles()
    local z=math.Clamp(math.min(ScrW()/1500,ScrH()/900),.67,1.65)
    if z==scale then return z end
    scale=z
    surface.CreateFont(title,{font='Roboto',size=math.max(15,math.floor(21*z)),weight=900,extended=true})
    surface.CreateFont(label,{font='Roboto',size=math.max(14,math.floor(17*z)),weight=700,extended=true})
    surface.CreateFont(small,{font='Roboto',size=math.max(12,math.floor(15*z)),weight=500,extended=true})
    return z
end
function C.Icon(index,x,y,size,c)
    atlas=atlas or Material('bizarre_anomalies/dimension/stakes.png','smooth mips')
    local u,v=(index-1)%4*.25,math.floor((index-1)/4)*.5
    surface.SetMaterial(atlas)
    surface.SetDrawColor(c)
    surface.DrawTexturedRectUV(math.floor(x-size*.5),math.floor(y-size*.5),size,size,u,v,u+.25,v+.5)
end
local function box(x,y,w,h,c)
    surface.SetDrawColor(c)
    surface.DrawRect(x,y,w,h)
end
local function stroke(x,y,w,h,c,alpha)
    surface.SetDrawColor(c.r,c.g,c.b,alpha)
    surface.DrawOutlinedRect(x,y,w,h)
end
local function text(str,font,x,y,c,width)
    if width then
        surface.SetFont(font)
        if surface.GetTextSize(str)>width then font=font==title and label or small end
        surface.SetFont(font)
        if surface.GetTextSize(str)>width then
            -- Two lines retain the entire caption at small resolutions.
            local a,b=str:match('^(.-) ([^ ]+ [^ ]+)$')
            if not a then a,b=str:match('^(.-) ([^ ]+)$') end
            if a then
                local dy=math.max(6,7*scale)
                draw.SimpleText(a,small,x,y-dy,c,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
                str,font,y=b,small,y+dy
            end
        end
    end
    draw.SimpleText(str,font,math.floor(x),math.floor(y),c,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
end
local function shade(x,y,w,h,c,a)
    fade=fade or Material('vgui/gradient-u')
    surface.SetMaterial(fade)
    surface.SetDrawColor(c.r,c.g,c.b,a)
    surface.DrawTexturedRect(x,y,w,h)
end
local function rhombus(x,y,r,c)
    surface.SetDrawColor(c)
    draw.NoTexture()
    surface.DrawTexturedRectRotated(x,y,r,r,45)
end
local function felt(x,y,w,h,c,weight)
    box(x+2,y+3,w,h,Color(0,0,0,93))
    box(x,y,w,h,ink)
    shade(x,y,w,h,c,10+weight*28)
    stroke(x,y,w,h,c,52+weight*178)
    if weight>.03 then stroke(x+4,y+4,w-8,h-8,c,78*weight) end
end

local gameMenu,focus,room,bids,shown
local targetID='BZ.Pocket.Highlight'
local function remove(p) if IsValid(p) then p:Remove() end end
local function closeMenu()
    remove(gameMenu)
    gameMenu=nil
end
function C.Untrack(w)
    if gameMenu and (not w or gameMenu.owner==w) then closeMenu() end
    if not focus or w and focus.weapon~=w then return end
    hook.Remove('PreDrawHalos',targetID)
    focus=nil
end
local function highlight()
    local f,p=focus,LocalPlayer()
    if not f or not IsValid(p) or not p:Alive() or not IsValid(f.weapon)
        or p:GetActiveWeapon()~=f.weapon or D.view or room then C.Untrack();return end
    local t=RealTime()
    if gameMenu or vgui.CursorVisible() then f.target,f.opacity=nil,0;return end
    if t>=f.next then
        local q=D.Target(p)
        if q and f.target~=q then f.target,f.opacity=q,0 end
        f.looking,f.next=q~=nil,t+.055
    end
    if not IsValid(f.target) then return end
    local b=BZ.Body(f.target)
    if not f.target:Alive() or not IsValid(b) or b:IsDormant() or b:GetNoDraw() or f.target:GetNetVar('disappearance',false) then
        f.target=nil;return
    end
    f.opacity=math.Approach(f.opacity,f.looking and 1 or 0,RealFrameTime()*7)
    if f.opacity==0 then f.target=nil;return end
    local a=ease(f.opacity)
    -- Depth test stays on, including while fading out near a corner.
    halo.Add({b},Color(158*a,122*a,78*a),1,1,1,true,false)
end
function C.Track(w)
    if D.view or room or not IsValid(w) or focus and focus.weapon==w then return end
    focus={weapon=w,next=0,opacity=0}
    hook.Add('PreDrawHalos',targetID,highlight)
end

function C.Challenge(w)
    local p=LocalPlayer()
    if room or gameMenu or D.view or p:GetActiveWeapon()~=w then return end
    local q
    if focus and focus.weapon==w and focus.looking and RealTime()<focus.next then
        q=focus.target
    else
        q=D.Target(p)
    end
    -- One reliable click, no aim stream. The server independently checks
    -- the selected player, equipped weapon, occlusion and distance.
    net.Start('bz_pd_challenge')
    net.WriteUInt(IsValid(q) and q:UserID() or 0,32)
    net.WriteBool(cookie.GetString('bz_dimension_game','roulette')=='wordwar')
    net.SendToServer()
end

local function button(parent,paint,click)
    local p=vgui.Create('DPanel',parent)
    p:SetMouseInputEnabled(true)
    p:SetCursor(click and 'hand' or 'arrow')
    p.hot=0
    p.Paint=function(self,w,h)
        self.hot=math.Approach(self.hot,click and self:IsHovered() and 1 or 0,RealFrameTime()*7)
        paint(self,w,h)
    end
    -- No stock Derma click sounds.
    if click then
        p.OnMousePressed=function(self,key)
            if key==MOUSE_LEFT then click(self) end
        end
    end
    return p
end
local function place(p,x,y,w,h)
    p:SetSize(math.floor(w),math.floor(h))
    p:SetPos(math.floor(x),math.floor(y))
end
function C.Choose(w)
    if gameMenu then closeMenu();return end
    if D.view or room or LocalPlayer():GetActiveWeapon()~=w then return end
    C.Track(w)
    local p=vgui.Create('EditablePanel')
    gameMenu=p
    p.owner=w
    p:MakePopup()
    local started=RealTime()
    -- The client preference selects only the next request. Both seats receive the authoritative mode.
    local selected=cookie.GetString('bz_dimension_game','roulette')
    if selected~='wordwar' then selected='roulette' end
    local games={}
    for i=1,2 do
        local roulette=i==1
        local mode=roulette and 'roulette' or 'wordwar'
        games[i]=button(p,function(self,width,h)
            local current=selected==mode
            local c=(current or self.hot>.18) and brass or ash
            local z=scale
            local hot=ease(self.hot)
            local top=(5-hot*5)*z
            felt(0,top,width,h-top,c,current and .62+.38*hot or hot*.57)
            shade(2,top+2,width-4,h-top-4,Color(109,28,40),(current and 85 or 35)+80*hot)
            if not roulette then
                BZ.DrawLanguageFlag(false,width-72*z,top+12*z,z)
                text('RUS',small,width-28*z,top+18*z,paper)
            end
            C.Icon(i+5,width/2,top+h*.31,z*(70+5*hot),c)
            text(roulette and 'RUSSIAN ROULETTE' or 'WORD WAR',title,width/2,h*.64,paper,width-12)
            if current then text(BZ.L('pd.selected'),small,width/2,h*.83,c,width-12) end
        end,function()
            if p.leaving then return end
            selected=mode
            cookie.Set('bz_dimension_game',mode)
            p.leaving=RealTime()
        end)
    end
    p.Paint=function(_,width,h)
        box(0,0,width,h,Color(6,5,7,93))
        local cx,cy=width/2,h/2
        local z=scale
        box(cx-275*z,cy-147*z,550*z,294*z,ink)
        stroke(cx-271*z,cy-143*z,542*z,286*z,brass,82)
        text('DEADLY GAMBIT',title,cx,cy-112*z,paper)
        for _,sign in ipairs({-1,1}) do
            rhombus(cx+sign*z*113,cy-112*z,5*z,brass)
        end
        local warn=games[2]:IsHovered()
        text(BZ.L(warn and 'ww.language' or 'pd.choose'),small,cx,cy+117*z,warn and brass or ash,514*z)
    end
    p.Think=function(self)
        local lp=LocalPlayer()
        if not IsValid(w) or not IsValid(lp) or lp:GetActiveWeapon()~=w or not lp:Alive() or D.view then closeMenu();return end
        local a=ease((RealTime()-started)/.18)
        if self.leaving then a=1-ease((RealTime()-self.leaving)/.15) end
        if self.leaving and a==0 then closeMenu();return end
        self:SetAlpha(255*a)
        local z=styles()
        local width,h=ScrW(),ScrH()
        self:SetSize(width,h)
        for i,v in ipairs(games) do
            place(v,width/2+z*(i==1 and -248 or 6),h/2+z*(-87+(1-a)*10),242*z,180*z)
        end
    end
    p.OnMousePressed=closeMenu
    p.OnKeyCodePressed=function(_,key) if key==KEY_ESCAPE then closeMenu() end end
    p:Think()
end

local function pick(s,index)
    if room~=s or s.revealed or CurTime()>=s.deadline or s.choice==index then return end
    s.choice=index
    net.Start('bz_pd_bid')
    net.WriteUInt(s.id,32)
    net.WriteUInt(index,3)
    net.SendToServer()
end
local function chooser(s)
    local p=vgui.Create('EditablePanel')
    bids=p
    local cards={}
    local started=RealTime()
    p:MakePopup()
    p:SetKeyboardInputEnabled(false)
    for i=1,D.stakeCount do
        local c=suit[i]
        cards[i]=button(p,function(self,w,h)
            local selected=s.choice==i
            local z=scale
            self.lift=math.Approach(self.lift or 0,selected and 1 or 0,RealFrameTime()*6)
            local lift=ease(self.lift)
            local v=math.max(lift,.58*ease(self.hot))
            local top=math.floor((1-v)*10*z)
            local height=h-math.floor(11*z)
            local cx=w*.5
            felt(0,top,w,height,c,v)
            text(numbers[i],small,16*z,top+16*z,c)
            if selected then
                rhombus(w-16*z,top+16*z,7*z,c)
                box(cx-w*.17,top+height-2,w*.34,2,c)
            end
            C.Icon(i,cx,top+height*.27,(49+lift*4)*z,c)
            text(names[i],title,cx,top+height*.57,paper,w-10)
            text(BZ.L(descriptions[i]),small,cx,top+height*.806,c,w-10)
        end,function() pick(s,i) end)
    end
    p.Paint=function(_,w)
        local z=scale
        local remain=math.max(0,s.deadline-CurTime())
        local c=suit[s.choice]
        box(0,0,w,37*z,Color(16,12,14,227))
        box(0,35*z,w*math.Clamp(remain/D.bidSeconds,0,1),2*z,c)
        text(BZ.L(s.wordwar and 'ww.risk' or 'pd.risk'),label,w*.48,17*z,paper,w-96*z)
        text(string.format('%02d',math.ceil(remain)),title,w-28*z,17*z,c)
    end
    p.Think=function(self)
        local z=styles()
        local w=math.floor(math.min(ScrW()*.96,z*1074))
        local h=math.floor(z*192)
        local gap=math.ceil(8*z)
        local card=(w-4*gap)/5
        local a=ease((RealTime()-started)/.27)
        if CurTime()>=s.deadline or s.revealed then
            if not self.shut then self.shut=RealTime();self:SetMouseInputEnabled(false) end
            a=1-ease((RealTime()-self.shut)/.22)
            if a==0 then self:Remove();bids=nil;return end
        end
        self:SetAlpha(a*255)
        place(self,(ScrW()-w)*.5,ScrH()-h-18*z+(1-a)*15*z,w,h)
        if self.layout~=w then
            self.layout=w
            for i,v in ipairs(cards) do place(v,(i-1)*(card+gap),42*z,card,149*z) end
        end
    end
    p:Think()
end
local function reveal(s)
    local p=vgui.Create('DPanel')
    shown=p
    p:SetMouseInputEnabled(false)
    p:SetKeyboardInputEnabled(false)
    local function ticket(i,y)
        local z=scale
        local mine=(s.yaw==0 and 1 or 2)==i
        local k=s.revealed[i]
        local w,h=414*z,79*z
        local x=(ScrW()-w)*.5
        local c=suit[k]
        felt(x,y,w,h,c,s.first==i and .9 or .33)
        C.Icon(k,x+44*z,y+h*.5,48*z,c)
        local center=x+w*.58
        local info=BZ.L(mine and 'pd.you' or 'pd.other')
        if s.first==i then info=info..'   /   '..BZ.L(s.tie and 'pd.first' or s.wordwar and 'ww.edge' or 'pd.edge') end
        text(info,small,center,y+h*.30,c,w-94*z)
        text(names[k],title,center,y+h*.67,paper)
    end
    p.Paint=function(_,w,h)
        ticket(s.yaw==0 and 2 or 1,h*.095)
        ticket(s.yaw==0 and 1 or 2,h*.79)
    end
    p.Think=function(self)
        styles()
        local left=s.revealEnd-CurTime()
        if left<=0 then self:Remove();shown=nil;return end
        self:SetAlpha(255*ease((D.revealSeconds-left-.14)/.28)*ease(left/.3))
        self:SetSize(ScrW(),ScrH())
    end
    p:Think()
end
function C.Enter(s)
    C.Untrack()
    room=s
end
function C.Close()
    remove(bids);remove(shown)
    bids,shown,room=nil,nil,nil
end
net.Receive('bz_pd_bid',function()
    local n=net.ReadUInt(32)
    local s=room
    if not s or n~=s.id or s.stage~=1 or s.revealed then return end
    local show,stop=net.ReadBool(),net.ReadFloat()
    if not show then
        if s.deadline then return end
        s.deadline,s.choice=stop,1
        chooser(s)
    else
        local a,b=net.ReadUInt(3),net.ReadUInt(3)
        s.revealed,s.revealEnd={a,b},stop
        s.first,s.tie=a>=b and 1 or 2,a==b
        reveal(s)
    end
end)

local penaltyID='BZ.Pocket.Penalty'
local limits={}
local note
local function predict(p,mv)
    if p~=LocalPlayer() or D.view or p:InVehicle() or not p:Alive() then return end
    if limits[2] and CurTime()<limits[2] then
        D.ReverseMovement(mv,mv:GetForwardSpeed(),mv:GetSideSpeed())
    end
end
local function clear()
    limits,note={},nil
    hook.Remove('SetupMove',penaltyID)
    hook.Remove('HUDPaint',penaltyID)
end
local function display()
    local t=CurTime()
    for i=1,2 do
        if limits[i] and t>=limits[i] then
            limits[i]=nil
            if i==2 then hook.Remove('SetupMove',penaltyID) end
        end
    end
    if note and t>=note.at+3.6 then note=nil end
    if not note and not next(limits) then clear();return end
    if D.view then return end
    local z=styles()
    local function ticket(i,x,y,w,k,remaining)
        local c=suit[i]
        surface.SetAlphaMultiplier(k)
        felt(x,y,w,42*z,c,.24)
        C.Icon(i,x+24*z,y+21*z,29*z,c)
        text(names[i],label,x+w*.5+(remaining and -3 or 17)*z,y+21*z,paper,w-76*z)
        if remaining then text(tostring(remaining),title,x+w-24*z,y+21*z,c) end
        surface.SetAlphaMultiplier(1)
    end
    if note and t>=note.at then
        local age=t-note.at
        ticket(note.kind,ScrW()*.5-136*z,ScrH()*.72,272*z,ease(age/.24)*ease((3.6-age)/.43))
    end
    for i=1,2 do
        if limits[i] then
            ticket(i,ScrW()-265*z,ScrH()*.245+49*z*(i-1),239*z,
                ease((limits[i]-t)/.35),math.ceil(limits[i]-t))
        end
    end
end
net.Receive('bz_pd_penalty',function()
    local k,stop=net.ReadUInt(3),net.ReadFloat()
    if k==0 then clear();return end
    if k>D.stakeCount then return end
    note={kind=k,at=CurTime()+D.openTime}
    if k<=2 then limits[k]=stop end
    if k==2 then hook.Add('SetupMove',penaltyID,predict,HOOK_HIGH or -1) end
    hook.Add('HUDPaint',penaltyID,display)
end)
function C.Cleanup()
    C.Untrack()
    C.Close()
    clear()
end
