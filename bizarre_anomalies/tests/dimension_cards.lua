-- Simulate only the UI contracts. No Source renderer or live mouse.
CLIENT=true; BZ={}
local D,C
local now,w,h=100,1920,1080
local function noop() end
local function no() return false end
function CurTime() return now end
RealTime=CurTime
function RealFrameTime() return .1 end
function ScrW() return w end
function ScrH() return h end
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
function IsValid(p) return p and not p.dead end
math.Clamp=function(v,a,b) return math.min(b,math.max(v,a)) end
math.Approach=function(v,n,d) return v+math.Clamp(n-v,-d,d) end
bit={band=function(a,b) return a&b end,bxor=function(a,b) return a~b end}
IN_FORWARD,IN_BACK,IN_MOVERIGHT,IN_MOVELEFT,MOUSE_LEFT,KEY_ESCAPE=1,2,4,8,1,63
local hooked,rx,out={},{},{}
hook={Add=function(key,id,f) hooked[key]=f end,Remove=function(key) hooked[key]=nil end}
local inbox,msg
local function pop() return table.remove(inbox,1) end
net={Receive=function(key,f) rx[key]=f end,ReadBool=pop,ReadUInt=pop,ReadFloat=pop,
    Start=function(key) msg={key} end,WriteUInt=function(n) msg[#msg+1]=n end,
    SendToServer=function() out[#out+1]=msg end}
local function recv(k,...) inbox={...};rx['bz_pd_'..k]() end
local panels,fonts,sprites={}, {},0
local P={}
P.__index=P
function P:Remove() self.dead=true;for _,p in ipairs(self.kids) do p:Remove() end end
function P:IsHovered() return self.hover end
function P:SetPos(x,y) self.x,self.y=x,y end
function P:SetSize(x,y) self.w,self.h=x,y end
function P:SetAlpha(a) self.a=a end
function P:SetKeyboardInputEnabled(on) self.kb=on end
function P:SetMouseInputEnabled(on) self.mouse=on end
function P:MakePopup() self.mouse,self.kb=true,true end
function P:SetCursor(s) self.cursor=s end
vgui={CursorVisible=no,Create=function(k,parent)
    local obj=setmetatable({x=0,y=0,a=255,kids={}},P)
    local list=parent and parent.kids or panels
    list[#list+1]=obj
    return obj
end}
local labels,font={}
surface={SetMaterial=noop,SetDrawColor=noop,DrawRect=noop,DrawOutlinedRect=noop,DrawTexturedRect=noop,
    SetAlphaMultiplier=noop,DrawTexturedRectRotated=noop,SetFont=function(k) font=k end,
    GetTextSize=function(str)
        local _,count=str:gsub('[^\128-\191]','')
        return fonts[font].size*.55*count,fonts[font].size
    end,CreateFont=function(k,d) assert(d.extended);fonts[k]=d end,
    DrawTexturedRectUV=function(x,y,sz,_,u,v,l,b)
        assert(sz>=16 and u>=0 and v>=0 and l<=1 and b<=1)
        sprites=sprites+1
    end}
draw={NoTexture=noop,SimpleText=function(s,f,x,y)
    assert(fonts[f] and x>=0 and y>=0 and not s:find('^pd%.'))
    labels[s]=true
end}
local function frame(p,X,Y)
    if not IsValid(p) then return end
    if p.Think then p:Think() end
    if not IsValid(p) then return end
    local x,y=(X or 0)+p.x,(Y or 0)+p.y
    assert(x>=0 and x+p.w<=w+1 and y>=0 and y+p.h<=h+1)
    if p.Paint then p:Paint(p.w,p.h) end
    for _,q in ipairs(p.kids) do frame(q,x,y) end
end
local weapon={}
local lp={Alive=function() return true end,GetActiveWeapon=function() return weapon end,InVehicle=no}
function LocalPlayer() return lp end
local saved
cookie={Set=function(k,v) saved=v end,GetString=function(k,v) return saved or v end}
local mats=0
function Material(k) mats=mats+1;return k end
function include(name) return dofile('lua/'..name) end
include('bizarre/dimension/sh_config.lua')
include('bizarre/dimension/sh_gamble.lua')
include('bizarre/dimension/cl_cards.lua')
D=BZ.Dimension;C=D.Cards
assert(not next(hooked) and not next(panels) and not next(fonts) and mats==0)
-- Soft focus is scoped to the equipped SWEP. No ignore-Z halo.
local target={Alive=function() return true end,IsDormant=no,GetNoDraw=no,GetNetVar=no,UserID=function() return 47 end}
local count,aim=0,target
function D.Target() return aim end
function BZ.Body(p) return p end
halo={Add=function(set,c,x,y,n,add,ignore)
    assert(#set==1 and set[1]==target and not ignore)
    count=count+1
end}
C.Track(weapon);hooked.PreDrawHalos()
assert(count==1)
SWEP={}
function weapon:GetOwner() return lp end
include('weapons/weapon_bz_dimension/shared.lua')
local predicted=true
function IsFirstTimePredicted() return predicted end
SWEP.PrimaryAttack(weapon)
predicted=false
SWEP.PrimaryAttack(weapon)
assert(#out==1 and out[1][1]=='bz_pd_challenge' and out[1][2]==47)
local calls,solo=0,false
function weapon:CallOnClient(name)
    assert(name=='SecondaryAttack')
    calls=calls+1
end
game={SinglePlayer=function() return solo end}
SERVER,CLIENT=true,false
SWEP.SecondaryAttack(weapon)
solo=true
SWEP.SecondaryAttack(weapon)
assert(calls==1)
SERVER,CLIENT=false,true
predicted=true
aim=nil;now=now+.2;hooked.PreDrawHalos();hooked.PreDrawHalos()
C.Untrack(weapon);assert(not next(hooked))
for _,lang in ipairs({'en','ru'}) do
    local words=include('bizarre/locale/'..lang..'.lua')
    BZ.L=function(key) return assert(words[key],key) end
    for _,res in ipairs({{800,600},{1024,768},{1280,720},{1920,1080},{3440,1440}}) do
        w,h=res[1],res[2]
        SWEP.SecondaryAttack(weapon)
        predicted=false
        SWEP.SecondaryAttack(weapon)
        predicted=true
        local g=panels[#panels]
        now=now+.23;frame(g)
        assert(#g.kids==2 and not g.kids[2].OnMousePressed)
        g.kids[1]:OnMousePressed(1)
        now=now+.25;frame(g);assert(g.dead and saved=='roulette')
        local r={stage=1,yaw=lang=='en' and 180 or 0,id=80}
        C.Enter(r);assert(not next(hooked))
        recv('bid',79,false,now+10)
        assert(panels[#panels]==g)
        recv('bid',80,false,now+10)
        local b=panels[#panels]
        now=now+.4;frame(b)
        assert(b.mouse and not b.kb and #b.kids==5 and b.y>h*.7 and r.choice==1)
        for i=2,5 do
            local card=b.kids[i]
            card.hover=true
            card:OnMousePressed(1)
            assert(out[#out][1]=='bz_pd_bid' and out[#out][2]==80 and out[#out][3]==i)
            frame(b);card.hover=false
        end
        local n=#out
        now=r.deadline
        b.kids[3]:OnMousePressed(1);frame(b)
        assert(n==#out and not b.mouse)
        recv('bid',80,true,now+D.revealSeconds,5,3)
        local reveal=panels[#panels]
        now=now+.5;frame(b);frame(reveal)
        assert(b.dead and not reveal.mouse and r.first==1)
        assert(labels['DEATH SENTENCE'] and labels['BLOOD PRICE'])
        now=r.revealEnd;frame(reveal);assert(reveal.dead)
        C.Close()
        -- A second admission cancelled during the choice must release the cursor.
        C.Enter({stage=1,yaw=0,id=81})
        recv('bid',81,false,now+10)
        C.Close()
        assert(panels[#panels].dead)
        recv('penalty',2,now+60)
        recv('penalty',1,now+30)
        local mv={f=12,s=-64,buttons=1+4+16}
        function mv:KeyDown(k) return bit.band(self.buttons,k)~=0 end
        function mv:GetButtons() return self.buttons end
        function mv:SetButtons(v) self.buttons=v end
        function mv:GetForwardSpeed() return self.f end
        function mv:GetSideSpeed() return self.s end
        function mv:SetForwardSpeed(n) self.f=n end
        function mv:SetSideSpeed(n) self.s=n end
        hooked.SetupMove(lp,mv)
        assert(mv.f==-12 and mv.s==64 and mv.buttons==2+8+16)
        now=now+3;hooked.HUDPaint()
        now=now+28;hooked.HUDPaint();assert(hooked.SetupMove)
        now=now+30;hooked.HUDPaint();assert(not next(hooked))
        recv('penalty',2,now+60);recv('penalty',0,0)
        C.Cleanup();assert(not next(hooked))
    end
end
assert(sprites>100 and mats==2)
print('DEADLY GAMBIT: local choice, focus, five stakes, deadline, reveal, overlapping penalties, prediction, RU/EN x 5 simulated screens OK')
