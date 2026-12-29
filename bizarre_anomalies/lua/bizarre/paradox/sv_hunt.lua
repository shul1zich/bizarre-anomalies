local P,S=BZ.Paradox,BZ.Schultz
local C=P.C.double
local up=Vector(0,0,1)
-- Match both sides of the native SWEP -> projectile contract. In
-- particular, several non-frags also derive from weapon_hg_grenade_tpik.
local types={
    weapon_hg_grenade_tpik='ent_hg_grenade_m67',
    weapon_hg_f1_tpik='ent_hg_grenade',
    weapon_hg_rgd_tpik='ent_hg_grenade_rgd5',
    weapon_hg_type59_tpik='ent_hg_grenade_type59',
    weapon_hg_hl2nade_tpik='ent_hg_grenade_hl2grenade',
    weapon_hg_pipebomb_tpik='ent_hg_grenade_pipebomb',
    weapon_hg_flashbang_tpik='ent_hg_grenade_flashbang',
    -- Optional WFA packs. Exact pairs keep smoke/charges out.
    weapon_hg_flaszarya_tpik='ent_hg_grenade_zarya',
    weapon_hg_rgogr_tpik='ent_hg_grenade_impactrgo',
    weapon_hg_mk2_tpik='ent_hg_grenade_mk2gren',
    weapon_hg_stilya_tpik='ent_hg_grenade_steilhandgren',
    weapon_hg_eihandgranat_tpik='ent_hg_grenade_eihandgren',
    weapon_hg_gebalteladung_tpik='ent_hg_grenade_gebalteladun',
    weapon_hg_rpg40='ent_hg_grenade_rpg40'
}
local kinds={}
for _,projectile in pairs(types) do
    kinds[projectile]=(projectile==types.weapon_hg_flashbang_tpik or projectile==types.weapon_hg_flaszarya_tpik) and 2 or 1
end
local function ready(w,t)
    -- ResetThrow leaves Thrower behind. The pin, spoon, throw animation
    -- and trap state determine safety, not that stale player reference.
    return not w.ReadyToThrow and not w.InThrowing and not w.SpoonTime
        and not w.TrappingRN and not w.ReadyToTrap and not w:GetNWBool('PlacedTrap',false)
        and (w.CoolDown or 0)<=t and (w.ReloadCD or 0)<=t
        and w.GetShowPin and w:GetShowPin() and w.GetShowGrenade and w:GetShowGrenade() and (not w.GetShowSpoon or w:GetShowSpoon())
        and scripted_ents.GetStored(w.ENT) and isstring(w.WorldModel) and w.WorldModel~=''
end
function P.GiveGrenade(x,kind)
    if x.dead or x.inv or x.dive or x.identity or x.releasing or not IsValid(x.e)
        or (kind~=1 and kind~=2) then return false,'busy' end
    if x.grenade then return false,'loaded' end
    local p=x.s.p
    local active,t=p:GetActiveWeapon(),CurTime()
    local choice,found
    for _,w in ipairs(p:GetWeapons()) do
        if IsValid(w) and kinds[w.ENT]==kind and w:GetOwner()==p and (w.count or 0)>=1 then
            if (types[w:GetClass()] or types[w.Base])==w.ENT then
                found=true
                if ready(w,t) then
                    choice=w
                    if w==active then break end
                elseif w==active then return false,'pin' end
            end
        end
    end
    if not choice then return false,found and 'pin' or 'noGrenade' end
    -- Z-City stacks grenades on the owned SWEP, not in an ammo pool.
    -- Debit before equipment callbacks can run. Never strip a different
    -- weapon just because it has the same class as the transferred one.
    local w=choice
    local class=w:GetClass()
    local item={kind=kind,class=w.ENT,model=w.WorldModel,offset=w.HoldPos,angle=w.HoldAng}
    w.count=w.count-1
    x.grenade=item
    if w.count==0 then
        local inv=p.inventory or p:GetNetVar('Inventory')
        local weapons=inv and inv.Weapons
        if weapons and (weapons[class]==w or weapons[class] and not IsValid(weapons[class])) then
            weapons[class]=nil
            p:SetNetVar('Inventory',inv)
        end
        if w.RemoveFake then w:RemoveFake() end
        if active==w then p:SelectWeapon(S.C.hands) end
        if IsValid(w) then
            if p.GetWeapon and p:GetWeapon(class)==w then p:StripWeapon(class)
            else w:Remove() end
        end
    end
    -- A pending kick against a person must not steal this attack. Door
    -- kicks still work, and a knockdown already applied stays applied.
    if x.kick and not x.kick.done and IsValid(x.kick.target) and x.kick.target:IsPlayer() then
        x.kick=nil; x.sequence=nil; x.e:SetNWFloat('BZ.PP.Kick',0)
    end
    x.s.dirty=true
    P.Dress(x)
    return true,kind==1 and 'fragGiven' or 'flashGiven'
