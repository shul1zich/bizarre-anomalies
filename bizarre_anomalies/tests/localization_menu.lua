-- Simulate opening a catalog and changing languages without re-opening it.
BZ={EventActive=function() return false end,AnomalyActive=function() return false end}
local s=dofile('tests/fixtures/locale.lua')
local panels,handlers,registered={},{},{}
local function noop() end
local function yes() return true end
local p={Nick=function() return 'Delta' end,IsBot=yes,Alive=function() return false end}
function LocalPlayer() return p end
player={GetAll=function() return {p} end}
function IsValid(x) return type(x)=='table' and not x.removed end
function GetGlobalString(_,d) return d end
TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER=0,1
local sw,sh=800,600
function ScrW() return sw end
function ScrH() return sh end
function Color(...) return {...} end
unpack=unpack or table.unpack
surface={CreateFont=noop,PlaySound=noop,SetFont=noop,GetTextSize=function(v) return #v*7 end}
chat={AddText=noop}
local listeners={}
hook={Remove=function(key,id)
    if type(id)=='string' then registered[key..id]=nil else listeners[id]=nil end
end,Add=function(key,id,fn)
    if type(id)=='string' then registered[key..id]=fn else listeners[id]=fn end
    s.events[key]=s.events[key] or {}
    table.insert(s.events[key],function(...)
        if type(id)=='string' then if registered[key..id]==fn then fn(...) end elseif IsValid(id) and listeners[id]==fn then fn(id,...) end
    end)
end}
local methods={}
for name in ('Dock DockMargin DockPadding SetPos SetTall Center MakePopup SetVisible SetTextColor SetWrap SetDark SetMultiSelect InvalidateLayout'):gmatch('%S+') do methods[name]=noop end
for name in ('Name Text Title PlaceholderText Wide Tooltip'):gmatch('%S+') do
    methods['Set'..name]=function(self,value) self[name]=value end
end
vgui={Create=function(kind,parent)
    local obj=setmetatable({kind=kind,children={},value='',lines={}}, {__index=methods})
    panels[#panels+1]=obj
    if parent then table.insert(parent.children,obj) end
    return obj
end}
function methods:GetChildren() return self.children end
function methods:GetText() return self.Text end
function methods:SetSize(w,h) self.Wide,self.Tall=w,h end
function methods:SetPos(x,y) self.x,self.y=x,y end
function methods:SetTall(h) self.Tall=h end
function methods:GetTall() return self.Tall end
function methods:Remove()
    if self.removed then return end
    self.removed=true
    for _,child in ipairs(self.children) do child:Remove() end
    if self.OnRemove then self:OnRemove() end
end
methods.SetZPos=noop
methods.RequestFocus=noop
methods.ScrollToChild=noop
methods.IsHovered=yes
function methods:GetWide() return self.Wide end
function methods:Add(kind) return vgui.Create(kind,self) end
function methods:GetValue() return self.value end
function methods:AddSheet() return {Tab=self:Add('DTab')} end
function methods:AddColumn() return self:Add('column') end
function methods:AddLine(txt)
    local line=self:Add('line'); self.lines[#self.lines+1]=line
    line:SetColumnText(1,txt); return line
end
function methods:SetColumnText(i,v) self[i]=v end
function methods:GetLine(i) return self.lines[i] end
function methods:GetLines() return self.lines end
function methods:GetSelectedLine() return self.selected end
function methods:SelectItem(line) self.selected=#self.lines end
function methods:Clear() self.lines={} end
function Derma_Query(text,title,yesText,_,noText)
    local box=vgui.Create('modal')
    box:Add('DLabel'):SetText(text); box:Add('DButton'):SetText(yesText); box:Add('DButton'):SetText(noText)
    return box
end
local queue
local function read() return table.remove(queue,1) end
net={Receive=function(key,f) handlers[key]=f end,ReadBool=read,ReadUInt=read,ReadString=read,
     Start=function() error('language switch attempted an outgoing request') end}
local function receive(key,...)
    queue={...}; handlers[key](); assert(#queue==0)
end
local function find(kind,attr,val)
    for _,obj in ipairs(panels) do
        if obj.kind==kind and (not attr or obj[attr]==val) then return obj end
    end
    error(kind..' not found: '..tostring(val))
end
dofile('lua/bizarre/cl_guide.lua')
dofile('lua/bizarre/cl_admin.lua')
local catalog=dofile('tests/fixtures/guide_server.lua')
receive(unpack(catalog))
receive('bz_admin_reply','doors.started',true,4,10)
local frame=find('DFrame')
local list=find('DListView')
local field=find('DTextEntry')
field.value='WONDER'
local function check(lang)
    assert(BZ.Language()==lang and frame.Title==BZ.L('menu.title'))
    assert(field.PlaceholderText==BZ.L('menu.search') and field.value=='WONDER')
    assert(list:GetLine(list:GetSelectedLine())[1]=='Delta'..BZ.L('menu.bot')..BZ.L('menu.dead'))
    find('column','Name',BZ.L('menu.player'))
    find('DTab','Text',BZ.L('menu.events'))
    find('DButton','Tooltip',BZ.L('guide.all'))
    for _,key in ipairs({'deadly_gamble','inverse','diver_down','off_axis','parallel_paradox','schultz_ii','schultz','weapon_bz_wou'}) do
        local row=find('DButton','BZGuideID',key)
        assert(#row.children==0 and row.DoRightClick)
        row.IsHovered=yes
        local count,experimental=0,0
        draw={RoundedBox=noop,SimpleText=function(text,_,x,y)
            if text=='EXPERIMENTAL' then
                experimental=experimental+1
                assert(x>100 and x+84<=420 and y==10)
            elseif text=='BETA' then
                count=count+1
                assert(x>100 and x+28<=420 and y==10)
            end
        end}
        row:Paint(420,52)
        assert(experimental==0)
        assert(count==((key=='schultz_ii' or key=='deadly_gamble') and 1 or 0))
    end
    find('DPanel','caption',BZ.L('doors.started',4,10))
    find('DLabel','Text',BZ.L('admin.scale'))
    find('DLabel','Text',BZ.L('admin.doors'))
    find('DLabel','Text',BZ.L('ct.desc'))
    find('DLabel','Text',BZ.L('menu.confirm'))
end
find('DButton','Text',BZ.L('menu.reset')).DoClick()
local total=#panels
local en=find('DButton','Tooltip',BZ.L('menu.en'))
local ru=find('DButton','Tooltip',BZ.L('menu.ru'))
check('ru'); en.DoClick(); check('en'); ru.DoClick(); check('ru')
en.DoClick(); ru.DoRightClick(); check('ru')
assert(#panels==total and s.manual=='auto' and s.writes==0)
BZ.Notify(p,'admin.denied') -- bots do not receive messages
assert(#panels==total)
BZ.Notify({IsBot=function() return false end},'admin.denied')
find('DLabel','Text',BZ.L('menu.personal'))
assert(#panels==total+6)
print('Admin and personal language panels, in-place switch, selections, event options, modal and tooltips OK')

-- Use the actual right-click handler. The packet stub raises on ANY send.
local personal=panels[total+1]
local browse=personal.children[2]
assert(personal.kind=='DFrame' and browse.kind=='DButton')
local questions={}
for _,obj in ipairs(panels) do
    if obj.BZGuideID then questions[#questions+1]=obj end
end
assert(#questions==21 and #BZ.Guide.cards==21)
local titles={}
local ids={'hip','voice','weapon_bz_mirror','door_paradox','mandom','debt','weapon_bz_puppet','rage','evade',
    'weapon_bz_erasure','weapon_bz_wou','schultz','schultz_ii','time_stop','parallel_paradox','off_axis','diver_down','inverse','deadly_gamble','hitman','cheap_trick'}
for n,c in ipairs(BZ.Guide.cards) do
    assert(c.id==ids[n] and c.number==string.format('%02d',n))
    titles[c.name]=c
end
KEY_J,KEY_ESCAPE=20,70
gui={HideGameUI=noop}
input={LookupBinding=function(k)
    return ({['+attack']='mouse1',['+attack2']='mouse2',['+menu']='b',['+use']='f',['+jump']='space'})[k] or 'u'
end,GetKeyName=function(k) return k==20 and 'j' or 'p' end}
function GetConVar(k)
    return {GetInt=function() return k=='bz_ts_key' and 0 or k=='bz_debt_key' and 0 or 41 end}
end
BZ.Axis={Key=function() return 'L' end}
local function pixels(str) return utf8.len(str)*8,17 end
surface.CreateFont=noop
surface.GetTextSize=pixels;s.width=pixels
surface.SetDrawColor=noop;surface.DrawRect=noop;surface.DrawLine=noop
math.Approach=function(_,target) return target end
function RealFrameTime() return .016 end
local function lastPanel()
    for i=#panels,1,-1 do if panels[i].kind=='EditablePanel' and IsValid(panels[i]) then return panels[i] end end
end
local seen={}
draw={RoundedBox=noop,SimpleText=function(str)
    assert(not str:find('^guide%.'),str)
    seen[str]=true
end}
local function paint(modal)
    seen={}
    local sheet=modal.children[#modal.children]
    assert(sheet.x>0 and sheet.y>0 and sheet.x+sheet.Wide<=sw and sheet.y+sheet.Tall<=sh)
    modal:Paint(sw,sh);sheet:Paint(sheet.Wide,sheet.Tall)
    local scroll=sheet.children[2]
    assert(scroll.Wide>0 and scroll.Tall>0 and scroll.y+scroll.Tall<=sheet.Tall)
    for _,row in ipairs(scroll.children) do
        assert(row.Tall>0)
        row:Paint(scroll.Wide-16,row.Tall)
        if row.DoClick and row~=scroll.children[#scroll.children] then
            local old=row.Tall
            row:DoClick();assert(row.expanded and row.Tall>old)
            row:Paint(scroll.Wide-16,row.Tall)
            row:DoClick();assert(not row.expanded and row.Tall==old)
        end
        for _,entry in ipairs(row.children) do
            assert(entry.x+entry.Wide<=scroll.Wide-16)
            entry:Paint(entry.Wide,entry.Tall)
        end
    end
    return sheet,scroll
end
local tabs={}
for _,obj in ipairs(panels) do if obj.kind=='DTab' then tabs[#tabs+1]=obj end end
assert(#tabs==2 and tabs[1].Text==BZ.L('menu.anomalies') and tabs[2].Text==BZ.L('menu.events'))
for i,q in ipairs(questions) do
    assert(q.BZGuideID==ids[i==20 and 21 or i==21 and 4 or i>=4 and i+1 or i],q.BZGuideID)
end
local openings=0
for _,lang in ipairs({'ru','en'}) do
    s.manualChoice(lang)
    for _,resolution in ipairs({{480,320},{640,480},{800,600},{1366,768},{2560,1440}}) do
        sw,sh=table.unpack(resolution)
        local unique={}
        for i,q in ipairs(questions) do
            q:DoRightClick()
            local modal=assert(lastPanel())
            local sheet,scroll=paint(modal)
            assert(seen[BZ.L('guide.controls')])
            for name,card in pairs(titles) do
                if seen[name] then
                    assert(not unique[name]);unique[name]=true
                    if card.id=='mandom' then assert(seen.P) end
                    if card.id=='time_stop' then assert(seen.J) end
                    if card.id=='debt' then assert(seen[BZ.L('guide.none')]) end
                    if card.id=='off_axis' then assert(seen.L) end
                    if card.id=='deadly_gamble' then assert(seen.B and seen[BZ.L('guide.m1')]) end
                end
            end
            if i%4==0 then
                modal:OnKeyCodePressed(KEY_ESCAPE)
            elseif i%4==1 then
                sheet.children[1]:DoClick()
            elseif i%4==2 then
                sheet.LocalCursorPos=function() return 20,20 end
                modal:OnMousePressed();assert(IsValid(modal))
                sheet.LocalCursorPos=function() return -1,20 end
                modal:OnMousePressed()
            else
                assert(registered['OnPauseMenuShowBZ.Guide.Modal']()==false)
            end
            assert(not IsValid(modal))
            for key in pairs(registered) do assert(not key:find('BZ.Guide.Modal',1,true)) end
            openings=openings+1
        end
        for name in pairs(titles) do assert(unique[name],name) end
    end
end
browse:Paint(24,22);browse:DoClick()
local modal=assert(lastPanel())
local _,scroll=paint(modal)
for name in pairs(titles) do assert(seen[name],name) end
scroll.children[1].children[1]:DoClick()
_,scroll=paint(modal)
assert(seen['THICC ASS'])
s.manualChoice('ru');sw,sh=400,350;s.run('OnScreenSizeChanged')
_,scroll=paint(modal)
assert(seen['THICC ASS'] and seen[BZ.L('guide.controls')])
scroll.children[#scroll.children]:DoClick()
paint(modal)
assert(seen[BZ.L('guide.all')])
personal:Remove()
assert(not lastPanel() and field.value=='WONDER' and list:GetLine(list:GetSelectedLine()).BZTarget==p)
print('Anomaly guide',openings,'card opens, mock font widths, 5 sizes, live resize, hotkeys, details, close paths and public index OK')

-- Simulate selection and server flags separately from clicks.
local q=find('DButton','BZGuideID','weapon_bz_wou')
local second={Alive=yes}
local active=true
BZ.AnomalyActive=function(who,id) return who==p and active and id=='weapon_bz_wou' end
local bg
draw.RoundedBox=function(_,_,_,_,h,color) if h==52 then bg=color end end
q:Paint(418,52);assert(bg[3]>bg[2] and bg[3]>100)
local first=list:GetSelectedLine()
list:AddLine('Second').BZTarget=second;list.selected=2
q:Paint(418,52);assert(bg[3]<100)
local now,request=0,{}
function RealTime() now=now+1;return now end
net.Start=function(k) assert(k=='bz_admin_action');request={} end
local function put(x) request[#request+1]=x end
net.WriteString=put;net.WriteEntity=put;net.WriteUInt=put;net.SendToServer=noop
for i=1,19 do
    local btn=questions[i]
    if btn.BZGuideID~='parallel_paradox' then
        btn:DoClick()
        assert(request[1]==(btn.BZGuideID:match('^weapon_bz_') and 0 or 1))
        assert(request[2]==btn.BZGuideID and request[3]==second)
    end
end
list.selected=first
active=false;q:Paint(418,52);assert(bg[3]<100)
for _,term in ipairs({'weapon_bz_wou','WONDER','wOu'}) do
    local n=#panels;field.value=term;field:OnChange()
    assert(#panels==n+1 and panels[#panels].BZGuideID=='weapon_bz_wou')
end
assert(next(listeners))
frame:Remove()
assert(not next(listeners),'a language callback retained the closed BZR panel')
print('BZR merged ordering, class/title search, mouse actions, four weapon lifecycles, reset and listener cleanup OK')
