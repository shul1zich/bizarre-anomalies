-- No server state. Only a deliberate dismissal acknowledges the first visit.
local ID='BZ.Welcome'
local seenKey,pendingKey='bz_welcome_seen','bz_welcome_pending'
if BZ.CloseWelcome then BZ.CloseWelcome() end

local function returning()
    if cookie.GetString(seenKey)=='1' then return true end
    -- A first-timer may have changed language just before a death or disconnect.
    if cookie.GetString(pendingKey)=='1' then return false end
    if cookie.GetString('bz_axis_key_v2')=='1' then return true end
    local language=GetConVar('bz_language'):GetString()
    return language=='ru' or language=='en'
end
local waiting=not returning()
local window,since
local transitions={'Player_Death','Player Spawn','Fake','Fake Up','Player Getup'}
local function stopWaiting()
    timer.Remove(ID)
    hook.Remove('InitPostEntity',ID)
    for _,event in ipairs(transitions) do hook.Remove(event,ID) end
end
local function detach()
    hook.Remove('OnPauseMenuShow',ID)
    hook.Remove('BZRLanguageChanged',ID)
    hook.Remove('OnScreenSizeChanged',ID)
end
local function discard()
    since=nil
    local w=window
    window=nil
    detach()
    if IsValid(w) then w:Remove() end
end
function BZ.CloseWelcome()
    stopWaiting()
    discard()
end

local function awake(org)
    return org and org.alive and not org.otrub and (org.consciousness or 1)>.4
end
local function inControl(p)
    if not IsValid(p) or not p:Alive() or p:GetObserverMode()~=OBS_MODE_NONE
        or p:IsFrozen() or p:InVehicle() or p:GetMoveType()~=MOVETYPE_WALK or GetViewEntity()~=p then return false end
    if IsValid(p.FakeRagdoll) or IsValid(p.OldRagdoll) or IsValid(p.FakeRagdollOld)
        or IsValid(p:GetNWEntity('FakeRagdoll')) or IsValid(p:GetNWEntity('FakeRagdollOld')) then return false end
    if hg and hg.override and hg.override[p] then return false end
    -- HG receives a new snapshot before interpolating the previous organism.
    if (hg or zb or p.organism) and not awake(p.organism) then return false end
    if p.new_organism and not awake(p.new_organism) then return false end
    if (fakeTimer and fakeTimer>CurTime()) or (zb and (zb.fade or 0)>0) then return false end
    local screen=hook.GetTable().RenderScreenspaceEffects
    if screen and screen.ZB_ScreenFade then return false end
    if BZ.Dimension and BZ.Dimension.view or p:GetNWBool('BZ.Puppet.Busy') or p:GetNWBool('BZ.Hidden') then return false end
    return true
end
local function freeScreen()
    if gui.IsGameUIVisible() or gui.IsConsoleVisible() or vgui.CursorVisible() or not system.HasFocus() then return false end
    if chat.IsChatOpen and chat.IsChatOpen() or hg and IsValid(hg.chat) and hg.chat.GetActive and hg.chat:GetActive() then return false end
    local focus=vgui.GetKeyboardFocus()
    return not IsValid(focus) or focus==vgui.GetWorldPanel() or not focus:IsVisible()
end
local function interrupted(p)
    if p~=LocalPlayer() then return end
    since=nil
    if IsValid(window) and not window.closing and (not window.manual or not IsValid(p) or not p:Alive()) then discard() end
end
local function acknowledge()
    local w=window
    if not IsValid(w) or w.closing then return end
    -- The click and a death packet can arrive between two readiness samples.
    if not w.manual and not inControl(LocalPlayer()) then discard(); return end
    w.closing=true
    waiting=false
    cookie.Set(seenKey,'1')
    cookie.Delete(pendingKey)
    stopWaiting()
    detach()
    w:Stop()
    w:AlphaTo(0,.16,0,function()
        if window==w then discard() end
    end)
end

