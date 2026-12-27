local P,S=BZ.Paradox,BZ.Schultz
local C=P.C
function P.CopyAppearance(e,p)
    e:SetSkin(p:GetSkin())
    e:SetMaterial(p:GetMaterial()); e:SetColor(p:GetColor())
    e:SetModelScale(p:GetModelScale(),0)
    for _,b in ipairs(p:GetBodyGroups()) do e:SetBodygroup(b.id,p:GetBodygroup(b.id)) end
    for i=0,#p:GetMaterials()-1 do e:SetSubMaterial(i,p:GetSubMaterial(i)) end
    e:SetNWVector('PlayerColor',p:IsPlayer() and p:GetPlayerColor() or p:GetNWVector('PlayerColor'))
    e:SetNWString('PlayerName',p:GetNWString('PlayerName',''))
    if e.SetNetVar and p.GetNetVar then
        local acc=p:GetNetVar('Accessories')
        if acc then e:SetNetVar('Accessories',istable(acc) and table.Copy(acc) or acc) end
        local armor=p:GetNetVar('Armor',p.armors or {})
        if istable(armor) then
            local worn={}
            for placement,item in pairs(armor) do
                if hg.armor and hg.armor[placement] and hg.armor[placement][item] then
                    worn[placement]=item
                    local mat=p:GetNWString('ArmorMaterials'..item,'')
                    if mat~='' then e:SetNWString('ArmorMaterials'..item,mat) end
                    e:SetNWInt('ArmorSkins'..item,p:GetNWInt('ArmorSkins'..item,0))
                end
            end
            e:SetNetVar('Armor',worn)
        end
    end
end
local serial=0
function P.Spawn(s,slot,target,t,invasion,replace)
    if not P.HasMesh() or (slot~=1 and slot~=2) or s.slots[slot]~=replace then return end
    if replace and (replace.inv or replace.releasing or invasion) then return end
    if invasion and (not S.Live(target) or s.hunter or t<s.invasion) then return end
    local pos=P.SpawnPoint(s.p)
    if not pos then return end
    local original=invasion and target or s.p
    local e=ents.Create(P.class)
    if not IsValid(e) then return end
    local yaw=s.p:EyeAngles().y
    serial=serial%65535+1
    local x={s=s,e=e,slot=slot,serial=serial,inv=invasion==true,mode=P.standard,original=original,target=target,
        hp=invasion and 0 or C.double.hp,side=slot==1 and 1 or -1,
        base=yaw,yaw=yaw,turn=0,tilt=0,glance=t,duck=t+math.Rand(3,6),up=0,seqs={},last=t}
    local ok,err=pcall(function()
        e:SetModel(original:GetModel()); e:SetPos(pos); e:SetAngles(Angle(0,yaw,0))
        -- Replicate the assembly clock with the actor, independently of
        -- the one-shot PAS message (late PVS, packet order, index reuse).
        e:SetNWFloat('BZ.PP.Assembled',t+P.lockTime)
        e:Spawn()
        if not IsValid(e) then return end
        P.CopyAppearance(e,original)
        -- Pass players during assembly, retaining world collision, traces
        -- and damage. Never create a second solid at the audio cue.
        x.group=e:GetCollisionGroup()
        x.forming=t+P.lockTime
        e:SetCollisionGroup(COLLISION_GROUP_PASSABLE_DOOR)
        e:DrawShadow(false)
        -- NextBot expects positive engine health. Damage to a pursuer is vetoed.
        e:SetMaxHealth(C.double.hp); e:SetHealth(C.double.hp)
        e:SetNWEntity('BZ.PP.Master',s.p)
        e:SetNWInt('BZ.PP.Slot',slot)
        e:SetNWInt('BZ.PP.Serial',serial)
        x.speed=invasion and original:GetWalkSpeed() or original:GetRunSpeed()
        if invasion then
            x.wake=t+C.invasion.delay
            e:SetNWBool('BZ.PP.Immortal',true)
            e:SetNWEntity('BZ.PP.Prey',target)
        end
        x.order=invasion and 0 or target and P.O.HUNT or P.O.MIMIC
        x.grenade=replace and replace.grenade or nil
        P.Dress(x); P.Rest(x,0,yaw)
    end)
    if not ok or not IsValid(e) then
        if IsValid(e) then e:Remove() end
        if not ok then ErrorNoHalt('[PARALLEL] spawn '..tostring(err)..'\n') end
        return
    end
    -- Do not lose a live copy on a failed replacement. Only the new
    -- instance can own the slot after publication.
    if replace then
        replace.grenade=nil
        P.Destroy(replace,'replace')
    end
    s.slots[slot]=x; e.BZParallel=x
    if invasion then s.hunter=x; s.invasion=t+C.invasion.cd else s.focus=slot end
    e:SetNWBool('BZ.PP.Grin',x.order==P.O.HUNT)
    P.FX(invasion and 'arrival' or 'birth',x,BZ.Body(original))
    return x
