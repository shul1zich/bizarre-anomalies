local S,R=BZ.Schultz,BZ.Revenant
local C=R.C
local up=Vector(0,0,1)
local coins={}
local function kill(e) if IsValid(e) then e:Remove() end end
local function removeClone(s)
    local x=s.clone
    if not x then return end
    s.clone=nil
    kill(x.hat); kill(x.weapon); kill(x.entity); kill(x.rag)
end
local function removeCoin(s)
    local x=s.coin
    if not x then return end
    s.coin=nil; coins[x.entity]=nil
    kill(x.entity)
end
function R.ClearActors(s)
    removeClone(s); removeCoin(s)
end
local function match(e,p)
    e:SetModel(p:GetModel())
    e:SetSkin(p:GetSkin())
    for _,b in ipairs(p:GetBodyGroups()) do e:SetBodygroup(b.id,p:GetBodygroup(b.id)) end
    for i=0,#p:GetMaterials()-1 do e:SetSubMaterial(i,p:GetSubMaterial(i)) end
    e:SetColor(p:GetColor())
    e:SetNWVector('BZ.Tint',p:IsPlayer() and p:GetPlayerColor() or p:GetNWVector('BZ.Tint'))
end
local function attach(e,mdl,bone,pos,ang,scale)
    local idx=e:LookupBone('ValveBiped.Bip01_'..bone)
    if not idx or not mdl then return end
    local a=ents.Create('prop_dynamic')
    if not IsValid(a) then return end
    a:SetModel(mdl); a:SetPos(e:GetPos()); a:Spawn()
    a:SetSolid(SOLID_NONE); a:FollowBone(e,idx)
    a:SetLocalPos(pos); a:SetLocalAngles(ang)
    a:SetModelScale(scale or 1,0)
    e:DeleteOnRemove(a)
    return a
end
local function pose(s,x,point,fire)
    local p,e,w=s.p,x.entity,s.gun
    if not IsValid(w) then return end
    local held=S.Held(p)==w
    local ang=(point-(e:GetPos()+up*60)):Angle()
    e:SetAngles(Angle(0,ang.y,0))
    local anim=w.reload and 'reload_revolver' or fire and 'range_revolver' or held and 'idle_revolver' or 'idle_all_01'
    if fire then x.fireUntil=CurTime()+.16 end
    if fire or not x.fireUntil or CurTime()>=x.fireUntil then
        local seq=e:LookupSequence(anim)
        if seq<0 then seq=p:GetSequence() end
        if seq>=0 and (fire or seq~=e:GetSequence()) then e:ResetSequence(seq); e:SetCycle(0) end
        if seq==p:GetSequence() and not fire then e:SetCycle(p:GetCycle()) end
    end
    e:SetPoseParameter('aim_pitch',-ang.p)
    e:SetPoseParameter('head_pitch',-ang.p)
    if IsValid(x.weapon) then x.weapon:SetNoDraw(not (held or fire)) end
end
local function aimPoint(s)
    local w=s.gun
    if IsValid(w) and S.Held(s.p)==w then
        local src,tr=S.HawkRay(s.p,w)
        if src and tr then return tr.HitPos end
    end
    return s.p:GetEyeTrace().HitPos
end
function R.Scapegoat(s,t)
    if s.clone or not S.Free(s.p,t) or not s.p:OnGround() then return false end
    local p=s.p
    local pos=p:GetPos()
    local dir=Angle(0,p:EyeAngles().y,0):Forward()
    local dest
    for dist=C.offset,66,-24 do
        local point=pos+dir*dist
        local floor=util.TraceLine({start=point+up*30,endpos=point-up*56,filter=p,mask=MASK_PLAYERSOLID})
        if floor.Hit and not floor.StartSolid then
            local to=floor.HitPos+up*2
            local path=util.TraceHull({start=pos+up*3,endpos=to,filter=p,mins=Vector(-16,-16,0),maxs=Vector(16,16,69),mask=MASK_PLAYERSOLID})
            if not path.Hit and not path.StartSolid and R.Space(p,to,{p}) then dest=to; break end
        end
    end
    if not dest then return false end
    local e=ents.Create('bz_rev_double')
    if not IsValid(e) then return false end
    e:SetPos(pos); e:SetModel(p:GetModel()); e:SetAngles(p:GetAngles()); e:Spawn()
    match(e,p)
    local x={entity=e,ends=t+C.cloneTime,next=t}
    e.BZDouble=s
    s.clone=x
    local hat=hg.Accessories and hg.Accessories.bz_revenant_stetson
    if hat and hat.malepos then
        x.hat=attach(e,hat.model,'Head1',unpack(hat.malepos))
        if IsValid(x.hat) then x.hat:SetColor(C.appearance.AColor) end
    end
    x.weapon=attach(e,s.gun.WorldModelFake or s.gun.WorldModel,'R_Hand',s.gun.WorldPos or vector_origin,s.gun.WorldAng or angle_zero)
    pose(s,x,p:GetEyeTrace().HitPos)
    s.verify=nil -- this is intentional travel after a respawn
    p:SetPos(dest); p:SetLocalVelocity(vector_origin)
    return true
