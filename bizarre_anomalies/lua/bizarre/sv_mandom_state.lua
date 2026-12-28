-- Snapshot adapter for the supplied Z-CITY build. Never copy an entire entity table.
local S={}; BZ.MandomState=S
local C=BZ.MandomConfig
local clockKeys={stun=true,lightstun=true,last_heartbeat=true,nextAdrenalineRegen=true,nextCough=true,
    hungryDmgCd=true,randomPainSound=true,timeToRandom=true,adrenaline_try=true,heartstoptime=true,
    lastsoundtime=true,just_damaged_bone=true,lasthit=true,healthRegen=true,sendPlyTime=true,fencingEnd=true}
local skip={owner=true,entindex=true,godmode=true,dmgstack=true,LodgedEntities=true,SpawnedBrainChunks=true}
function S.Copy(v,seen,depth,budget)
    if isvector(v) then return Vector(v.x,v.y,v.z) end
    if isangle(v) then return Angle(v.p,v.y,v.r) end
    local t=type(v)
    if t=='number' or t=='string' or t=='boolean' then return v end
    if isentity(v) then return v end
    if t~='table' then return nil end
    seen=seen or {}; depth=depth or 0; budget=budget or {n=4096}
    if depth>7 or seen[v] or budget.n<=0 then return nil end
    seen[v]=true; local out={}
    for k,x in pairs(v) do
        if budget.n<=0 then break end
        if type(k)=='string' or type(k)=='number' then
            budget.n=budget.n-1; out[k]=S.Copy(x,seen,depth+1,budget)
        end
    end
    seen[v]=nil; return out
end
function S.Body(p)
    if not p:Alive() then
        local r=p:GetNWEntity('RagdollDeath'); if IsValid(r) then return r end
        if IsValid(p.RagdollDeath) then return p.RagdollDeath end
        if IsValid(p.FakeRagdoll) then return p.FakeRagdoll end
        local fake=p:GetNWEntity('FakeRagdoll'); if IsValid(fake) then return fake end
        return nil
    end
    return BZ.Body(p)
end
function S.Pos(e) return IsValid(e) and e:WorldSpaceCenter() or nil end
function S.Physics(e)
    local out={}
    for i=0,math.min(e:GetPhysicsObjectCount(),C.MaxPhysics)-1 do
        local p=e:GetPhysicsObjectNum(i)
        if IsValid(p) then out[i]={pos=p:GetPos(),ang=p:GetAngles(),vel=p:GetVelocity(),av=p:GetAngleVelocity(),motion=p:IsMotionEnabled()} end
    end
    return out
end
function S.Pose(e,s,freeze)
    if not IsValid(e) then return end
    if e:IsPlayer() then e:SetPos(s.pos); if s.eye then e:SetEyeAngles(s.eye) end; return end
    if not e:IsRagdoll() then e:SetPos(s.pos); e:SetAngles(s.ang) end
    for i,b in pairs(s.phys or {}) do
        local p=e:GetPhysicsObjectNum(i)
        if IsValid(p) then
            p:EnableMotion(false); p:SetPos(b.pos); p:SetAngles(b.ang)
            if not freeze then
                p:EnableMotion(b.motion); p:SetVelocity(b.vel); p:AddAngleVelocity(b.av-p:GetAngleVelocity())
                if b.motion then p:Wake() end
            end
        end
    end
end
function S.Organism(p)
    local out={}; local budget={n=4096}; for k,v in pairs(p.organism or {}) do if not skip[k] then out[k]=S.Copy(v,nil,0,budget) end end
    if BZ.Puppet and BZ.Puppet.NormalizeOrganismSnapshot then BZ.Puppet.NormalizeOrganismSnapshot(p,out) end
    if BZ.Paradox and BZ.Paradox.ShockSnapshot then BZ.Paradox.ShockSnapshot(p,out) end
    return out
