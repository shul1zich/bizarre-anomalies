-- Only observe B32 for a live SIX IN ONE dispatch or a server debug session.
-- In the default path the engine traces once per segment. Z-City schedules
-- the next segment from callbackBullet after the outer FireBullet returns.
local S=BZ.Schultz
local C=S.C
local id='BZ.Schultz.Six'
local phys='HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]'
local pending={}
local serial=0
local watching=false

local function log(x,...)
    if S.debug then print('[SCHULTZ B32]',x.id,x.class,...) end
end

local function expire()
    if BZ.TimeStop and BZ.TimeStop.world then return end
    local t=CurTime()
    for w,x in pairs(pending) do
        if not IsValid(w) or t>=x.untilTime then S.EndSix(w,x.reason or 'no further segment observed') end
    end
end
local function start(w,s)
    if pending[w] then S.EndSix(w,'next shot') end
    if not next(pending) then timer.Create(id,.1,0,expire) end
    serial=serial+1
    local x={s=s,id=serial,class=w:GetClass(),previous=w.bullet,untilTime=CurTime()+.5}
    pending[w]=x
    S.WatchSix()
    return x
end
local before
function S.BeginSix(s,profile)
    local x=start(s.gun,s)
    x.shock=profile.ShockMultiplier or 1
    -- Continuations are fresh tables. Bind them before the optional
    -- replacement sees EntityFireBullets, independently of hook ordering.
    local w=s.gun
    local native=w.FireLuaBullets
    x.prior=rawget(w:GetTable(),'FireLuaBullets')
    x.dispatch=function(self,b,...)
        if self==w and pending[w]==x and b.AmmoType==C.sixAmmo then before(w,b) end
        return native(self,b,...)
    end
    w.FireLuaBullets=x.dispatch
    return x
end
function S.EndSix(w,reason)
    local x=pending[w]
    if not x then return end
    pending[w]=nil
    if x.s and IsValid(w) and rawget(w:GetTable(),'FireLuaBullets')==x.dispatch then w.FireLuaBullets=x.prior end
    if x.s and IsValid(w) and x.info and w.bullet==x.info then w.bullet=x.previous end
    log(x,'end',reason)
    if not next(pending) then timer.Remove(id); S.WatchSix() end
end

local function reference(w)
    if S.debug and IsValid(w) then
        local name=w:GetClass()
        return name=='weapon_ptrd' or name=='weapon_ptrs'
    end
