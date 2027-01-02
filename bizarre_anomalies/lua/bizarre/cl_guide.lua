-- The index also includes the four weapon cards and both global events.
-- Keep it client-local so anyone can read it without requesting an admin catalog.
local G={cards={
    {id='hip', name='THICC ASS', intro='guide.hip', tip='guide.hipTip',
        keys={
            {'space','guide.hipKey1'},
        },
        more={
            {'guide.score','guide.hipNote1'},
        },
    },
    {id='voice', name='BLOOD VOICE', intro='guide.voice', tip='guide.voiceTip',
        keys={
            {'+voicerecord','guide.voiceKey1'},
        },
        more={
            {'guide.scream','guide.voiceNote1'},
        },
    },
    {id='weapon_bz_mirror', name='MIRROR DAMAGE', intro='guide.mirror', tip='guide.mirrorTip',
        keys={
            {'+attack','guide.mirrorKey1'},
            {'+reload','guide.mirrorKey2'},
        },
    },
    {id='door_paradox', name='DOOR PARADOX', intro='guide.door_paradox', tip='guide.door_paradoxTip',
        keys={
            {'+use','guide.door_paradoxKey1'},
            {'+reload','guide.door_paradoxKey2'},
        },
    },
    {id='mandom', name='MANDOM', intro='guide.mandom', tip='guide.mandomTip',
        keys={
            {'bz_mandom_key','guide.mandomKey1'},
        },
        more={
            {'guide.recovery','guide.mandomNote1'},
            {'guide.busy','guide.clock'},
        },
    },
    {id='debt', name='DEBT', intro='guide.debt', tip='guide.debtTip',
        keys={
            {'bz_debt_key','guide.debtKey1'},
            {'bz_debt_key','guide.debtKey2'},
        },
    },
    {id='weapon_bz_puppet', name='PUPPET MASTER', intro='guide.puppet', tip='guide.puppetTip',
        keys={
            {'+attack','guide.puppetKey1'},
            {'space','guide.puppetKey2'},
            {'F6','guide.puppetKey3'},
            {'T','guide.puppetKey4'},
            {'F7','guide.puppetKey5'},
            {'F8','guide.puppetKey6'},
            {'F9','guide.puppetKey7'},
        },
    },
    {id='rage', name='BLOOD RAGE', intro='guide.rage', tip='guide.rageTip',
        keys={
            {'bz_rage_key','guide.rageKey1'},
        },
        more={
            {'guide.after','guide.rageNote1'},
            {'guide.busy','guide.axes'},
        },
    },
    {id='evade', name='STYLISH EVADE', intro='guide.evade', tip='guide.evadeTip',
        keys={
            {'bz_evade_key_v2','guide.evadeKey1'},
        },
    },
    {id='weapon_bz_erasure', name='TIME ERASURE', intro='guide.erasure', tip='guide.erasureTip',
        keys={
            {'+attack','guide.erasureKey1'},
            {'+attack2','guide.erasureKey2'},
        },
    },
    {id='weapon_bz_wou', name='WONDER OF U', intro='guide.wou', tip='guide.wouTip',
        keys={
            {'+attack','guide.wouKey1'},
            {'+attack2','guide.wouKey2'},
        },
        more={
            {'guide.luck','guide.wouNote1'},
        },
    },
    {id='schultz', name='SCHULTZ I', intro='guide.schultz', tip='guide.schultzTip',
        keys={
            {'cycle','guide.schultzKey1'},
            {'+use','guide.schultzKey2'},
            {'+reload','guide.schultzKey3'},
        },
        more={
            {'QUICK DRAW','guide.schultzNote1'},
            {'PIPE BOMB','guide.schultzNote2'},
            {'RICOCHET','guide.schultzNote3'},
            {'NOT SO FAST','guide.schultzNote4'},
            {'SIX IN ONE','guide.schultzNote5'},
            {'HAWK EYE','guide.schultzNote6'},
            {'BLOOD HUNTER','guide.schultzNote7'},
            {'guide.busy','guide.stances'},
        },
    },
    {id='schultz_ii', name='SCHULTZ II', intro='guide.schultz_ii', tip='guide.schultz_iiTip',
        keys={
            {'cycle','guide.schultz_iiKey1'},
            {'+use','guide.schultz_iiKey2'},
            {'+menu','guide.schultz_iiKey3'},
        },
        more={
            {'QUICK DRAW II','guide.schultz_iiNote1'},
            {'TRIPLE PIPE BOMB','guide.schultz_iiNote2'},
            {'RICOCHET II','guide.schultz_iiNote3'},
            {'SCAPEGOAT','guide.schultz_iiNote4'},
            {'EYES OF THE ABYSS','guide.schultz_iiNote5'},
            {'FIVE SOULS','guide.schultz_iiNote6'},
            {'FINAL REQUIEM','guide.schultz_iiNote7'},
            {'NOT SO FAST II','guide.schultz_iiNote8'},
            {'guide.busy','guide.stances'},
        },
    },
    {id='time_stop', name='TIME STOP', intro='guide.time_stop', tip='guide.time_stopTip',
        keys={
            {'bz_ts_key','guide.time_stopKey1'},
        },
        more={
            {'guide.cost','guide.time_stopNote1'},
            {'guide.busy','guide.clock'},
        },
    },
    {id='parallel_paradox', name='PARALLEL PARADOX', intro='guide.parallel_paradox', tip='guide.parallel_paradoxTip',
        keys={
            {'cycle','guide.parallel_paradoxKey1'},
            {'+use','guide.parallel_paradoxKey2'},
            {'mouse3','guide.parallel_paradoxKey3'},
        },
        more={
            {'PARALLEL INVASION','guide.parallel_paradoxNote1'},
            {'DEAD DOUBLE','guide.parallel_paradoxNote2'},
            {'MIMIC','guide.parallel_paradoxNote3'},
            {'DIMENSIONAL SWAP','guide.parallel_paradoxNote4'},
            {'LAST CHANCE','guide.parallel_paradoxNote5'},
            {'DIMENSIONAL TRACE','guide.parallel_paradoxNote6'},
            {'guide.busy','guide.stances'},
        },
    },
    {id='off_axis', name='OFF AXIS', intro='guide.off_axis', tip='guide.off_axisTip',
        keys={
            {'bz_axis_key','guide.off_axisKey1'},
            {'+jump','guide.off_axisKey2'},
        },
    },
    {id='diver_down', name='DIVER DOWN', intro='guide.diver_down', tip='guide.diver_downTip',
        keys={
            {'+forward','guide.diver_downKey1'},
            {'+back','guide.diver_downKey2'},
            {'+duck','guide.diver_downKey3'},
            {'+jump','guide.diver_downKey4'},
        },
    },
    {id='inverse', name='INVERSE', intro='guide.inverse', tip='guide.inverseTip',
        keys={
            {'+attack','guide.inverseKey1'},
            {'+attack2','guide.inverseKey2'},
        },
        more={
            {'guide.tiers','guide.inverseNote1'},
            {'guide.scale','guide.inverseNote2'},
        },
    },
    {id='deadly_gamble', name='DEADLY GAMBIT', intro='guide.deadly_gamble', tip='guide.deadly_gambleTip',
        keys={
            {'+attack2','guide.deadly_gambleMenu'},
            {'+attack','guide.deadly_gambleKey1'},
            {'+menu','guide.deadly_gambleKey2'},
        },
        more={
            {'guide.odds','guide.deadly_gambleNote1'},
            {'guide.wordwar','guide.deadly_gambleWords'},
            {'WORD WAR','guide.deadly_gambleLexicon'},
            {'guide.wordcards','guide.deadly_gambleCards'},
            {'guide.stakes','guide.deadly_gambleStakes'},
        },
    },
    {id='hitman', name='HITMAN', intro='guide.hitman', tip='guide.hitmanTip',
        keys={
            {'+attack','guide.hitmanKey1'},
            {'+walk','guide.hitmanKey2'},
            {'+attack2','guide.hitmanKey3'},
            {'+menu','guide.hitmanKey4'},
        },
        more={
            {'UNSEEN','guide.hitmanNote1'},
            {'EXPOSURE','guide.hitmanNote2'},
            {'VANISH','guide.hitmanNote3'},
            {'SILENT DISARM','guide.hitmanNote4'},
            {'BLACKOUT','guide.hitmanNote5'},
            {'DISGUISE','guide.hitmanNote6'},
            {'0%','guide.hitmanNote7'},
        },
    },
    {id='cheap_trick', name='CHEAP TRICK', intro='ct.intro', tip='ct.tip', global=true,
        keys={{'gaze_time','ct.gaze'},{'grace_time','ct.grace'}},
    },
}}
BZ.Guide=G
local byId={}
for n,card in ipairs(G.cards) do
    card.number=string.format('%02d',n)
    card.section=(card.global or card.id=='door_paradox') and 'guide.global' or 'guide.personal'
    byId[card.id]=card