end
-- Debris only, no owner reference, organism, inventory or corpse rewards.
function P.PoseRag(e,rag,velocity)
    -- SetupBones is client-only. Use the cached server matrices, discarding
    -- missing or stale (including v49 zero-column) transforms as a group.
    local parts={}
    for i=0,rag:GetPhysicsObjectCount()-1 do
        local ph=rag:GetPhysicsObjectNum(i)
        local bone=rag:TranslatePhysBoneToBone(i)
        local m=bone>=0 and e:GetBoneMatrix(bone)
        if not m or not IsValid(ph) then return end
        local pos=m:GetTranslation()
        if not (pos:DistToSqr(e:GetPos())<110^2) or pos:LengthSqr()==0 then return end
        parts[#parts+1]={ph,pos,m:GetAngles()}
    end
    for _,v in ipairs(parts) do
        v[1]:SetPos(v[2]); v[1]:SetAngles(v[3]); v[1]:SetVelocity(velocity); v[1]:Wake()
    end
end
local function fall(x,t)
    local e=x.e
    -- At most one short-lived physics body per slot.
    local previous=x.s.debris[x.slot]
    if IsValid(previous) then previous:Remove(); x.s.falls[previous]=nil end
    local rag=ents.Create('prop_ragdoll')
    if not IsValid(rag) then return end
    x.s.debris[x.slot]=rag; x.s.falls[rag]=t+C.fall
    rag.dontPickup=true
    rag:SetModel(e:GetModel()); rag:SetPos(e:GetPos()); rag:SetAngles(e:GetAngles())
    rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    rag:Spawn()
    if not IsValid(rag) then return end
    rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    P.CopyAppearance(rag,e)
    rag:SetRenderMode(RENDERMODE_TRANSALPHA)
    rag:SetNWFloat('BZ.PP.Fall',t)
    P.PoseRag(e,rag,x.velocity or vector_origin)
    P.FX('fall',x,rag)
    return true
end
function P.CleanFalls(s,t)
    for rag,finish in pairs(s.falls) do
        if not IsValid(rag) or t>=finish then
            if IsValid(rag) then rag:Remove() end
            s.falls[rag]=nil
        elseif finish-t<.86 then
            local color=rag:GetColor()
            color.a=math.floor(255*((finish-t)/.86)^1.55)
            rag:SetColor(color)
        end
    end
end

-- One short-lived latch per victim even with several simultaneous owners.
-- SetupMove affects only locomotion. Weapons, view and the victim's input
-- remain live, and the Source movement solver still clips against the map.
local pulls={}
local function pull(p,mv)
    local x=pulls[p]
    if x and x.warn and CurTime()<x.warn and IsValid(x.e) and BZ.Body(p)==p then
        P.PullMove(mv,x.e:GetPos())
    end
end
local function cancel(x)
    if x.target and pulls[x.target]==x then
        pulls[x.target]=nil
        if not next(pulls) then hook.Remove('SetupMove','BZ.Parallel.Pull') end
    end
    if not x.warn then return end
    x.warn=nil; x.fusingBody=nil; x.s.dirty=true
    if IsValid(x.e) then x.e:SetNWFloat('BZ.PP.Fuse',0) end
end
function P.Destroy(x,why)
    if not x or x.dead then return end
    local s,e=x.s,x.e
    cancel(x)
    P.Quiet(x)
    x.dead=true
    if s.slots[x.slot]==x then s.slots[x.slot]=nil end
    if s.hunter==x then s.hunter=nil; P.Proximity(CurTime(),true) end
    -- One death path for direct damage, NextBot:OnKilled and the live
    -- dive rag. Take the hand/velocity snapshot before releasing either.
    if why=='broken' and x.grenade and IsValid(e) and IsValid(s.p) then
        local ok,err=pcall(P.DropCargo,x)
        if not ok then ErrorNoHalt('[PARALLEL] death drop '..tostring(err)..'\n') end
    end
    x.grenade=nil
    local exit
    if x.dive then
        local rag=x.dive.rag
        -- The hidden actor is still at takeoff. Anchor the final effect
        -- and its sound recipients to the body before releasing it.
        if IsValid(rag) then exit=rag:WorldSpaceCenter()-Vector(0,0,35) end
        if why=='broken' and IsValid(rag) then
            local old=s.debris[x.slot]
            if IsValid(old) then s.falls[old]=nil; old:Remove() end
            if x.dive.cb then rag:RemoveCallback('PhysicsCollide',x.dive.cb) end
            rag.BZParallel=nil
            s.debris[x.slot]=rag; s.falls[rag]=CurTime()+C.fall
            rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS); rag:SetRenderMode(RENDERMODE_TRANSALPHA)
            rag:SetNWFloat('BZ.PP.Fall',CurTime())
            P.FX('fall',x,rag,exit); x.dive=nil; why='spent'
        else P.EndDive(x) end
    end
    if s.focus==x.slot then
        local other=3-x.slot
        s.focus=s.slots[other] and not s.slots[other].inv and other or nil
    end
    if x.path then x.path:Invalidate(); x.path=nil end
    if IsValid(e) then
        e.BZParallel=nil
        if why~='lost' then
            local ok,err=pcall(function()
                if why=='broken' then
                    if not fall(x,CurTime()) then P.FX('breakup',x) end
                elseif why=='dismiss' or why=='replace' then P.FX('dismiss',x,nil,exit) end
            end)
            e:Remove()
            if not ok then ErrorNoHalt('[PARALLEL] teardown '..tostring(err)..'\n') end
        end
    end
    if not s.clearing and why~='replace' then P.Sync(s) end
