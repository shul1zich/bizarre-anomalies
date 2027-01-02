local H,S=BZ.Hitman,BZ.Schultz
H.owners={}
H.hooks={}
local owners,hooks=H.owners,H.hooks
local serial=0
for _,k in ipairs({'presence','state','vision'}) do util.AddNetworkString('bz_hitman_'..k) end
for _,snd in pairs(H.sounds) do resource.AddFile('sound/'..snd) end
for _,file in ipairs({'skin','lid','lashes','iris','sclera','vessels'}) do
    resource.AddFile('materials/bizarre_anomalies/hitman/'..file..'.png')
end
function H.Active(p)
    local s=owners[p]
    if s and not s.muted and not BZ.Suppressed(p) then return s end
end
include('bizarre/hitman/sv_sight.lua')
include('bizarre/hitman/sv_body.lua')
include('bizarre/hitman/sv_disguise.lua')
include('bizarre/hitman/sv_inventory.lua')

-- Public packets contain only the flags needed for third-person rendering,
-- movement sounds and animation. Inventory, bearings and meters are private.
local function presence(s,recipient,off)
    local mode=off and 0 or s.muted and 1 or s.vanish and 2 or s.mask and 5 or s.x==0 and 3 or 4
    if not recipient and mode==s.mode then return end
    net.Start('bz_hitman_presence')
    net.WriteUInt(s.index,13)
    net.WriteUInt(s.uid,16)
    net.WriteUInt(mode,3)
    if recipient then net.Send(recipient) else s.mode=mode; net.Broadcast() end
end
local function sync(s,force)
    presence(s)
    if s.p:IsBot() then return end
    -- The closed eye never needs a stream of hidden exposure samples.
    if s.mask and not force then return end
    local x=math.floor(s.x*2+.5)
    local ends=s.vanish or s.ready
    if not force and s.lastX==x and s.lastCount==s.count and s.lastDir==s.dir and s.lastStock==s.stock
        and s.lastDue==s.due and s.lastEnds==ends and s.lastMuted==s.muted then return end
    s.lastX,s.lastCount,s.lastDir,s.lastStock=x,s.count,s.dir,s.stock
    s.lastDue,s.lastEnds,s.lastMuted=s.due,ends,s.muted
    net.Start('bz_hitman_state')
    net.WriteBool(s.muted)
    net.WriteUInt(x,8)
    net.WriteUInt(math.min(63,s.count),6)
    net.WriteUInt(s.dir,3)
    net.WriteUInt(math.min(255,s.stock),8)
    net.WriteFloat(s.due)
    net.WriteBool(s.vanish~=nil)
    net.WriteFloat(ends)
    net.WriteBool(s.mask~=nil)
    if s.mask then net.WriteString(s.mask.look.name) end
    net.Send(s.p)
end
H.Sync=sync
net.Receive('bz_hitman_vision',function(_,p)
    if not H.sensors or not IsValid(p) then return end
    local prev=H.sensors[p]
    local t=CurTime()
    if prev and t-prev.t<.055 then return end
    H.sensors[p]={t=t,sight=net.ReadUInt(5)/31,aspect=math.Clamp(net.ReadUInt(9)/100,1,3.56),expires=t+1.25}
    H.views[p]=nil
end)

local function forget(s)
    s.contacts,s.count,s.dir,s.details={},0,0,nil
end
local function soundAt(s,cue)
    if IsValid(s.p) then
        local body=BZ.Body(s.p)
        -- Single spatial emitter on the server. No predicted owner copy.
        if IsValid(body) then sound.Play(H.sounds[cue],body:WorldSpaceCenter(),82,100,1) end
    end
end
function H.EndVanish(s,finishing)
    if not s.vanish then return end
    s.vanish=nil
    s.ready=CurTime()+H.cooldown
    s.next=CurTime()
    local p=s.p
    if IsValid(p) then
        if p:GetNetVar('disappearance')==true and not BZ.Erasure.IsActive(p) then
            p:SetNetVar('disappearance',s.previous)
        end
        soundAt(s,'leave')
    end
    s.previous=nil
    if not finishing then sync(s,true) end
end
function H.Toggle(p,w)
    local s=H.Active(p)
    if not s or w and (s.w~=w or p:GetActiveWeapon()~=w) then return false end
    local t=CurTime()
    if s.vanish or s.mask then return false end
    if t<s.ready or not S.Free(p,t) or p:IsFrozen() or p:GetNWBool('BZ.Puppet.Busy') or
        p.organism.otrub or p.organism.needotrub or p.organism.canmove==false
        or p:GetNetVar('handcuffed',false) or BZ.Erasure.IsActive(p) then return false end
    s.vanish=t+H.duration
    s.previous=p:GetNetVar('disappearance')
    p:SetNetVar('disappearance',true)
    forget(s)
    s.next=t
    soundAt(s,'enter')
    sync(s,true)
    return true