local colors={
    dim=Color(7,8,11,151),shadow=Color(0,0,0,65),edge=Color(65,64,69),
    base=Color(28,30,35),rule=Color(56,58,65),well=Color(19,20,25),
    white=Color(247,245,242),copy=Color(210,211,217),muted=Color(174,178,188),
    red=Color(229,61,73),rose=Color(251,132,137),mint=Color(157,226,183)
}
local faces={}
local function typography(scale)
    if faces[scale] then return faces[scale] end
    local result={}
    for role,info in pairs({brand={20,900},headline={22,750},body={17,450},strong={17,700},
        flag={13,750},button={15,800},command={39,900}}) do
        local name=ID..'.'..role..math.floor(scale*100)
        surface.CreateFont(name,{font='Roboto',size=math.floor(info[1]*scale+.5),weight=info[2],extended=true,antialias=true})
        result[role]=name
    end
    faces[scale]=result
    return result
end
local mid=TEXT_ALIGN_CENTER
local function action(parent,x,y,w,h,fn,paint)
    local button=vgui.Create('DButton',parent)
    button:SetText('')
    button:SetPos(x,y)
    button:SetSize(w,h)
    local mix=0
    button.Paint=function(self,width,height)
        mix=math.Approach(mix,self:IsHovered() and 1 or 0,RealFrameTime()*7)
        paint(width,height,mix,self:IsDown() and 1 or 0)
    end
    button.DoClick=fn
    return button