end

-- Keep live releases out of occupied hulls. Death has one opportunity
-- only: perform a bounded local sweep even if navigation used its budget.
local shell=Vector(3,3,3)
local function clearPoint(x,body,hand,dir,dying)
    local side=Vector(-dir.y,dir.x,0)
    local start=body:WorldSpaceCenter()
    local filter={body,x.e}
    local offsets={side*12+up*8,up*19-side*13,up*31,-dir*16+up*12}
    if dying then table.insert(offsets,1,vector_origin) end
    for _,offset in ipairs(offsets) do
        if not dying and P.traces<2 then return end
        local pos=hand+offset
        if not dying then P.traces=P.traces-1 end
        local path=util.TraceHull({start=start,endpos=pos,mins=-shell,maxs=shell,filter=filter,mask=MASK_SOLID})
        if not path.StartSolid and not path.Hit then
            if not dying then P.traces=P.traces-1 end
            local room=util.TraceHull({start=pos,endpos=pos,mins=-shell,maxs=shell,mask=MASK_SHOT})
            if not room.StartSolid and not room.Hit then return pos end
        end
    end
    if dying then
        -- The dead carrier is about to become debris. In tight quarters
        -- retract along the wrist line rather than crossing a closed door.
        local tr=util.TraceHull({start=start,endpos=hand,mins=-shell,maxs=shell,mask=MASK_SOLID,filter=filter})
        if not tr.StartSolid and not tr.AllSolid then
            return tr.Hit and LerpVector(math.max(0,(tr.Fraction or 0)-.06),start,hand) or hand
        end
        local room=util.TraceHull({start=hand,endpos=hand,mins=-shell,maxs=shell,mask=MASK_SOLID,filter=filter})
        if not room.StartSolid and not room.Hit then return hand end
    end
end
local function release(x,d,t,dying)
    local g=x.grenade
    if not g or x.releasing or not dying and (d and d.released or t<(x.releaseRetry or 0)) then return end
    local body=d and d.rag or x.e
    local dir=d and d.dir or body:GetForward()
    local hand
    if d and IsValid(d.hand) then
        hand=d.hand:GetPos()
    else
        local bone=body:LookupBone('ValveBiped.Bip01_R_Hand')
        local matrix=bone and body:GetBoneMatrix(bone)
        hand=matrix and matrix:GetTranslation()
        if not hand or hand:DistToSqr(body:WorldSpaceCenter())>72^2 then
            hand=d and body:WorldSpaceCenter() or body:WorldSpaceCenter()+dir*19
        end
    end
    x.releaseRetry=t+.24
    local pos=clearPoint(x,body,hand,dir,dying)
    if not pos then return end
    local velocity
    if d then
        local root=IsValid(d.torso) and d.torso or body:GetPhysicsObject()
        velocity=d.impactVelocity or IsValid(root) and root:GetVelocity() or body:GetVelocity()
    else
        velocity=body.loco:GetVelocity()
        if dying and velocity:LengthSqr()<1 then velocity=body:GetVelocity() end
        -- Source may already have zeroed locomotion by OnKilled. Only
        -- trust a recent animation sample in that particular case.
        if dying and velocity:LengthSqr()<1 and x.velocity and (x.drive or body:Health()<=0)
            and t-(x.animationTime or -1) < .15 then velocity=x.velocity end
    end
    -- One committed native entity per paid item, even if Spawn/Arm
    -- invokes other addons synchronously. On failure keep the cargo.
    x.releasing=true
    x.grenade=nil
    local ent
    local ok,armed=pcall(function()
        ent=ents.Create(g.class)
        if not IsValid(ent) then return end
        local owner=x.s.p
        ent:SetOwner(owner)
        ent.owner=owner; ent.owner2=owner; ent.Owner=owner; ent.shouldBoom=true
        ent.team=owner:Team(); ent.steamid=owner:SteamID()
        ent:SetAngles(dir:Angle()); ent:SetPos(pos); ent:Spawn()
        if not IsValid(ent) or not ent.Explode or not isnumber(ent.timeToBoom) then return end
        local ph=ent:GetPhysicsObject()
        if not IsValid(ph) then return end
        ph:SetVelocity(velocity)
        -- These paid projectiles must fire once. Keep the native cleanup
        -- inside PoopBomb (Combine trail and Pipe-Bomb loop), discard only
        -- its random dud result. Never modify the registered entity class.
        local nativeCheck=ent.PoopBomb
        if nativeCheck then
            ent.PoopBomb=function(self)
                nativeCheck(self)
                return false
            end
        end
        local fuse=t-ent.timeToBoom+C.warning
        if g.kind==2 then
            if not ent.Arm then return end
            ent:Arm(fuse)
        else
            -- Same timer path as the native TPIK throw. No synthetic blast.
            ent.timer=fuse
            ent:EmitSound('weapons/m67/handling/m67_pinpull.wav',65)
        end
        return ent.timer~=nil
    end)
    x.releasing=nil
    if not ok or not armed then
        if IsValid(ent) then ent:Remove() end
        if not x.dead then x.grenade=g end
        if not ok then ErrorNoHalt('[PARALLEL] grenade '..tostring(armed)..'\n') end
        return
    end
    x.s.dirty=true; x.releaseRetry=nil
    if d then d.released=true end
    if not x.dead and IsValid(x.e) then P.Dress(x) end
