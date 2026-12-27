local P,S=BZ.Paradox,BZ.Schultz
include('bizarre/paradox/sv_shy.lua')
local O={FOLLOW=1,HOLD=2,MOVE=3,HUNT=4,ENGAGE=5,MIMIC=6}
P.O=O
local function releasePose(x)
    if x.carry and x.carry.pose and IsValid(x.e) then
        x.e:SetNWFloat('BZ.PP.DownEnd',0)
        x.e:SetNetVar('BZ.PP.Down',false)
    end
end
function P.Retarget(x,target,order,point,mode)
    if x.inv then return end
    P.Quiet(x); x.talkAt=nil
    x.scout=nil
    x.yielding=nil; x.retreat=nil; x.panel=nil; x.front=nil; x.waitKey=nil
    x.doorOrder=nil; x.triedLane=nil; x.attempted=nil; x.openLeaf=nil; x.openCenter=nil
    x.entry=nil; x.door=nil; x.avoid=nil; x.avoidPoint=nil; x.inspect=0
    x.formation=nil; x.roam=nil; x.kick=nil; x.laugh=nil; x.runup=nil; x.releaseRetry=nil
    releasePose(x)
    x.mode=mode or P.standard
    x.order=order or (target and O.HUNT or O.MIMIC)
    if x.dive then
        x.dive.released=true
        if IsValid(x.dive.rag) then x.dive.rag:SetNWBool('BZ.PP.Grin',x.order==O.HUNT) end
    end
    x.search=x.order==O.HUNT and not target and {scan=0,wait=0} or nil
    x.target=target; x.point=point; x.warn=nil
    x.identity=nil; x.carry=nil; x.escape=nil; x.escapeFrom=nil; x.leg=nil; x.low=nil; x.aimPitch=nil
    x.firing=nil; x.burst=nil; x.reload=nil; x.nextShot=nil; x.rounds=0; x.sight=nil
    x.glance=0; x.visual=0; x.loadout=nil; x.followCheck=nil
    P.ClearPath(x)
    if IsValid(x.e) then
        x.e:SetNWFloat('BZ.PP.Fuse',0)
        x.e:SetNWFloat('BZ.PP.Kick',0)
        x.e:SetNWBool('BZ.PP.Grin',x.order==O.HUNT)
        x.e:SetNWBool('BZ.PP.Aiming',x.order==O.ENGAGE)
        x.base=x.e:GetAngles().y
    end
    x.s.dirty=true
end
function P.Command(x,action,hint)
    if not P.weaponEcho and action==O.ENGAGE then return false end
    local mode=P.variants[action]
    if mode then action=O.MIMIC end
    local target,point,panel
    if action==O.MOVE then
        local tr,door=P.MoveRay(x.s.p,x.s.slots,S.Eyes(x.s.p),hint)
        if not tr or not util.IsInWorld(tr.HitPos) then return false,'space' end
        if door then
            panel=P.DoorOrder(x,door,tr)
            if not panel then return false,'space' end
            point=panel.points[1]
        else
            point=tr.HitPos+Vector(0,0,1)
            local test=util.TraceHull({start=point,endpos=point,filter=x.e,mins=P.mins,maxs=P.maxs,mask=MASK_PLAYERSOLID})
            if test.StartSolid or test.Hit then return false,'space' end
        end
    elseif action==O.HUNT or action==O.ENGAGE then
        target=P.Aim(x.s.p,true,false)
        if not target and action~=O.HUNT or target and P.Protected(target) then return false,'target' end
    end
    P.Retarget(x,target,action,point,mode)
    x.doorOrder=panel
    return true
end

-- Cache the visual loadout, never a playable weapon or a real clip.
local holdTypes={ar2='AR2',smg='SMG1',shotgun='SHOTGUN',crossbow='CROSSBOW',
    revolver='REVOLVER',pistol='PISTOL',knife='KNIFE',melee='MELEE',grenade='GRENADE'}
