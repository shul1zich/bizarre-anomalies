-- Run production packet readers and UI callbacks against a drawing/transport spy.
SERVER=false; CLIENT=true; BZ={}
local function no() return false end
local function noop() end
local function stub(t) return setmetatable(t or {},{__index=function() return noop end}) end
local events,receive,actions,labels={}, {},{},{}
local now=100
function CurTime() return now end
function IsValid(x) return type(x)=='table' and not rawget(x,'dead') end
function Color(...) return {...} end
function Material() return {} end
function CreateClientConVar() return {GetInt=function() return 34 end} end
function ScrW() return 1280 end
function ScrH() return 720 end
input={GetKeyName=function() return 'G' end}
function IsFirstTimePredicted() return true end
bit={band=function(a,b) return a&b end,lshift=function(a,b) return a<<b end}
local p=stub({Alive=function() return true end,EyeAngles=function() return {y=0} end})
function LocalPlayer() return p end
function p:GetWeapon() return {Clip1=function() return 3 end} end
function p:SetEyeAngles(v) self.angle=v end
hook={Add=function(k,_,f) events[k]=f end}
concommand={Add=function(k,f) actions[k]=f end}
local data={}
local function read() assert(#data>0,'packet overread'); return table.remove(data,1) end
local choice
net=stub({Receive=function(k,f) receive[k]=f end,ReadBool=read,ReadAngle=read,ReadUInt=read,
    ReadString=read,ReadFloat=read,ReadVector=read,WriteUInt=function(id,n) assert(n==3); choice=id end})
local function packet(k,...)
    data={...}
    receive['bz_schultz_'..k]()
    assert(#data==0,'unread owner state')
end
local dots,sounds=0,0
surface=stub({PlaySound=function() sounds=sounds+1 end})
render=stub({DrawSphere=function() dots=dots+1 end})
draw=stub({SimpleText=function(s) labels[s]=true end})
file={Exists=no}
local buttons={}
vgui={Create=function(kind)
    local obj=stub({Remove=function(self) self.dead=true end})
    if kind=='DButton' then buttons[#buttons+1]=obj end
    return obj
end}
dofile('lua/bizarre/sh_schultz.lua')
dofile('lua/bizarre/cl_schultz.lua')
local function hud(stage,final)
    labels={}
    packet('state',stage,'grant',0,0,0,0,0,0,final or 0,false,false,1,0,0,0)
    events.HUDPaint()
end
for stage=1,6 do
    hud(stage)
    assert(labels[7-stage] and labels['ПАТРОНЫ   3 / 6'] and labels['VENDETTA   ↑'])
    for id,n in pairs(BZ.Schultz.C.unlock) do
        assert((labels[BZ.Schultz.C.names[id]]==true)==(stage>=n))
    end
end
assert(sounds==6)
packet('turn',42); assert(p.angle==42)
events.PlayerButtonDown(p,34)
assert(#buttons==3)
buttons[2].DoClick(); assert(choice==5)
packet('brass',4,2,102,{},{}); events.PostDrawTranslucentRenderables(false,false)
assert(dots==2)
now=103; events.PostDrawTranslucentRenderables(false,false); assert(dots==2)
hud(6,109); assert(labels['DEATH CAN WAIT    6.0'])
packet('state',0,'death'); labels={}; events.HUDPaint(); assert(not next(labels))
events.PreCleanupMap()
print('SCHULTZ client mock: six stages, separate lives/ammo, private compass, menu, turn, brass expiry, final countdown and removal')