end
function R.HurtClone(e,d)
    local s=e.BZDouble
    local x=s and s.clone
    if not x or x.entity~=e or x.dead or d:GetAttacker()==s.p or d:GetDamage()<=0 then return end
    e:SetHealth(e:Health()-d:GetDamage())
    if e:Health()>0 then return end
    x.dead=true; x.ends=CurTime()+1; x.center=e:WorldSpaceCenter()
    local rag=ents.Create('prop_ragdoll')
    if IsValid(rag) then
        rag:SetPos(e:GetPos()); rag:SetAngles(e:GetAngles()); rag:SetModel(e:GetModel()); rag:Spawn()
        match(rag,e)
        for i=0,rag:GetPhysicsObjectCount()-1 do
            local phys=rag:GetPhysicsObjectNum(i)
            local mat=e:GetBoneMatrix(rag:TranslatePhysBoneToBone(i))
            if IsValid(phys) and mat then phys:SetPos(mat:GetTranslation()); phys:SetAngles(mat:GetAngles()) end
        end
        x.rag=rag
    end
    e:SetNotSolid(true); e:SetNoDraw(true)
    kill(x.hat); kill(x.weapon)
    R.Sync(s)
end

-- Share the registered ammo callback with Z-City. No global class changes.
function R.Dispatch(p,w,src,point,filter,ammo,damage,mul)
    local meta=hg.ammotypeshuy[ammo]
    local a=meta and meta.BulletSettings
    if not a or not IsValid(w) or not w.FireLuaBullets then return false end
    local dir=(point-src):GetNormalized()
    local b={Attacker=p,Inflictor=w,AmmoType=ammo,Src=src,Dir=dir,Filter=filter,Num=1,Spread=vector_origin,
        Force=(a.Force or 1)/1.5,Damage=damage or a.Damage,Penetration=(a.Penetration or 0)*(mul or 1),
        Diameter=a.Diameter or 1,Speed=a.Speed,Distance=a.Distance or 56756,MaxPenLen=100,penetrated=0,
        Callback=hg.bulletHit,DontUsePhysBullets=true}
    w:FireLuaBullets(b)
    return true