function P.Dress(x,weapon)
    local w=P.weaponEcho and (weapon or S.Held(x.original)) or nil
    local carrying=x.grenade and x.order~=O.ENGAGE
    local gun=IsValid(w) and S.Kind(w)=='gun'
    local proxy=P.weaponEcho and x.order==O.ENGAGE and not gun
    local key=carrying and x.grenade or proxy and 'prop' or IsValid(w) and w or false
    if x.loadout==key then return end
    x.loadout=key
    local e=x.e
    e:SetNWBool('BZ.PP.Cargo',carrying==true)
    if carrying then
        e:SetNWString('BZ.PP.Model',x.grenade.model)
        e:SetNWVector('BZ.PP.Offset',x.grenade.offset or Vector(3,1,-1))
        e:SetNWAngle('BZ.PP.Angle',x.grenade.angle or Angle(0,0,180))
        e:SetNWFloat('BZ.PP.Scale',1); e:SetNWString('BZ.PP.Groups','')
        e:SetNWBool('BZ.PP.Rifle',false)
        x.hold='GRENADE'; x.gun=false
        return
    end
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
    if not P.weaponEcho then return end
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
    local gun=P.weaponEcho and S.Held(p) or nil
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
        shooting=P.weaponEcho and (p:KeyDown(IN_ATTACK) or recent),zoom=P.weaponEcho and p:KeyDown(IN_ATTACK2)}
end
function P.Continue(x,c,t)
    P.Retarget(x,nil)
    if x.forming then x.forming=t; x.e:SetNWFloat('BZ.PP.Assembled',t) end
    x.carry=c; x.identity=t+P.C.swap.identity
    local e=x.e
    x.velocity=c.velocity; x.low=c.low; x.face=c.view.y; x.crouch=c.low and 1 or 0
    x.escapeYaw=c.velocity:Length2D()>1 and c.velocity:Angle().y or c.view.y
    x.escapeFrom=e:GetPos()-c.velocity:GetNormalized()*165
    x.base=c.view.y; x.aimPitch=-c.view.p; x.tilt=x.aimPitch; x.turn=0
    x.sequence=P.weaponEcho and not c.rag and c.seq or nil; x.seq=nil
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
        if x.sequence then e:ResetSequence(c.seq); e:SetCycle(c.cycle); e:SetPlaybackRate(c.pace) end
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
    local leader=x.s.p
    local owner=BZ.Body(leader)
    local vel=owner:GetVelocity()
    local pace=vel:Length2D()
    if not x.formation or pace>30 then x.formation=pace>30 and vel:Angle().y or leader:EyeAngles().y end
    local yaw=x.formation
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
    if math.abs(goal.z-x.e:GetPos().z)<24 and (delta<distance+7 or pace<5 and delta<distance+21) then
        local heading=P.Look(x,S.Eyes(leader))
        P.Rest(x,dt,heading,x.aimPitch)
        return
    end
    P.Travel(x,goal,t,dt,math.max(42,speed),distance)
    P.Look(x,S.Eyes(leader))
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
-- Only the current subject gets a tracking check. A lost contact grants
-- one short walk to the last seen position, never live vision through walls.
local function eligible(x,q)
    return q~=x.s.p and S.Live(q) and not S.Hidden(q) and not P.Protected(q)
end
local function contact(x,q,src)
    local dest=S.Eyes(q)
    if src:DistToSqr(dest)>(x.mode==P.shy and 920 or 640)^2 then return false end
    P.traces=P.traces-1
    local tr=util.TraceLine({start=src,endpos=dest,filter={x.e,q,BZ.Body(q)},mask=MASK_VISIBLE})
    return not tr.Hit and not tr.StartSolid
end
local function forget(x,m,t)
    m.bypass=nil; m.cutoff=nil; m.weave=nil; m.pressure=nil; m.dodgeAt=nil; m.point=nil
    m.pace=nil; m.start=nil; m.visible=nil; m.reconsider=nil; m.failed=nil
    m.react=nil; m.dest=nil; m.person=nil; m.look=nil; m.lastPos=nil; m.rest=nil; m.hide=nil; m.untilTime=nil
    m.calm=t+math.Rand(3,6); m.wait=t+math.Rand(.65,1.5)
    x.base=x.e:GetAngles().y; x.formation=nil; x.avoid=nil; x.avoidPoint=nil
    P.ClearPath(x)
