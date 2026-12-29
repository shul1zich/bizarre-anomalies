local I=BZ.Inverse
function I.Muted(p)
    return BZ.Suppressed and BZ.Suppressed(p) or false
end
local C=I.config
local owners={}
I.owners=owners
include('bizarre/inverse/sv_classes.lua')
include('bizarre/inverse/sv_hits.lua')
local id='BZ.Inverse'
for _,k in ipairs({'state','impact','feedback'}) do util.AddNetworkString('bz_inverse_'..k) end
local function sync(s,off)
    local p=s.p
    if not IsValid(p) or p:IsBot() then return end
    net.Start('bz_inverse_state')
    net.WriteUInt(off and 0 or s.segment,4)
    if not off then
        net.WriteInt(s.dir,3); net.WriteFloat(s.since or 0); net.WriteFloat(s.expire or 0)
        net.WriteBool(s.muted==true)
    end
    net.Send(p)
end
local canTune
function I.Update(s,t,dir)
    local muted=I.Muted(s.p)
    -- A lost SWEP or blackout can precede a delayed maintenance tick.
    -- Discard an unobserved manual completion but still settle decay.
    local interrupted=(s.since or s.limit) and (muted or not canTune(s,t))
    if interrupted then s.since=nil; s.dir=0; s.limit=nil end
    if muted or interrupted then dir=0 end
    local changed,rises=I.Advance(s,t,dir)
    -- Only a committed upward step emits TOKEN. HUD snapshots, admin
    -- overrides and predicted SWEP attacks never issue this cue.
    for i=1,rises do BZ.AudioCue(s.p,0) end
    if changed or muted~=s.muted or interrupted then
        s.muted=muted
        sync(s)
    end
end
function I.Stop(p)
    local s=owners[p]
    if s then I.Update(s,CurTime(),0) end
end
I.Suppress=I.Stop

local function equipped(s)
    return IsValid(s.w) and s.w:GetOwner()==s.p and s.p:GetActiveWeapon()==s.w
end
canTune=function(s,t)
    local p=s.p
    if not equipped(s) or not BZ.Schultz.Free(p,t) or p:IsFrozen() then return false end
    local o=p.organism
    return o.alive and not o.otrub and not o.needotrub and not o.incapacitated and o.canmove~=false
        and not (o.rarmamputated and o.larmamputated) and (o.stun or 0)<=t
        and (o.lightstun or 0)<=t and (p.HandsStun or 0)<=t and not p:GetNetVar('handcuffed',false)
end
local function input(p,cmd)
    local s=owners[p]
    if not s or (s.dir==0 and not s.limit and not equipped(s)) then return end
    local t=CurTime()
    local l,r=cmd:KeyDown(IN_ATTACK),cmd:KeyDown(IN_ATTACK2)
    local dir=0
    if l~=r and canTune(s,t) then dir=l and 1 or -1 end
    if dir~=(s.limit or s.dir) or s.since and t>=s.since+I.Duration(s.dir)
        or s.expire and t>=s.expire then I.Update(s,t,dir) end
end
local function issue(s)
    local p=s.p
    if IsValid(s.w) and s.w:GetOwner()==p then return true end
    if IsValid(s.w) then s.w:Remove() end
    local w=p:GetWeapon(C.class)
    if not IsValid(w) then
        s.giving=true
        w=p:Give(C.class,true)
        s.giving=nil
    end
    if not IsValid(w) or w:GetOwner()~=p then return false end
    s.w=w; w.DontEquipInstantly=true
    if hg.RenewInv then hg.RenewInv(p) end
    return true
end
local function maintain()
    local t=CurTime()
    for p,s in pairs(owners) do
        if not IsValid(p) or not p:Alive() then I.Remove(p)
        else
            I.Update(s,t)
            if not s.muted and not s.giving and (not IsValid(s.w) or s.w:GetOwner()~=p)
                and t>=(s.nextIssue or 0) and BZ.Schultz.Free(p,t) then
                s.nextIssue=t+.5
                issue(s)
            end
        end
    end
