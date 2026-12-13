local S=BZ.Schultz
local C=S.C
local function actor(p,a)
    if IsValid(a) and a:IsPlayer() and a~=p then return a end
end
local function cause(s,t)
    if (s.hitAt or -100)+C.attackMemory>=t then return actor(s.p,s.attacker) end
end
local function control(o)
    o.alive=true
    o.otrub=false; o.needotrub=false
    o.needfake=false; o.fake=false
    o.incapacitated=false
    o.canmove=true; o.canmovehead=true
    o.stun=0; o.lightstun=0
end
local function disabled(o,t)
    return o.otrub or o.needotrub or o.alive==false or o.incapacitated or o.canmove==false
        or o.canmovehead==false or (o.stun or 0)>t
end
function S.Loss(s,reason)
    if s.pending or s.final or s.spawning or s.finishing then return false end
    local p,t=s.p,CurTime()
    s.reason=reason
    s.killer=cause(s,t)
    s.chain=s.killer and s.triggerHit
    s.rounds=S.Rounds(s.gun)
    s.team=p:Team()
    s.origin=p:GetPos()
    s.angle=p:EyeAngles()
    s.model=p:GetModel()
    s.aim={}; s.incoming=nil
    s.voluntary=nil
    S.Cancel(s)
    if s.stage==6 and p:Alive() then
        s.final=t+C.finalTime
        s.equip=true
        control(p.organism)
        S.Sync(s,'last')
    else
        s.pending=true
    end
    S.Log(s,reason)
    return true
end
function S.Damage(original,e,d)
    local p=BZ.PlayerOfBody(e)
    local s=S.owners[p]
    if not s then return original(e,d) end
    if s.spawning then return true end
    if not s.pending and not s.final and d:GetDamage()>0 then
        local source=d:GetAttacker()
        local trigger=IsValid(source) and source:IsRagdoll() and source.BZSchultzTrigger and d:IsBulletDamage()
        local a=actor(p,trigger and source.BZSchultzTrigger or source)
        if d:IsDamageType(DMG_FALL) or d:GetAttacker()==p then a=nil end
        if a or d:IsDamageType(DMG_FALL) or d:GetAttacker()==p then
            s.attacker=a; s.hitAt=CurTime()
            s.triggerHit=trigger or S.firing~=nil
        end
        if a and d:IsBulletDamage() and not s.triggerHit then S.Threat(a,p) end
    end
    local result=original(e,d)
    if s.stage==6 and p:Alive() and not s.finishing then
        if disabled(p.organism,CurTime()) or p:Health()<=0 or
            (result~=true and e==p and d:GetDamage()>=p:Health() and d:GetDamage()>0) then
            S.Loss(s,'lethal damage')
        end
        if s.final then
            -- HG has processed the wound. Prevent only the subsequent engine death.
            control(p.organism)
            if p:Health()<1 then p:SetHealth(1) end
            if d:GetDamage()>=p:Health() then d:SetDamage(0) end
        end
    end
    return result
end

-- The native fake console command calls hg.Fake without an origin flag.
local function voluntary()
    local cmd=concommand.GetTable().fake
    if not cmd then return false end
    for level=2,22 do
        local f=debug.getinfo(level,'f')
        if not f then break end
        if f.func==cmd then return true end
    end
    return false