end
-- A held pistol is not a threat by itself. Use Z-City's actual muzzle
-- and first obstruction (the same trace as HAWK EYE). Only plain SWEPs
-- without the Z-City transform get an eye ray.
local function aiming(x,q,w)
    if not w or P.traces<=0 or q.organism.otrub or q.organism.canmove==false then return false end
    P.traces=P.traces-1
    local src,tr
    if w.GetTrace then
        src,tr=S.HawkRay(q,w)
    else
        src=S.Eyes(q)
        tr=util.TraceLine({start=src,endpos=src+q:EyeAngles():Forward()*1050,
            mask=MASK_SHOT,filter={q,BZ.Body(q),w}})
    end
    if not src or not tr or tr.StartSolid or tr.AllSolid then return false end
    if tr.Entity==x.e then return true end
    if IsValid(tr.Entity) and (tr.Entity:IsPlayer() or tr.Entity:IsRagdoll()) then return false end
    -- A little tolerance for weapon sway, but never extend a segment
    -- through a player or a wall in front of the double.
    if not tr.HitPos then return false end
    local line=tr.HitPos-src
    local len=line:LengthSqr()
    if len<1 then return false end
    local delta=x.e:GetPos()-src
    local f=delta:Dot(line)/len
    if f<=0 then return false end
    local z=math.Clamp(line.z*f-delta.z,8,x.low and 40 or 62)
    delta.z=delta.z+z
    f=delta:Dot(line)/len
    return f>0 and f<=1 and (delta-line*f):LengthSqr()<17^2
end

local function observe(x,m,t)
    if t<m.scan or P.traces<1 then return end
    local shy,curious=x.mode==P.shy,x.mode==P.curious
    m.scan=t+(curious and .38 or .2)
    local src=x.e:GetPos()+Vector(0,0,x.low and 39 or 58)
    local current=m.person
    if current and not eligible(x,current) then forget(x,m,t); current=nil end
    if curious and current then
        m.visible=contact(x,current,src)
        if m.visible then m.lastPos=BZ.Body(current):GetPos(); m.seen=t
        elseif t-m.seen>1.3 then forget(x,m,t) end
        return
    end
    -- Always check the existing subject. Of the other candidates sample
    -- firearms first, so a closer unarmed bystander can't mask a shooter.
    local choices={}
    local function add(q)
        if not eligible(x,q) then return end
        local w=not curious and S.Held(q) or nil
        local gun=S.Kind(w)=='gun' and w or nil
        local dist=src:DistToSqr(S.Eyes(q))
        local priority=dist-(gun and 1000000 or 0)-(q==current and 2000000 or 0)
        if #choices==4 and priority>=choices[4].priority then return end
        local i=#choices+1
        while i>1 and priority<choices[i-1].priority do i=i-1 end
        table.insert(choices,i,{q=q,gun=gun,dist=dist,priority=priority})
        choices[5]=nil
    end
    if current then add(current) end
    for _,q in ipairs(ents.FindInSphere(src,shy and 720 or 535)) do
        if q~=current and IsValid(q) and q:IsPlayer() then add(q) end
    end
    local best,range,threat=nil,math.huge
    m.visible=false
    for _,v in ipairs(choices) do
        if P.traces<=0 then break end
        local q=v.q
        if contact(x,q,src) then
            if aiming(x,q,v.gun) then threat=q; break end
            if v.dist<range then best,range=q,v.dist end
            if q==current then m.visible=true end
        end
    end
    if curious then
        if not best or t<m.calm then return end
        m.person=best; m.react='watch'; m.visible=true; m.seen=t
        m.lastPos=BZ.Body(best):GetPos(); m.rest=nil
    elseif shy or threat then
        local q=threat or m.visible and current or best
        if not q then
            if m.hide and t>=m.hide then forget(x,m,t) end
            return
        end
        local new=q~=current
        if new then
            m.bypass=nil; m.cutoff=nil; m.start=nil; m.dest=nil; m.weave=nil; m.look=nil; m.point=nil
            m.failed=nil; m.reconsider=nil; m.dodgeAt=nil
        end
        m.person=q; m.react='flee'; m.seen=t; m.visible=true; m.lastPos=BZ.Body(q):GetPos()
        if threat then
            if t>=(m.pressure or 0) then m.dodgeAt=t; m.weave=nil end
            m.pressure=t+1.12
        end
        if not shy then m.untilTime=t+4 end
        P.Remember(x,m,BZ.Body(q),t)
        if not new then return end
    else
        if m.react then return end
        -- A single glance per encounter. Breaking eye contact for a
        -- single sample does not turn a passer-by into a new encounter.
        if best and (best~=m.noticed or t>=(m.again or 0)) and t>=m.calm then
            m.look=best; m.noticed=best
            m.attend=t+math.Rand(1,3); m.calm=m.attend+1
        end
        if best==m.noticed and best then m.again=t+2 end
        if m.look and (best~=m.look or t>=m.attend) then m.look=nil end
        m.point=m.look and S.Eyes(m.look) or nil
        return
    end
    m.dest=nil; m.wait=0; x.low=nil
    P.ClearPath(x)