end
function P.DropCargo(x)
    local d=x.dive
    if d and not IsValid(d.rag) then d=nil end
    release(x,d,CurTime(),true)
end

local function knock(p,dir,dive)
    if not S.Live(p) or p:InVehicle() or P.Protected(p) then return end
    local standing=BZ.Body(p)==p
    if standing then
        p:SetVelocity(dir*150)
        if dive or math.random(5)>1 then hg.Fake(p) end
    end
    local b=BZ.Body(p)
    if b~=p then
        local root=b:GetPhysicsObject()
        if IsValid(root) and root:IsMotionEnabled() then root:ApplyForceCenter(dir*root:GetMass()*150) end
        return standing and b==p.FakeRagdoll and b:IsRagdoll()
    end
end

-- The Z-City leg sequence is an external animation on some models.
-- A client-side leg pose covers those that don't embed the sequence.
function P.Kick(x,target,t)
    if x.grenade and target:IsPlayer() then return end
    if x.kick or t<(x.kickAt or 0) or not x.e.loco:IsOnGround() then return end
    local e=x.e
    x.kickAt=t+C.kickCD
    local seq=e:LookupSequence('kick_pistol_base')
    x.kick={hit=t+.33,ends=t+.70,target=target,sequence=seq>=0}
    if seq>=0 then
        e:ResetSequence(seq); e:SetCycle(0); e:SetPlaybackRate(1); x.sequence=nil
    else e:SetNWFloat('BZ.PP.Kick',t+.70) end
    e:EmitSound('player/clothes_generic_foley_0'..math.random(1,5)..'.wav',65)
end
local foot=Vector(5,5,5)
function P.StepKick(x,t)
    local k=x.kick
    if not k then return end
    if not IsValid(k.target) then x.kick=nil; return end
    if t>=k.ends then
        x.kick=nil
        if IsValid(k.fell) and x.target==k.target and BZ.Body(k.target)==k.fell then
            P.Laugh(x,k.fell,t)
        end
        return
    end
    if k.done or t<k.hit then return end
    k.done=true
    local e=x.e
    if not e.loco:IsOnGround() then return end
    local src=e:WorldSpaceCenter()
    local dir=e:GetForward()
    local tr=util.TraceHull({start=src,endpos=src+dir*82,mins=-foot,maxs=foot,filter=P.PanelFilter(x),mask=MASK_SHOT})
    if tr.StartSolid or not tr.Hit or not IsValid(tr.Entity) then return end
    if k.target:IsPlayer() then
        if x.grenade or k.target~=x.target or tr.Entity~=BZ.Body(k.target) then return end
        if BZ.Inverse and BZ.Inverse.BlockAction(k.target,1,tr.HitPos) then return end
        k.fell=knock(k.target,dir,false) and k.target.FakeRagdoll or nil
    elseif tr.Entity==k.target then P.StrikeDoor(x,tr,t)
    else return end
    e:EmitSound('player/shove_0'..math.random(1,5)..'.wav',65)