end
hooks.PlayerSwitchFlashlight=function(p)
    local s=owners[p]
    if s and s.vanish then H.EndVanish(s) end
end
hooks.PlayerCanLegAttack=function(p)
    local s=H.Active(p)
    if s then H.Reveal(s); H.BeginKick(s) end
end
hooks.Fake=function(p)
    local s=owners[p]
    if s then H.CancelKick(s); s.swing=nil end
end
hooks.HG_PlayerFootstep=function(p,pos,_,snd,volume)
    local s=H.Active(p)
    if not s or s.mask then return end
    if not s.vanish then if s.x==0 then return true end; return end
    if H.Slow(p) then return true end
    -- HG skips crouches and +walk entirely. Restore a real material step
    -- on its own step event, including while braking from a sprint.
    if p:Crouching() or p:IsWalking() then
        local path='zcitysnd/'..snd
        if p.PlayerClassName=='Gordon' or not SoundDuration or SoundDuration(path)<=0 then path=snd end
        EmitSound(path,pos,p:EntIndex(),CHAN_AUTO,math.Clamp(volume or .6,.45,1),75)
        return true
    end
end
hooks.OnPlayerHitGround=function(p,water,_,speed)
    local s=H.Active(p)
    if s and not s.mask and not water and s.x==0 and speed<340 then s.landed=CurTime()+.14 end
end
hooks.EntityEmitSound=function(data)
    local p=BZ.PlayerOfBody(data.Entity)
    local s=H.Active(p)
    local kick=H.contact
    if not s and not kick then return end
    local name=(data.SoundName or ''):lower()
    if kick then
        if p==kick.p and (name:find('weapons/melee/blunt_light',1,true) or name:find('player/shove_',1,true)) then
            local queue=kick.kickSounds or {}
            queue[#queue+1]={name=data.SoundName,level=data.SoundLevel or 75,pitch=data.Pitch or 100,
                volume=data.Volume or 1,channel=data.Channel or CHAN_AUTO}
            kick.kickSounds=queue
            return false
        end
        if p==kick.kicking and name:find('physics/body/body_medium_impact',1,true) then return false end
    end
    if not s or s.mask then return end
    if s.kickBind and name:find('player/clothes_generic',1,true) then return false end
    local quiet=s.vanish and H.Slow(p) or not s.vanish and s.x==0
    return H.MuteSound(data,s.vanish,quiet,(s.landed or 0)>CurTime())
end
local function suspended(s,on)
    if s.muted==on then return end
    s.muted=on
    s.held,s.reject=nil,nil
    H.CancelKick(s)
    s.last,s.next=CurTime(),CurTime()
    forget(s)
    if on then
        H.Reveal(s,true)
        H.Unwrap(s)
        H.EndVanish(s,true)
    else
        s.checkArmor,s.checkGun,s.stockDirty=true,true,true
    end
    sync(s,true)
end
function H.Suppress(p)
    if owners[p] then suspended(owners[p],true) end
end
local function step(s,t)
    local p=s.p
    if not IsValid(p) or not p:Alive() then H.Remove(p); return end
    suspended(s,not not BZ.Suppressed(p))
    if s.muted or not p.organism or t<s.next then return end
    if s.vanish and t>=s.vanish then H.EndVanish(s) end
    H.Inventory(s,t)
    local rate,pending=0,false
    if not s.vanish and not S.Hidden(p) then
        if not H.list or t>=H.listUntil then
            H.list=player.GetHumans()
            H.listUntil=t+.18
        end
        rate,pending=H.Scan(s,t,H.list)
    elseif next(s.contacts) then forget(s) end
    local dt=H.Advance(s,t,rate)
    if not s.mask then H.Stress(s,t,dt) end
    if owners[p]~=s then return end
    if not s.mask and s.x>=60 and not s.vanish and not p.organism.otrub and (s.breathAt or 0)<=t then
        p:EmitSound('snds_jack_hmcd_breathing/'..(ThatPlyIsFemale and ThatPlyIsFemale(p) and 'f' or 'm')..math.random(4)..'.wav',55,98,.45)
        s.breathAt=t+1.8
    end
    sync(s)
    s.next=t+((pending or s.x>0) and .099 or .174)
    if s.vanish then s.next=math.min(s.next,s.vanish) end
