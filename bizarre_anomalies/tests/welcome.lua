-- Simulate Z-City startup without modifying any server or launching Source.
BZ={Dimension={}}
local s=dofile('tests/fixtures/locale.lua')
local function noop() end
local function no() return false end
local time,sw,sh=0,1280,720
local jobs,handlers,commands,cookies={},{},{},{}
local live,pause,cursor,focus,console,typing,focused,view,clipboard
local me={nw={},org={},alive=true,mode=0,move=2}
function me:Alive() return self.alive end
function me:IsFrozen() return self.frozen end
function me:InVehicle() return self.vehicle end
function me:GetObserverMode() return self.mode end
function me:GetMoveType() return self.move end
function me:GetNWEntity(k) return self.nw[k] end
function me:GetNWBool(k) return self.nw[k] end
function LocalPlayer() return live end
function GetViewEntity() return view end
function IsValid(p) return type(p)=='table' and not p.removed end
function ScrW() return sw end
function ScrH() return sh end
function CurTime() return time end
RealTime=CurTime
function RealFrameTime() return 1/60 end
function SetClipboardText(v) clipboard=v end
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
function GetConVar(key)
    assert(key=='bz_language')
    return {GetString=function() return s.manual end}
end
function math.Clamp(x,min,max) return math.min(max,math.max(min,x)) end
function math.Approach(x,to,by) return x>to and math.max(to,x-by) or math.min(to,x+by) end
unpack=unpack or table.unpack
TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER,TEXT_ALIGN_RIGHT=0,1,2
KEY_ESCAPE=70;MOVETYPE_WALK=2;OBS_MODE_NONE=0
hook={
    GetTable=function() return handlers end,
    Add=function(ev,id,f)
        assert(ev~='Think')
        handlers[ev]=handlers[ev] or {}
        handlers[ev][id]=f
    end,
    Remove=function(ev,id) if handlers[ev] then handlers[ev][id]=nil end end
}
local function event(ev,...)
    for _,fn in pairs(handlers[ev] or {}) do fn(...) end
end
s.events.BZRLanguageChanged={function() event('BZRLanguageChanged') end}
timer={
    Remove=function(id) jobs[id]=nil end,
    Create=function(id,interval,_,fn)
        assert(not jobs[id] and interval==.5)
        jobs[id]=fn
    end
}
cookie={
    GetString=function(k) return cookies[k] end,
    Set=function(k,v) cookies[k]=v end,
    Delete=function(k) cookies[k]=nil end
}
concommand={Add=function(k,fn) commands[k]=fn end}
net={Receive=noop,Start=function() error('network traffic') end}
system={HasFocus=function() return focused~=false end}
chat={IsChatOpen=function() return typing end}
gui={IsGameUIVisible=function() return pause end,IsConsoleVisible=function() return console end,HideGameUI=noop}
local font,fonts,paint='',{},false
surface={SetFont=function(k) font=k end,CreateFont=function(k,v) assert(not paint);fonts[k]=v end,
    SetDrawColor=noop,DrawRect=noop,DrawPoly=noop}
local function measure(str)
    local height=fonts[font] and fonts[font].size or 14
    return math.ceil(utf8.len(str)*height*.52),height
end
surface.GetTextSize=measure;s.width=measure
draw={NoTexture=noop,RoundedBox=noop,SimpleText=noop}
local panels,roots={},{}
local methods={RequestFocus=noop,Stop=noop}
for _,k in ipairs({'Text','Alpha','Tooltip'}) do
    methods['Set'..k]=function(self,v) self[k]=v end
end
function methods:SetPos(x,y) self.x,self.y=x,y end
function methods:SetSize(w,h) self.w,self.h=w,h end
function methods:GetWide() return self.w end
function methods:IsVisible() return not self.removed end
function methods:MakePopup() self.popup=true end
function methods:IsHovered() return self.hover end
function methods:IsDown() return self.down end
function methods:Remove()
    if self.removed then return end
    for _,v in ipairs(self.kids) do v:Remove() end
    self.removed=true
    if self.OnRemove then self:OnRemove() end
end
function methods:AlphaTo(n,duration,_,fn)
    assert(duration>0)
    self.Alpha=n
    if fn then fn() end
