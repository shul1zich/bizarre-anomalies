-- Isolate the language callbacks from per-anomaly hook/net doubles. Use the
-- shipped dictionaries, preference resolver, sender and receiver in each test.
local state={game='ru',manual='auto',callbacks={},events={},packet={},lines={},writes=0}
local env=setmetatable({},{__index=_G})
local function add(k,fn)
    state.events[k]=state.events[k] or {}
    table.insert(state.events[k],fn)
end
local function run(k,...)
    for _,f in ipairs(state.events[k] or {}) do f(...) end
end
local function change(name,key,value)
    local old=state[key]; state[key]=value
    state.callbacks[name](name,old,value)
end
function state.gameLanguage(code) change('gmod_language','game',code) end
function state.manualChoice(code) change('bz_language','manual',code) end
local function write(v) table.insert(state.packet,v) end
local function read() return table.remove(state.packet,1) end
local function output(text) state.lines[#state.lines+1]=text end
env.include=function(name) return assert(loadfile('lua/'..name,'t',env))() end
env.GetConVar=function() return {GetString=function() return state.game end} end
env.CreateClientConVar=function(name,default,save,userinfo)
    assert(name=='bz_language' and default=='auto' and save and not userinfo)
    return {GetString=function() return state.manual end,SetString=function(_,s) state.manualChoice(s) end}
end
env.hook={Add=function(k,_,fn) add(k,fn) end,Run=run}
env.cvars={AddChangeCallback=function(k,f) state.callbacks[k]=f end}
env.weapons={GetStored=function(k) return state.stored and state.stored[k] end}
env.ents={FindByClass=function() return state.live or {} end}
env.IsValid=function(p) return type(p)=='table' and not p.removed end
env.util={AddNetworkString=function() end}
env.chat={AddText=function(_,text) output(text) end}
env.print=output
env.unpack=table.unpack or unpack
env.net={Receive=function(_,f) state.rx=f end,Start=function() state.writes=state.writes+1 end,
    WriteUInt=write,WriteDouble=write,WriteBool=write,WriteString=write,
    ReadUInt=read,ReadDouble=read,ReadBool=read,ReadString=read,
    Send=function() state.rx(); assert(#state.packet==0) end}
state.include=env.include
-- Simulate font metrics where older scenarios stub only draw.SimpleText.
env.surface={
    SetFont=function(f) if surface and surface.SetFont then surface.SetFont(f) end end,
    GetTextSize=function(text)
        if state.width then return state.width(text) end
        return (utf8.len(text) or #text)*6,12
    end
}
env.Matrix=function()
    return {Translate=function(_,v) state.tx=v.x; state.ty=v.y end,Scale=function(_,v) state.scale=v.x end}
end
env.Vector=function(x,y,z) return {x=x,y=y,z=z} end
env.draw={}
for _,fn in ipairs({'SimpleText','SimpleTextOutlined'}) do
    env.draw[fn]=function(text,font,x,y,...)
        if state.pushed then x,y=state.tx+x*state.scale,state.ty+y*state.scale end
        return draw[fn](text,font,x,y,...)
    end
end
env.cam={
    PushModelMatrix=function() assert(not state.pushed); state.pushed=true end,
    PopModelMatrix=function() assert(state.pushed); state.pushed=false end
}
state.run=run
function state.load()
    env.include('bizarre/locale/cl_main.lua')
    env.include('bizarre/locale/sv_messages.lua')
end
state.load()
return state