end
-- Follow the subject's *outgoing* velocity. Following raw speed even
-- while the player is walking towards us caused repeated full stops.
local function curiousFollow(x,m,t,dt)
    local fresh=m.visible and t-m.seen<.4
    local body=fresh and BZ.Body(m.person)
    local pos=body and body:GetPos() or m.lastPos
    local delta=pos-x.e:GetPos()
    local floor=math.abs(delta.z)<26
    delta.z=0
    local d=delta:Length2D()
    local along=body and body:GetVelocity():Dot(delta:GetNormalized()) or 0
    local tracking=along>32
    local stop=tracking and 72 or 92
    local start=tracking and 112 or 134
    if floor and d<=(m.rest and start or stop) then
        m.rest=true; m.pace=0
        local yaw=P.Look(x,body and S.Eyes(m.person) or pos+Vector(0,0,57))
        P.Rest(x,dt,yaw,x.aimPitch)
        return
    end
    m.rest=nil
    local wanted=math.max(0,along)+2.15*(d-102)
    if not floor then wanted=math.max(115,wanted) end
    wanted=math.Clamp(wanted,40,x.speed)
    local pace=m.pace or math.min(x.speed,x.e.loco:GetVelocity():Length2D())
    m.pace=math.Approach(pace,wanted,dt*(wanted>pace and 345 or 530))
    -- Retain a short tolerance on moving paths. We brake against the
    -- current distance, not the follower's older snapshot of the goal.
    P.Travel(x,pos,t,dt,m.pace,tracking and 14 or 40)
    if body then P.Look(x,S.Eyes(m.person)) end
end
-- A bounded trail of visited positions rather than a map-wide area list.
-- Penalise a failed destination too, without pretending we visited it.
local function rememberArea(m,point,t)
    local recent=m.recent or {}
    m.recent=recent
    if recent[1] and recent[1].pos:DistToSqr(point)<190^2 then return end
    table.insert(recent,1,{pos=point,at=t})
    recent[11]=nil
