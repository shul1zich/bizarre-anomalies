local frame,status
local guide=BZ.Guide
local function click() surface.PlaySound("buttons/lightswitch2.wav") end
local function soft() surface.PlaySound("buttons/blip1.wav") end
local betaFill,betaText=Color(86,68,122),Color(239,227,255)
local palette={active=Color(44,91,67),neutral=Color(47,50,56),hover=Color(63,68,76),text=Color(235,237,240),muted=Color(170,177,185),green=Color(146,228,175)}
-- No external icons or emoji font required. The flag remains legible at 1x.
local function flag(us,x,y)
    surface.SetDrawColor(245,245,242)
    surface.DrawRect(x,y,18,12)
    if us then
        surface.SetDrawColor(189,51,65)
        for i=0,5 do surface.DrawRect(x,y+i*2,18,1) end
        surface.SetDrawColor(45,65,123); surface.DrawRect(x,y,8,7)
        surface.SetDrawColor(245,245,242)
        for i=1,5,2 do for j=1,7,2 do surface.DrawRect(x+j,y+i,1,1) end end
    else
        surface.SetDrawColor(43,81,170); surface.DrawRect(x,y+4,18,4)
        surface.SetDrawColor(202,48,54); surface.DrawRect(x,y+8,18,4)
    end