end
local function run()
    local t=CurTime()
    for _,s in pairs(owners) do
        if not OverrideSpawn then
            local ok,err=xpcall(step,debug.traceback,s,t)
            if not ok then
                ErrorNoHalt('[HITMAN] '..tostring(err)..'\n')
                H.Remove(s.p)
            end
        end
    end
end
local function joined(p)
    if p:IsBot() then return end
    H.list=nil
    for _,s in pairs(owners) do presence(s,p) end
    if owners[p] then sync(owners[p],true) end
end
local function ready(p,_,cmd)
    if not H.join[p] or cmd:IsForced() then return end
    H.join[p]=nil
    if not next(H.join) then hook.Remove('SetupMove',H.id) end
    joined(p)
end
hooks.PlayerInitialSpawn=function(p)
    if p:IsBot() then return end
    if not next(H.join) then hook.Add('SetupMove',H.id,ready) end
    H.join[p]=true
end
hooks.PlayerSpawn=function(p)
    if not OverrideSpawn and not (BZ.Dimension and BZ.Dimension.actors and BZ.Dimension.actors[p]) then H.Remove(p) end
end
hooks['Player Getup']=function(p)
    local s=owners[p]
    if s then
        s.checkGun,s.stockDirty,s.held=true,true,nil
        H.RefreshMask(s)
    end
end
hooks.PlayerDeath=function(p) H.Remove(p) end
hooks.PlayerSilentDeath=hooks.PlayerDeath
hooks.PlayerDisconnected=function(p)
    H.list=nil
    H.sensors[p],H.views[p],H.join[p]=nil,nil,nil
    if not next(H.join) then hook.Remove('SetupMove',H.id) end
    for _,s in pairs(owners) do s.contacts[p]=nil end
    H.Remove(p)
end
for _,event in ipairs({'PreCleanupMap','PostCleanupMap','ZB_EndRound','ZB_PreRoundStart','OnReloaded','ShutDown'}) do
    hooks[event]=function() H.Reset() end
end
local function stop()
    hook.Remove('SetupMove',H.id)
    for name in pairs(hooks) do hook.Remove(name,H.id) end
    timer.Remove(H.id)
    H.Movement()
    H.Physiology(false)
    BZ.Damage.Release('hitman')
    H.list,H.listUntil,H.views,H.sensors,H.join,H.contact=nil,nil,nil,nil,nil,nil
end
local function start()
    if not H.Physiology(true) then return false end
    if not BZ.Damage.Acquire('hitman',H.Impact) then H.Physiology(false); return false end
    H.views,H.sensors,H.join={},{},{}
    for name,fn in pairs(hooks) do
        if name=='DoPlayerDeath' or name=='PlayerCanPickupWeapon' or name=='PlayerSwitchFlashlight' or name=='PlayerSwitchWeapon' then
            hook.Add(name,H.id,fn,HOOK_HIGH or -1)
        else hook.Add(name,H.id,fn) end
    end
    H.Movement(H.Active)
    timer.Create(H.id,.025,0,run)
    return true
end
local function setup(s)
    if IsValid(s.p.FakeRagdoll) then s.checkGun=true
    elseif not H.Issue(s) then return false end
    H.Loadout(s,s.last)
    BZ.SetAnomalyActive(s.p,'hitman',true)
    sync(s,true)
    return true
end
function H.Apply(p)
    if owners[p] then return true end
    if not S.Live(p) or BZ.Suppressed(p) then return false end
    local control=weapons.GetStored(H.class)
    if not control or not control.BZHitmanControl or not weapons.GetStored(H.flash) then return false end
    if not next(owners) and not start() then return false end
    serial=serial+1
    local t=CurTime()
    local s={p=p,uid=p:UserID(),index=p:EntIndex(),serial=serial,watched={},muted=false,x=0,
        last=t,next=t+serial%4*.025,ready=0,release=t,due=t,stock=0}
    forget(s)
    owners[p]=s
    local ok,result=xpcall(setup,debug.traceback,s)
    if ok and result then return true end
    if not ok then ErrorNoHalt('[HITMAN] '..tostring(result)..'\n') end
    H.Remove(p)
    return false
end
function H.Remove(p)
    local s=owners[p]
    if not s then return false end
    owners[p]=nil
    H.Reveal(s,true)
    H.EndVanish(s,true)
    presence(s,nil,true)
    H.CancelKick(s)
    if IsValid(p) then BZ.SetAnomalyActive(p,'hitman',false) end
    if not next(owners) then stop() end
    H.TakeBack(s)
    return true
end
function H.Reset()
    for p in pairs(owners) do H.Remove(p) end
    return true
end
include('bizarre/hitman/sv_admin.lua')