end
local function reveal(x,d)
    local q=d:GetAttacker()
    if IsValid(q) and not q:IsPlayer() then q=BZ.PlayerOfBody(q) or q:GetOwner() end
    local s=x.s
    if not S.Live(q) or q==s.p or s.p:IsBot() or BZ.Suppressed(s.p) then return end
    s.marks[q]=CurTime()+C.mark
    net.Start('bz_pp_reveal')
    net.WriteUInt(q:EntIndex(),16); net.WriteUInt(q:UserID(),32); net.WriteFloat(s.marks[q])
    net.Send(s.p)
end
function P.Broken(x,d)
    if x.dead or x.inv then return end
    if d then reveal(x,d) end
    P.Destroy(x,'broken')
end
-- Source routes VPhysics impact damage through the same callback as
-- bullets. Only ignore the dive's own contacts, never a weapon hit.
local function diveImpact(x,d)
    local dive=x.dive
    if not dive then return false end
    local kind=d:GetDamageType()
    if kind~=DMG_CRUSH and kind~=DMG_FALL and kind~=DMG_CRUSH+DMG_PREVENT_PHYSICS_FORCE then return false end
    local source=d:GetInflictor()
    if not IsValid(source) or source:IsWorld() or source==dive.rag or source==x.e then return true end
    if source:IsWeapon() or source.ishggrenade then return false end
    if source==dive.target or source==BZ.Body(dive.target) then return true end
    return source:GetMoveType()==MOVETYPE_NONE and not source:IsPlayer()
end
function P.Hurt(x,d)
    if x.dead or d:GetDamage()<=0 or diveImpact(x,d) then return end
    if x.inv then P.Spark(x,d); return end
    x.hp=math.max(0,x.hp-d:GetDamage())
    if x.hp<=0 then P.Broken(x,d); return end
    if x.search and d:IsBulletDamage() then
        local attacker=BZ.PlayerOfBody(d:GetAttacker())
        if S.Live(attacker) then P.Hear(x,attacker,BZ.Body(attacker):GetPos(),CurTime()) end
    end
    x.e:SetHealth(math.ceil(x.hp))
    x.s.dirty=true