end

-- Resolve each key when the sheet opens. Space and middle mouse are raw
-- inputs in the minigames and the orders menu, not +jump and +attack3.
local names={gaze_time='ct.holdTime',grace_time='ct.graceTime',mouse1='guide.m1',mouse2='guide.m2',mouse3='guide.m3',space='guide.space',cycle='guide.cycle'}
local function keycap(key)
    if key=='bz_axis_key' and BZ.Axis and BZ.Axis.Key then
        key=BZ.Axis.Key()
    elseif key:sub(1,3)=='bz_' then
        local c=GetConVar(key)
        local code=c and c:GetInt() or 0
        if key=='bz_ts_key' and code<=0 then code=KEY_J end
        key=code>0 and input.GetKeyName(code) or ''
    elseif key:sub(1,1)=='+' then
        key=input.LookupBinding(key) or ''
    end
    if key=='' then return BZ.L('guide.none') end
    local name=names[key:lower()]
    return name and BZ.L(name) or key:upper()
end

local base=Color(30,33,39)
local raised=Color(44,48,55)
local hover=Color(57,62,72)
local line=Color(66,70,80)
local text=Color(240,242,244)
local muted=Color(190,197,208)
local green=Color(154,229,182)
local plum=Color(194,177,241)
local accent=Color(129,109,184)
local inset=Color(41,58,54)
local veil=Color(10,12,16,178)
local title,body,bold,small='BZ.Guide.Title','BZ.Guide.Body','BZ.Guide.Bold','BZ.Guide.Small'
local fontsReady
local function fonts()
    if fontsReady then return end
    for name,pair in pairs({[title]={24,850},[body]={17,450},[bold]={16,750},[small]={14,750}}) do
        surface.CreateFont(name,{font='Roboto',size=pair[1],weight=pair[2],extended=true,antialias=true})
    end
    fontsReady=true
