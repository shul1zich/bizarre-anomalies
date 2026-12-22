local P,S=BZ.Paradox,BZ.Schultz
local C=P.C.double
local up=Vector(0,0,1)
local grenades={
    {weapon_hg_grenade_tpik='ent_hg_grenade_m67',weapon_hg_f1_tpik='ent_hg_grenade',
        weapon_hg_rgd_tpik='ent_hg_grenade_rgd5',weapon_hg_type59_tpik='ent_hg_grenade_type59'},
    {weapon_hg_flashbang_tpik='ent_hg_grenade_flashbang'}
}
-- TPIK stacks live in SWEP.count. A primed weapon can throw on Holster
-- and the post-throw animation defers its debit; never touch either.
function P.GiveGrenade(x,kind)
    if x.dead or x.inv or x.dive or x.identity or not grenades[kind] then return false,'busy' end
    if x.grenade then return false,'loaded' end
    local p=x.s.p
    local found
    for _,w in ipairs(p:GetWeapons()) do
        local class=w:GetClass()
        local projectile=grenades[kind][class]
        if projectile and w.ENT==projectile and w:GetOwner()==p and (w.count or 0)>=1 then
            found=true
            if not w.ReadyToThrow and not w.InThrowing and not w.SpoonTime and not w.Thrower
                and not w:GetNWBool('PlacedTrap',false) and (w.CoolDown or 0)<=CurTime()
                and w:GetShowPin() and w:GetShowGrenade() and scripted_ents.GetStored(projectile) then
                local inv=p.inventory and p.inventory.Weapons
                x.grenade={kind=kind,class=projectile,model=w.WorldModel,
                    offset=kind==2 and w.HoldPos or nil,angle=kind==2 and w.HoldAng or nil}
                x.loadout=nil; x.visual=0; x.s.dirty=true
                w.count=w.count-1
                if w.count==0 then
                    if inv and inv[class]==w then
                        inv[class]=nil
                        p:SetNetVar('Inventory',p.inventory)
                    end
                    if p:GetActiveWeapon()==w then p:SelectWeapon(S.C.hands) end
                    w:Remove()
                end
                return true,kind==1 and 'fragGiven' or 'flashGiven'
            end
        end
    end
    return false,found and 'pin' or 'noGrenade'
end

-- Native M84 tests visibility to the grenade origin. A hand can be under
-- the torso or embedded in the floor on contact. Use a short clear arc
-- from the hand, with both a world sweep and a free endpoint.
local shell=Vector(3,3,3)
local function flashPoint(d,hand)
    local side=Vector(-d.dir.y,d.dir.x,0)
    local start=d.rag:WorldSpaceCenter()
    local filter={d.rag,d.target,BZ.Body(d.target)}
    for _,offset in ipairs({up*18+side*14,up*24-side*16,up*31,up*10-d.dir*18}) do
        local pos=hand+offset
        local path=util.TraceHull({start=start,endpos=pos,mins=-shell,maxs=shell,filter=filter,mask=MASK_SOLID})
        if not path.StartSolid and not path.Hit then
            local room=util.TraceHull({start=pos,endpos=pos,mins=-shell,maxs=shell,mask=MASK_SHOT})
            if not room.StartSolid and not room.Hit then return pos end
        end
    end
end

-- Arm at contact (or on landing after a miss). Z-City owns the actual
-- projectile, fuse, shrapnel, visibility and flashbang network effect.
local function release(x,d,t)
    if not x.grenade or d.released then return end
    d.released=true
    local g=x.grenade
    local pos=IsValid(d.hand) and d.hand:GetPos() or d.rag:WorldSpaceCenter()
    if g.kind==2 then
        pos=flashPoint(d,pos)
        if not pos then return end -- still carrying it, never spawn through a wall
    end
    local ent=ents.Create(g.class)
    if not IsValid(ent) then return end
    ent:SetOwner(x.s.p)
    ent.owner=x.s.p; ent.owner2=x.s.p; ent.shouldBoom=true
    if g.kind==2 then
        ent.Owner=x.s.p
        ent:SetAngles(d.dir:Angle())
    end
    ent:SetPos(pos); ent:Spawn()
    if not IsValid(ent) or not ent.Explode or not ent.timeToBoom or g.kind==2 and not ent.Arm then
        if IsValid(ent) then ent:Remove() end
        return
    end
    x.grenade=nil; x.s.dirty=true; x.loadout=nil
    x.e:SetNWBool('BZ.PP.Cargo',false)
    local fuse=t-ent.timeToBoom+C.warning
    local ph=ent:GetPhysicsObject()
    if g.kind==2 then
        -- Arm ejects the spoon. The inherited Think calls M84:Explode
        -- exactly once, including hg.isVisible and the flashbang packet.
        ent:Arm(fuse)
        if IsValid(ph) then ph:SetVelocity(d.dir*42+up*112) end
    else
        ent.timer=fuse
        if IsValid(ph) then ph:SetVelocity(d.dir*26) end
        ent:EmitSound('weapons/m67/handling/m67_pinpull.wav',65)
    end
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
        if k.target~=x.target or tr.Entity~=BZ.Body(k.target) then return end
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
        if data.Speed>75 and S.Live(d.target) and data.HitEntity==BZ.Body(d.target) then d.contact=true end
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
            d.contact=nil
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
    -- A carrier caught at point blank needs room to accelerate. Back up
    -- only on clear navmesh, retaining the target as the facing direction.
    if close and x.grenade and not x.runup and dist>1 and dist<100 and not x.takeoff and t>=(x.diveAt or 0)
        and t>=(x.backoff or 0) and P.traces>0 then
        x.backoff=t+3
        local dest=P.AreaAt(e:GetPos()-dir*146)
        if dest and (dest-e:GetPos()):Length2D()>105 then
            P.traces=P.traces-1
            local tr=util.TraceHull({start=e:GetPos()+up*4,endpos=dest+up*4,mins=P.mins,maxs=P.maxs,
                filter=e,mask=MASK_PLAYERSOLID})
            if not tr.Hit and not tr.StartSolid then x.takeoff=dest end
        end
    end
    if x.takeoff then
        if dist<186 and t<x.backoff-1.6 and not P.Travel(x,x.takeoff,t,dt,x.speed,12,delta:Angle().y) then
            x.runup=nil
            return
        end
        x.takeoff=nil
        P.ClearPath(x)
    end
    if close and dist<72 and P.traces>0 then
        P.traces=P.traces-1
        local tr=util.TraceLine({start=e:WorldSpaceCenter(),endpos=b:WorldSpaceCenter(),
            filter={e,b,x.target},mask=MASK_SHOT})
        if tr.Hit or tr.StartSolid then return P.Chase(x,x.target,t,dt) end
        x.runup=nil
        P.Rest(x,dt,delta:Angle().y)
        if facing and b==x.target then P.Kick(x,x.target,t) end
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