end
local function picker(parent)
    local group=vgui.Create('DPanel',parent)
    group:SetPos(parent:GetWide()-216,2); group:SetSize(112,20)
    group.Paint=function(_,w,h)
        draw.SimpleText('/','DermaDefaultBold',w/2,h/2,palette.muted,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end
    for i,code in ipairs({'en','ru'}) do
        local b=vgui.Create('DButton',group)
        b:SetText(''); b:SetSize(51,20); b:SetPos((i-1)*61,0)
        BZ.BindText(b,'SetTooltip','menu.'..code)
        b.Paint=function(self,w,h)
            local on=BZ.Language()==code
            draw.RoundedBox(4,0,0,w,h,on and palette.active or self:IsHovered() and palette.hover or palette.neutral)
            flag(code=='en',5,4)
            draw.SimpleText(code:upper(),'DermaDefaultBold',36,10,on and palette.green or palette.text,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        end
        b.DoClick=function() BZ.SetLanguage(code) end
        b.DoRightClick=function() BZ.SetLanguage('auto') end
    end
end
-- The personal view has the same local guide but no admin catalog.
local personal
hook.Add('BZRLanguagePanel','BZ.Language',function()
    if IsValid(personal) then personal:MakePopup(); return end
    personal=vgui.Create('DFrame')
    personal:SetSize(math.min(392,ScrW()-32),132); personal:Center(); personal:SetTitle('BZR'); personal:MakePopup()
    picker(personal)
    personal.OnRemove=guide.Close
    local browse=guide.Browse(personal,personal); browse:Dock(BOTTOM); browse:DockMargin(4,4,4,4)
    local hint=vgui.Create('DLabel',personal)
    hint:Dock(FILL); hint:SetWrap(true)
    BZ.BindText(hint,'SetText','menu.personal')
end)
local function playerLabel(p)
    return p:Nick()..(p:IsBot() and BZ.L('menu.bot') or '')..(p:Alive() and '' or BZ.L('menu.dead'))
end
local function open(catalog)
    if IsValid(frame) then frame:Remove() end
    frame=vgui.Create('DFrame'); frame:SetSize(math.min(860,ScrW()-40),math.min(580,ScrH()-40)); frame:Center(); BZ.BindText(frame,'SetTitle','menu.title'); frame:MakePopup(); picker(frame); soft(); frame.OnClose=function() surface.PlaySound('buttons/button19.wav') end
    frame.OnRemove=guide.Close
    local left=vgui.Create('DPanel',frame); left:Dock(LEFT); left:SetWide(230); left:DockMargin(0,0,8,0)
    local label=vgui.Create('DLabel',left); label:Dock(TOP); BZ.BindText(label,'SetText','menu.target'); label:SetDark(true); label:DockMargin(8,6,0,6)
    local players=vgui.Create('DListView',left); players:Dock(FILL); players:SetMultiSelect(false); BZ.BindText(players:AddColumn(''),'SetName','menu.player')
    local function selected()
        local line=players:GetLine(players:GetSelectedLine() or 0); return line and line.BZTarget
    end
    players.OnRowSelected=function() soft() end
    hook.Add('BZRLanguageChanged',players,function(self)
        for _,line in ipairs(self:GetLines()) do
            if IsValid(line.BZTarget) then line:SetColumnText(1,playerLabel(line.BZTarget)) end
        end
    end)
    local function refresh()
        local old=selected() or LocalPlayer(); players:Clear()
        for _,p in ipairs(player.GetAll()) do local line=players:AddLine(playerLabel(p)); line.BZTarget=p; if p==old then players:SelectItem(line) end end
    end
    local refreshBtn=vgui.Create('DButton',left); refreshBtn:Dock(BOTTOM); BZ.BindText(refreshBtn,'SetText','menu.refresh'); refreshBtn.DoClick=function() click(); refresh() end; refresh()
    local function send(kind,id,stop,options)
        local p=selected()
        if kind<2 and (not IsValid(p) or (not p:Alive() and not (kind==1 and (id=='mandom' or id=='schultz_ii') and BZ.AnomalyActive(p,id)))) then BZ.BindText(status,'SetText','menu.living'); surface.PlaySound('buttons/button10.wav'); return end
        if (frame.BZNextAction or 0)>RealTime() then return end; frame.BZNextAction=RealTime()+0.4; click()
        net.Start('bz_admin_action'); net.WriteUInt(kind,2); net.WriteString(id); net.WriteEntity(IsValid(p) and p or NULL)
        if kind==2 then
            net.WriteBool(stop==true)
            if not stop then net.WriteUInt(#options,8); for _,v in ipairs(options) do net.WriteString(v) end end
        end
        net.SendToServer()
    end
    local reset=vgui.Create('DButton',left); reset:Dock(BOTTOM); BZ.BindText(reset,'SetText','menu.reset')
    reset.DoClick=function()
        click()
        local query=Derma_Query(BZ.L('menu.confirm'),'BZR',BZ.L('menu.yes'),function()
            if IsValid(frame) then send(3,'') end
        end,BZ.L('menu.no'))
        -- Console and gmod_language changes can also occur during a modal.
        local function bind(panel)
            if not IsValid(panel) then return end
            if panel.GetText and panel.SetText then
                for _,key in ipairs({'menu.confirm','menu.yes','menu.no'}) do
                    if panel:GetText()==BZ.L(key) then BZ.BindText(panel,'SetText',key); break end
                end
            end
            for _,child in ipairs(panel:GetChildren()) do bind(child) end
        end
        bind(query)
    end
    status=vgui.Create('DLabel',frame); status:Dock(BOTTOM); status:SetTall(28); BZ.BindText(status,'SetText','menu.select'); status:SetTextColor(palette.text)
    local tabs=vgui.Create('DPropertySheet',frame); tabs:Dock(FILL)
    local function tab(title,kind,entries,icon)
        local panel=vgui.Create('DPanel',tabs); panel:DockPadding(7,7,7,7)
        local search=vgui.Create('DTextEntry',panel); search:Dock(TOP); BZ.BindText(search,'SetPlaceholderText','menu.search'); search:DockMargin(0,0,0,6)
        if kind==1 then
            local bar=vgui.Create('DPanel',panel); bar:Dock(TOP); bar:DockMargin(0,0,0,6)
            bar.Paint=function() end
            local narrow=frame:GetWide()<730
            bar:SetTall(narrow and 70 or 36)
            local browse=guide.Browse(bar,frame); browse:Dock(narrow and TOP or RIGHT)
            local hint=vgui.Create('DLabel',bar); hint:Dock(FILL); hint:DockMargin(0,0,6,0)
            hint:SetWrap(true); hint:SetDark(true); BZ.BindText(hint,'SetText','menu.toggle')
        end
        if kind==2 then
            local hint=vgui.Create('DLabel',panel); hint:Dock(TOP); hint:SetTall(32); hint:SetWrap(true); hint:SetDark(true); BZ.BindText(hint,'SetText','menu.global')
        end
        local scroll=vgui.Create('DScrollPanel',panel); scroll:Dock(FILL)
        -- Generic event cards. Schema comes from the server, no event-specific UI.
        local expanded,values={},{}
        local function eventCard(item)
            local id,name,desc,options=item[1],item[2],item[3],item[4]
            local card=scroll:Add('DPanel'); card:Dock(TOP); card:DockMargin(0,0,0,8)
            card.Paint=function(self,w,h) draw.RoundedBox(7,0,0,w,h,Color(35,38,44)) end
            local head=vgui.Create('DButton',card); head:Dock(TOP); head:SetTall(58); head:SetText('')
            guide.Attach(head,id,frame,true)
            head.Paint=function(self,w,h)
                local on=BZ.EventActive(id)
                draw.RoundedBox(7,0,0,w,h,on and palette.active or self:IsHovered() and palette.hover or palette.neutral)
                draw.RoundedBox(2,0,7,4,h-14,on and palette.green or Color(143,125,190))
                BZ.DrawLabel(w-92,name,'DermaDefaultBold',14,10,palette.text)
                draw.SimpleText(on and BZ.L('menu.active') or BZ.L('menu.inactive'),'DermaDefault',14,32,on and palette.green or palette.muted)
                draw.SimpleText(expanded[id] and '−' or '+','DermaLarge',w-19,h/2,palette.text,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
            end
            local content=vgui.Create('DPanel',card); content:Dock(TOP); content:DockPadding(10,6,10,8); content.Paint=function() end
            local info=vgui.Create('DLabel',content); info:Dock(TOP); info:SetTall(38); info:SetWrap(true); BZ.BindText(info,'SetText',desc); info:SetTextColor(palette.muted)
            values[id]=values[id] or {}; local v=values[id]
            local function button(parent,title,fn,tint)
                local b=vgui.Create('DButton',parent); b:SetText(''); b.Paint=function(self,w,h)
                    local c=isfunction(tint) and tint() or tint or palette.neutral
                    if self:IsHovered() then c=Color(math.min(c.r+17,255),math.min(c.g+17,255),math.min(c.b+17,255)) end
                    draw.RoundedBox(5,0,0,w,h,c); draw.SimpleText(isfunction(title) and title() or title,'DermaDefaultBold',w/2,h/2,palette.text,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
                end; b.DoClick=fn; return b
            end
            for i,o in ipairs(options) do
                local idx=i; local opt=o
                local label=vgui.Create('DLabel',content); label:Dock(TOP); label:SetTall(23); BZ.BindText(label,'SetText',opt.title); label:SetTextColor(palette.text)
                local live=GetGlobalString('BZ.EventOption.'..id..'.'..opt.id,'')
                if not v[idx] then v[idx]=opt.choices[1][1]; if BZ.EventActive(id) then for _,c in ipairs(opt.choices) do if c[1]==live then v[idx]=live end end end end
                if #opt.choices<=2 then
                    local choices=vgui.Create('DPanel',content); choices:Dock(TOP); choices:SetTall(30); choices:DockMargin(0,0,0,5); choices.Paint=function() end
                    local buttons={}
                    for _,c in ipairs(opt.choices) do
                        local choice=c
                        local b=vgui.Create('DButton',choices); b:SetText(''); buttons[#buttons+1]=b
                        b.Paint=function(self,w,h)
                            local chosen=v[idx]==choice[1]
                            draw.RoundedBox(5,0,0,w,h,chosen and Color(85,71,120) or self:IsHovered() and palette.hover or palette.neutral)
                            if chosen then draw.RoundedBox(2,5,h-3,w-10,2,Color(188,158,242)) end
                            BZ.DrawLabel(w-8,BZ.L(choice[2]),'DermaDefaultBold',w/2,h/2,palette.text,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
                        end
                        b.DoClick=function() if v[idx]~=choice[1] then v[idx]=choice[1]; soft() end end
                    end
                    choices.PerformLayout=function(self,w,h)
                        local bw=(w-(#buttons-1)*5)/#buttons
                        for i,b in ipairs(buttons) do b:SetPos((i-1)*(bw+5),0); b:SetSize(bw,h) end
                    end
                else
                    local combo=vgui.Create('DComboBox',content); combo:Dock(TOP); combo:SetTall(30); combo:DockMargin(0,0,0,5); combo:SetSortItems(false)
                    local function optionsChanged()
                        combo:CloseMenu()
                        combo:Clear()
                        for _,c in ipairs(opt.choices) do combo:AddChoice(BZ.L(c[2]),c[1],v[idx]==c[1]) end
                    end
                    optionsChanged()
                    hook.Add('BZRLanguageChanged',combo,optionsChanged)
                    combo.OnSelect=function(_,_,_,data) v[idx]=data; soft() end
                end
            end
            local actions=vgui.Create('DPanel',content); actions:Dock(TOP); actions:SetTall(36); actions:DockMargin(0,5,0,0); actions.Paint=function() end
            local stop=button(actions,function() return BZ.L('menu.stop') end,function() if BZ.EventActive(id) then send(2,id,true) else soft() end end,function() return BZ.EventActive(id) and Color(94,57,65) or palette.neutral end); stop:Dock(RIGHT); stop:SetWide(112); stop:DockMargin(6,0,0,0)
            local start=button(actions,function() return BZ.EventActive(id) and BZ.L('menu.restart') or BZ.L('menu.start') end,function() send(2,id,false,v) end,Color(55,99,76)); start:Dock(FILL)
            local live=vgui.Create('DLabel',content); live:Dock(TOP); live:SetTall(24); live:SetTextColor(palette.green)
            live.Paint=function(self,w,h)
                if not BZ.EventActive(id) then return end
                local labels={}; for _,o in ipairs(options) do local current=GetGlobalString('BZ.EventOption.'..id..'.'..o.id,''); for _,c in ipairs(o.choices) do if c[1]==current then labels[#labels+1]=BZ.L(c[2]) end end end
                BZ.DrawLabel(w,table.concat(labels,'  /  '),'DermaDefault',0,h/2,palette.green,TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
            end
            live:SetText('')
            local h=38+#options*58+41+24+14
            content:SetTall(h)
            local function layout() content:SetVisible(expanded[id]==true); card:SetTall(58+(expanded[id] and h or 0)); scroll:InvalidateLayout(true) end
            head.DoClick=function() expanded[id]=not expanded[id]; click(); layout() end
            layout()
        end
        local function fill()
            scroll:Clear(); local q=string.lower(search:GetValue())
            if #entries==0 then
                local empty=scroll:Add('DLabel'); empty:Dock(TOP); empty:SetTall(35); empty:SetDark(true)
                BZ.BindText(empty,'SetText',kind==0 and 'menu.noWeapons' or 'menu.none')
            end
            for _,item in ipairs(entries) do
                local id,name=item[1],item[2]
                if q=='' or string.find(string.lower(id),q,1,true) or string.find(string.lower(name),q,1,true) then
                    if kind==2 then eventCard(item) else
                    local row=scroll:Add('DButton'); row:Dock(TOP); row:DockMargin(0,0,0,5); row:SetTall(52); row:SetText('')
                    local help=kind==1 and ('help.'..id) or ('weapon.'..id:sub(11))
                    if BZ.L(help)~=help then BZ.BindText(row,'SetTooltip',help) end
                    guide.Attach(row,id,frame)
                    local badge=kind==1 and (id=='schultz_ii' or id=='deadly_gamble') and 'BETA'
                    local titleWidth,badgeWidth
                    if badge then
                        surface.SetFont('DermaDefaultBold')
                        titleWidth=surface.GetTextSize(name)
                        badgeWidth=surface.GetTextSize(badge)+12
                    end
                    row.Paint=function(self,w,h)
                        local target=selected(); local on=kind==1 and BZ.AnomalyActive(target,id)
                        draw.RoundedBox(5,0,0,w,h,on and palette.active or self:IsHovered() and palette.hover or palette.neutral)
                        if on then draw.RoundedBox(2,0,4,4,h-8,palette.green) end
                        if badge then
                            local limit=math.max(1,w-68-badgeWidth)
                            BZ.DrawLabel(limit,name,'DermaDefaultBold',12,10,palette.text)
                            local x=20+math.min(titleWidth,limit)
                            draw.RoundedBox(4,x,8,badgeWidth,18,betaFill)
                            draw.SimpleText(badge,'DermaDefaultBold',x+6,10,betaText)
                        else
                            BZ.DrawLabel(w-60,name,'DermaDefaultBold',12,10,palette.text)
                        end
                        local sub=kind==1 and (not IsValid(target) and BZ.L('menu.choose') or on and BZ.L('menu.remove') or BZ.L('menu.give')) or id
                        if item.missing and not on then sub=BZ.L('menu.missing') end
                        BZ.DrawLabel(w-60,sub,'DermaDefault',12,30,on and palette.green or palette.muted)
                    end
                    row.DoClick=function()
                        if item.missing and not BZ.AnomalyActive(selected(),id) then
                            BZ.BindText(status,'SetText','menu.mesh')
                            return
                        end
                        send(kind,id)
                    end
                    end
                end
            end
        end
        search.OnChange=fill; fill(); local sheet=tabs:AddSheet(BZ.L(title),panel,icon)
        BZ.BindText(sheet.Tab,'SetText',title)
        hook.Add('BZRLanguageChanged',sheet.Tab,function(self)
            self:InvalidateLayout(true); tabs:InvalidateLayout(true)
        end)
    end
    tab('menu.weapons',0,catalog[1],'icon16/gun.png'); tab('menu.anomalies',1,catalog[2],'icon16/lightning.png'); tab('menu.events',2,catalog[3],'icon16/world.png')
    tabs.OnActiveTabChanged=function() soft() end
end
net.Receive('bz_admin_open',function()
    local catalog={{},{},{}}
    for k=1,3 do
        local n=net.ReadUInt(8)
        for i=1,n do
            local item={net.ReadString(),net.ReadString()}; catalog[k][i]=item
            if k==2 and item[1]=='parallel_paradox' then item.missing=not net.ReadBool() end
            if k==3 then
                item[3]=net.ReadString(); item[4]={}
                local count=net.ReadUInt(8)
                for j=1,count do
                    local o={id=net.ReadString(),title=net.ReadString(),choices={}}; item[4][j]=o
                    local nc=net.ReadUInt(8); for c=1,nc do o.choices[c]={net.ReadString(),net.ReadString()} end
                end
            end
        end
    end
    open(catalog)
end)
net.Receive('bz_admin_reply',function()
    local key=net.ReadString()
    local success=net.ReadBool()
    local args={}
    if key=='doors.started' then args={net.ReadUInt(16),net.ReadUInt(16)} end
    if IsValid(frame) and IsValid(status) then
        BZ.BindText(status,'SetText',key,unpack(args))
        surface.PlaySound(success and 'buttons/button14.wav' or 'buttons/button10.wav')
    end
    chat.AddText(Color(90,200,230),'[BZR] ',color_white,BZ.L(key,unpack(args)))
end)
