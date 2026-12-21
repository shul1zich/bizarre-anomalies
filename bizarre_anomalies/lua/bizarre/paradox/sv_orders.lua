local P,S=BZ.Paradox,BZ.Schultz
local O={FOLLOW=1,HOLD=2,MOVE=3,HUNT=4,ENGAGE=5,MIMIC=6}
P.O=O
local function releasePose(x)
    if x.carry and x.carry.pose and IsValid(x.e) then
        x.e:SetNWFloat('BZ.PP.DownEnd',0)
        x.e:SetNetVar('BZ.PP.Down',false)
    end
end
function P.Retarget(x,target,order,point)
    releasePose(x)
    x.order=order or (target and O.HUNT or O.MIMIC)
    x.target=target; x.point=point; x.warn=nil
    x.identity=nil; x.carry=nil; x.escape=nil; x.escapeFrom=nil; x.leg=nil; x.low=nil; x.aimPitch=nil
    x.firing=nil; x.burst=nil; x.reload=nil; x.nextShot=nil; x.rounds=0; x.sight=nil
    x.glance=0; x.visual=0; x.loadout=nil; x.followCheck=nil
    P.ClearPath(x)
    if IsValid(x.e) then
        x.e:SetNWFloat('BZ.PP.Fuse',0)
        x.e:SetNWBool('BZ.PP.Aiming',x.order==O.ENGAGE)
        x.base=x.e:GetAngles().y
    end
    x.s.dirty=true
end
function P.Command(x,action)
    local target,point
    if action==O.HUNT or action==O.ENGAGE or action==O.MOVE then
        local other,tr=P.Aim(x.s.p,true)
        if action==O.MOVE then
            if not tr.Hit or tr.HitSky or tr.StartSolid or other or not tr.HitNormal
                or tr.HitNormal.z<.65 or not util.IsInWorld(tr.HitPos) then return false,'space' end
            point=tr.HitPos+Vector(0,0,1)
            local test=util.TraceHull({start=point,endpos=point,filter=x.e,mins=P.mins,maxs=P.maxs,mask=MASK_PLAYERSOLID})
            if test.StartSolid or test.Hit then return false,'space' end
        else
            target=other
            if not target or P.Protected(target) then return false,'target' end
        end
    end
    P.Retarget(x,target,action,point)
    return true
end

-- Cache the visual loadout, never a playable weapon or a real clip.
local holdTypes={ar2='AR2',smg='SMG1',shotgun='SHOTGUN',crossbow='CROSSBOW',
    revolver='REVOLVER',pistol='PISTOL',knife='KNIFE',melee='MELEE',grenade='GRENADE'}
function P.Dress(x,weapon)
    local w=weapon or S.Held(x.original)
    local gun=S.Kind(w)=='gun'
    local proxy=x.order==O.ENGAGE and not gun
    local key=proxy and 'prop' or IsValid(w) and w or false
    if x.loadout==key then return end
    x.loadout=key
    local e=x.e
    local model=proxy and 'models/weapons/w_pistol.mdl' or IsValid(w) and (w.WorldModelFake or w.WorldModel)
    if not isstring(model) or model=='' or not util.IsValidModel(model) or not proxy and w:GetClass()==S.C.hands then
        e:SetNWString('BZ.PP.Model',''); x.hold=nil; x.gun=false; return
    end
    if proxy then w={Primary={}} end
    local offset,rot=w.WorldPos or vector_origin,w.WorldAng or angle_zero
    if w.WorldModelFake and w.FakePos and w.FakeAng then
        rot=Angle(rot.p,rot.y,rot.r)
        rot:RotateAroundAxis(rot:Forward(),180)
        offset,rot=LocalToWorld(w.FakePos,w.FakeAng,offset,rot)
    end
    local primary=w.Primary or {}
    local sound=primary.Sound
    if istable(sound) then sound=sound[1] end
    if not isstring(sound) or sound=='' then sound='weapons/pistol/pistol_fire2.wav' end
    e:SetNWVector('BZ.PP.Offset',offset)
    e:SetNWAngle('BZ.PP.Angle',rot)
    e:SetNWFloat('BZ.PP.Scale',w.FakeScale or 1)
    e:SetNWString('BZ.PP.Groups',isstring(w.FakeBodyGroups) and w.FakeBodyGroups or '')
    e:SetNWString('BZ.PP.Model',model)
    e:SetNWString('BZ.PP.Muzzle',isstring(w.FakeAttachment) and w.FakeAttachment or 'muzzle')
    e:SetNWString('BZ.PP.Eject',isstring(w.FakeEjectBrassATT) and w.FakeEjectBrassATT or 'ejectbrass')
    e:SetNWBool('BZ.PP.Rifle',w.LHandPos~=nil and w.LHandPos~=false)
    e:SetNWVector('BZ.PP.Grip',isvector(w.LHPos) and w.LHPos or Vector(13,4,-3))
    local h=not proxy and w:GetHoldType() or 'pistol'
    x.hold=holdTypes[h] or (gun and (w.LHandPos and 'AR2' or 'PISTOL') or 'MELEE')
    if gun and w.LHandPos and h=='rpg' then x.hold='AR2' end
    x.gun=gun or proxy
    x.report=sound
    x.mag=math.Clamp(tonumber(primary.ClipSize) or 12,2,30)
    x.delay=math.Clamp(tonumber(primary.Wait or primary.Delay) or .18,.105,.65)
    x.reloadTime=math.Clamp(tonumber(w.ReloadTime) or 1.65,1,3.8)
