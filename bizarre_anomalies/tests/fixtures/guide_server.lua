-- Build the same catalog that !bzr sends to the client. Only the unrelated
-- power implementations and the engine are doubles.
local now,rx,commands,packet,action=100,{},{},{}
local hooks,jobs={},{}
local function fire(event,...)
    for _,fn in pairs(hooks[event] or {}) do fn(...) end
end
local function flush()
    local work=jobs; jobs={}
    for _,fn in ipairs(work) do fn() end
    assert(#jobs==0,debug.traceback('inventory polling'))
end
local function noop() end
local function write(v) packet[#packet+1]=v end
local function read() return table.remove(action,1) end
local env=setmetatable({
    SERVER=true,CLIENT=false,BZ={},Vector=noop,ErrorNoHalt=error,
    CurTime=function() return now end,IsValid=function(e) return type(e)=='table' and not e.removed end,
    isfunction=function(e) return type(e)=='function' end,isstring=function(e) return type(e)=='string' end,
    net={Start=function(name) packet={name} end,Receive=function(k,f) rx[k]=f end,
        WriteUInt=write,WriteString=write,WriteBool=write,Send=noop,ReadUInt=read,ReadBool=read,ReadEntity=read,ReadString=read},
    concommand={Add=function(k,f) commands[k]=f end},util={AddNetworkString=noop},hook={Add=function(ev,name,f) hooks[ev]=hooks[ev] or {}; hooks[ev][name]=f end,
        Remove=function(ev,name) hooks[ev][name]=nil end},
    timer={Simple=function(delay,fn) assert(delay==0); jobs[#jobs+1]=fn end},
    weapons={GetStored=function(id) return {ClassName=id} end}
},{__index=_G})
function env.include(path) return assert(loadfile('lua/'..path,'t',env))() end
local function run(name) assert(loadfile('lua/bizarre/'..name..'.lua','t',env))() end
run('sh_config')
run('dimension/sh_config')
run('dimension/sv_anomaly')
local B,D=env.BZ,env.BZ.Dimension
local denial
B.Notify=function(_,key) denial=key end
for _,k in ipairs({'Mandom','Debt','Rage','Evade','Axis','Revenant','Schultz','Diver','TimeStop','Inverse','Paradox','Hitman'}) do
    B[k]={Apply=noop,Remove=noop,Reset=noop}
end
B.Paradox.HasMesh=function() return false end
for _,k in ipairs({'WOU','Puppet','Mirror','Erasure'}) do
    B[k]={Give=function(p) return p:Give(B[k..'Config'].Class)~=nil end,Reset=noop}
    B[k..'Config']={Class='weapon_bz_'..k:lower()}
end
B.ApplyHip,B.ApplyVoice,B.RemoveHip,B.RemoveVoice=noop,noop,noop,noop
B.Doors={Start=noop,Stop=noop}
D.members={}
run('sv_trick')
run('sv_admin')
local admin={IsPlayer=function() return true end,IsAdmin=function() return true end}
local target={IsPlayer=admin.IsPlayer,IsAdmin=noop,IsBot=noop,inventory={Weapons={}},held={}}
function target:Alive() return not self.dead end
function target:SetNWBool(k,v) self[k]=v end
function target:GetNWBool(k,default) return self[k] or default end
function target:SetNetVar(k,v) assert(k=='Inventory' and v==self.inventory) end
function target:GetNWEntity() return nil end
function target:GetWeapon(class) return self.held[class] end
function target:Give(class)
    assert(not self:GetWeapon(class))
    local w={GetClass=function() return class end,SetNetVar=noop}
    function w:GetOwner() return self.owner end
    function w:GetParent() return self.parent end
    function w:IsMarkedForDeletion() return self.removed end
    function w:CallOnRemove(_,fn,ply) self.callback=function() fn(self,ply) end end
    function w:Remove()
        self.removed=true
        if self.owner then self.owner.held[class]=nil end
        if self.callback then self.callback() end
    end
    fire('WeaponEquip',w,self)
    w.owner=self;self.inventory.Weapons[class]=w;self.held[class]=w
    return w
end
local other=setmetatable({held={},inventory={Weapons={}}},{__index=function(_,k) if type(target[k])=="function" then return target[k] end end})
env.player={GetAll=function() return {target,other} end}
local id='deadly_gamble'
local function toggle(sender,key,kind)
    packet={}
    action={kind or 1,key or id,target}
    now=now+1
    rx.bz_admin_action(0,sender)
    return packet[2],packet[3]
end
env.player.GetHumans=function() return {} end
for _,case in ipairs({{false,0,'ct.empty'},{false,1,'admin.options'},{true,0,'ct.inactive'}}) do
    action={2,'cheap_trick',target,case[1],case[2]}
    now=now+1
    rx.bz_admin_action(0,admin)
    assert(packet[2]==case[3] and packet[3]==false)
end
packet={}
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
flush()
local function present(k) return B.AnomalyActive(target,k) end
for _,k in ipairs({'weapon_bz_mirror','weapon_bz_puppet','weapon_bz_erasure','weapon_bz_wou'}) do
    assert(not toggle(target,k,0) and not present(k))
    assert(toggle(admin,k,0)=='admin.given' and present(k))
    local w=target:GetWeapon(k)
    flush()
    assert(toggle(admin,k,0)=='admin.removed' and w.removed and not present(k))
    assert(not target.inventory.Weapons[k]); flush()
    -- Equip happens before owner assignment, drop and pickup can share a tick.
    w=target:Give(k);flush();assert(present(k))
    target.held[k]=nil;w.owner=nil
    fire('PlayerDroppedWeapon',target,w);flush()
    assert(not present(k))
    target.held[k]=w;fire('WeaponEquip',w,target);w.owner=target;flush()
    assert(present(k))
    -- Live fake can hold the SWEP. Never use an unrelated or corpse bag.
    local rag={inventory={Weapons={[k]=w}},SetNetVar=target.SetNetVar}
    target.FakeRagdoll=rag;target.held[k]=nil;w.owner=nil;w.parent=rag
    fire('Fake',target,rag);fire('PlayerDroppedWeapon',target,w);flush()
    assert(present(k))
    env.OverrideSpawn=true;fire('PlayerSpawn',target);env.OverrideSpawn=nil
    target.FakeRagdoll=nil;target.FakeRagdollOld=rag;fire('Fake Up',target);flush()
    assert(present(k))
    target.FakeRagdollOld=nil;target.held[k]=w;w.owner=target;w.parent=nil
    fire('Player Getup',target);flush();assert(present(k))
    target.FakeRagdoll=rag;target.held[k]=nil;w.owner=nil;w.parent=rag
    fire('Fake',target);flush()
    assert(toggle(admin,k,0)=='admin.removed' and not rag.inventory.Weapons[k])
    target.FakeRagdoll=nil;flush()
    w=target:Give(k);flush();w:Remove();flush();assert(not present(k))
    w=target:Give(k);flush()
    target.dead=true;fire('PlayerDeath',target);assert(not present(k))
    target.held[k]=nil;w.parent=rag;w.owner=nil
    fire('ItemsTransfered',target,rag);flush()
    target.dead=false;fire('PlayerSpawn',target);flush()
    assert(not present(k) and not w.removed)
    -- Changing hands must not let one owner's removal strip a different SWEP.
    local nextWeapon=target:Give(k);flush()
    target.held[k]=nil;other.held[k]=nextWeapon;nextWeapon.owner=other
    fire('WeaponEquip',nextWeapon,other);flush()
    assert(not present(k) and B.AnomalyActive(other,k))
    assert(toggle(admin,k,0)=='admin.given' and not nextWeapon.removed)
    flush()
end
-- Max stake revokes the losing player's weapons without granting absent
-- ones, running a global reset, or touching the other owner's inventory.
local order={}
for _,k in ipairs({'schultz_ii','mandom','parallel_paradox','schultz','off_axis'}) do
    B.SetAnomalyActive(target,k,true)
    B.Admin.anomaly[k].remove=function(p)
        assert(p==target)
        order[#order+1]=k
        B.SetAnomalyActive(p,k,false)
    end
end
B.RemovePlayerAnomalies(target);flush()
assert(order[1]=='mandom' and order[2]=='schultz_ii' and #order==5 and not next(target.held))
for k in pairs(B.Admin.weapon) do assert(not present(k) and B.AnomalyActive(other,k)) end
B.RemovePlayerAnomalies(target);flush()
assert(#order==5 and not next(target.held))
D.Cleanup=noop
assert(B.ResetAllAnomalies());flush()
assert(not next(target.held) and not next(other.held))
for k in pairs(B.Admin.weapon) do assert(not present(k) and not B.AnomalyActive(other,k)) end
assert(toggle(admin,'weapon_unregistered',0)=='admin.badWeapon')
commands.bzr(admin)
assert(packet[1]=='bz_admin_open' and B.Admin.anomaly[id].title:find('19',1,true))
return packet
