-- Word input stays in VGUI. No SayText, commands or network drafts.
local D=BZ.Dimension
local K,H=D.WW,D.WordHUD
local A=include('bizarre/locale/wordwar_letters.lua')
local UI={}
D.WordUI=UI
local s
local qLetter=A.Upper(A.Layout('q'))
local errors={'ww.format','ww.duplicate','ww.wrong','ww.unknown'}
local function own(g)
    return g.mine and not g.paused and not g.out and not g.voice
end
local function cards(g)
    return own(g) and g.bonus and (g.extensions>0 or g.skip)
end
local function click(path,volume,pitch)
    sound.Play(path,s.center+vector_up*(D.RR.tableZ+6),56,pitch or 100,volume)
end
local function focus(g)
    if own(g) and not gui.IsGameUIVisible() and not gui.IsConsoleVisible() then g.entry:RequestFocus() end
end
local function change(g,text,caret)
    g.reset=true
    g.entry:SetText(text)
    g.entry:SetCaretPos(caret or A.Length(text))
    g.blank=text==''
    g.reset=false
end
local function keyboard(g)
    local enabled=own(g)
    g.root:SetKeyboardInputEnabled(enabled)
    g.root:SetMouseInputEnabled(enabled)
    g.entry:SetKeyboardInputEnabled(enabled)
    if not enabled and g.entry:HasFocus() then g.entry:KillFocus() end
    H.Layout(g)
    focus(g)
end
local function send(g,action)
    if not s or s.words~=g or not own(g) or CurTime()>=g.untilTime then return end
    if g.pending then return end
    if action==K.extend and g.extensions==0 or action==K.skip and not g.skip then return end
    -- The golden initial is a read-only part of the field. Only its
    -- continuation enters the native edit buffer (including select-all).
    local raw=(g.prefix or '')..g.entry:GetText():match('^%s*(.-)%s*$')
    if action==K.answer and #raw>160 then
        g.error,g.errTime='ww.format',RealTime()
        return
    end
    g.pending=true
    net.Start('bz_pd_entry')
    net.WriteUInt(s.id,32)
    net.WriteUInt(g.seq,32)
    net.WriteUInt(action,2)
    if action==K.answer then net.WriteString(raw) end
    net.SendToServer()
end
local function dismiss(g)
    g.menu,g.hold=nil,nil
    g.waitUp=input.IsKeyDown(KEY_Q)
    H.Layout(g)
    focus(g)
end
local function action(g,code)
    if not cards(g) then return end
    dismiss(g)
    send(g,code)
end
local function press(g)
    if g.hold or g.menu or g.waitUp or not cards(g) then return end
    g.hold={started=RealTime(),text=g.entry:GetText(),caret=g.entry:GetCaretPos()}