end
local function roam(x,m,t)
    local origin=x.e:GetPos()
    local dir=Angle(0,x.e:GetAngles().y+math.Rand(-92,92),0):Forward()
    local _,area=P.AreaAt(origin)
    local explore=x.mode==P.standard
    if explore then rememberArea(m,origin,t) end
    local best,score
    local function consider(pos)
        if not pos then return end
        local d=pos-origin
        local len=d:Length2D()
        if len<95 or math.abs(d.z)>(explore and 168 or 75) then return end
        local cost=dir:Dot(d:GetNormalized())*1.5+math.min(len/380,1)+math.Rand(0,.35)
        if explore then
            cost=cost+math.min(len/470,2.25)
            if m.miss and t<m.avoidUntil and m.miss:DistToSqr(pos)<175^2 then cost=cost-9 end
            for _,v in ipairs(m.recent) do
                local nearness=1-v.pos:DistToSqr(pos)/470^2
                if nearness>0 then cost=cost-6*nearness*math.max(0,1-(t-v.at)/75) end
            end
        elseif x.mode==P.shy then cost=cost-6*P.Risk(m,pos,t) end
        if not score or cost>score then best,score=pos,cost end
    end
    for i=1,3 do
        local angle=dir:Angle().y+(i-2)*52
        local range=explore and math.Rand(480,1070) or math.Rand(160,440)
        consider(P.AreaAt(origin+Angle(0,angle,0):Forward()*range))
    end
    if area and explore then
        -- Consider branches beyond the immediate neighbours, but leave
        -- path computation and locked doors to the regular follower.
        local queue,visited={area},{[area]=true}
        for i=1,22 do
            local a=queue[i]
            if not a then break end
            if i>1 then consider(a:GetCenter()) end
            if #queue<22 then
                for _,b in ipairs(a:GetAdjacentAreas()) do
                    if not visited[b] and b:IsValid() and not b:IsBlocked() then
                        visited[b]=true; queue[#queue+1]=b
                        if #queue==22 then break end
                    end
                end
            end
        end
    elseif area then
        for i,a in ipairs(area:GetAdjacentAreas()) do
            if i>8 then break end
            if a:IsValid() and not a:IsBlocked() then consider(a:GetCenter()) end
        end
    end
    m.dest=best
    m.fast=x.mode~=P.shy and math.random(4)==1
    if not best then m.wait=t+.95; return end
    m.arrive=t+(explore and math.Clamp(best:Distance(origin)*2/math.max(1,x.s.p:GetWalkSpeed())+2,5,19) or math.Rand(4,7))
end
local function mimic(x,t,dt)
    local m=x.roam
    if not m then
        m={wait=t+math.Rand(.6,1.8),scan=t,calm=0}
        x.roam=m
    end
    if m.danger and t>=m.danger.untilTime and not m.react then m.danger=nil end
    observe(x,m,t)
    if m.react and (not eligible(x,m.person) or m.untilTime and t>=m.untilTime) then
        forget(x,m,t)
    end
    -- The last position remains a navigation hint, never a source of
    -- sight. Expire stale observations if the shared trace budget runs out.
    local scout
    if m.react=='watch' and m.visible and t-m.seen<.8 then scout=m.person end
    if x.scout~=scout then x.scout=scout; x.s.dirty=true end
    if m.react=='watch' then return curiousFollow(x,m,t,dt) end
    if m.react=='flee' then return P.Flee(x,m,t,dt) end
    if t>=m.wait and not m.dest then roam(x,m,t) end
    if m.dest then
        local speed=m.fast and x.speed or x.mode==P.shy and x.s.p:GetSlowWalkSpeed() or x.s.p:GetWalkSpeed()
        x.low=nil; x.aimPitch=nil
        if t>=m.arrive or x.nav=='blocked' or P.Travel(x,m.dest,t,dt,speed,20) then
            if x.mode==P.standard and (x.nav=='blocked' or t>=m.arrive) then
                m.miss=m.dest; m.avoidUntil=t+10
            end
            m.dest=nil; m.wait=t+(x.nav=='blocked' and P.C.retry or math.Rand(1.3,4.2))
            x.base=x.e:GetAngles().y; x.glance=0
            P.ClearPath(x)
        end
    else idle(x,t,dt) end
    if m.point and t<m.attend and S.Live(m.look) then
        local yaw=P.Look(x,m.point)
        if not x.drive then x.face=yaw; x.head=0 end
    end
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
        if x.doorOrder then P.MoveDoor(x,t,dt); return end
        if P.Travel(x,x.point,t,dt,x.speed,13) then P.Retarget(x,nil,O.HOLD) end
    elseif x.order==O.ENGAGE then engage(x,t,dt)
    else mimic(x,t,dt) end
end

-- Free HUNT is opt-in. An explicit order has no search state and cannot
-- be stolen by a noise or a passer-by. Store points, not unseen shooters.
function P.Hear(x,shooter,pos,t)
    local m=x.search
    if not m or x.dead or x.frozen or x.dive or x.target or x.s.p==shooter or t<(m.listen or 0) then return end
    m.listen=t+.24
    m.place=Vector(pos.x,pos.y,pos.z); m.untilTime=t+8
    m.dest=nil; m.scan=0
end
local shots=setmetatable({},{__mode='k'})
function P.Shot(e,data)
    if not data or (data.penetrated or 0)>0 or (data.DistanceTraveled or 0)>0 then return end
    local q=BZ.PlayerOfBody(data.Shooter) or BZ.PlayerOfBody(data.Attacker) or BZ.PlayerOfBody(e)
    local t=CurTime()
    if not S.Live(q) or t<(shots[q] or 0) or BZ.TimeStop.world or BZ.Mandom.TemporalBusy() then return end
    shots[q]=t+.12
    local src=data.Src or data.Pos or S.Eyes(q)
    local pos=BZ.Body(q):GetPos()
    local dir=data.DirOriginal or data.Dir
    for _,s in pairs(P.owners) do
        if s.p~=q and not s.suppressed then
            for _,x in pairs(s.slots) do
                if x.search and IsValid(x.e) and x.e:GetPos():DistToSqr(src)<1050^2 then
                    P.Hear(x,q,pos,t)
                elseif x.mode==P.shy and isvector(dir) and x.roam and x.roam.person==q and x.roam.visible and IsValid(x.e) then
                    local delta=x.e:WorldSpaceCenter()-src
                    if dir:Dot(delta:GetNormalized())>.965 then
                        if t>=(x.roam.pressure or 0) then x.roam.dodgeAt=t end
                        x.roam.pressure=t+1.12
                    end
                end
            end
        end
    end
end
function P.PhysicalShot(b)
    if b then P.Shot(b.Shooter,b) end
end
function P.SearchSight(x,t)
    local m=x.search
    if t<m.scan then return end
    local current=x.target
    if P.traces<1 and (not current or t-m.seen<.32) then return end
    m.scan=t+.16
    local src=x.e:GetPos()+Vector(0,0,58)
    local found
    if current and eligible(x,current) and P.traces>0 and contact(x,current,src) then
        found=current
    elseif P.traces>0 then
        local near={}
        for _,q in ipairs(ents.FindInSphere(src,640)) do
            if q~=current and IsValid(q) and q:IsPlayer() and eligible(x,q) then
                local d=src:DistToSqr(S.Eyes(q))
                local i=#near+1
                while i>1 and near[i-1].d>d do i=i-1 end
                if i<=4 then table.insert(near,i,{p=q,d=d}); near[5]=nil end
            end
        end
        for _,v in ipairs(near) do
            if P.traces<=0 then break end
            if contact(x,v.p,src) then found=v.p; break end
        end
    end
    if found~=current then
        x.target=found; x.runup=nil
        if x.kick and x.kick.target==current then x.kick=nil; x.e:SetNWFloat('BZ.PP.Kick',0) end
        if found then m.dest=nil; x.entry=nil; P.ClearPath(x) end
    end
    if found then
        m.seen=t; m.place=BZ.Body(found):GetPos(); m.untilTime=t+8
    end
end
function P.Investigate(x,t,dt)
    local m=x.search
    if m.place then
        if t>=m.untilTime or P.Travel(x,m.place,t,dt,x.speed,32) then
            m.place=nil; m.wait=t+.55; x.glance=0
            P.ClearPath(x)
        end
        return
    end
    if not m.dest and t>=m.wait then roam(x,m,t) end
    if not m.dest then return idle(x,t,dt) end
    if t>=m.arrive or x.nav=='blocked' or P.Travel(x,m.dest,t,dt,m.fast and x.speed or x.s.p:GetWalkSpeed(),20) then
        if x.nav=='blocked' or t>=m.arrive then m.miss=m.dest; m.avoidUntil=t+10 end
        m.dest=nil; m.wait=t+.7; P.ClearPath(x)
    end
end