end
local inset=Vector(3,3,3)
local function near(e,b,limit,target)
    local p=e:NearestPoint(b:WorldSpaceCenter())
    local q=b:NearestPoint(p)
    if p:DistToSqr(q)>limit*limit then return false end
    local ray={start=e:WorldSpaceCenter(),endpos=b:WorldSpaceCenter(),filter={e,b,target},mask=MASK_SHOT}
    ray.mins=-inset; ray.maxs=inset
    local tr=util.TraceHull(ray)
    return not tr.Hit and not tr.StartSolid
end
-- The first .86s of the score are anticipation only. Once per approach,
-- never reserve the victim, change speed or pull before actual contact.
local function anticipate(x,t,body)
    local c=C.invasion
    if x.wake and x.wake-t>c.approach then return end
    local range=c.pull+(x.wake and 0 or x.speed*c.approach)
    local e=x.e
    if e:GetPos():DistToSqr(body:GetPos())>(range+240)^2 then x.approached=nil; return end
    local gap=e:NearestPoint(body:WorldSpaceCenter())
    local d=gap:DistToSqr(body:NearestPoint(gap))
    if d>(range+95)^2 then x.approached=nil; return end
    if x.approached or d>range^2 or t<(x.previewAt or 0) or P.traces<1
        or x.target:InVehicle() or pulls[x.target] then return end
    P.traces=P.traces-1
    x.previewAt=t+.24
    if near(e,body,range,x.target) then
        x.approached=true; x.previewAt=t+2
        P.FX('fracture',x,body)
    end
end
local function fuse(x,t,dt,body)
    local target,e=x.target,x.e
    if x.fusingBody and x.fusingBody~=body then cancel(x) end
    if target:InVehicle() or pulls[target] and pulls[target]~=x then
        cancel(x); P.Rest(x,dt); return
    end
    if not near(e,body,x.warn and C.invasion.pull+26 or C.invasion.pull,target) then
        cancel(x); anticipate(x,t,body); P.Chase(x,target,t,dt); return
    end
    if not x.warn then
        if not next(pulls) then hook.Add('SetupMove','BZ.Parallel.Pull',pull) end
        pulls[target]=x; x.fusingBody=body
        x.warn=t+C.invasion.fusion; x.s.dirty=true
        e:SetNWFloat('BZ.PP.Fuse',x.warn)
        P.FX('fusion',x,body)
    end
    if t>=x.warn then
        P.FX('merge',x,body)
        P.Destroy(x,'spent')
        if S.Live(target) and not P.Protected(target) then
            -- Run Z-City DoPlayerDeath/PlayerDeath first, including the
            -- REVENANT death snapshot. Never remove a living player's fake.
            local old=target.RagdollDeath
            target:Kill()
            if IsValid(target) and not target:Alive() then
                local corpse=target.RagdollDeath
                if IsValid(corpse) and corpse:IsRagdoll() and (corpse~=old or corpse==body) then
                    corpse:Remove()
                end
            end
        end
        return
    end
    if body~=target then
        local ph=body:GetPhysicsObject()
        if IsValid(ph) and ph:IsMotionEnabled() then
            local to=e:WorldSpaceCenter()-body:WorldSpaceCenter()
            to.z=0
            ph:ApplyForceCenter(to:GetNormalized()*math.min(850,to:Length()*13)*ph:GetMass())
        end
    end
    local offset=body:GetPos()-e:GetPos()
    if offset:Length2D()<36 then
        P.Rest(x,dt,offset:Angle().y)
    else P.Chase(x,target,t,dt) end
end
local paused={'talkAt','identity','escape','reload','nextShot','duck','glance','up','kickAt','diveAt'}
local function settle(x,t)
    local e=x.e
    if not x.dive then e:DrawShadow(true) end
    if e:GetCollisionGroup()==COLLISION_GROUP_PASSABLE_DOOR then
        local pos=e:GetPos()
        local tr=util.TraceHull({start=pos,endpos=pos,mins=P.mins,maxs=P.maxs,
            ignoreworld=true,mask=MASK_PLAYERSOLID,filter=function(v) return v:IsPlayer() end})
        if tr.StartSolid or tr.Hit then
            x.forming=t+.24
            return
        end
        e:SetCollisionGroup(x.group)
    end
    x.forming=nil; x.group=nil