end
function S.RestoreOrg(p,s)
    if not p.organism then return end
    local org=p.organism; local delta=CurTime()-s.t
    for k,v in pairs(s.org or {}) do
        if clockKeys[k] and type(v)=='number' and v>0 then org[k]=v+delta
        else org[k]=S.Copy(v) end
    end
    for _,k in ipairs({'fencingEnd','heartstoptime','just_damaged_bone'}) do if s.org[k]==nil then org[k]=nil end end
    if BZ.Paradox and BZ.Paradox.ShockRestored then BZ.Paradox.ShockRestored(p) end
    org.stun=org.stun or 0; org.lightstun=org.lightstun or 0
    org.owner=p; org.alive=true; org.dmgstack={}; org.LodgedEntities=nil; org.SpawnedBrainChunks=nil
    for _,k in ipairs({'wounds','arterialwounds'}) do
        for _,w in pairs(org[k] or {}) do if type(w)=='table' and isnumber(w[5]) then w[5]=w[5]+delta end end
        if p.SetNetVar then p:SetNetVar(k,org[k] or {}) end
    end
    p.fullsend=true
    if hg and hg.send_organism then local ok,err=pcall(hg.send_organism,org); if not ok then ErrorNoHalt('[BZR MANDOM] organism replication: '..tostring(err)..'\n') end end
end
local weaponFields={'reload','LastReload','ReloadNext','StaminaReloadTime','StaminaReloadMul','drawBullet','Chambered',
    'count','Spoon','SpoonTime','ReadyToThrow','IsLowThrow','InThrowing','deploy','holster','countevent','SndReloadCD',
    'LastPrimaryDryFire','checkingammo','inspect','hudinspect','cooldowndeploy'}
local weaponClock={reload=true,LastReload=true,ReloadNext=true,SpoonTime=true,deploy=true,holster=true,LastPrimaryDryFire=true,hudinspect=true,cooldowndeploy=true}
function S.Weapon(w,t)
    local s={t=t,class=w:GetClass(),clip=w:Clip1(),clip2=w:Clip2(),next1=w:GetNextPrimaryFire(),next2=w:GetNextSecondaryFire(),fields={},grenade=isstring(w.ENT) and string.StartWith(w.ENT,'ent_hg_grenade') and w.ENT or nil}
    -- A personal revolver may have spent chambers interleaved with live
    -- ones. A clip count alone cannot describe this point in the rewind.
    if w.BZVirtualReserve and w.Drum and w.SendDrum then
        s.drum={}
        s.clip=0
        for i=1,#w.Drum do
            s.drum[i]=w.Drum[i]
            if w.Drum[i]==1 then s.clip=s.clip+1 end
        end
    end
    for _,k in ipairs(weaponFields) do local v=w[k]; if type(v)=='number' or type(v)=='boolean' then s.fields[k]=v end end
    if w.GetNetVar then s.sg=w:GetNetVar('shootgunReload',0) end
    if w.ishgweapon and type(w.Primary)=='table' then
        s.hg=true; s.primaryNext=w.Primary.Next or 0; s.primaryNextFire=w.Primary.NextFire or 0
        s.automatic=w.Primary.Automatic==true; s.realAutomatic=w.Primary.RealAutomatic
        s.lastShoot=w.LastShootTime and w:LastShootTime() or 0
        s.deploy=w.GetDeploy and w:GetDeploy() or 0; s.holster=w.GetHolster and w:GetHolster() or 0
    end
    return s
end
function S.RestoreWeapon(w,s,allowGrenade)
    if not IsValid(w) or w:GetClass()~=s.class then return end
    local d=CurTime()-s.t
    w:SetClip1(s.clip); w:SetClip2(s.clip2)
    if s.hg and w.SetNWInt then w:SetNWInt('Clip1',s.clip) end
    w:SetNextPrimaryFire(math.max(CurTime(),s.next1+d)); w:SetNextSecondaryFire(math.max(CurTime(),s.next2+d))
    for _,k in ipairs(weaponFields) do
        if k~='count' or allowGrenade or not s.grenade then
            local v=s.fields[k]; if weaponClock[k] and isnumber(v) and v>0 then v=v+d end
            -- Do not overwrite methods/inherited non-state values.
            if not isfunction(w[k]) and (v~=nil or type(w[k])=='number' or type(w[k])=='boolean') then w[k]=v end
        end
    end
    if s.hg and type(w.Primary)=='table' then
        w.Primary.Next=math.max(CurTime(),(s.primaryNext or 0)+d)
        w.Primary.NextFire=math.max(CurTime(),(s.primaryNextFire or 0)+d)
        w.Primary.Automatic=s.automatic; w.Primary.RealAutomatic=s.realAutomatic
        if w.SetLastShootTime then w:SetLastShootTime(s.lastShoot>0 and s.lastShoot+d or 0) end
        if w.SetDeploy then w:SetDeploy(s.deploy>0 and math.max(0,s.deploy+d) or 0) end
        if w.SetHolster then w:SetHolster(s.holster>0 and math.max(0,s.holster+d) or 0) end
        w.FakeSoundPlayed=nil; w.FakeEventPlayed=nil; w.SprayI=0; w.shot=0; w.shot2=0; w.dwr_reverbDisable=w.reload and true or nil
        if w.reload and w.reload<=CurTime() then w.reload=nil; w.dwr_reverbDisable=nil end
    end
    -- An in-progress throw callback cannot be rewound safely; return to a stable held grenade.
    if s.grenade then
        w.InThrowing=false; w.ReadyToThrow=false; w.SpoonTime=false; w.Spoon=true; w.IsLowThrow=false
        if w.SetShowPin then w:SetShowPin(true); w:SetShowSpoon(true); w:SetShowGrenade(true) end
    end
    if w.SetNetVar and s.sg then w:SetNetVar('shootgunReload',s.sg>0 and s.sg+d or 0) end
    if s.drum and w.BZVirtualReserve and w.SendDrum then
        w.Drum=table.Copy(s.drum)
        BZ.Schultz.CommitDrum(w)
        local owner=w:GetOwner()
        local state=BZ.Schultz.owners[owner] or BZ.Revenant and BZ.Revenant.owners[owner]
        if state and state.gun==w then BZ.Schultz.AuditDrum(state) end
    end
    return w.reload,w.LastReload,w.StaminaReloadTime,w.StaminaReloadMul
