local S,R=BZ.Schultz,BZ.Revenant
local C=R.C
local up=Vector(0,0,1)
local function kill(e) if IsValid(e) then e:Remove() end end
local function removeClone(s)
    local x=s.clone
    if not x then return end
    s.clone=nil
    kill(x.hat); kill(x.weapon); kill(x.entity); kill(x.rag)
end
function R.ClearActors(s)
    removeClone(s); R.StopEyes(s)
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
    -- Keep yaw stable across range/idle transitions and near-zero traces.
    if (point-e:GetPos()):Length2D()>8 then
        local dt=math.Clamp(CurTime()-(x.poseTime or CurTime()),0,.15)
        x.yaw=x.yaw and math.ApproachAngle(x.yaw,ang.y,dt*620) or ang.y
        x.poseTime=CurTime()
        e:SetAngles(Angle(0,x.yaw,0))
    end
    local anim=fire and 'range_revolver' or w.reload and 'reload_revolver' or held and 'idle_revolver' or 'idle_all_01'
    if fire then x.fireUntil=CurTime()+.16 end
    if fire or not x.fireUntil or CurTime()>=x.fireUntil then
        local seq=e:LookupSequence(anim)
        if seq<0 then seq=e:LookupSequence(held and 'idle_pistol' or 'idle_all_01') end
        if seq>=0 and (fire or seq~=e:GetSequence()) then e:ResetSequence(seq); e:SetCycle(0) end
    end
    e:SetPoseParameter('aim_pitch',-ang.p)
    e:SetPoseParameter('head_pitch',-ang.p)
    if IsValid(x.weapon) then
        x.weapon:SetNoDraw(not (held or fire))
        if fire or x.reload~=w.reload then
            local seq=x.weapon:LookupSequence(fire and 'fire' or w.reload and 'reload' or 'idle')
            if seq>=0 then x.weapon:ResetSequence(seq); x.weapon:SetCycle(0) end
            x.reload=w.reload
        end
    end
end
local function aimPoint(s)
    local w=s.gun
    if IsValid(w) and S.Held(s.p)==w then
        local src,tr=S.HawkRay(s.p,w)
        if src and tr then return tr.HitPos,tr.Entity end
    end
    local tr=s.p:GetEyeTrace()
    return tr.HitPos,tr.Entity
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
    if not s.form2 and hat and hat.malepos then
        x.hat=attach(e,hat.model,'Head1',unpack(hat.malepos))
        if IsValid(x.hat) then x.hat:SetColor(C.appearance.AColor) end
    end
    local w=s.gun
    local offset,rot=w.WorldPos or vector_origin,w.WorldAng or angle_zero
    if w.WorldModelFake and w.FakePos and w.FakeAng then
        -- FollowBone supplies the hand frame. Apply the world-model roll
        -- before the fake-model transform, without mutating the SWEP angle.
        rot=Angle(rot.p,rot.y,rot.r)
        rot:RotateAroundAxis(rot:Forward(),180)
        offset,rot=LocalToWorld(w.FakePos,w.FakeAng,offset,rot)
    end
    x.weapon=attach(e,w.WorldModelFake or w.WorldModel,'R_Hand',offset,rot,w.FakeScale)
    if IsValid(x.weapon) and w.WorldModelFake then
        for i=0,6 do x.weapon:SetBodygroup(i,w:GetBodygroup(i)) end
        if w.FakeBodyGroups then x.weapon:SetBodyGroups(w.FakeBodyGroups) end
        x.weapon:ResetSequence(math.max(0,x.weapon:LookupSequence('idle')))
        x.weapon:ManipulateBoneScale(6,vector_origin) -- WFA ModelCreated
    end
    pose(s,x,p:GetEyeTrace().HitPos)
    s.verify=nil -- this is intentional travel after a respawn
    p:SetPos(dest); p:SetLocalVelocity(vector_origin)
    return true
end
function R.HurtClone(e,d)
    local s=e.BZDouble
    local x=s and s.clone
    if not x or x.entity~=e or x.dead or d:GetAttacker()==s.p or d:GetDamage()<=0 then return end
    local oldHP=e:Health()
    e:SetHealth(oldHP-d:GetDamage())
    if e:Health()>0 then
        if oldHP~=e:Health() then R.Sync(s) end
        return
    end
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
    R.Sync(s,R.cue.shatter)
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
local function candidate(s,q)
    return q~=s.p and S.Live(q) and not S.Hidden(q)