end

-- Only a PAS effect packet. Nothing in this path invokes a weapon method
-- that can fire, debit, reload, create a projectile or cause damage.
local function cue(x,reload,duration)
    net.Start('bz_pp_fire')
    net.WriteEntity(x.e); net.WriteBool(reload); net.WriteFloat(duration)
    net.WriteUInt(x.serial,16)
    if not reload then net.WriteString(x.report) end
    net.SendPAS(x.e:GetPos())
end
local function fire(x,t)
    if not x.gun or t<(x.nextShot or 0) then return end
    if x.rounds>=x.mag then
        x.rounds=0; x.burst=0; x.reload=t+x.reloadTime
        x.nextShot=x.reload; cue(x,true,x.reloadTime)
        return
    end
    if not x.burst or x.burst==0 then x.burst=math.random(2,5) end
    x.burst=x.burst-1; x.rounds=x.rounds+1
    x.nextShot=t+x.delay+(x.burst==0 and math.Rand(.36,.77) or 0)
    cue(x,false,x.delay)
end
function P.Capture(p,plan,t)
    local body=BZ.Body(p)
    local v=body:GetVelocity()
    local velocity=Vector(v.x,v.y,0)
    local gun=S.Held(p)
    local reload=IsValid(gun) and isnumber(gun.reload) and gun.reload>t and gun.reload-t
    local recent=IsValid(gun) and isfunction(gun.LastShootTime) and t-gun:LastShootTime()<.18
    -- Capture *before* FakeUp removes the old body. No absolute coordinates
    -- or new physical ragdoll are needed to reproduce this pose.
    local pose
    if plan.rag and body:GetModel()==p:GetModel() then
        for i=0,math.min(24,body:GetPhysicsObjectCount())-1 do
            local bone=body:TranslatePhysBoneToBone(i)
            local mat=bone>=0 and body:GetBoneMatrix(bone)
            if mat then
                pose=pose or {}
                pose[bone]={mat:GetTranslation()-plan.old,mat:GetAngles()}
            end
        end
    end
    return {pose=pose,view=plan.view,seq=plan.seq,cycle=plan.cycle,low=plan.rag or p:Crouching(),rag=plan.rag,
        pace=p:GetPlaybackRate(),velocity=velocity,gun=gun,reload=reload,
        shooting=p:KeyDown(IN_ATTACK) or recent,zoom=p:KeyDown(IN_ATTACK2)}
end
function P.Continue(x,c,t)
    P.Retarget(x,nil)
    x.carry=c; x.identity=t+P.C.swap.identity
    local e=x.e
    x.velocity=c.velocity; x.low=c.low; x.face=c.view.y; x.crouch=c.low and 1 or 0
    x.escapeYaw=c.velocity:Length2D()>1 and c.velocity:Angle().y or c.view.y
    x.escapeFrom=e:GetPos()-c.velocity:GetNormalized()*165
    x.base=c.view.y; x.aimPitch=-c.view.p; x.tilt=x.aimPitch; x.turn=0
    x.sequence=not c.rag and c.seq or nil; x.seq=nil
    e:SetAngles(Angle(0,x.base,0))
    P.Dress(x,c.gun)
    e:SetNWBool('BZ.PP.Aiming',x.gun and (c.shooting or c.zoom) or false)
    if c.pose and e.SetNetVar and e:GetModel()==x.s.p:GetModel() then
        local recipients=RecipientFilter()
        recipients:AddPVS(e:GetPos()); recipients:AddPlayer(x.s.p)
        e:SetNetVar('BZ.PP.Down',c.pose,recipients)
        e:SetNWFloat('BZ.PP.DownEnd',x.identity)
    else c.pose=nil end
    if not c.rag then
        for _,name in ipairs({'head_yaw','aim_yaw','move_x','move_y','body_yaw','duck'}) do
            e:SetPoseParameter(name,x.s.p:GetPoseParameter(name) or 0)
        end
        e:ResetSequence(c.seq); e:SetCycle(c.cycle); e:SetPlaybackRate(c.pace)
    else P.Rest(x,0,x.base,x.aimPitch,true) end
    if c.velocity:Length2D()>6 then e.loco:SetVelocity(c.velocity) end
    if c.reload and x.gun then
        x.nextShot=t+c.reload
        cue(x,true,math.min(3.8,c.reload))
    end