end
local center=TEXT_ALIGN_CENTER
local function label(maxWidth,str,font,x,y,color)
    BZ.DrawLabel(math.max(1,maxWidth),str,font,x,y,color,TEXT_ALIGN_LEFT,center)
end
local function button(parent,click)
    local b=vgui.Create('DButton',parent)
    b:SetText('')
    b.DoClick=click
    return b
end
local function divider(x,y,w)
    surface.SetDrawColor(line)
    surface.DrawRect(x,y,w,1)
end
local function arrow(x,y,down,col)
    surface.SetDrawColor(col)
    if down then
        surface.DrawLine(x-4,y-2,x,y+2)
        surface.DrawLine(x,y+2,x+4,y-2)
    else
        surface.DrawLine(x-2,y-4,x+2,y)
        surface.DrawLine(x+2,y,x-2,y+4)
    end
end

-- Measure words only when the page, language or viewport changes. No
-- per-frame wrapping, polling or hidden VGUI trees for unopened entries.
local function wrap(str,width,font)
    local lines,part={},''
    surface.SetFont(font or body)
    for word in str:gmatch('%S+') do
        local nextLine=part=='' and word or part..' '..word
        if part~='' and surface.GetTextSize(nextLine)>width then
            lines[#lines+1]=part
            part=word
        else
            part=nextLine
        end
    end
    lines[#lines+1]=part
    return lines
end
G.Wrap=wrap
local function paragraph(lines,x,y,w,color)
    for i,str in ipairs(lines) do label(w,str,body,x,y+(i-1)*21+10,color) end
end
local function details(page,card)
    local width=page.width
    local function heading(key)
        local str=BZ.L(key)
        surface.SetFont(small)
        local offset=surface.GetTextSize(str)+12
        local section=page.row('DPanel',35)
        section.Paint=function(_,w)
            label(w,str,small,0,18,plum)
            divider(offset,18,w-offset)
        end
    end
    local copy=wrap(BZ.L(card.intro),width)
    local intro=page.row('DPanel',#copy*21+4)
    intro.Paint=function(_,w) paragraph(copy,0,0,w,text) end

    heading('guide.controls')
    local caps,capWidth={},44
    for i,pair in ipairs(card.keys) do
        caps[i]=keycap(pair[1])
        surface.SetFont(bold)
        capWidth=math.max(capWidth,surface.GetTextSize(caps[i])+22)
    end
    capWidth=math.min(capWidth,math.floor(width*.39))
    for i,pair in ipairs(card.keys) do
        local cap=caps[i]
        local lines=wrap(BZ.L(pair[2]),width-capWidth-14)
        local control=page.row('DPanel',math.max(28,#lines*21)+9)
        control.Paint=function(_,w)
            draw.RoundedBox(5,0,1,capWidth,26,inset)
            BZ.DrawLabel(capWidth-8,cap,bold,capWidth/2,14,green,center,center)
            paragraph(lines,capWidth+14,3,w-capWidth-14,text)
        end
    end

    local note=wrap(BZ.L(card.tip),width-28)
    local tip=page.row('DPanel',#note*21+24)
    tip.Paint=function(_,w,h)
        draw.RoundedBox(5,0,4,w,h-4,raised)
        draw.RoundedBox(1,0,12,3,h-20,accent)
        paragraph(note,14,14,w-28,muted)
    end
    if not card.more then return end
    heading('guide.details')
    for i,pair in ipairs(card.more) do
        local name=BZ.L(pair[1])
        local lines=wrap(BZ.L(pair[2]),width-22)
        local row=page.row('DButton',37)
        row:SetText('')
        row.Paint=function(self,w,h)
            if self:IsHovered() or self.expanded then draw.RoundedBox(5,0,0,w,h-2,raised) end
            label(w-44,name,bold,10,17,self.expanded and green or text)
            arrow(w-16,17,self.expanded,muted)
            if self.expanded then paragraph(lines,10,36,w-22,muted) end
        end
        row.DoClick=function(self)
            self.expanded=not self.expanded
            self:SetTall(self.expanded and 47+#lines*21 or 37)
            page.scroll:InvalidateLayout(true)
            if self.expanded then page.scroll:ScrollToChild(self) end
        end
    end
end

local function index(page)
    local cols=page.width>=460 and 2 or 1
    local width=math.floor((page.width-8*(cols-1))/cols)
    local linePanel
    for n,card in ipairs(G.cards) do
        local column=(n-1)%cols
        if column==0 then
            linePanel=page.row('DPanel',53)
            linePanel.Paint=function() end
        end
        local section=BZ.L(card.section)
        local entry=button(linePanel,function() page.show(card) end)
        entry:SetPos(column*(width+8),0)
        entry:SetSize(width,47)
        entry.Paint=function(self,w,h)
            draw.RoundedBox(6,0,0,w,h,self:IsHovered() and hover or raised)
            label(23,card.number,small,10,23,plum)
            label(w-59,card.name,bold,36,15,text)
            label(w-59,section,small,36,33,muted)
            arrow(w-13,23,false,self:IsHovered() and green or muted)
        end
    end
end

local popup
function G.Close(parent)
    if IsValid(popup) and (not parent or popup.owner==parent) then
        local panel=popup
        popup=nil
        panel:Remove()
    end
end
function G.Open(parent,id)
    if id and not byId[id] then return end
    G.Close()
    fonts()
    local modal=vgui.Create('EditablePanel')
    popup=modal
    modal.owner=parent
    modal.Paint=function(_,w,h) draw.RoundedBox(0,0,0,w,h,veil) end
    local function close() G.Close(parent) end
    local sheet,selected
    local function show(card)
        selected=card
        if IsValid(sheet) then sheet:Remove() end
        modal:SetSize(ScrW(),ScrH())
        local width=math.min(ScrW()-28,card and 544 or 592)
        local maxHeight=math.min(ScrH()-32,card and 592 or 636)
        local padding=width<420 and 14 or 22
        local head=card and card.name or BZ.L('guide.all')
        sheet=vgui.Create('DPanel',modal)
        sheet.Paint=function(_,w,h)
            draw.RoundedBox(10,0,0,w,h,base)
            divider(padding,57,w-padding*2)
            if card then
                draw.RoundedBox(4,padding,17,30,24,inset)
                draw.SimpleText(card.number,small,padding+15,29,green,center,center)
            end
            local x=padding+(card and 42 or 0)
            label(w-x-padding-40,head,title,x,29,text)
        end
        local x=button(sheet,close)
        x:SetPos(width-padding-30,14)
        x:SetSize(30,30)
        x:SetTooltip(BZ.L('guide.close'))
        x.Paint=function(self,w,h)
            if self:IsHovered() then draw.RoundedBox(6,0,0,w,h,hover) end
            surface.SetDrawColor(self:IsHovered() and text or muted)
            surface.DrawLine(10,10,20,20)
            surface.DrawLine(10,20,20,10)
        end
        local scroll=vgui.Create('DScrollPanel',sheet)
        local page={scroll=scroll,width=width-padding*2-18,show=show}
        local total,order=0,0
        function page.row(kind,height)
            total=total+height
            order=order+1
            local row=scroll:Add(kind)
            row:SetZPos(order)
            row:Dock(TOP)
            row:SetTall(height)
            return row
        end
        if card then
            details(page,card)
            local back=page.row('DButton',40)
            back:SetText('')
            back.Paint=function(self,w)
                divider(0,6,w)
                label(w-24,BZ.L('guide.all'),small,19,25,self:IsHovered() and text or plum)
                surface.SetDrawColor(plum)
                surface.DrawLine(9,21,5,25)
                surface.DrawLine(5,25,9,29)
            end
            back.DoClick=function() show(nil) end
        else
            index(page)
        end
        local h=math.min(maxHeight,86+total)
        sheet:SetSize(width,h)
        sheet:SetPos(math.floor((ScrW()-width)/2),math.floor((ScrH()-h)/2))
        scroll:SetPos(padding,72)
        scroll:SetSize(width-padding*2,h-86)
        modal:RequestFocus()
    end
    modal.OnMousePressed=function(self)
        local x,y=sheet:LocalCursorPos()
        if x<0 or y<0 or x>=sheet:GetWide() or y>=sheet:GetTall() then close() end
    end
    modal.OnKeyCodePressed=function(_,code)
        if code==KEY_ESCAPE then gui.HideGameUI(); close() end
    end
    -- Source can intercept Escape before a focused panel sees it.
    local function rebuild() if popup==modal then show(selected) end end
    local hookId='BZ.Guide.Modal'
    hook.Add('OnPauseMenuShow',hookId,function()
        if popup==modal then close(); return false end
    end)
    hook.Add('BZRLanguageChanged',hookId,rebuild)
    hook.Add('OnScreenSizeChanged',hookId,rebuild)
    modal.OnRemove=function()
        if popup and popup~=modal then return end
        popup=nil
        hook.Remove('OnPauseMenuShow',hookId)
        hook.Remove('BZRLanguageChanged',hookId)
        hook.Remove('OnScreenSizeChanged',hookId)
    end
    modal:MakePopup()
    show(byId[id])
end

local iconFont
function G.Icon(parent,x,y)
    if not iconFont then
        iconFont='BZ.Guide.Icon'
        surface.CreateFont(iconFont,{font='Roboto',size=19,weight=900,antialias=true})
    end
    local b=button(parent,function() G.Open(parent) end)
    b:SetSize(24,22); b:SetPos(x,y)
    BZ.BindText(b,'SetTooltip','guide.all')
    local mix,tint=0,Color(232,190,84)
    b.Paint=function(self,w,h)
        mix=math.Approach(mix,self:IsHovered() and 1 or 0,RealFrameTime()*6)
        tint.r,tint.g,tint.b=232+23*mix,190+39*mix,84+58*mix
        draw.SimpleText('?',iconFont,w/2,h/2-mix,tint,center,center)
    end
end

-- DButton dispatches the two clicks separately. The guide never calls
-- the grant handler, including on unavailable cards and the event header.
function G.Attach(row,id,owner)
    if not byId[id] then return end
    row.BZGuideID=id
    row.DoRightClick=function() G.Open(owner,id) end
end