end
local bindings={}
local function adapt(tab,key,fn)
    local old=tab[key]
    if type(old)~='function' then return end
    local function wrapper(...) return fn(old,...) end
    bindings[#bindings+1]={tab,key,old,wrapper}
    tab[key]=wrapper
end
function S.Detach()
    for i,b in pairs(bindings) do
        if b[1][b[2]]==b[4] then b[1][b[2]]=b[3] end
        bindings[i]=nil
    end
end
function S.Attach()
    if not next(S.owners) or next(bindings) then return end
    -- Pulse runs after lungs and blood and before Org Think can kill the owner.
    adapt(hg.organism.module.pulse,2,function(old,p,o,dt)
        old(p,o,dt)
        local s=S.owners[p]
        if s and s.stage==6 and p:Alive() and not s.finishing then
            if disabled(o,CurTime()) then S.Loss(s,'organism') end
            if s.final then control(o) end
        end
    end)
    for _,key in ipairs({'ExplodeHead','BreakNeck'}) do
        local id=key
        adapt(hg,id,function(old,e,...)
            local p=BZ.PlayerOfBody(e)
            local s=S.owners[p]
            if s and s.stage==6 and not s.finishing and p:Alive() then
                S.Loss(s,id)
                s.fatal=s.fatal or id
                return
            end
            return old(e,...)
        end)
    end
    adapt(hg,'Fake',function(old,p,...)
        local s=S.owners[p]
        if s and p:Alive() and not p:InVehicle() and not s.finishing and not s.spawning then
            if s.final then control(p.organism); return end
            if not IsValid(p.FakeRagdoll) then
                s.voluntary=voluntary()
                if not s.voluntary and s.stage==6 then S.Loss(s,'forced ragdoll'); return end
            end
        end
        return old(p,...)
    end)
end
hook.Add('Fake','BZ.Schultz',function(p)
    local s=S.owners[p]
    if s and not s.voluntary and not p:InVehicle() and p:Alive() then S.Loss(s,'forced ragdoll') end
end)
hook.Add('Fake Up','BZ.Schultz',function(p)
    local s=S.owners[p]
    if s then s.voluntary=nil end
end)
hook.Add('HG_OnOtrub','BZ.Schultz',function(p)
    local s=S.owners[p]
    if s then S.Loss(s,'unconscious') end
end)
local function death(p,a)
    local s=S.owners[p]
    if not s or s.spawning then return end
    if not s.pending and not s.final then
        -- A completed engine death cannot be postponed or reversed on stage VI.
        if a==p and not disabled(p.organism,CurTime()) and (s.hitAt or 0)+.2<CurTime() then
            s.attacker=nil; s.triggerHit=nil
        end
        if s.stage==6 then s.finishing=true; s.rounds=S.Rounds(s.gun); s.killer=cause(s,CurTime()); s.chain=s.triggerHit
        else S.Loss(s,'death') end
    end
    if not s.final and actor(p,a) then s.killer=a end
    s.pending=true
    s.dead=true
    s.deathTick=engine.TickCount()
end
hook.Add('DoPlayerDeath','BZ.Schultz',death)
hook.Add('PlayerDeath','BZ.Schultz',function(p,_,a) death(p,a) end)
local function corpse(p,rag)
    local s=S.owners[p]
    if s and IsValid(rag) then s.rag=rag end
end
hook.Add('ItemsTransfered','BZ.Schultz',corpse)
hook.Add('PostPostPlayerDeath','BZ.Schultz',corpse)

local low,high=Vector(-16,-16,0),Vector(16,16,72)
function S.Clear(pos,filter)
    if not util.IsInWorld(pos) then return false end
    local tr=util.TraceHull({start=pos,endpos=pos,mins=low,maxs=high,mask=MASK_PLAYERSOLID,filter=filter})
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end
function S.Place(s)
    local filter={s.p,s.rag}
    local origin=s.origin+Vector(0,0,6)
    local offset=math.random(360)
    for _,radius in ipairs({math.random(C.rebirthMin,C.rebirthMax),C.rebirthMin,250,120,56}) do
        for i=1,12 do
            local dest=origin+Angle(0,offset+i*30,0):Forward()*radius
            local path=util.TraceHull({start=origin,endpos=dest,mins=low,maxs=high,filter=filter,mask=MASK_PLAYERSOLID})
            if not path.Hit and not path.StartSolid then
                local floor=util.TraceHull({start=dest,endpos=dest-Vector(0,0,64),mins=low,maxs=high,
                    mask=MASK_PLAYERSOLID,filter=filter})
                local spot=floor.HitPos+Vector(0,0,2)
                if floor.Hit and floor.HitNormal.z>.72 and not floor.StartSolid and
                    (floor.HitWorld or IsValid(floor.Entity) and floor.Entity:GetMoveType()==MOVETYPE_NONE)
                    and bit.band(util.PointContents(spot),CONTENTS_SLIME+CONTENTS_WATER)==0 and S.Clear(spot,s.p) then
                    return spot
                end
            end
        end
    end
end
local function spawn(s)
    local p=s.p
    local pos=S.Place(s)
    local prev=OverrideSpawn
    OverrideSpawn=true
    local ok,err=pcall(function()
        p:UnSpectate()
        if p:Team()~=s.team then p:SetTeam(s.team) end
        hg.OverrideSpawn(p)
        p:Spawn()
    end)
    OverrideSpawn=prev
    if not ok then error(err) end
    if not p:Alive() then return false end
    if hg.ragdollFake then hg.ragdollFake[p]=nil end
    p.RagdollDeath=nil; p.FakeRagdoll=nil; p.FakeRagdollOld=nil; p.OldRagdoll=nil
    for _,key in ipairs({'RagdollDeath','FakeRagdoll','FakeRagdollOld','spect'}) do p:SetNWEntity(key,NULL) end
    if util.NetworkStringToID('Player Ragdoll')~=0 then
        net.Start('Player Ragdoll'); net.WriteEntity(p); net.WriteEntity(NULL); net.Broadcast()
    end
    p.gottarespawn=nil; p.fakecd=0; p.ragdoll_index=0; p.viewmode=3; p.chosenSpectEntity=nil
    p:SetViewEntity(p); p:SetMoveType(MOVETYPE_WALK); p:SetNoDraw(false)
    p:SetRenderMode(RENDERMODE_NORMAL); p:DrawWorldModel(true); p:DrawShadow(true)
    p:SetCollisionGroup(COLLISION_GROUP_PLAYER)
    p:SetHull(low,high); p:SetHullDuck(low,Vector(16,16,36))
    p:SetViewOffset(Vector(0,0,64)); p:SetViewOffsetDucked(Vector(0,0,28))
    if s.model then p:SetModel(s.model) end
    p:SetHealth(p:GetMaxHealth())
    hg.organism.list[p]=p.organism
    -- Org Clear resets the organs but not every transient flag from Org Think.
    -- The corpse already owns its copy. A stale needotrub must not spend life II.
    control(p.organism)
    hg.organism.Clear(p.organism)
    p:SetLocalVelocity(vector_origin)
    if pos and S.Clear(pos,p) then p:SetPos(pos) end
    p:SetEyeAngles(s.angle)
    p:ScreenFade(16,Color(0,0,0,0),0,0)
    if not p:IsBot() then p:ConCommand('soundfade 0 0') end
    if not S.Issue(s,s.rounds) then return false end
    p:SelectWeapon(C.hands)
    return true
end
local function rebirth(s,t)
    local p=s.p
    local rag=IsValid(s.rag) and s.rag or p:GetNWEntity('RagdollDeath')
    if S.Live(s.killer) then
        s.marks[s.killer]=true
        S.Schedule(s,rag,s.killer,t)
    end
    S.CleanGun(s,rag)
    if s.stage==6 or p:Alive() then S.Remove(p,true); return end
    s.spawning=true
    local ok,result=pcall(spawn,s)
    s.spawning=nil
    if not ok or not result then
        ErrorNoHalt('[SCHULTZ] technical spawn failed '..tostring(result))
        S.Remove(p,true)
        return
    end
    s.stage=s.stage+1
    s.pending=nil; s.dead=nil; s.rag=nil; s.chain=nil; s.triggerHit=nil
    s.attacker=nil; s.hitAt=nil; s.busy=nil
    if S.Live(s.killer) then S.Sync(s,'mark') end
    s.killer=nil
    S.Sound(p,'rebirth')
    S.Sync(s,'unlock')
end
function S.LifeTick(s,t)
    local p=s.p
    if s.dead then
        if engine.TickCount()>s.deathTick then rebirth(s,t) end
    elseif not p:Alive() then death(p)
    elseif s.pending then p:Kill()
    elseif s.final then
        if t>=s.final then
            s.finishing=true
            if s.fatal then hg[s.fatal](p) end
            if p:Alive() then p:Kill() end
            return
        end
        control(p.organism)
        if IsValid(p.FakeRagdoll) then hg.FakeUp(p,true,true) end
        if s.equip and S.Issue(s,6) then
            s.equip=nil
            p:SelectWeapon(C.class)
            s.gun.reload=nil; s.gun.countevent=nil; s.gun.deploy=nil
            s.gun:SetNWFloat('BZ.S.Last',s.final)
            s.gun:SetNextPrimaryFire(t)
            s.gun.Primary.Next=t; s.gun.Primary.NextFire=t
            S.Sound(p,'quick')
        end
    elseif BZ.Evade.IsCaptured(p) or (BZ.Puppet.IsBusy(p) and not BZ.Puppet.IsControlling(p)) then
        S.Loss(s,'forced control')
    elseif disabled(p.organism,t) or (IsValid(p.FakeRagdoll) and not s.voluntary and not p:InVehicle()) then
        S.Loss(s,'incapacitated')
    end
end