end
local function layout()
    local w=window
    if not IsValid(w) or w.closing then return end
    if IsValid(w.sheet) then w.sheet:Remove() end
    local sheet=vgui.Create('DPanel',w)
    w.sheet=sheet
    local sw,sh=ScrW(),ScrH()
    w:SetSize(sw,sh)
    -- Bounded font set, measured in the active language, never in Paint.
    local scale=math.Clamp(math.floor(math.min(sw/1540,sh/900)*4+.5)/4,1,2)
    if sh<640 or sw<560 then scale=.75 end
    local function px(n) return math.floor(n*scale+.5) end
    local fonts=typography(scale)
    local width=math.min(sw-24,px(530))
    local left=px(28)
    local content=width-left*2
    local text={}
    local top=px(77)
    local function block(key,face,color,step,after)
        local font=fonts[face]
        local lines=BZ.Guide.Wrap(BZ.L(key),content,font)
        for _,line in ipairs(lines) do
            text[#text+1]={line,font,top+px(step*.5),color}
            top=top+px(step)
        end
        top=top+px(after)
    end
    block('welcome.thanks','headline',colors.white,27,5)
    block('welcome.command','body',colors.copy,22,12)
    local commandY=top
    top=top+px(87)
    block('welcome.sandbox','body',colors.copy,22,4)
    block('welcome.requires','strong',colors.rose,22,14)
    block('welcome.balance','body',colors.copy,22,14)
    block('welcome.feedback','body',colors.copy,22,20)
    local footer=top
    local height=footer+px(80)
    -- Keep the flags under the cursor if the other language wraps differently.
    local x=math.floor((sw-width)/2)
    if w.sw~=sw or w.sh~=sh then
        w.sw,w.sh,w.top=sw,sh,math.floor((sh-height)/2)
    end
    local y=math.max(0,math.min(w.top,sh-height-8))
    sheet:SetSize(width,height)
    sheet:SetPos(x,y)
    BZ.LanguagePicker(sheet,width-left-px(112),px(20),scale,fonts.flag)
    local logo={}
    for i=0,2 do
        local l=left+px(i*8)
        logo[#logo+1]={{x=l+px(6),y=px(21)},{x=l+px(11),y=px(21)},
            {x=l+px(5),y=px(39)},{x=l,y=px(39)}}
    end
    local title='BIZARRE ANOMALIES'
    local bye=BZ.L('welcome.play')
    local radius=px(12)
    w.Paint=function(_,a,b)
        draw.RoundedBox(0,0,0,a,b,colors.dim)
        draw.RoundedBox(radius+4,x-4,y,width+8,height+9,colors.shadow)
    end
    sheet.Paint=function(_,a,b)
        draw.RoundedBox(radius,0,0,a,b,colors.edge)
        draw.RoundedBox(radius,1,1,a-2,b-2,colors.base)
        surface.SetDrawColor(colors.rule)
        surface.DrawRect(left,px(59),content,1)
        surface.DrawRect(left,footer,content,1)
        draw.NoTexture()
        surface.SetDrawColor(colors.red)
        for _,vertices in ipairs(logo) do surface.DrawPoly(vertices) end
        BZ.DrawLabel(content-px(156),title,fonts.brand,left+px(37),px(30),colors.white,TEXT_ALIGN_LEFT,mid)
        for _,line in ipairs(text) do
            BZ.DrawLabel(content,line[1],line[2],left,line[3],line[4],TEXT_ALIGN_LEFT,mid)
        end
        BZ.DrawLabel(content-px(170),bye,fonts.strong,left,footer+px(40),colors.white,TEXT_ALIGN_LEFT,mid)
    end

    local edge=Color(0,0,0)
    local copyText,doneText=BZ.L('welcome.copy'),BZ.L('welcome.copied')
    local function copy()
        if w.closing then return end
        SetClipboardText('!bzr')
        w.copied=RealTime()+1.6
    end
    action(sheet,left,commandY,content,px(66),copy,function(a,b,m,pressed)
        local copied=(w.copied or 0)>RealTime()
        edge.r,edge.g,edge.b=83+92*m,54+9*m,60+18*m
        draw.RoundedBox(px(8),0,0,a,b,edge)
        draw.RoundedBox(px(8),1,1,a-2,b-2,colors.well)
        draw.RoundedBox(px(2),0,px(15),px(3),b-px(30),colors.red)
        local cy=math.floor(b/2)+pressed
        draw.SimpleText('!bzr',fonts.command,px(19),cy,colors.white,TEXT_ALIGN_LEFT,mid)
        local tint=copied and colors.mint or m>.45 and colors.white or colors.muted
        draw.SimpleText(copied and doneText or copyText,fonts.button,a-px(48),cy,tint,TEXT_ALIGN_RIGHT,mid)
        local gx=a-px(34)
        for i=0,1 do
            local dx,dy=gx+px(i*5),cy+px(i*5-9)
            draw.RoundedBox(2,dx,dy,px(11),px(14),tint)
            draw.RoundedBox(1,dx+px(1),dy+px(1),px(11)-2*px(1),px(14)-2*px(1),colors.well)
        end
    end)
    local ok=Color(0,0,0)
    local accept=BZ.L('welcome.ok')
    action(sheet,width-left-px(152),footer+px(19),px(152),px(42),acknowledge,function(a,b,m,pressed)
        ok.r,ok.g,ok.b=177+26*m-19*pressed,44+10*m,58+14*m
        draw.RoundedBox(px(7),0,pressed,a,b-pressed,ok)
        draw.SimpleText(accept,fonts.button,a/2,b/2+pressed,colors.white,mid,mid)
    end)
end

local function show(manual)
    if IsValid(window) then window:MakePopup(); return end
    local w=vgui.Create('EditablePanel')
    window=w
    w.manual=manual
    w.openedAlive=IsValid(LocalPlayer()) and LocalPlayer():Alive()
    w.OnRemove=function()
        if window~=w then return end
        detach()
        window=nil
        since=nil
    end
    w.OnKeyCodePressed=function(_,key)
        if key==KEY_ESCAPE then gui.HideGameUI(); acknowledge() end
    end
    hook.Add('OnPauseMenuShow',ID,function() acknowledge(); return false end)
    hook.Add('OnScreenSizeChanged',ID,layout)
    hook.Add('BZRLanguageChanged',ID,layout)
    layout()
    w:SetAlpha(0)
    w:MakePopup()
    w:RequestFocus()
    w:AlphaTo(255,.22,0)
end

local function check()
    local p=LocalPlayer()
    if IsValid(window) then
        if window.manual then
            if window.openedAlive and (not IsValid(p) or not p:Alive()) then discard() end
        elseif not inControl(p) then interrupted(p) end
        return
    end
    if not inControl(p) or not freeScreen() then since=nil; return end
    since=since or CurTime()
    if CurTime()-since>=3 then show(false) end
end
if waiting then
    hook.Add('InitPostEntity',ID,function()
        hook.Remove('InitPostEntity',ID)
        if not waiting then return end
        cookie.Set(pendingKey,'1')
        for _,event in ipairs(transitions) do hook.Add(event,ID,interrupted) end
        timer.Create(ID,.5,0,check)
    end)
end
concommand.Add('bz_help',function() show(true) end)