end

local function part(rag,name)
    local i=rag:LookupBone('ValveBiped.Bip01_'..name)
    local j=i and rag:TranslateBoneToPhysBone(i)
    if j and j>=0 then return rag:GetPhysicsObjectNum(j) end
end
local function startDive(x,t,dir)
    local e=x.e
    local rag=ents.Create('prop_ragdoll')
    if not IsValid(rag) then return false end
    local d={rag=rag,dir=dir,target=x.target,release=t+.68,stand=t+1.25,widen=t+2.35}
    x.dive=d
    rag.dontPickup=true
    rag:SetModel(e:GetModel()); rag:SetPos(e:GetPos()); rag:SetAngles(e:GetAngles())
    rag:Spawn()
    if not IsValid(rag) or not IsValid(rag:GetPhysicsObject()) then
        P.EndDive(x)
        return false
    end
    P.ClearPath(x)
    e.loco:SetVelocity(vector_origin)
    e:SetNotSolid(true); e:DrawShadow(false)
    e:SetNWEntity('BZ.PP.Dive',rag)
    rag:SetCollisionGroup(COLLISION_GROUP_NONE)
    rag:SetNWBool('BZ.PP.Grin',true)
    rag.BZParallel=x
    P.CopyAppearance(rag,e)
    P.PoseRag(e,rag,dir*400+up*92)
    d.torso=part(rag,'Spine2')
    d.hand=part(rag,'R_Hand'); d.left=part(rag,'L_Hand')
    -- Match hg_divejump's 400-unit horizontal launch. hg.Fake requires
    -- a player, so only the struck player uses it. No fake player owner.
    for i=0,rag:GetPhysicsObjectCount()-1 do
        local ph=rag:GetPhysicsObjectNum(i)
        if IsValid(ph) then
            local arm=ph==d.hand or ph==d.left
            ph:SetVelocity(dir*(arm and 585 or ph==d.torso and 448 or 385)+up*(arm and 60 or 108))
            ph:Wake()
        end
    end
    if IsValid(d.torso) then d.torso:AddAngleVelocity(Vector(0,0,-130)) end
    d.last=rag:WorldSpaceCenter()
    d.rightPos=IsValid(d.hand) and d.hand:GetPos()
    d.leftPos=IsValid(d.left) and d.left:GetPos()
    d.filter={rag,e}
    d.cb=rag:AddCallback('PhysicsCollide',function(_,data)
        -- Defer changes to the next decision step, outside VPhysics.
        if not d.released and not d.contact and data.Speed>75 and S.Live(d.target)
            and data.HitEntity==BZ.Body(d.target) then
            d.contact=true
            d.impactVelocity=data.OurOldVelocity
        end
    end)
    x.diveAt=t+math.Rand(C.diveMin,C.diveMax)
    x.s.dirty=true
    return true
end
function P.EndDive(x)
    local d=x.dive
    if not d then return end
    x.dive=nil; x.runup=nil; x.s.dirty=true
    if IsValid(d.rag) then
        d.rag.BZParallel=nil
        if d.cb then d.rag:RemoveCallback('PhysicsCollide',d.cb) end
        d.rag:Remove()
    end
    if IsValid(x.e) then
        x.e:SetNWEntity('BZ.PP.Dive',NULL)
        x.e:DrawShadow(true); x.e:SetNotSolid(false)
    end
end
local function getUp(x,d,pos,t)
    local e=x.e
    if IsValid(d.rag) and e.SetNetVar then
        local pose={}
        for i=0,math.min(24,d.rag:GetPhysicsObjectCount()-1) do
            local bone=d.rag:TranslatePhysBoneToBone(i)
            local ph=d.rag:GetPhysicsObjectNum(i)
            if bone>=0 and IsValid(ph) and ph:GetPos():DistToSqr(pos)<110^2 then
                pose[bone]={ph:GetPos()-pos,ph:GetAngles()}
            end
        end
        if next(pose) then
            local filter=RecipientFilter(); filter:AddPVS(pos); filter:AddPlayer(x.s.p)
            e:SetNetVar('BZ.PP.Down',pose,filter)
            e:SetNWFloat('BZ.PP.DownEnd',t+.64)
            x.rising=t+.64
        end
    end
    P.EndDive(x)
    e:SetPos(pos); x.low=true
