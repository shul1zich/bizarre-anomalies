-- Build the same catalog that !bzr sends to the client. Only the unrelated
-- power implementations and the engine are doubles.
local now,rx,commands,packet,action=100,{},{},{}
local function noop() end
local function write(v) packet[#packet+1]=v end
local function read() return table.remove(action,1) end
local env=setmetatable({
    SERVER=true,CLIENT=false,BZ={},Vector=noop,ErrorNoHalt=error,
    CurTime=function() return now end,IsValid=function(e) return type(e)=='table' and not e.removed end,
    isfunction=function(e) return type(e)=='function' end,isstring=function(e) return type(e)=='string' end,
    net={Start=function(name) packet={name} end,Receive=function(k,f) rx[k]=f end,
        WriteUInt=write,WriteString=write,WriteBool=write,Send=noop,ReadUInt=read,ReadEntity=read,ReadString=read},
    concommand={Add=function(k,f) commands[k]=f end},util={AddNetworkString=noop},hook={Add=noop}
},{__index=_G})
local function run(name) assert(loadfile('lua/bizarre/'..name..'.lua','t',env))() end
run('sh_config')
run('dimension/sh_config')
run('dimension/sv_anomaly')
local B,D=env.BZ,env.BZ.Dimension
local denial
B.Notify=function(_,key) denial=key end
for _,k in ipairs({'Mandom','Debt','Rage','Evade','Axis','Revenant','Schultz','Diver','TimeStop','Inverse','Paradox'}) do
    B[k]={Apply=noop,Remove=noop,Reset=noop}
end
B.Paradox.HasMesh=function() return false end
for _,k in ipairs({'WOU','Puppet','Mirror','Erasure'}) do
    B[k]={Give=noop,Reset=noop}
    B[k..'Config']={Class='weapon_bz_'..k:lower()}
end
B.ApplyHip,B.ApplyVoice,B.RemoveHip,B.RemoveVoice=noop,noop,noop,noop
B.Doors={Start=noop,Stop=noop}
D.members={}
run('sv_admin')
local admin={IsPlayer=function() return true end,IsAdmin=function() return true end}
local target={IsPlayer=admin.IsPlayer,IsAdmin=noop,IsBot=noop,Alive=admin.IsPlayer,inventory={Weapons={}}}
function target:SetNWBool(k,v) self[k]=v end
function target:GetNWBool(k,default) return self[k] or default end
function target:GetWeapon(class) return self.inventory.Weapons[class] end
function target:Give(class)
    assert(class==D.class and not self:GetWeapon(class))
    local w={GetClass=function() return class end,GetOwner=function() return target end}
    function w:CallOnRemove(_,fn) self.callback=fn end
    function w:Remove() self.removed=true; self:callback() end
    self.inventory.Weapons[class]=w
    return w
end
local id='deadly_gamble'
local function toggle(sender,key)
    packet={}
    action={1,key or id,target}
    now=now+1
    rx.bz_admin_action(0,sender)
    return packet[2]
end
commands.bzr(target)
assert(denial=='admin.denied' and not packet[1])
assert(not toggle(target) and not target:GetWeapon(D.class))
assert(toggle(admin)=='admin.applied' and B.AnomalyActive(target,id))
local grant=target:GetWeapon(D.class)
assert(D.Owns(target,grant))
target.BZPocket=17
assert(toggle(admin,'mandom')=='admin.living')
assert(toggle(admin)=='admin.removed' and grant.removed and not B.AnomalyActive(target,id))
assert(toggle(admin)=='admin.living' and not target:GetWeapon(D.class))
target.BZPocket=nil
assert(toggle(admin)=='admin.applied')
assert(toggle(admin)=='admin.removed')
commands.bzr(admin)
assert(packet[1]=='bz_admin_open' and B.Admin.anomaly[id].title:find('19',1,true))
return packet