end
local function choose(s,x,t)
    if t<(x.search or 0) and (not x.target or candidate(s,x.target)) then return x.target end
    local origin=x.entity:WorldSpaceCenter()
    local closest=math.huge
    x.target=nil
    for _,q in ipairs(player.GetAll()) do
        if candidate(s,q) then
            local d=BZ.Body(q):WorldSpaceCenter():DistToSqr(origin)
            if d<closest then closest=d; x.target=q end
        end
    end
    x.search=t+.3
    return x.target
end
local function torso(q)
    local body=BZ.Body(q)
    return S.BonePoint(body,'Spine2') or body:WorldSpaceCenter()
end
local function echo(s,x,point,charged)
    local e=x.entity
    pose(s,x,point,true)
    if e.SetupBones then e:SetupBones() end
    local head=e:GetPos()+up*60
    local hand=S.BonePoint(e,'R_Hand') or head
    local filter={e,s.gun}
    if IsValid(x.weapon) then filter[#filter+1]=x.weapon end
    if IsValid(x.hat) then filter[#filter+1]=x.hat end
    local path=util.TraceLine({start=head,endpos=hand,mask=MASK_SHOT,filter=filter})
    local src=(path.Hit or path.StartSolid) and head or hand
    local fired
    if charged then
        local ignore={}
        for _,ent in ipairs(filter) do ignore[ent]=true end
        fired=S.FireSpecial(s,{src=src,dir=(point-src):GetNormalized(),ignore=ignore},C.ammo)
    else
        fired=R.Dispatch(s.p,s.gun,src,point,filter,C.ammo,nil,C.penetrationMultiplier)
    end
    if fired then
        sound.Play(s.gun.Primary.Sound[1],src,90,100,.9)
        local fx=EffectData()
        fx:SetOrigin(src); fx:SetAngles((point-src):Angle()); fx:SetEntity(e); fx:SetScale(1)
        util.Effect('MuzzleFlash',fx,true,true)
    end
end

function R.CommandClone(s,e)
    local x=s.clone
    if not x or x.entity~=e or x.dead or x.command or CurTime()>=x.ends then return false end
    if not x.target then x.search=nil end
    local q=choose(s,x,CurTime())
    if not q then return false end
    x.command=CurTime()+.32
    x.next=0
    return true
end
function R.Confirmed(s,point,charged)
    if not s or s.removed or s.death then return end
    s.serial=((s.serial or 0)+1)%256
    R.Sync(s)
    local x=s.clone
    if not x or x.dead or x.command or not IsValid(x.entity) or CurTime()>=x.ends then return end
    if not point then
        local hit
        point,hit=aimPoint(s)
        if hit==x.entity then return end -- wait for the real physical contact
    end
    echo(s,x,point,charged)
end

function R.Contact(w,data)
    local tr=data.Trace
    local owner=R.owners[data.Attacker]
    if owner and owner.firing and w==owner.gun and tr and not owner.confirmed then
        owner.confirmed=tr.HitPos
    end
    if not tr then return end
    if owner and owner.firing and w==owner.gun and owner.clone and tr.Entity==owner.clone.entity then
        R.CommandClone(owner,tr.Entity)
    end
end
function R.Actors(s,t)
    local x=s.clone
    if x then
        if x.dead then
            if t>=x.ends then
                R.CorpseBlast(s,IsValid(x.rag) and x.rag:WorldSpaceCenter() or x.center)
                removeClone(s); R.Sync(s)
            end
        elseif (t>=x.ends and not x.command) or not IsValid(x.entity) or not IsValid(s.gun) then removeClone(s); R.Sync(s)
        elseif t>=x.next and R.actorBudget>0 then
            R.actorBudget=R.actorBudget-1; x.next=t+.065
            local point,hit=aimPoint(s)
            if x.command then
                if not candidate(s,x.target) then x.command=nil; x.target=nil; return end
                point=torso(x.target)
                pose(s,x,point)
                local yaw=(point-x.entity:GetPos()):Angle().y
                if t>=x.command or math.abs(math.AngleDifference(yaw,x.yaw or yaw))<6 then
                    local center=x.entity:WorldSpaceCenter()
                    echo(s,x,point,false)
                    if s.clone==x then removeClone(s); R.CorpseBlast(s,center); R.Sync(s,R.cue.shatter) end
                end
            else
                local aim=0
                if hit==x.entity and S.Held(s.p)==s.gun then
                    local q=choose(s,x,t)
                    aim=q and 2 or 1
                    if q then point=torso(q) end
                else x.target=nil; x.search=nil end
                if (x.aim or 0)~=aim then x.aim=aim; R.Sync(s) end
                pose(s,x,point)
            end
        end
    end
end