end
before=function(w,b)
    if b.AmmoType~=C.sixAmmo then return end
    local x=pending[w]
    if not x or not x.s or b.Attacker~=x.s.p then return end
    -- Z-City sh_luabullets handles a scalar only AFTER EntityFireBullets.
    -- OOSD inspects components earlier. Convert the final cone (including
    -- homigrad_base's x3) once, before any observer, also on continuations.
    local spread=b.Spread
    if type(spread)=='number' then b.Spread=Vector(spread,spread,0) end
    b.DontUsePhysBullets=true
    if x.info==b then return end
    -- A new segment created after the fall has no Inflictor by default.
    -- Keep native armor and physiology tied to the firing SWEP, not hands.
    x.info=b
    b.Inflictor=w
    b.ShockMultiplier=x.shock
    local body=BZ.Body(x.s.p)
    if body~=x.s.p and b.penetrated==0 and type(b.Filter)=='table' then
        b.Filter[#b.Filter+1]=body
        if IsValid(w.fakeGun) then b.Filter[#b.Filter+1]=w.fakeGun end
    end
end
local function trace(w,data)
    if data.AmmoType~=C.sixAmmo or not data.Trace or not IsValid(w) then return end
    local x=pending[w]
    -- PostEntityFireBullets reports the actual trace. The transient SWEP
    -- cache can already be empty or belong to an unrelated shot here.
    local b=x and x.s and x.info or w.bullet or data
    if b.AmmoType~=C.sixAmmo then b=data end
    local depth=b.penetrated or 0
    if reference(w) and (not x or depth==0) then x=start(w) end
    if not x or x.s and data.Attacker~=x.s.p then return end
    local tr=data.Trace
    x.confirmed=true
    x.untilTime=CurTime()+.5
    x.info=b
    local event='launch'
    if depth>0 then
        -- Z-City increments penetrated on a bounce as well as a crossing.
        event='continuation'
        if x.normal and b.Dir and b.Dir:Dot(x.normal)<0 then
            event='exit'
            if x.s then x.s.crossings=(x.s.crossings or 0)+1 end
        end
    end
    x.normal=tr.HitNormal
    x.reason=tr.HitSky and 'sky' or tr.AllSolid and 'all solid' or tr.StartSolid and 'start solid'
        or not tr.Hit and 'clear trace' or not b.Callback and 'missing callback'
        or (depth>6 or (b.limit_ricochet or 0)>6) and 'Z-City continuation limit'
        or IsValid(tr.Entity) and tr.Entity.organism and 'organism contact'
        or 'surface contact, no continuation observed'
    log(x,'FireLuaBullets',event,'depth',depth,'src',b.Src,'dir',b.Dir,'damage',b.Damage,
        'pen',b.Penetration,'callback',b.Callback==hg.bulletHit,'material',tr.MatType,
        'solid',tr.StartSolid,'hit',tr.Entity,tr.HitPos)
    if x.s then
        if b~=data then w.bullet=b end
        -- Damage and armor must see the real w.bullet for this dispatch.
        -- Do not overwrite another shot's data on the following frame.
        timer.Simple(0,function()
            if pending[w]~=x or not IsValid(w) then return end
            if w.bullet==b then w.bullet=x.previous end
            if tr.Hit then S.SixDoor(x.s.p,tr,tr.Normal) end
        end)
    end
end

-- Some servers opt into PhysBullets_ReplaceDefault. Observe the actual
-- translated object, preserving its Hit implementation and native decisions.
local function physical(b)
    if b.AmmoType~=C.sixAmmo then return end
    local w=b.Inflictor
    local x=pending[w]
    if reference(w) then x=start(w) end
    if not x or x.s and x.s.p~=b.Shooter then return end
    x.confirmed=true
    x.untilTime=CurTime()+b.LifeTime+.2
    log(x,'PhysBullet','src',b.Pos,'velocity',b.Vel,'damage',b.Damage,'pen',b.Penetration,
        'dieOnHit',b.DieOnHit,'mask',b.TraceMask,'lifetime',b.LifeTime)
    local function observe(fn)
        return function(obj,dir,len,ric,angle,speed,tr)
            log(x,ric and 'bounce' or 'entry','material',tr.MatType,'hit',tr.Entity,tr.HitPos,'remaining',speed)
            if x.s and not x.s.removed then S.SixDoor(x.s.p,tr,obj.Vel:GetNormalized()) end
            if fn then return fn(obj,dir,len,ric,angle,speed,tr) end
        end
    end
    b.PostPenetration=observe(b.PostPenetration)
    b.PostRicochet=observe(b.PostRicochet)
    local stop,remove=b.OnStopped,b.PostRemove
    b.OnStopped=function(obj,pos,reason,tr)
        x.reason=reason
        log(x,'stop',reason,pos or obj.Pos,tr and tr.Entity)
        if stop then return stop(obj,pos,reason,tr) end
    end
    b.PostRemove=function(obj)
        if x.s then x.s.bullets[obj]=nil end
        if pending[w]==x then S.EndSix(w,x.reason or obj.bzReason or 'removed') end
        if remove then return remove(obj) end
    end
    if x.s then x.s.bullets[b]=x.untilTime end
end
function S.WatchSix()
    local enabled=S.debug==true or next(pending)~=nil
    if enabled==watching then return end
    watching=enabled
    if enabled then
        hook.Add('EntityFireBullets',id,before,HOOK_HIGH or -1)
        hook.Add('PostEntityFireBullets',id,trace)
        hook.Add(phys,id,physical)
    else
        hook.Remove('EntityFireBullets',id)
        hook.Remove('PostEntityFireBullets',id)
        hook.Remove(phys,id)
    end
end
function S.ResetSix()
    for w in pairs(pending) do S.EndSix(w,'cleanup') end
    S.debug=false
    S.WatchSix()
end