end
function R.Confirmed(s,point)
    if not s or s.removed or s.death then return end
    s.serial=((s.serial or 0)+1)%256
    R.Sync(s)
    local x=s.clone
    if not x or x.dead or not IsValid(x.entity) or CurTime()>=x.ends then return end
    local e=x.entity
    point=point or aimPoint(s)
    pose(s,x,point,true)
    if e.SetupBones then e:SetupBones() end
    local head=e:GetPos()+up*60
    local hand=S.BonePoint(e,'R_Hand') or head
    local filter={e,s.gun}
    if IsValid(x.weapon) then filter[#filter+1]=x.weapon end
    if IsValid(x.hat) then filter[#filter+1]=x.hat end
    local path=util.TraceLine({start=head,endpos=hand,mask=MASK_SHOT,filter=filter})
    local src=(path.Hit or path.StartSolid) and head or hand
    if R.Dispatch(s.p,s.gun,src,point,filter,C.ammo,nil,C.penetrationMultiplier) then
        sound.Play(s.gun.Primary.Sound[1],src,90,100,.9)
        local fx=EffectData()
        fx:SetOrigin(src); fx:SetAngles((point-src):Angle()); fx:SetEntity(e); fx:SetScale(1)
        util.Effect('MuzzleFlash',fx,true,true)
    end
end

function R.Toss(s,t)
    if s.coin then return false end
    local p=s.p
    local src,dir=S.Eyes(p),p:GetAimVector()
    local dest=src+dir*32
    local tr=util.TraceHull({start=src,endpos=dest,mins=Vector(-6,-6,-6),maxs=Vector(6,6,6),filter={p,s.gun,BZ.Body(p)},mask=MASK_SOLID})
    if tr.Hit or tr.StartSolid then return false end
    local e=ents.Create('bz_rev_coin')
    if not IsValid(e) then return false end
    e:SetPos(dest); e:Spawn()
    local phys=e:GetPhysicsObject()
    if not IsValid(phys) then kill(e); return false end
    s.coin={entity=e,ends=t+C.coinTime}; coins[e]=s
    phys:Wake(); phys:SetVelocity(dir*125+up*250+p:GetVelocity()); phys:AddAngleVelocity(Vector(700,80,150))
    sound.Play(C.cues.toss,dest,68,124,.65)
    return true
end
local redirecting=false
function R.StrikeCoin(e,p,ammo,damage,w)
    local s=coins[e]
    if not s or redirecting or not S.Live(p) then return false end
    local x=s.coin
    if not x or x.used or CurTime()>=x.ends then return false end
    if isnumber(ammo) then ammo=game.GetAmmoName(ammo) end
    if not hg.ammotypeshuy[ammo] and IsValid(w) and w:IsWeapon() and w.Primary then ammo=w.Primary.Ammo end
    if not hg.ammotypeshuy[ammo] then return false end
    local origin=e:GetPos()
    local best
    local list=p==s.p and player.GetAll() or {p}
    local candidates={}
    for _,q in ipairs(list) do
        if q~=s.p and S.Live(q) and not S.Hidden(q) then
            local pos=BZ.Body(q):WorldSpaceCenter()
            candidates[#candidates+1]={q=q,pos=pos,d=pos:DistToSqr(origin)}
        end
    end
    table.sort(candidates,function(a,b) return a.d<b.d end)
    for _,v in ipairs(candidates) do
        local tr=util.TraceLine({start=origin,endpos=v.pos,mask=MASK_SHOT,filter=e})
        if not tr.StartSolid and (not tr.Hit or tr.Entity==BZ.Body(v.q)) then best=v.pos; break end
    end
    if not best then return false end
    x.used=true; e.BZRedirected=true; e:SetNotSolid(true); e:SetNoDraw(true)
    sound.Play(C.cues.strike,origin,72,125,.8)
    -- Avoid nested lag compensation while the incoming trace is still active.
    x.pending={p=p,w=IsValid(w) and w:IsWeapon() and w or S.Held(p),src=origin,pos=best,ammo=ammo,damage=damage}
    return true
end
function R.Contact(w,data)
    local tr=data.Trace
    local owner=R.owners[data.Attacker]
    if owner and owner.firing and w==owner.gun and tr and not owner.confirmed then
        owner.confirmed=tr.HitPos
    end
    if not tr or not coins[tr.Entity] then return end
    -- PostEntityFireBullets in sh_luabullets runs BEFORE the callback.
    -- Stop the incoming segment, including any penetration continuation.
    if redirecting or R.StrikeCoin(tr.Entity,data.Attacker,data.AmmoType,data.Damage,w) then return false end
end
function R.Actors(s,t)
    local x=s.clone
    if x then
        if x.dead then
            if t>=x.ends then
                R.CorpseBlast(s,IsValid(x.rag) and x.rag:WorldSpaceCenter() or x.center)
                removeClone(s); R.Sync(s)
            end
        elseif t>=x.ends or not IsValid(x.entity) then removeClone(s); R.Sync(s)
        elseif t>=x.next and R.actorBudget>0 then
            R.actorBudget=R.actorBudget-1; x.next=t+.065
            pose(s,x,aimPoint(s))
        end
    end
    local c=s.coin
    if not c then return end
    if c.pending then
        local z=c.pending
        removeCoin(s)
        if not S.Live(z.p) then return end
        local filter={} -- the shooter must be hittable on a return
        for other in pairs(coins) do filter[#filter+1]=other end
        redirecting=true
        local ok,err=pcall(R.Dispatch,z.p,IsValid(z.w) and z.w or z.p,z.src,z.pos,filter,z.ammo,z.damage)
        redirecting=false
        if not ok then ErrorNoHalt('[REVENANT] coin '..tostring(err)..'\n')
        elseif err then sound.Play(C.cues.redirect,z.src,75,105,.8) end
    elseif t>=c.ends or not IsValid(c.entity) then removeCoin(s) end
end
