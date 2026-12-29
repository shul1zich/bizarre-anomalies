-- Simulate opening a catalog and changing languages without re-opening it.
BZ={EventActive=function() return false end,AnomalyActive=function() return false end}
local s=dofile('tests/fixtures/locale.lua')
local panels,handlers={},{}
local function noop() end
local function yes() return true end
local p={Nick=function() return 'Delta' end,IsBot=yes,Alive=function() return false end}
function LocalPlayer() return p end
player={GetAll=function() return {p} end}
function IsValid(x) return type(x)=='table' and not x.removed end
function GetGlobalString(_,d) return d end
function ScrW() return 800 end
function ScrH() return 600 end
function Color(...) return {...} end
unpack=unpack or table.unpack
surface={PlaySound=noop,SetFont=noop,GetTextSize=function(v) return #v*7 end}
chat={AddText=noop}
hook={Add=function(key,id,fn)
    s.events[key]=s.events[key] or {}
    table.insert(s.events[key],function(...)
        if type(id)=='string' then fn(...) elseif IsValid(id) then fn(id,...) end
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
function methods:SetSize(w) self.Wide=w end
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
dofile('lua/bizarre/cl_admin.lua')
receive('bz_admin_open',1,'weapon_bz_wou','11 — WONDER OF U',6,'inverse','18 — INVERSE','diver_down','17 — DIVER DOWN','off_axis','16 — OFF AXIS','parallel_paradox','15 — PARALLEL PARADOX',false,'schultz_ii','13 — SCHULTZ II · THE REVENANT','schultz','SCHULTZ',
    1,'door_paradox','Door Paradox','admin.doors',2,'mode','admin.scale',2,'rare','admin.rare','all','admin.all',
    'revenge','admin.breaking',2,'off','admin.unbreakable','on','admin.breakable')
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
    find('DButton','Tooltip',BZ.L('weapon.wou'))
    for _,key in ipairs({'help.inverse','help.diver_down','help.off_axis','help.parallel_paradox','help.schultz_ii','help.schultz','weapon.wou'}) do
        local row=find('DButton','Tooltip',BZ.L(key))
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
        assert(count==(key=='help.schultz_ii' and 1 or 0))
    end
    find('DLabel','Text',BZ.L('doors.started',4,10))
    find('DLabel','Text',BZ.L('admin.scale'))
    find('DLabel','Text',BZ.L('admin.doors'))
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
assert(#panels==total+5)
print('Admin and personal language panels, in-place switch, selections, event options, modal and tooltips OK')