end
function P.Update(x,t)
    local s,e,target=x.s,x.e,x.target
    if not IsValid(e) then P.Destroy(x,'lost'); return end
    if x.forming and t>=x.forming then settle(x,t) end
    if x.cut and t>=x.cut then e:RemoveEffects(EF_NOINTERP); x.cut=nil end
    local elapsed=math.max(0,t-x.last)
    x.last=t
    if BZ.TimeStop.world or BZ.Mandom.TemporalBusy() then
        if x.dive then
            local d=x.dive
            d.release=d.release+elapsed; d.stand=d.stand+elapsed; d.widen=d.widen+elapsed
        end
        x.kick=nil; x.transition=nil; x.entry=nil
        if x.laugh then x.laugh.ends=x.laugh.ends+elapsed end
        local m=x.roam
        if m and m.danger then
            m.danger.untilTime=m.danger.untilTime+elapsed
            if m.previous then m.previous.untilTime=m.previous.untilTime+elapsed end
            if m.anchorExpiry then m.anchorExpiry=m.anchorExpiry+elapsed end
            if m.seen then m.seen=m.seen+elapsed end
            if m.arrive then m.arrive=m.arrive+elapsed end
            if m.hide then m.hide=m.hide+elapsed end
            if m.pressure then m.pressure=m.pressure+elapsed end
            if m.dodgeAt then m.dodgeAt=m.dodgeAt+elapsed end
            if m.straighten then m.straighten=m.straighten+elapsed end
            if m.untilTime then m.untilTime=m.untilTime+elapsed end
        end
        for _,k in ipairs(paused) do if x[k] then x[k]=x[k]+elapsed end end
        if not x.frozen then
            if x.scout then x.scout=nil; x.roam.visible=false; x.roam.scan=0 end
            P.Quiet(x); x.retreat=nil; x.yielding=nil
            x.frozen=true; cancel(x); P.ClearPath(x)
            e.loco:SetVelocity(vector_origin); e:SetPlaybackRate(0); s.dirty=true
        end
        return
    end
    if x.frozen then
        x.frozen=nil; e:SetPlaybackRate(1); s.dirty=true
        if x.carry and x.carry.pose then e:SetNWFloat('BZ.PP.DownEnd',x.identity) end
    end
    if target and not S.Live(target) then
        if x.inv then P.Destroy(x,'expired'); return end
        P.Retarget(x,nil,x.search and P.O.HUNT); target=nil
    end
    if x.dive then P.Quiet(x); P.StepDive(x,t); return end
    local dt=math.min(.1,elapsed)
    if x.rising then
        if t<x.rising then P.Rest(x,dt,nil,nil,true); return end
        x.rising=nil; x.low=nil; e:SetNetVar('BZ.PP.Down',false)
    end
    if x.search and not P.Protected(s.p) and not x.laugh then
        P.SearchSight(x,t)
        target=x.target
    end
    if (target or x.search) and (P.Protected(s.p) or target and P.Protected(target)) then P.Quiet(x); x.kick=nil; x.laugh=nil; x.entry=nil; cancel(x); P.Rest(x,dt); return end
    -- No path, door actions or pull before the full five seconds have
    -- elapsed. Watch can update gaze and speed without moving the feet.
    if x.wake then
        if t<x.wake then
            P.Watch(x,t)
            anticipate(x,t,BZ.Body(target))
            P.Look(x,x.eyes)
            P.Rest(x,dt,nil,x.aimPitch,false,x.head)
            return
        end
        x.wake=nil
    end
    if x.yielding and P.YieldDoor(x,t) then return end
    P.StepKick(x,t)
    P.Chatter(x,t)
    if x.laugh then
        if t<x.laugh.ends then
            local body=IsValid(x.laugh.body) and x.laugh.body or BZ.Body(target)
            local yaw=P.Look(x,body:WorldSpaceCenter())
            P.Rest(x,dt,yaw,x.aimPitch)
            return
        end
        x.laugh=nil
    end
    if not x.inv and x.order~=P.O.HUNT then P.Behave(x,t,dt); return end
    if t>=(x.visual or 0) then P.Dress(x); x.visual=t+.25 end
    local b=BZ.Body(target)
    if x.entry and P.Passage(x,t,dt) then return end
    if x.search and not target then P.Investigate(x,t,dt); return end
    if x.inv then
        P.Watch(x,t)
        fuse(x,t,dt,b)
        if not x.dead then P.Look(x,x.eyes) end
    else P.Hunt(x,t,dt,b) end
end