end
-- Store a camera pose independent of the hidden player origin and live ragdoll interpolation.
function S.Camera(p,b)
    local eye=p:EyeAngles()
    if b~=p and b.LookupAttachment then
        local id=b:LookupAttachment('eyes')
        local a=id and id>0 and b:GetAttachment(id)
        if a and isvector(a.Pos) and isangle(a.Ang) then return a.Pos,a.Ang end
        local head=b:LookupBone('ValveBiped.Bip01_Head1')
        local m=head and b:GetBoneMatrix(head)
        if m then return m:GetTranslation(),eye end
    end
    if b==p then return p.EyePos and p:EyePos() or p:GetPos()+p:GetViewOffset(),eye end
    return b:WorldSpaceCenter(),eye
end
function S.Player(p,t,epoch)
    local b=S.Body(p); if not IsValid(b) then return end
    local s={t=t,epoch=epoch,alive=p:Alive(),rag=b~=p,body=b,pos=b:GetPos(),center=b:WorldSpaceCenter(),ang=b:GetAngles(),
        eye=p:EyeAngles(),vel=p:GetVelocity(),phys=b~=p and S.Physics(b) or nil,vehicle=p:InVehicle(),
        blocked=(BZ.Diver and BZ.Diver.active[p]~=nil) or p:GetMaterial()=='NULL' or b:GetMaterial()=='NULL',hp=p:Health(),armor=p:Armor(),model=p:GetModel()}
    s.camPos,s.camAng=S.Camera(p,b)
    if not s.alive then return s end
    if type(p.organism)~='table' then return end
    -- Retain animation metadata with the existing bounded player snapshot.
    -- Never query bones or apply these values to the live character.
    if b==p and not s.blocked and not s.vehicle then
        local seq=p:GetSequence()
        if seq and seq>=0 then
            local pose={seq=seq,cycle=math.Clamp(math.floor(p:GetCycle()*255+0.5),0,255)}
            for i,param in ipairs(BZ.MandomConfig.EchoParams) do
                local value=p:GetPoseParameter(param[1]) or 0
                pose[i]=128+math.floor(math.Clamp(value/param[2],-1,1)*127+0.5)
            end
            s.pose=pose
        end
    end
    s.org=S.Organism(p); s.ammo=S.Copy(p:GetAmmo()); s.weapons={}; s.active=p:GetActiveWeapon()
    s.armors=S.Copy(p.armors); s.armorsHealth=S.Copy(p.armors_health)
    s.appearance=S.Copy(p.CurAppearance); s.team=p:Team(); s.skin=p:GetSkin(); s.groups={}
    for i=0,p:GetNumBodyGroups()-1 do s.groups[i]=p:GetBodygroup(i) end
    s.ducking=p.Crouching and p:Crouching() or false; s.hullMin,s.hullMax=p:GetHull(); s.duckMin,s.duckMax=p:GetHullDuck(); s.view=p:GetViewOffset(); s.duckView=p:GetViewOffsetDucked()
    if BZ.Axis then BZ.Axis.Snapshot(p,s) end
    for _,w in ipairs(p:GetWeapons()) do s.weapons[w]=S.Weapon(w,t) end
    return s