end
vgui={
    GetWorldPanel=noop,CursorVisible=function() return cursor end,GetKeyboardFocus=function() return focus end,
    Create=function(kind,parent)
        local panel=setmetatable({kind=kind,kids={},x=0,y=0},{__index=methods})
        if parent then parent.kids[#parent.kids+1]=panel else roots[#roots+1]=panel end
        panels[#panels+1]=panel
        return panel
    end
}
dofile('lua/bizarre/cl_guide.lua')
dofile('lua/bizarre/cl_admin.lua')
local function loadClient() dofile('lua/bizarre/cl_welcome.lua') end
local function advance(count)
    for i=1,count do time=time+.5; for _,fn in pairs(jobs) do fn() end end
end
local function current()
    local found
    for _,w in ipairs(roots) do
        if not w.removed then
            assert(not found and w.popup and w.Alpha==255)
            found=w
        end
    end
    return found
end
local function quiet()
    assert(not current() and not next(jobs))
    for k,h in pairs(handlers) do assert(not h['BZ.Welcome'],k) end
    for _,panel in ipairs(panels) do assert(panel.removed) end
end
local function paintTree(node)
    paint=true
    if node.Paint then node:Paint(node.w,node.h) end
    for _,kid in ipairs(node.kids) do
        if not kid.removed then
            assert(kid.x>=0 and kid.x+kid.w<=node.w+1 and kid.y>=0 and kid.y+kid.h<=node.h+1,'panel overflow')
            paintTree(kid)
        end
    end
    paint=false
end
local function ack() current().sheet.kids[3]:DoClick() end
local function notYet()
    assert(not current() and not cookies.bz_welcome_seen)
end
hg={override={}};zb={fade=7}
loadClient();advance(20);notYet()
assert(not next(jobs) and #panels==0 and not next(fonts))
event('InitPostEntity')
advance(10);notYet()
live=me;view=me;advance(12);notYet()
me.organism={alive=true,otrub=false,consciousness=1}
advance(10);notYet()
zb.fade=0
advance(5);notYet()
-- A short death and respawn both between timer samples invalidate the entire delay.
me.alive=false;event('Player_Death',me)
advance(14);notYet()
me.alive=true;event('Player Spawn',me)
fakeTimer=time+4;advance(7);notYet();fakeTimer=nil
local function block(enter,leave)
    advance(4);notYet();enter();advance(9);notYet();leave()
end
block(function() me.nw.FakeRagdoll={} end,function() me.nw.FakeRagdoll=nil end)
block(function() me.FakeRagdollOld={} end,function() me.FakeRagdollOld=nil end)
block(function() hg.override[me]=true end,function() hg.override[me]=nil end)
block(function() me.organism.otrub=true end,function() me.organism.otrub=false end)
block(function() me.new_organism={alive=true,otrub=true} end,function() me.new_organism=nil end)
block(function() me.organism.consciousness=.2 end,function() me.organism.consciousness=1 end)
block(function() me.move=0 end,function() me.move=MOVETYPE_WALK end)
block(function() me.mode=1 end,function() me.mode=0 end)
block(function() me.frozen=true end,function() me.frozen=false end)
block(function() view={} end,function() view=me end)
block(function() BZ.Dimension.view=true end,function() BZ.Dimension.view=nil end)
block(function() cursor=true end,function() cursor=false end)
block(function() focused=false end,function() focused=true end)
block(function() console=true end,function() console=false end)
block(function() pause=true end,function() pause=false end)
block(function() focus={IsVisible=function() return true end} end,function() focus=nil end)
block(function() typing=true end,function() typing=false end)
block(function() hg.chat={GetActive=function() return true end} end,function() hg.chat=nil end)
block(function() handlers.RenderScreenspaceEffects={ZB_ScreenFade=noop} end,function() handlers.RenderScreenspaceEffects=nil end)
advance(6);notYet()
advance(1)
local first=assert(current())
first.sheet.kids[1].kids[1]:DoClick()
assert(BZ.Language()=='en' and first==current() and not cookies.bz_welcome_seen)
me.alive=false;event('Player_Death',me);notYet()
-- Reload with the saved language from the interrupted welcome.
loadClient();event('InitPostEntity');advance(8);notYet()
me.alive=true;event('Player Spawn',me);advance(6);notYet();advance(1)
local second=assert(current())
assert(first~=second)
second.sheet.kids[2]:DoClick();assert(clipboard=='!bzr' and not cookies.bz_welcome_seen)
for _,size in ipairs({{1280,720},{1366,768},{1920,1080},{2560,1440},{3840,2160}}) do
    sw,sh=table.unpack(size)
    event('OnScreenSizeChanged')
    local initialY=second.sheet.y
    for i,lang in ipairs({'en','ru'}) do
        second.sheet.kids[1].kids[i]:DoClick()
        assert(BZ.Language()==lang and current()==second and second.sheet.y==initialY)
        local labels={}
        draw.SimpleText=function(str,f,x,y,_,align)
            local length=utf8.len(str)*fonts[f].size*.52
            if str~='/' and str~='EN' and str~='RU' then
                local half=align==TEXT_ALIGN_CENTER and length/2 or 0
                assert(x>=half and y>0 and y<second.sheet.h and x+half<=second.sheet.w)
            end
            labels[str]=true
        end
        paintTree(second)
        assert(labels['!bzr'] and labels[BZ.L('welcome.ok')] and labels[BZ.L('welcome.copied')])
    end
end
-- Do not persist a dismissal if the player died in the last half-second.
me.alive=false;ack();notYet()
me.alive=true;advance(7);assert(current())
ack();quiet();assert(cookies.bz_welcome_seen=='1' and not cookies.bz_welcome_pending)
s.manualChoice('auto')
loadClient();event('InitPostEntity');advance(30);quiet()
console=true;me.alive=false
commands.bz_help();local manual=assert(current())
commands.bz_help();assert(current()==manual and manual.manual)
manual:OnKeyCodePressed(KEY_ESCAPE);quiet()
cookies={bz_axis_key_v2='1'}
loadClient();event('InitPostEntity');advance(10);quiet()
assert(not cookies.bz_welcome_seen)
commands.bz_help();assert(current());event('OnPauseMenuShow');quiet()
cookies={};s.manualChoice('en')
loadClient();event('InitPostEntity');assert(not next(jobs));quiet()
commands.bz_help();assert(current());ack();quiet()
print('Welcome: interrupted load, death and respawn, 19 blockers, persistence, manual help, 10 layouts and cleanup OK (simulated)')