end
local function spawn(p) if not OverrideSpawn then I.Remove(p) end end
local hooks={
    StartCommand=input,
    Ragdoll_Create=I.Stop,HG_OnOtrub=I.Stop,
    PlayerDeath=function(p) I.Remove(p) end,PlayerSilentDeath=function(p) I.Remove(p) end,
    PlayerDisconnected=function(p) I.Remove(p) end,PlayerSpawn=spawn,
    PlayerCanPickupWeapon=function(p,w)
        if w:GetClass()==C.class and not (owners[p] and owners[p].giving) then return false end
    end,
    WeaponEquip=function(w,p)
        if w:GetClass()~=C.class then return end
        local s=owners[p]
        if not s or not (s.giving or w==s.w) then w:Remove() end
    end,
    PlayerDroppedWeapon=function(p,w)
        if w:GetClass()~=C.class then return end
        I.Stop(p)
        if IsValid(w) then w:Remove() end
    end
}
function I.Apply(p)
    if not BZ.Schultz.Live(p) then return false end
    if owners[p] then
        local s=owners[p]
        I.Update(s,CurTime()); sync(s)
        if BZ.Schultz.Free(p,CurTime()) then issue(s) end
        return true
    end
    if not next(owners) then
        if not BZ.Damage.Acquire('inverse',I.Intercept) then return false end
        BZ.Damage.Reactions('inverse',I.Reaction)
        for event,fn in pairs(hooks) do hook.Add(event,id,fn) end
        timer.Create(id,.1,0,maintain)
    end
    local s={p=p,muted=I.Muted(p)}
    owners[p]=s
    I.Set(s,1,CurTime())
    if not IsValid(p.FakeRagdoll) and not issue(s) then I.Remove(p); return false end
    BZ.SetAnomalyActive(p,'inverse',true)
    sync(s)
    return true
end
function I.Remove(p)
    local s=owners[p]
    if not s then return false end
    owners[p]=nil
    if IsValid(p) then
        BZ.SetAnomalyActive(p,'inverse',false)
        sync(s,true)
        if p:HasWeapon(C.class) then p:StripWeapon(C.class) end
        if p.inventory and p.inventory.Weapons then
            p.inventory.Weapons[C.class]=nil
            p:SetNetVar('Inventory',p.inventory)
        end
    end
    if IsValid(s.w) then s.w:Remove() end
    if not next(owners) then
        timer.Remove(id)
        for event in pairs(hooks) do hook.Remove(event,id) end
        BZ.Damage.Reactions('inverse',nil)
        BZ.Damage.Release('inverse')
    end
    return true
end
function I.Reset()
    for p in pairs(owners) do I.Remove(p) end
    return true
end
for _,event in ipairs({'PreCleanupMap','PostCleanupMap','OnReloaded','ZB_EndRound','ZB_PreRoundStart','ShutDown'}) do
    hook.Add(event,id,function() I.Reset() end)
end

local function command(name,run)
    concommand.Add('bz_inverse_'..name,function(admin,_,args)
        if IsValid(admin) and not admin:IsAdmin() then return end
        run(admin,args)
    end)
end
local function owner(admin,args)
    local uid=tonumber(args[1])
    local p=uid and Player(uid) or admin
    local s=owners[p]
    if not s then BZ.Console(admin,'inverse.noOwner'); return end
    I.Update(s,CurTime())
    return s
end
local function status(admin,s)
    if not s then return end
    BZ.Console(admin,'inverse.status',s.p:UserID(),s.segment,{key=C.names[s.segment]},s.dir,
        s.expire and math.max(0,s.expire-CurTime()) or 0,IsValid(s.w) and 1 or 0,s.muted and 1 or 0)
end
command('status',function(admin,args) status(admin,owner(admin,args)) end)
command('set',function(admin,args)
    local n=tonumber(args[2])
    if not tonumber(args[1]) or not n or not C.names[n] then BZ.Console(admin,'inverse.usage'); return end
    local s=owner(admin,args)
    if s then I.Set(s,n,CurTime()); sync(s); status(admin,s) end
end)
command('debug',function(admin,args)
    I.debug=args[1]=='1'
    BZ.Console(admin,'inverse.debug',I.debug and 1 or 0)
end)
command('classify',function(admin,args)
    local p=tonumber(args[1]) and Player(tonumber(args[1])) or admin
    if not IsValid(p) then BZ.Console(admin,'inverse.usage'); return end
    local n,c,ammo=I.Weapon(BZ.Schultz.Held(p))
    BZ.Console(admin,'inverse.class',c,ammo,n,{key=C.names[n] or 'inverse.other'})
end)