end
function S.IsGrenade(e)
    return e.ishggrenade==true and string.StartWith(e:GetClass(),'ent_hg_grenade')
end
function S.Kind(e)
    if not IsValid(e) or e:IsPlayer() or e:IsNPC() or IsValid(e:GetParent()) then return end
    if S.IsGrenade(e) then return 'grenade' end
    if e:GetClass()=='ent_throwable' and isstring(e.wep) then return 'throwable' end
    if e:IsWeapon() and not IsValid(e:GetOwner()) then return 'weapon' end
    if e.BZDoorRevenge then return end
    if e:GetClass()=='prop_physics' or e:GetClass()=='prop_physics_multiplayer' then if not constraint.HasConstraints(e) then return 'prop' end; return end
    if e:GetClass()=='prop_ragdoll' and not IsValid(e:GetNWEntity('ply')) then return 'rag' end
end
function S.Object(e,t,kind)
    local s={t=t,kind=kind,class=e:GetClass(),pos=e:GetPos(),center=e:WorldSpaceCenter(),ang=e:GetAngles(),phys=S.Physics(e),
        model=e:GetModel(),skin=e:GetSkin(),color=e:GetColor(),material=e:GetMaterial(),hp=e:Health()}
    if kind=='weapon' then s.weapon=S.Weapon(e,t) end
    if kind=='grenade' then
        s.fuse=e.timer; s.created=e.CreateTime; s.owner=e.owner; s.owner2=e.owner2; s.engineOwner=e:GetOwner()
        s.boom=e.shouldBoom; s.exploded=e.Exploded; s.team=e.team; s.steamid=e.steamid
        s.trap=IsValid(e.cons) or IsValid(e.cons2) or e.lpos~=nil
    end
    if kind=='throwable' then
        s.throw={}; for _,k in ipairs({'wep','owner','WorldModel','localshit','damage','penetration','shouldntlodge','poisoned2','DamageType','MaxSpeed','returndamage','returnblood','AttackHit','AttackHitFlesh','AeroDrag','dont_account_for_placement','modelscale','created'}) do s.throw[k]=S.Copy(e[k]) end
        s.constrained=constraint.HasConstraints(e); s.special=IsValid(e.bombowner)
    end
    if kind=='prop' then s.constrained=constraint.HasConstraints(e); s.map=e:CreatedByMap(); s.spawned=e.BZMandomBorn end
    return s
end
function S.RestoreObject(e,s)
    if not IsValid(e) then return end
    S.Pose(e,s,false)
    if s.kind=='grenade' then
        local d=CurTime()-s.t; e.timer=isnumber(s.fuse) and s.fuse+d or s.fuse
        e.CreateTime=isnumber(s.created) and s.created+d or CurTime(); e.Exploded=s.exploded; e.shouldBoom=s.boom
        e.owner=s.owner; e.owner2=s.owner2; e.team=s.team; e.steamid=s.steamid
        if IsValid(s.engineOwner) then e:SetOwner(s.engineOwner) else e:SetOwner(NULL) end
    elseif s.kind=='throwable' and s.throw then
        for k,v in pairs(s.throw) do e[k]=S.Copy(v) end
        e.created=isnumber(s.throw.created) and s.throw.created+CurTime()-s.t or CurTime()-1
    elseif s.kind=='weapon' then S.RestoreWeapon(e,s.weapon,false)
    elseif s.kind=='prop' then e:SetHealth(s.hp) end
end
function S.Recreate(s)
    if s.kind~='grenade' and s.kind~='throwable' and (s.kind~='prop' or s.constrained or s.map) then return end
    if s.kind=='throwable' and (s.constrained or s.special or not s.throw or not weapons.GetStored(s.throw.wep)) then return end
    if s.trap or s.exploded or not isstring(s.model) or s.model=='' then return end
    local e=ents.Create(s.class); if not IsValid(e) then return end
    if s.kind=='throwable' then e.WorldModel=s.model; for k,v in pairs(s.throw) do e[k]=S.Copy(v) end end
    e:SetModel(s.model); e:SetPos(s.pos); e:SetAngles(s.ang); e:Spawn(); e:Activate()
    e:SetSkin(s.skin); e:SetColor(s.color); e:SetMaterial(s.material)
    S.RestoreObject(e,s); return e
end