end
local function echo(x,t,dt)
    local c=x.carry
    if t>=x.identity then
        releasePose(x)
        x.identity=nil; x.carry=nil; x.aimPitch=nil; x.low=nil
        x.firing=nil; x.s.dirty=true; x.glance=0
        x.e:SetNWBool('BZ.PP.Aiming',false)
        if c.velocity:Length2D()>45 then
            x.escape=t+math.Rand(2.4,4.4); x.point=P.Cover(x,false)
            P.ClearPath(x)
        else x.base=x.e:GetAngles().y end
        return false
    end
    local speed=c.velocity:Length2D()
    x.firing=x.gun and (c.shooting or c.zoom)
    if speed>6 then
        if not x.leg then x.leg=P.Cover(x,true) end
        if P.Travel(x,x.leg,t,dt,speed,10,c.view.y) then x.leg=nil end
    else P.Rest(x,dt,c.view.y,x.aimPitch,c.low) end
    if c.shooting and not c.reload then fire(x,t) end
    return true
end
local function follow(x,t,dt)
    local owner=BZ.Body(x.s.p)
    local vel=owner:GetVelocity()
    local pace=vel:Length2D()
    local yaw=pace>30 and vel:Angle().y or x.s.p:EyeAngles().y
    local offset=Angle(0,yaw+(x.slot==1 and 152 or -152),0):Forward()*84
    local goal=owner:GetPos()+offset
    -- A formation offset can be behind a wall or off the landing.
    -- In a tight doorway follow the leader's own route instead.
    if not x.followCheck or t>=x.followCheck then
        x.followCheck=t+.35
        x.singleFile=not P.OnMesh(goal)
        if not x.singleFile and P.traces>0 then
            P.traces=P.traces-1
            local tr=util.TraceHull({start=owner:GetPos()+Vector(0,0,4),endpos=goal+Vector(0,0,4),
                filter={owner,x.s.p,x.e},mins=P.mins,maxs=P.maxs,mask=MASK_PLAYERSOLID})
            x.singleFile=tr.Hit or tr.StartSolid
        end
    end
    local distance=x.singleFile and 56 or 12
    if x.singleFile then goal=owner:GetPos() end
    local delta=(x.e:GetPos()-goal):Length2D()
    local limit=math.max(pace,x.speed)
    local speed=math.min(limit,pace+math.max(0,delta-distance-4)*2)
    if math.abs(goal.z-x.e:GetPos().z)<24 and (delta<distance+7 or pace<5 and delta<distance+21) then P.Rest(x,dt,yaw); return end
    P.Travel(x,goal,t,dt,math.max(42,speed),distance)
end
local function engage(x,t,dt)
    local b=BZ.Body(x.target)
    local src=x.e:GetPos()+Vector(0,0,56)
    local aim=b:WorldSpaceCenter()
    local delta=aim-src
    local ang=delta:Angle()
    if t>=(x.sight or 0) then
        if P.traces<1 then return end
        P.traces=P.traces-1
        local tr=util.TraceLine({start=src,endpos=aim,mask=MASK_SHOT,filter={x.e,b,x.target}})
        x.visible=not tr.Hit and not tr.StartSolid; x.sight=t+.12
    end
    x.firing=true
    x.aimPitch=math.Clamp(-ang.p,-55,55)
    local reload=t<(x.reload or 0)
    if not x.visible or delta:Length2D()>750 then
        P.Travel(x,b:GetPos(),t,dt,x.speed,48,ang.y)
    else P.Rest(x,dt,ang.y,x.aimPitch,reload) end
    if x.visible and not reload and math.abs(math.AngleDifference(ang.y,x.e:GetAngles().y))<12 then fire(x,t) end
end
local function idle(x,t,dt)
    if t>=x.glance then
        x.glance=t+math.Rand(1.2,3.8)
        x.look=math.Rand(-47,47); x.pitch=math.Rand(-11,11)
        x.yaw=x.base+math.Rand(-32,32)
    end
    if t>=x.duck then
        x.duck=t+math.Rand(6,10); x.up=t+math.Rand(1.1,2.4)
    end
    P.Rest(x,dt,x.yaw,x.pitch,t<x.up,x.look)
end
function P.Behave(x,t,dt)
    if x.identity and echo(x,t,dt) then return end
    if t>=(x.visual or 0) then P.Dress(x); x.visual=t+.25 end
    if x.escape then
        local pace=math.min(x.speed,math.max(0,x.escape-t)*920)
        if t>=x.escape or P.Travel(x,x.point,t,dt,pace,16) then
            x.base=x.e:GetAngles().y
            P.Retarget(x,nil)
        end
    elseif x.order==O.FOLLOW then follow(x,t,dt)
    elseif x.order==O.HOLD then P.Rest(x,dt,x.base)
    elseif x.order==O.MOVE then
        if P.Travel(x,x.point,t,dt,x.speed,13) then P.Retarget(x,nil,O.HOLD) end
    elseif x.order==O.ENGAGE then engage(x,t,dt)
    else idle(x,t,dt) end
end