end
local function layout(g)
    local p=vgui.Create('EditablePanel')
    g.root=p
    p.Paint=function(_,w,h) H.Paint(g,w,h) end
    p.OnMousePressed=function() dismiss(g) end
    local e=vgui.Create('DTextEntry',p)
    g.entry=e
    e:SetMultiline(false)
    e:SetAllowNonAsciiCharacters(true)
    e:SetHistoryEnabled(false)
    e:SetPaintBackground(false)
    e:SetDrawBorder(false)
    e.Paint=function(self,w,h) H.Field(g,self,w,h) end
    -- Let the engine handle selection, arrows, paste, deletion and normal
    -- text composition. Do not run DTextEntry's FocusNext on Enter.
    e.OnKeyCodeTyped=function(_,key)
        if not own(g) then return end
        if key==KEY_Q then press(g);return end
        if key==KEY_ESCAPE or key==KEY_TAB then dismiss(g);return end
        if not g.menu and (key==KEY_ENTER or key==KEY_PAD_ENTER) then send(g,K.answer) end
    end
    e.AllowInput=function(_,char)
        if not own(g) or g.menu then return true end
        if input.IsKeyDown(KEY_Q) and A.Upper(A.Layout(char))==qLetter then
            if g.waitUp or g.hold and g.hold.typed then return true end
            press(g)
            if g.hold then g.hold.typed=true end
        end
        return false
    end
    e.OnTextChanged=function(self)
        if g.reset then return end
        local raw=self:GetText()
        local caret=self:GetCaretPos()
        if #raw>160 then
            change(g,'')
            g.error,g.errTime='ww.format',RealTime()
            return
        end
        if raw=='' then g.qwerty=false end
        if raw:find('[A-Za-z]') then g.qwerty=true end
        local value=A.Layout(raw,g.qwerty)
        -- A whole word pasted into a blank field may include its initial.
        -- Never eat individual repeated keystrokes, e.g. the second V in VVOD.
        local n=A.Length(g.label or '')
        if n>0 and g.blank and A.Length(value)>n and A.Upper(value):find(g.label,1,true)==1 then
            value=value:sub(#g.label+1)
            caret=math.max(0,caret-n)
        end
        g.blank=value==''
        if value~=raw then change(g,value,caret) end
        if g.hold then
            -- A second edit while Q is still down means fast typing.
            if g.hold.edited then g.hold=nil;g.waitUp=true
            else g.hold.edited=true end
        end
        g.error=nil
    end
    g.cards={}
    for _,code in ipairs({K.extend,K.skip}) do
        local card=vgui.Create('DPanel',p)
        card.code=code
        card:SetCursor('hand')
        card:SetMouseInputEnabled(true)
        card.Paint=function(self,w,h) H.Action(g,self,w,h) end
        card.OnMousePressed=function(self,k)
            if k==MOUSE_LEFT then action(g,self.code) end
        end
        g.cards[#g.cards+1]=card
    end
    p:MakePopup()
end

function UI.Bind(key)
    if not s then return false end
    if key=='+menu' or key=='+menu_context' then return true end
    local g=s.words
    -- While Tab is held, release keyboard capture for native push-to-talk.
    -- Never synthesize a voice command or change a user's key bindings.
    return g and (own(g) or g.voice) and key~='+voicerecord' and key~='-voicerecord'
        and key~='toggleconsole' and key~='cancelselect'
end
function UI.Enter(room) s=room end
function UI.Close()
    if not s or not s.words then return end
    local g=s.words
    if IsValid(g.entry) and g.entry:HasFocus() then g.entry:KillFocus() end
    if IsValid(g.root) then
        g.root:SetKeyboardInputEnabled(false)
        g.root:SetMouseInputEnabled(false)
        g.root:Remove()
    end
    s.words=nil
end
function UI.Exit()
    UI.Close()
    s=nil
end
local function keys(g,t)
    local voice=input.IsKeyDown(KEY_TAB)
    if g.voice~=voice then
        g.voice=voice
        g.hold,g.menu=nil,nil
        keyboard(g)
    end
    if voice or gui.IsGameUIVisible() or gui.IsConsoleVisible() then return end
    if not g.entry:HasFocus() and not IsValid(vgui.GetKeyboardFocus()) then focus(g) end
    if not input.IsKeyDown(KEY_Q) then
        if g.menu then
            local choice
            for _,p in ipairs(g.cards) do
                if p:IsVisible() and p:IsHovered() then choice=p.code end
            end
            dismiss(g)
            if choice then send(g,choice) end
        end
        g.waitUp,g.hold=false,nil
    elseif g.hold and t-g.hold.started>=.25 and cards(g) then
        -- Restore precisely the pre-key selection, even mid-word. A quick
        -- tap never enters this branch, so the native letter stays intact.
        change(g,g.hold.text,g.hold.caret)
        g.hold,g.menu=nil,true
        H.Layout(g)
    end
end
function UI.Tick()
    local g=s and s.words
    if not g or not IsValid(g.root) then return end
    local t=RealTime()
    if ScrW()~=g.width or ScrH()~=g.height then H.Layout(g) end
    if g.paused or g.out then return end
    if g.mine then keys(g,t) end
    local left=math.ceil(g.untilTime-CurTime())
    if left~=g.tick then
        g.tick=left
        if left>0 and left<=3 then click('buttons/button16.wav',.23,91) end
    end
    if g.error then
        local age=t-g.errTime
        g.shake=math.sin(age*48)*3*math.max(0,1-age*3.5)*g.z
        g.entry:SetPos(math.floor(g.fieldX+g.shake),math.floor(152*g.z))
        if age>1.65 then g.error=nil end
    elseif g.errTime then
        g.errTime,g.shake=nil,nil
        H.Layout(g)
    end
end
net.Receive('bz_pd_invalid',function()
    local id,seq=net.ReadUInt(32),net.ReadUInt(32)
    local g=s and s.words
    if not g or id~=s.id or seq~=g.seq or not g.mine then return end
    g.error,g.errTime=errors[net.ReadUInt(3)],RealTime()
    g.pending=nil
    click('buttons/button19.wav',.15,78)
    focus(g)
end)
local function seatName(p)
    if not IsValid(p) then return end
    local name=p.GetPlayerName and p:GetPlayerName() or ''
    if name=='' and p.Nick then name=p:Nick() end
    if name~='' then return (name:gsub('%c',' ')) end
end
net.Receive('bz_pd_words',function()
    local id,seq=net.ReadUInt(32),net.ReadUInt(32)
    if not s or s.id~=id or s.stage~=1 then return end
    local g=s.words
    if g and seq<=g.seq then return end
    local event=net.ReadUInt(3)
    local seat=net.ReadBool() and 2 or 1
    local me=s.yaw==0 and 1 or 2
    local t=CurTime()
    if not g then
        g={history={},changed=t}
        s.words=g
        layout(g)
    end
    g.seq,g.mine=seq,seat==me
    g.home=g.home or seatName(LocalPlayer())
    g.away=g.away or seatName(Player and Player(s.other))
    g.bonus=net.ReadUInt(2)==me
    g.extensions,g.skip=net.ReadUInt(2),net.ReadBool()
    g.answers,g.untilTime=net.ReadUInt(16),net.ReadFloat()
    local prefix=net.ReadString()
    g.paused,g.out=event==K.blackout,event==K.timeout
    g.error,g.pending,g.menu,g.hold=nil,nil,nil,nil
    g.voice,g.waitUp=false,input.IsKeyDown(KEY_Q)
    g.maxTime=math.max(.1,g.untilTime-t)
    if event~=K.extended then
        g.qwerty=false
        change(g,'')
        g.changed,g.prev=t,g.label
        g.prefix,g.label=prefix,A.Upper(prefix)
        local _,two=A.Head(prefix)
        g.two=two~=nil
        g.tick=nil
        g.notice=nil
    end
    if event==K.accepted or event==K.blackout then
        local word=A.Upper(net.ReadString())
        g.accepted=t
        if g.mine then g.opponent=word end
        table.insert(g.history,word)
        if #g.history>3 then table.remove(g.history,1) end
        click('buttons/button17.wav',.19,103)
    end
    if event==K.extended or event==K.skipped then
        g.notice,g.noticeTime=event==K.extended and 'ww.noticeTime' or 'ww.noticeSkip',RealTime()
        click('buttons/lightswitch2.wav',.21,85)
    end
    if event~=K.extended then
        click('schultz/394500__mobeyee__metal-click.wav',.26,g.paused and 76 or 97)
        if g.mine and not g.paused and not g.out then click('buttons/button14.wav',.14,93) end
    end
    keyboard(g)
end)