end
local function stretch(ph,d,side)
    if not IsValid(ph) then return end
    local aim=d.torso:GetPos()+d.dir*27+Vector(-d.dir.y,d.dir.x,0)*side+up*4
    local err=aim-ph:GetPos()
    if err:LengthSqr()<75^2 then ph:SetVelocity(d.torso:GetVelocity()+err*8) end
end
local function crossed(d,from,to,body)
    if not from or not to or from:DistToSqr(to)<=16 then return false end
    local tr=util.TraceHull({start=from,endpos=to,filter=d.filter,mins=-foot,maxs=foot,mask=MASK_SHOT})
    return not tr.StartSolid and tr.Entity==body
end
function P.StepDive(x,t)
    local d=x.dive
    local rag=d.rag
    if not IsValid(rag) then P.EndDive(x); return end
    local pos=rag:WorldSpaceCenter()
    if not d.released and x.target==d.target and S.Live(x.target) and not P.Protected(x.target) and not P.Protected(x.s.p) then
        if IsValid(d.torso) then stretch(d.hand,d,10); stretch(d.left,d,-10) end
        local body=BZ.Body(x.target)
        -- Some collision groups skip player/ragdoll touch callbacks.
        -- Sweep only the volume actually travelled, stopping on first hit.
        local right=IsValid(d.hand) and d.hand:GetPos()
        local left=IsValid(d.left) and d.left:GetPos()
        local hit=d.contact or crossed(d,d.last,pos,body)
            or crossed(d,d.rightPos,right,body) or crossed(d,d.leftPos,left,body)
        d.rightPos,d.leftPos=right,left
        if hit then
            local ray=util.TraceLine({start=pos,endpos=body:WorldSpaceCenter(),filter={rag,x.e,body,x.target},mask=MASK_SHOT})
            if not ray.Hit and not ray.StartSolid then
                release(x,d,t); d.released=true
                knock(x.target,d.dir,true)
            end
            d.contact=nil; d.impactVelocity=nil
        end
        if t>=d.release then release(x,d,t); d.released=true end
    else d.released=true end
    d.last=pos
    if t<d.stand then return end
    local wide=t>=d.widen
    local landing=P.Landing(x,wide)
    if landing then getUp(x,d,landing,t)
    else
        -- An occupied doorway can clear. Keep the same vulnerable body
        -- and retry near it, never back at the launch point.
        d.stand=t+(wide and P.C.retry or .24)
    end
end
function P.Hunt(x,t,dt,b)
    local e=x.e
    local delta=b:WorldSpaceCenter()-e:WorldSpaceCenter()
    local dir=Vector(delta.x,delta.y,0):GetNormalized()
    local dist=delta:Length2D()
    local toward=e.loco:GetVelocity():Dot(dir)
    local facing=e:GetForward():Dot(dir)>.78
    local close=math.abs(delta.z)<40
    if x.kick then
        P.Rest(x,dt,(x.kick.target:WorldSpaceCenter()-e:WorldSpaceCenter()):Angle().y)
        return
    end
    -- If there was no room to dive, let go at the hand instead of
    -- repeatedly backing away or kicking with a loaded cargo slot.
    if close and dist<72 and P.traces>0 then
        P.traces=P.traces-1
        local tr=util.TraceLine({start=e:WorldSpaceCenter(),endpos=b:WorldSpaceCenter(),
            filter={e,b,x.target},mask=MASK_SHOT})
        if tr.Hit or tr.StartSolid then return P.Chase(x,x.target,t,dt) end
        x.runup=nil
        local loaded=x.grenade~=nil
        if loaded and facing and e.loco:IsOnGround() then release(x,nil,t) end
        P.Rest(x,dt,delta:Angle().y)
        if not loaded and facing and b==x.target then P.Kick(x,x.target,t) end
        return
    end
    if toward>115 and facing then x.runup=x.runup or t else x.runup=nil end
    if close and x.runup and t-x.runup>=.14 and t>=(x.diveAt or 0) and dist<=C.diveDistance
        and e.loco:IsOnGround() and P.traces>0 then
        P.traces=P.traces-1
        local tr=util.TraceHull({start=e:WorldSpaceCenter(),endpos=b:WorldSpaceCenter(),
            filter={e,b,x.target},mins=Vector(-12,-12,-12),maxs=Vector(12,12,24),mask=MASK_PLAYERSOLID})
        if not tr.Hit and not tr.StartSolid and startDive(x,t,dir) then return end
    end
    P.Chase(x,x.target,t,dt)
end
