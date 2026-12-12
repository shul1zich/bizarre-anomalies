-- Door Paradox: server-only event. No scan, door state changes or hooks until Start.
-- Lua auto-refresh: retire a previous live instance before replacing its API.
if BZ.Doors and isfunction(BZ.Doors.Stop) then BZ.Doors.Stop() end
BZ.Doors = {}
local D=BZ.Doors
local ID='BZ.DoorParadox'
local classes={'prop_door','prop_door_rotating','func_door','func_door_rotating'}
local modes={rare='door_paradox_1_rare',all='door_paradox_2_all'}
local events={'PlayerUse','KeyPress','KeyRelease','PlayerDisconnected','PlayerDeath','EntityRemoved','PreCleanupMap','PostCleanupMap','ShutDown','AcceptInput','CanProperty','EntityTakeDamage','hg_CanDestroyDoor','PhysgunPickup','GravGunPickupAllowed','AllowPlayerPickup'}
local state
local serial=0
-- Read-only queries for other anomalies. No implicit start or scan.
function D.Manages(e)
    return state~=nil and (state.entries[e]~=nil or state.props[e]~=nil or state.replicas[e]~=nil)
end
function D.Controls(p)
    return state~=nil and (state.inversions[p]~=nil or state.rituals[p]~=nil)
end
local function activeFlag(mode,on) SetGlobalBool('BZ.Event.'..modes[mode],on) end
local function intact(e)
    return IsValid(e) and not e:GetNoDraw() and e:GetSolid()~=SOLID_NONE and (not e.IsSolid or e:IsSolid())
end
-- Snapshot the doorway, not the swinging leaf; prefer the native closed pose.
local function geometry(e)
    if not intact(e) or IsValid(e:GetParent()) then return end
    local lo,hi=e:OBBMins(),e:OBBMaxs()
    local size=hi-lo
    if size.z<48 or math.max(size.x,size.y)<20 then return end
    local pos,ang=e:GetPos(),e:GetAngles()
    local class=e:GetClass()
    if class=='prop_door_rotating' or class=='prop_door' then
        local a=e:GetInternalVariable('m_angRotationClosed')
        if isangle(a) then ang=a elseif isvector(a) then ang=Angle(a.x,a.y,a.z) end
    elseif class=='func_door_rotating' then
        local a=e:GetInternalVariable('m_vecAngle1')
        if isangle(a) then ang=a elseif isvector(a) then ang=Angle(a.x,a.y,a.z) end
    elseif class=='func_door' then
        local p=e:GetInternalVariable('m_vecPosition1')
        if isvector(p) then pos=p end
    end
    local normal=size.x<=size.y and Vector(1,0,0) or Vector(0,1,0)
    normal:Rotate(ang)
    if math.abs(normal.z)>0.25 then return end -- floor/ceiling hatches are not safe walk-through exits
    normal.z=0; normal:Normalize()
    local center=(lo+hi)*0.5; center:Rotate(ang); center=center+pos
    local bottom=math.huge
    for _,x in ipairs({lo.x,hi.x}) do for _,y in ipairs({lo.y,hi.y}) do for _,z in ipairs({lo.z,hi.z}) do
        local corner=Vector(x,y,z); corner:Rotate(ang); bottom=math.min(bottom,corner.z+pos.z)
    end end end
    return {ent=e,rotating=class=='prop_door_rotating' or class=='func_door_rotating',center=center,normal=normal,tangent=Vector(-normal.y,normal.x,0),bottom=bottom,
        halfDepth=math.min(size.x,size.y)*0.5,halfWidth=math.max(size.x,size.y)*0.5}
end
local function collect()
    local list={}
    for _,class in ipairs(classes) do
        for _,e in ipairs(ents.FindByClass(class)) do
            local g=geometry(e); if g then list[#list+1]=g end
        end
    end
    return list
end
local function take(list,i) local v=list[i]; list[i]=list[#list]; list[#list]=nil; return v end
local function farPartner(a,list)
    -- Random among the farthest fifth; no all-pairs table, no runtime search.
    local ranked={}
    for i,b in ipairs(list) do ranked[i]={i=i,d=a.center:DistToSqr(b.center)} end
    table.sort(ranked,function(x,y) return x.d>y.d end)
    return take(list,ranked[math.random(1,math.max(1,math.ceil(#ranked*0.2)))].i)
end
-- Types are assigned once per event. No world objects or polling before Start.
D.Settings={
    NearRadius=200, NearInterval=0.15, TrapRadius=145, TrapDamage=220,
    TrapUseDelay=1.6, TrapBreakDelay=1, DemonReturn=40, RestoreDelay=40, AmbushChance=0.10,
    MimicPush=850, MimicSpeed=440, ChaseSpeed=200, ChaseEscape=520, ChaseMax=10, ChaseStep=0.05, VortexTime=5, FallingDelay=3, GazeChaseSpeed=600, GazeHitInterval=2, RespectBreakPush=300, RespectBreakDamage=7,
    SwingPush=405, SwingContact=28, PersonalContact=23, FlightPush=650, RitualRange=145, RitualStep=0.1, LookDuration=10, LookPush=110, SwingDuration=0.85, ThrowPush=260, BreakThrowSpeed=1500, UseThrowSpeed=1050,
    Sounds={warning='snds_jack_gmod/flareburn.wav',ignite='weapons/molotov/handling/molotov_idle_burn_loop.wav',explosion='m67/m67_detonate_01.wav',
        scream='npc/stalker/go_alert2a.wav',knock='physics/wood/wood_box_impact_soft1.wav',
        footstep='player/footsteps/concrete1.wav',fall='physics/wood/wood_crate_break2.wav',
        launch='physics/metal/metal_box_impact_hard2.wav',slam='physics/wood/wood_box_impact_hard3.wav'}
}
local C=D.Settings
-- Three equally rare types. Transfer the former FALLING excess evenly to the other eight.
local share=1.15
local types={{'paradox',9.6+share},{'hysteria',11.2+share},{'hysteria_swing',6.8+share},{'hysteria_falling',6.8+share},{'booby_trap',8+share},{'personal_space',15.2+share},{'falling_door',5.6},{'rejection',6.4+share},{'demon',5.6},{'respect',10+share},{'dont_look',5.6}}
util.AddNetworkString('BZ.Door.Debug')
util.AddNetworkString('BZ.Door.Demon')
util.AddNetworkString('BZ.Door.Invert')
local function hasModel(e)
    local m=e:GetModel(); return isstring(m) and m:sub(1,1)~='*' and util.IsValidProp(m)
end
local function eligible(g,kind)
    if kind=='dont_look' or kind=='respect' then
        local speed=g.ent:GetInternalVariable('m_flSpeed') or g.ent:GetInternalVariable('Speed')
        local wait=g.ent:GetInternalVariable('m_flAutoReturnDelay') or g.ent:GetInternalVariable('m_flWait') or g.ent:GetInternalVariable('wait') or g.ent:GetInternalVariable('returndelay')
        return type(speed)=='number' and type(wait)=='number'
    end
    -- Native opening and anomalous use do not depend on a detachable physics model.
    return true
end
local function doorOpen(e)
    if e:GetClass()=='prop_door_rotating' or e:GetClass()=='prop_door' then
        local v=e:GetInternalVariable('m_eDoorState'); if v~=nil then return v~=0 end
    end
    return DoorIsOpen2(e)
end
local function link(s,a,b) s.links[a.ent]={from=a,to=b} end
local function build(list,mode)
    serial=serial+1
    local s={mode=mode,id=ID..'.'..serial,entries={},links={},held={},count=0,available=#list,
        wrappers={},replicas={},props={},initial={},lastHit={},timers={},markers={},grid={},debuggers={},forceAmbush={},rituals={},ritualCount=0,inversions={},eligibility={},ambushDoors={demon={},booby_trap={}}}
    local wanted=mode=='all' and #list or math.min(#list,math.max(#list>=60 and 14 or 2,math.floor(#list*0.2+0.5)))
    local paradox,counts={},{}
    -- Cache compatibility once at activation. Required slots use augmenting matching:
    -- a flexible type cannot steal the only compatible leaf of a constrained type.
    for _,g in ipairs(list) do
        g.breakable=hasModel(g.ent); g.compat={}
        for _,v in ipairs(types) do
            if eligible(g,v[1]) then g.compat[v[1]]=true; s.eligibility[v[1]]=(s.eligibility[v[1]] or 0)+1 end
        end
    end
    local function assign(kind,chosen)
        local candidates={}
        for i,g in ipairs(list) do if g.compat[kind] and (not chosen or g==chosen) then candidates[#candidates+1]=i end end
        if #candidates==0 or s.count>=wanted then return false end
        local g=take(list,candidates[math.random(#candidates)]); local e=g.ent
        s.entries[e]={g=g,kind=kind}; counts[kind]=(counts[kind] or 0)+1; s.count=s.count+1
        s.initial[e]={hp=e.HP,clawed=e.Clawed,open=doorOpen(e),locked=e:GetInternalVariable('m_bLocked'),solid=e:GetSolid(),flags=e:GetSolidFlags(),nodraw=e:GetNoDraw(),speed=e:GetInternalVariable('m_flSpeed') or e:GetInternalVariable('Speed'),wait=e:GetInternalVariable('m_flAutoReturnDelay') or e:GetInternalVariable('m_flWait') or e:GetInternalVariable('wait') or e:GetInternalVariable('returndelay')}
        if kind=='paradox' then paradox[#paradox+1]=g end
        if s.ambushDoors[kind] then s.ambushDoors[kind][#s.ambushDoors[kind]+1]=s.entries[e] end
        return true
    end
    local function pair()
        if wanted-s.count<2 or #list<2 then return false end
        assign('paradox'); assign('paradox'); return true
    end
    local slots={}
    local pairsWanted=wanted>=14 and 2 or wanted>=2 and 1 or 0
    if wanted>=10 then
        slots={'rejection','dont_look','hysteria_swing','personal_space','hysteria_falling','falling_door','respect','demon','booby_trap','hysteria'}
        if wanted>=50 then slots[#slots+1]='hysteria_swing'; slots[#slots+1]='hysteria_falling' end
    elseif wanted>=2 then slots={'hysteria_swing','hysteria_falling','demon','booby_trap'} end
    while #slots>wanted-pairsWanted*2 do table.remove(slots) end
    local order={}; for _,g in ipairs(list) do order[#order+1]=g end
    for i=#order,2,-1 do local j=math.random(i); order[i],order[j]=order[j],order[i] end
    local owner,matched={},{}
    local function match(i,seen)
        for _,g in ipairs(order) do
            if g.compat[slots[i]] and not seen[g] then
                seen[g]=true
                if not owner[g] or match(owner[g],seen) then owner[g]=i; matched[i]=g; return true end
            end
        end
        return false
    end
    -- Try the rarest eligible pool first; augmenting paths still allow reassignment.
    table.sort(slots,function(a,b)
        if a=='rejection' then return b~='rejection' end
        if b=='rejection' then return false end
        return (s.eligibility[a] or 0)<(s.eligibility[b] or 0)
    end)
    for i=1,#slots do match(i,{}) end
    for i,k in ipairs(slots) do if matched[i] then assign(k,matched[i]) end end
    for i=1,pairsWanted do pair() end
    while s.count<wanted do
        local ranked={}
        for _,v in ipairs(types) do
            if v[1]~='paradox' or wanted-s.count>=2 then
                ranked[#ranked+1]={kind=v[1],gap=wanted*v[2]/100-(counts[v[1]] or 0)+math.Rand(-0.15,0.15)}
            end
        end
        table.sort(ranked,function(a,b) return a.gap>b.gap end)
        local added=false
        for _,v in ipairs(ranked) do
            if v.kind=='paradox' then added=pair() else added=assign(v.kind) end
            if added then break end
        end
        if not added then break end
    end
    while #paradox>=2 do
        local a=take(paradox,math.random(#paradox)); local b=farPartner(a,paradox)
        link(s,a,b); link(s,b,a)
    end
    return s
end
local function canWalk(p)
    return IsValid(p) and p:IsPlayer() and p:Alive() and not p:InVehicle()
        and not p:IsFrozen() and p:GetMoveType()==MOVETYPE_WALK and BZ.Body(p)==p
        and not (p.organism and p.organism.otrub)
end
local function exitPosition(p,g,side)
    local mins,maxs
    if p:Crouching() then mins,maxs=p:GetHullDuck() else mins,maxs=p:GetHull() end
    -- Keep the axis-aligned player hull completely outside the closed door plane.
    local extent=math.max(math.abs(mins.x),math.abs(maxs.x))*math.abs(g.normal.x)
        +math.max(math.abs(mins.y),math.abs(maxs.y))*math.abs(g.normal.y)
    local outward=g.normal*side
    local base=Vector(g.center.x,g.center.y,g.bottom)+outward*(g.halfDepth+extent+6)
    local lateral=math.min(24,math.max(0,g.halfWidth-extent-2))
    for _,extra in ipairs({0,12,24}) do
        for _,offset in ipairs({0,lateral,-lateral}) do
            local guess=base+outward*extra+g.tangent*offset
            local floor=util.TraceLine({start=guess+Vector(0,0,32),endpos=guess-Vector(0,0,48),filter=p,mask=MASK_PLAYERSOLID})
            if floor.Hit and not floor.StartSolid and not floor.AllSolid and floor.HitNormal.z>=0.65 then
                local dest=floor.HitPos+Vector(0,0,2-mins.z)
                -- No passing through a wall to reach a candidate farther from the doorway.
                local start=Vector(base.x,base.y,dest.z)
                local hull=util.TraceHull({start=start,endpos=dest,mins=mins,maxs=maxs,filter=p,mask=MASK_PLAYERSOLID})
                local fit=util.TraceHull({start=dest,endpos=dest,mins=mins,maxs=maxs,filter=p,mask=MASK_PLAYERSOLID})
                if not hull.Hit and not hull.StartSolid and not hull.AllSolid and not fit.Hit and not fit.StartSolid and not fit.AllSolid and util.IsInWorld(dest) then return dest,outward end
            end
        end
    end
end
local function notify(p,msg) if not p:IsBot() then p:ChatPrint('[BZR] '..msg) end end
local function teleport(s,p,e)
    local pair=s.links[e]
    if not pair or not intact(e) or not intact(pair.to.ent) then return false end
    local delta=p:GetPos()-pair.from.center
    local side=delta:Dot(pair.from.normal)>=0 and 1 or -1
    local dest,outward,ambush
    -- A rare misdirection leaves a live trap behind the player. Never auto-activate it.
    if s.forceAmbush[p] or math.random()<C.AmbushChance then
        s.forceAmbush[p]=nil
        local now=CurTime()
        for _,kind in ipairs({'demon','booby_trap'}) do
            local candidates={}
            for _,d in ipairs(s.ambushDoors[kind]) do
                local target=d.g.ent
                if s.entries[target]==d and intact(target) and not d.broken and not d.normal and not d.fuse and not d.spent
                    and not doorOpen(target) and (d.safeUntil or 0)<=now and (d.lastAttack or -math.huge)+C.DemonReturn<=now
                    and (d.lastAmbush or -math.huge)+C.DemonReturn<=now then candidates[#candidates+1]=d end
            end
            while #candidates>0 do
                local d=take(candidates,math.random(#candidates))
                dest,outward=exitPosition(p,d.g,-side)
                if not dest then dest,outward=exitPosition(p,d.g,side) end
                if dest then d.lastAmbush=now; ambush=true; break end
            end
            if dest then break end
        end
    end
    if not dest then dest,outward=exitPosition(p,pair.to,-side) end
    if not dest then notify(p,'Пространство за дверью заблокировано.'); return false end
    local view=p:EyeAngles()
    local incoming=pair.from.normal*(-side)
    local yaw=math.NormalizeAngle(view.y+math.AngleDifference(outward:Angle().y,incoming:Angle().y))
    local angle=ambush and Angle(0,outward:Angle().y,0) or Angle(view.p,yaw,0)
    if BZ.WOU and BZ.WOU.Displaced then BZ.WOU.Displaced(p) end
    p:SetPos(dest); p:SetLocalVelocity(vector_origin); p:SetEyeAngles(angle)
    return false -- prevent normal Use; no changes to locks or door inputs
end
local function actor(e)
    if not IsValid(e) then return end
    if e:IsPlayer() then return e end
    if e.GetOwner then local p=e:GetOwner(); if IsValid(p) and p:IsPlayer() then return p end end
    local p=e.owner or e.Owner; if IsValid(p) and p:IsPlayer() then return p end
end
local function validActor(p) return IsValid(p) and p:IsPlayer() and p:Alive() end
local function wrap(s,t,key,make)
    local old=t and t[key]; if not isfunction(old) then return end
    local replacement=make(old); t[key]=replacement
    s.wrappers[#s.wrappers+1]={t=t,key=key,old=old,new=replacement}
end
local function pack(...) return {n=select('#',...),...} end
local function withActor(s,p,fn,...)
    local previous=s.actor; s.actor=validActor(p) and p or previous
    local result=pack(pcall(fn,...)); s.actor=previous
    if not result[1] then error(result[2],0) end
    return unpack(result,2,result.n)
end
local function live(s,e,d)
    return state==s and IsValid(e) and s.entries[e]==d
end
local function protected(p)
    return not validActor(p) or p:HasGodMode() or (p.organism and p.organism.godmode)
        or (BZ.Mandom and BZ.Mandom.IsProtected and BZ.Mandom.IsProtected(BZ.Body(p)))
end
-- All delayed work has an owner; no uncancellable timer.Simple closures.
local function cancel(s,id)
    timer.Remove(id); s.timers[id]=nil
end
local function later(s,e,d,suffix,delay,fn)
    local id=s.id..'.'..e:EntIndex()..'.'..suffix
    s.timers[id]=e
    timer.Create(id,delay,1,function()
        s.timers[id]=nil
        if live(s,e,d) then fn() end
    end)
    return id
end
local function stopFuse(d)
    if d.fuseSound then d.fuseSound:Stop(); d.fuseSound=nil end
    if d.igniteSound then d.igniteSound:Stop(); d.igniteSound=nil end
end
local function cancelDoorTimers(s,e)
    local ids={}; for id,owner in pairs(s.timers) do if owner==e then ids[#ids+1]=id end end
    for _,id in ipairs(ids) do cancel(s,id) end
end
-- Engine I/O uses the original entity as caller for event-driven motion.
-- The guard permits these door inputs while suppressing normal Use. Do not edit map areaportal targets or door models.
local function fire(e,input,value,activator)
    e:Fire(input,value or '',0,activator or e,e)
end
local function open(e,p)
    fire(e,'Unlock')
    if e:GetClass()=='prop_door_rotating' and IsValid(p) then fire(e,'OpenAwayFrom','!activator',p)
    else fire(e,'Open','',p) end
end
local function toggle(e,p)
    if doorOpen(e) then fire(e,'Close') else open(e,p) end
end
local function setSpeed(e,v)
    if e.SetSaveValue and type(v)=='number' then e:SetSaveValue('Speed',v); e:SetSaveValue('m_flSpeed',v) end
end
local function setWait(e,v)
    if e.SetSaveValue and type(v)=='number' then
        if e:GetClass()=='prop_door_rotating' or e:GetClass()=='prop_door' then
            e:SetSaveValue('returndelay',v); e:SetSaveValue('m_flAutoReturnDelay',v)
        else e:SetSaveValue('wait',v); e:SetSaveValue('m_flWait',v) end
    end
end
local function restoreOriginal(s,e,closeForEvent)
    local initial=s.initial[e]; if not IsValid(e) or not initial then return end
    e.HP=initial.hp; e.Clawed=initial.clawed
    setSpeed(e,initial.speed)
    if type(initial.wait)=='number' and closeForEvent and (s.entries[e].kind=='respect' or s.entries[e].kind=='dont_look' or s.entries[e].kind=='demon' or s.entries[e].kind=='rejection') then setWait(e,-1) else setWait(e,initial.wait) end
    e:SetNoDraw(initial.nodraw); e:SetNotSolid(false)
    if e:GetSolid()~=initial.solid then e:SetSolid(initial.solid) end
    e:SetSolidFlags(initial.flags)
    if closeForEvent then fire(e,'Unlock'); fire(e,'Close'); return end
    if initial.open then fire(e,'Unlock'); fire(e,'Open') else fire(e,'Close') end
    if initial.locked~=nil then fire(e,(initial.locked==true or initial.locked==1) and 'Lock' or 'Unlock') end
end
local function knockback(p,dir,speed,ragdoll)
    if protected(p) then return end
    local impulse=dir:GetNormalized()*speed+Vector(0,0,45)
    if ragdoll and BZ.ZCity then
        local body=BZ.ZCity.Fake(p)
        if IsValid(body) then
            -- Native body, bounded impulse; no scripted health damage for non-lethal throws.
            for i=0,body:GetPhysicsObjectCount()-1 do
                local phys=body:GetPhysicsObjectNum(i); if IsValid(phys) then phys:AddVelocity(impulse) end
            end
            return
        end
    end
    if BZ.WOU and BZ.WOU.Displaced then BZ.WOU.Displaced(p) end
    if BZ.Body(p)==p then p:SetVelocity(impulse) end
end
local function restoreReplica(s,e)
    local r=s.replicas[e]; if not r then return end
    s.replicas[e]=nil; if r.prop then s.props[r.prop]=nil end
    if r.launch then cancel(s,r.launch) end; if r.finish then cancel(s,r.finish) end; if r.hitTimer then cancel(s,r.hitTimer) end; if r.motion then cancel(s,r.motion) end
    if IsValid(r.prop) then r.prop:Remove() end
    if IsValid(e) then
        if r.permanent then
            -- Broken doors remain open until the owned recharge restores the original.
            e:SetNoDraw(true); e:SetNotSolid(true)
        else
            e:SetNoDraw(false); e:SetNotSolid(false); if e:GetSolid()~=r.solid then e:SetSolid(r.solid) end; e:SetSolidFlags(r.flags)
        end
    end
end
-- A single owned one-shot per broken door. No per-door polling.
-- Only the opener is inverted; overlapping door effects are reference counted.
-- Client owns raw mouse/movement input; server bots use an active-only command hook.
local invertID=ID..'.invert'
local function sendInvert(p,on)
    if not IsValid(p) or p:IsBot() then return end
    net.Start('BZ.Door.Invert'); net.WriteBool(on); net.Send(p)
end
local function clearInvert(s,d,closeOnly)
    if closeOnly and d.invertAttack then return end
    if d.attackTimer then cancel(s,d.attackTimer); d.attackTimer=nil end
    d.invertAttack=nil; d.invertUntil=nil
    local p=d.inverted; if not p then return end
    d.inverted=nil
    local set=s.inversions[p]; if not set then return end
    set[d]=nil
    if not next(set) then s.inversions[p]=nil; sendInvert(p,false) end
    if not IsValid(p) or p:IsBot() then
        local bots=false; for w in pairs(s.inversions) do if IsValid(w) and w:IsBot() then bots=true; break end end
        if not bots then hook.Remove('StartCommand',invertID) end
    end
end
local function clearPlayerInvert(s,p)
    local set=s.inversions[p]; if not set then return end
    local pending={}; for d in pairs(set) do pending[#pending+1]=d end
    for _,d in ipairs(pending) do clearInvert(s,d) end
end
local function startInvert(s,d,p,attack)
    if protected(p) then return end
    if d.inverted==p and not attack then return end
    clearInvert(s,d)
    local set=s.inversions[p]
    if not set then set={}; s.inversions[p]=set; sendInvert(p,true) end
    set[d]=true; d.inverted=p; d.invertAttack=attack or nil
    if attack then d.invertUntil=d.safeUntil end
    if p:IsBot() then
        hook.Add('StartCommand',invertID,function(w,cmd)
            if state~=s or not s.inversions[w] or not w:IsBot() or not canWalk(w) then return end
            if w:GetNWBool('BZ.Puppet.Busy',false) then return end
            cmd:SetForwardMove(-cmd:GetForwardMove()); cmd:SetSideMove(-cmd:GetSideMove())
            local f,b,l,r=cmd:KeyDown(IN_FORWARD),cmd:KeyDown(IN_BACK),cmd:KeyDown(IN_MOVELEFT),cmd:KeyDown(IN_MOVERIGHT)
            cmd:RemoveKey(IN_FORWARD); cmd:RemoveKey(IN_BACK); cmd:RemoveKey(IN_MOVELEFT); cmd:RemoveKey(IN_MOVERIGHT)
            if f then cmd:AddKey(IN_BACK) end; if b then cmd:AddKey(IN_FORWARD) end
            if l then cmd:AddKey(IN_MOVERIGHT) end; if r then cmd:AddKey(IN_MOVELEFT) end
        end)
    end
end
local function recharge(s,e,d)
    d.safeUntil=CurTime()+C.RestoreDelay
    later(s,e,d,'restore',C.RestoreDelay,function()
        clearInvert(s,d); d.exorcised=nil
        restoreReplica(s,e)
        d.broken=nil; d.normal=d.kind=='paradox' and not s.links[e] or nil; d.spent=nil; d.fuse=nil; d.breakFuse=nil
        d.fuseSide=nil; d.swinging=nil; d.rejecting=nil; d.rejectAttempts=nil; d.mimicSwing=nil; d.safeUntil=nil
        stopFuse(d)
        restoreOriginal(s,e,true)
    end)
end
local function stopNear(s,d)
    if not d.nearRegistered then return end
    d.nearRegistered=nil; s.nearCount=math.max(0,(s.nearCount or 0)-1)
    if s.nearCount==0 and s.nearID then timer.Remove(s.nearID); s.nearID=nil end
end
local function unlink(s,e)
    local old=s.links[e]; if not old then return end
    s.links[e]=nil
    for source,l in pairs(s.links) do
        if l.to.ent==e then
            if old.to.ent~=source and s.links[old.to.ent] and intact(old.to.ent) then l.to=old.to
            else
                s.links[source]=nil; local d=s.entries[source]; if d then d.normal=true; fire(source,'Unlock') end
            end
            break
        end
    end
end
local function collapse(s,e,d,vel,p,throw,lethal,permanent,allowProxy)
    if s.replicas[e] or not intact(e) then return false end
    local function replica(model,proxy)
        local prop=ents.Create('prop_physics')
        if not IsValid(prop) then return end
        prop.BZDoorRevenge=true -- already excluded by MANDOM's history adapter
        prop:SetModel(model); prop:SetPos(e:GetPos()+Vector(0,0,2)); prop:SetAngles(e:GetAngles())
        if not proxy then prop:SetMaterial(e:GetMaterial()); prop:SetSkin(e:GetSkin()); prop:SetColor(e:GetColor()) end
        prop:Spawn(); prop:Activate()
        if not IsValid(prop:GetPhysicsObject()) then prop:Remove(); return end
        return prop
    end
    local prop
    if d.g.breakable then
        prop=replica(e:GetModel(),false)
        if not IsValid(prop) then d.g.breakable=false end
    end
    -- Brush doors cannot become prop_physics. Only self-activated FALLING uses
    -- a stock physical proxy; a native destruction request never substitutes it.
    if not IsValid(prop) and allowProxy then
        prop=replica('models/props_c17/door01_left.mdl',true)
        if IsValid(prop) then
            local offset=prop:WorldSpaceCenter()-prop:GetPos()
            prop:SetPos(d.g.center-offset+Vector(0,0,2))
        end
    end
    if not IsValid(prop) then return false end
    local r={prop=prop,solid=e:GetSolid(),flags=e:GetSolidFlags(),target=p,permanent=permanent}
    s.replicas[e]=r; if IsValid(prop) then s.props[prop]=e end
    if permanent then
        d.broken=true; recharge(s,e,d)
        local marker=s.markers[e]; s.markers[e]=nil; if IsValid(marker) then marker:Remove() end
        fire(e,'Unlock'); fire(e,'Open')
    end
    e:SetNoDraw(true); e:SetNotSolid(true)
    local phys=prop:GetPhysicsObject()
    prop:SetCollisionGroup(COLLISION_GROUP_NONE)
    phys:EnableMotion(true); phys:Wake(); phys:SetMass(math.Clamp(phys:GetMass(),30,70))
    phys:SetVelocity(isvector(vel) and vel:GetNormalized()*100+Vector(0,0,-45) or Vector(0,0,-45))
    phys:AddAngleVelocity(Vector(100,65,0)); prop:EmitSound(C.Sounds.fall,75,95)
    if throw and validActor(p) then
        prop:AddCallback('PhysicsCollide',function(self,data)
            if not live(s,e,d) or s.replicas[e]~=r or not r.launched or r.hit or protected(p) then return end
            if (data.OurOldVelocity and data.OurOldVelocity:Length() or data.Speed or 0)<240 or (data.HitEntity~=p and data.HitEntity~=BZ.Body(p)) then return end
            r.hit=true
            r.hitTimer=later(s,e,d,'hit',0,function()
                if s.replicas[e]~=r or protected(p) then return end
                if lethal then p:Kill() else
                    local dir=data.OurOldVelocity or (BZ.Body(p):WorldSpaceCenter()-prop:WorldSpaceCenter())
                    knockback(p,dir,C.ThrowPush,true)
                    if IsValid(prop) and IsValid(prop:GetPhysicsObject()) then prop:GetPhysicsObject():SetVelocity(vector_origin) end
                end
            end)
        end)
        r.launch=later(s,e,d,'launch',2,function()
            if s.replicas[e]~=r then return end
            if not IsValid(prop) or not validActor(p) then restoreReplica(s,e); return end
            local body=BZ.Body(p); local object=prop:GetPhysicsObject()
            if not IsValid(body) or not IsValid(object) then restoreReplica(s,e); return end
            local delta=body:WorldSpaceCenter()-prop:WorldSpaceCenter()
            if delta:Length()>1800 or delta:Length()<1 then restoreReplica(s,e); return end
            r.launched=true; object:Wake(); object:SetVelocity(delta:GetNormalized()*(lethal and C.BreakThrowSpeed or C.UseThrowSpeed)+Vector(0,0,45))
            prop:EmitSound(C.Sounds.launch,75,85)
        end)
        r.finish=later(s,e,d,'finish',7,function() restoreReplica(s,e) end)
    elseif permanent then
        -- Retain the fallen door as ordinary debris; no periodic simulation in Lua.
        r.finish=later(s,e,d,'debris',5,function() if IsValid(prop) then prop:SetCollisionGroup(COLLISION_GROUP_WEAPON) end end)
    end
    return true
end
-- Flying replicas are non-solid while driven: the only impacts are our bounded native impulses.
-- This avoids Source prop damage, wall tunnelling side effects and physics explosions.
local function stopFlight(r)
    local prop=r.prop; r.flying=nil
    if not IsValid(prop) then return end
    local phys=prop:GetPhysicsObject()
    if IsValid(phys) then
        -- A chase may end inside brush geometry. Drop at the last clear position instead.
        if r.lastClear then prop:SetPos(r.lastClear) else prop:SetPos(r.origin) end
        if prop.SetMoveType then prop:SetMoveType(MOVETYPE_VPHYSICS) end
        phys=prop:GetPhysicsObject()
        if IsValid(phys) then phys:EnableMotion(true); phys:Wake(); phys:SetVelocity(Vector(0,0,-80)) end
    end
    prop:SetCollisionGroup(COLLISION_GROUP_WEAPON); prop:SetNotSolid(false)
end
local function clearFlightPos(pos,prop)
    if not util.IsInWorld(pos) then return false end
    local tr=util.TraceHull({start=pos,endpos=pos,mins=Vector(-42,-42,-42),maxs=Vector(42,42,42),mask=MASK_SOLID_BRUSHONLY,filter=prop})
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end
local function segmentDistanceSqr(p,a,b)
    local delta=b-a; local len=delta:LengthSqr()
    local t=len>0 and math.Clamp((p-a):Dot(delta)/len,0,1) or 0
    return p:DistToSqr(a+delta*t)
end
local function launchFlight(s,e,d,p,vortex,vel,allowProxy)
    if not collapse(s,e,d,vel,p,false,false,true,allowProxy) then return end
    local r=s.replicas[e]; if not r or not IsValid(r.prop) then return end
    if r.finish then cancel(s,r.finish); r.finish=nil end
    local prop=r.prop
    prop:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    -- Keep a fallen leaf until recharge. No motion timer once it lands.
    r.launch=later(s,e,d,'flight_launch',vortex and 1 or C.FallingDelay,function()
        if s.replicas[e]~=r or not IsValid(prop) then return end
        if not vortex and not validActor(p) then prop:SetCollisionGroup(COLLISION_GROUP_WEAPON); return end
        local phys=prop:GetPhysicsObject(); if not IsValid(phys) then return end
        local started=CurTime(); local origin=prop:GetPos(); r.origin=origin; local last=started; local hit={}
        local pos=origin; r.lastClear=clearFlightPos(pos,prop) and pos or nil
        if not r.lastClear then
            for _,side in ipairs({1,-1}) do local candidate=d.g.center+d.g.normal*(side*65); if clearFlightPos(candidate,prop) then r.lastClear=candidate; break end end
        end
        r.flying=true; r.launched=true; prop:SetNotSolid(true); phys:EnableMotion(false)
        if prop.SetMoveType then prop:SetMoveType(MOVETYPE_NONE) end
        local function finish()
            if r.motion then cancel(s,r.motion); r.motion=nil end
            stopFlight(r)
        end
        prop:EmitSound(C.Sounds.launch,78,95)
        local function step()
            if not live(s,e,d) or s.replicas[e]~=r or not IsValid(prop) then finish(); return end
            local now=CurTime(); local elapsed=now-started; local dt=math.Clamp(now-last,0,C.ChaseStep*2); last=now
            local target=not vortex and validActor(p) and BZ.Body(p) or nil
            if (vortex and elapsed>=C.VortexTime) or (not vortex and (not IsValid(target) or elapsed>=C.ChaseMax)) then finish(); return end
            local dest
            if vortex then
                local a=elapsed*8.6; local radius=80+55*math.sin(elapsed*5.7)
                dest=origin+Vector(math.cos(a)*radius,math.sin(a)*radius,30+45*math.sin(elapsed*7.3))
            else
                local delta=target:WorldSpaceCenter()-pos; local distance=delta:Length()
                if elapsed>=0.65 and distance>C.ChaseEscape then finish(); return end
                dest=pos+delta:GetNormalized()*math.min(distance,C.ChaseSpeed*dt)
            end
            if clearFlightPos(dest,prop) then r.lastClear=dest end
            local ang=Angle(elapsed*480,elapsed*720,elapsed*380)
            prop:SetPos(dest); prop:SetAngles(ang)
            if IsValid(phys) and phys.SetPos then phys:SetPos(dest); phys:SetAngles(ang) end
            if vortex then
                for _,victim in ipairs(player.GetAll()) do
                    if validActor(victim) and IsValid(BZ.Body(victim)) and now>=(hit[victim] or 0) and segmentDistanceSqr(BZ.Body(victim):WorldSpaceCenter(),pos,dest)<68*68 then
                        hit[victim]=now+0.9; knockback(victim,BZ.Body(victim):WorldSpaceCenter()-dest,540,true)
                    end
                end
            elseif now>=(hit[p] or 0) and segmentDistanceSqr(target:WorldSpaceCenter(),pos,dest)<40*40 then
                hit[p]=now+1; knockback(p,(dest-pos):LengthSqr()>0.01 and dest-pos or d.g.normal,C.FlightPush,true)
            end
            pos=dest
        end
        r.motion=s.id..'.'..e:EntIndex()..'.flight_motion'
        s.timers[r.motion]=e; timer.Create(r.motion,C.ChaseStep,0,step)
        step()
    end)
end
-- Only the gaze replica uses these helpers. Model origins are often at the hinge
-- or bottom, so moving/checking the origin as if it were the center embeds the leaf.
local function gazeCenter(r)
    local offset=r.gazeLocalCenter*1; offset:Rotate(r.prop:GetAngles())
    return r.prop:GetPos()+offset
end
local function gazePose(r,center,ang)
    local offset=r.gazeLocalCenter*1; offset:Rotate(ang)
    local origin=center-offset; local prop=r.prop
    prop:SetAngles(ang); prop:SetPos(origin)
    local phys=prop:GetPhysicsObject()
    if IsValid(phys) and phys.SetPos then phys:SetAngles(ang); phys:SetPos(origin) end
end
local function gazeClear(r,center,full)
    if not util.IsInWorld(center) then return false end
    local tr=util.TraceHull({start=center,endpos=center,mins=r.gazeMins,maxs=r.gazeMaxs,
        mask=full and (MASK_SOLID or MASK_SOLID_BRUSHONLY) or MASK_SOLID_BRUSHONLY,filter=r.prop})
    return not tr.Hit and not tr.StartSolid and not tr.AllSolid
end
local function stopGazeFlight(r)
    r.flying=nil
    local prop=r.prop; if not IsValid(prop) then return end
    local center=gazeCenter(r); local drop
    -- Preserve the observed position if possible. Search downward first when
    -- the target is upstairs and the leaf is just inside a floor/ceiling.
    if gazeClear(r,center,true) then drop=center else
        for _,z in ipairs({-16,-32,-64,-96,-128,16,32,64}) do
            local candidate=center+Vector(0,0,z)
            if gazeClear(r,candidate,true) then drop=candidate; break end
        end
        if not drop then
            for _,off in ipairs({Vector(48,0,0),Vector(-48,0,0),Vector(0,48,0),Vector(0,-48,0)}) do
                local candidate=center+off
                if gazeClear(r,candidate,true) then drop=candidate; break end
            end
        end
        if not drop and r.gazeLastClear and gazeClear(r,r.gazeLastClear,true) then drop=r.gazeLastClear end
    end
    -- No safe pose: remain stationary and non-solid until unseen or restored.
    -- Never re-enable VPhysics at a known embedded position.
    if not drop then return end
    gazePose(r,drop,r.gazeRestAngle)
    if prop.SetMoveType then prop:SetMoveType(MOVETYPE_VPHYSICS) end
    local phys=prop:GetPhysicsObject()
    if IsValid(phys) then
        if phys.GetAngleVelocity then phys:AddAngleVelocity(phys:GetAngleVelocity()*-1) end
        prop:SetCollisionGroup(COLLISION_GROUP_WEAPON); prop:SetNotSolid(false)
        phys:EnableMotion(true); phys:Wake(); phys:SetVelocity(Vector(0,0,-80))
    end
end
-- DON'T LOOK revenge: no work until destruction; one owned flight timer until restore.
local function visibleLeaf(p,prop,r)
    local eye=p:EyePos(); local a=p:EyeAngles()
    local pitch,yaw=math.rad(a.p),math.rad(a.y)
    local forward=Vector(math.cos(pitch)*math.cos(yaw),math.cos(pitch)*math.sin(yaw),-math.sin(pitch))
    local right=Vector(-math.sin(yaw),math.cos(yaw),0)
    local up=Vector(math.sin(pitch)*math.cos(yaw),math.sin(pitch)*math.sin(yaw),math.cos(pitch))
    local fov=p.GetFOV and p:GetFOV() or 90; if fov<=0 then fov=90 end
    local horizontal=math.tan(math.rad(math.Clamp(fov,20,150)*0.5))*1.34
    local vertical=math.tan(math.rad(math.Clamp(fov,20,150)*0.5))*0.75
    local filter={p,BZ.Body(p)}
    local function check(localPos)
        local point=prop.LocalToWorld and prop:LocalToWorld(localPos) or (prop:GetPos()+localPos)
        local delta=point-eye; local depth=delta:Dot(forward)
        if depth<=0 or math.abs(delta:Dot(right))>depth*horizontal or math.abs(delta:Dot(up))>depth*vertical then return false end
        local tr=util.TraceLine({start=eye,endpos=point,mask=MASK_VISIBLE or MASK_SOLID_BRUSHONLY,filter=filter})
        return not tr.Hit or tr.Entity==prop or (tr.Fraction or 0)>=0.995
    end
    -- Cache local geometry once, prefer last visible point (usually one ray while watched).
    local points=r.gazePoints; local prev=r.lastSeenPoint
    if prev and check(points[prev]) then return true end
    for i,point in ipairs(points) do
        if i~=prev and check(point) then r.lastSeenPoint=i; return true end
    end
    return false
end
local function gazeRevenge(s,e,d,p,vel)
    if not collapse(s,e,d,vel,p,false,false,true) then return end
    local r=s.replicas[e]; if not r or not IsValid(r.prop) or not validActor(p) then return end
    if r.finish then cancel(s,r.finish); r.finish=nil end
    local prop=r.prop; local last=CurTime(); local nextHit=0; r.origin=prop:GetPos()
    local lo,hi=prop:OBBMins(),prop:OBBMaxs(); r.gazeLocalCenter=(lo+hi)*0.5; r.gazePoints={r.gazeLocalCenter}
    local size=hi-lo
    r.gazeRestAngle=size.x<=size.y and Angle(90,0,0) or Angle(0,0,90)
    local extent=Vector(0,0,0)
    for _,x in ipairs({lo.x,hi.x}) do for _,y in ipairs({lo.y,hi.y}) do for _,z in ipairs({lo.z,hi.z}) do
        local v=Vector(x,y,z)-r.gazeLocalCenter; v:Rotate(r.gazeRestAngle)
        extent.x=math.max(extent.x,math.abs(v.x)); extent.y=math.max(extent.y,math.abs(v.y)); extent.z=math.max(extent.z,math.abs(v.z))
    end end end
    extent=extent+Vector(2,2,2); r.gazeMins=extent*-1; r.gazeMaxs=extent
    local initial=gazeCenter(r); if gazeClear(r,initial,false) then r.gazeLastClear=initial end
    for ix=0,2 do for iy=0,2 do for iz=0,2 do
        if ix~=1 or iy~=1 or iz~=1 then
            r.gazePoints[#r.gazePoints+1]=Vector(lo.x+(hi.x-lo.x)*ix/2,lo.y+(hi.y-lo.y)*iy/2,lo.z+(hi.z-lo.z)*iz/2)
        end
    end end end
    prop:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    r.motion=s.id..'.'..e:EntIndex()..'.gaze_motion'; s.timers[r.motion]=e
    local function finish()
        if r.motion then cancel(s,r.motion); r.motion=nil end
        if r.flying then stopGazeFlight(r) end
    end
    timer.Create(r.motion,C.ChaseStep,0,function()
        if not live(s,e,d) or s.replicas[e]~=r or not IsValid(prop) or not validActor(p) then finish(); return end
        local body=BZ.Body(p); if not IsValid(body) then finish(); return end
        local now=CurTime(); local dt=math.Clamp(now-last,0,C.ChaseStep*2); last=now
        if visibleLeaf(p,prop,r) then
            if r.flying then stopGazeFlight(r) end
            return
        end
        local phys=prop:GetPhysicsObject(); if not IsValid(phys) then finish(); return end
        local pos=gazeCenter(r)
        if not r.flying then
            if gazeClear(r,pos,false) then r.gazeLastClear=pos end
            r.flying=true; prop:SetNotSolid(true); phys:EnableMotion(false)
            if prop.SetMoveType then prop:SetMoveType(MOVETYPE_NONE) end
            prop:EmitSound(C.Sounds.launch,72,78)
        end
        local delta=body:WorldSpaceCenter()-pos; local distance=delta:Length()
        local dest=pos+delta:GetNormalized()*math.min(distance,C.GazeChaseSpeed*dt)
        if gazeClear(r,dest,false) then r.gazeLastClear=dest end
        local ang=Angle(0,delta:Angle().y,0)
        gazePose(r,dest,ang)
        if now>=nextHit and canWalk(p) and segmentDistanceSqr(body:WorldSpaceCenter(),pos,dest)<40*40 then
            nextHit=now+C.GazeHitInterval
            knockback(p,distance>1 and delta or d.g.normal,C.FlightPush,true)
        end
    end)
end
local function detonate(s,e,d)
    stopFuse(d); d.fuse=nil; d.spent=true
    local pos=d.g.center; local outward=d.g.normal*(d.fuseSide or 1)
    local offset=d.g.halfDepth+10
    local tr=util.TraceLine({start=pos+outward*offset,endpos=pos+outward*offset,mask=MASK_SOLID_BRUSHONLY,filter=e})
    if tr.StartSolid then pos=pos-outward*offset else pos=pos+outward*offset end
    if util.NetworkStringToID and util.NetworkStringToID('projectileFarSound')~=0 then
        -- Identical packet layout to ent_hg_grenade: native close/distant acoustic layers.
        net.Start('projectileFarSound'); net.WriteString(C.Sounds.explosion)
        net.WriteString('m67/m67_detonate_far_dist_01.wav'); net.WriteVector(pos); net.WriteEntity(e)
        net.WriteBool(false); net.WriteString('m67/water/m67_water_detonate_01.wav'); net.Broadcast()
    else
        sound.Play('ambient/explosions/explode_4.wav',pos,120,100,1)
    end
    ParticleEffect('pcf_jack_airsplode_small3',pos,Angle(0,0,0))
    hg.ExplosionEffect(pos,C.TrapRadius,C.TrapDamage)
    -- Do not call hgBlastDoors: no recursive door reactions from the trap's own blast.
    -- Uses the Z-City organism damage pipeline through native DMG_BLAST.
    local previous=s.trapBlast; s.trapBlast=true
    local ok,err=pcall(util.BlastDamage,e,e,pos,C.TrapRadius,C.TrapDamage); s.trapBlast=previous
    if not ok then ErrorNoHalt("[BZR] Door trap damage: "..tostring(err).."\n") end
    if d.breakFuse then collapse(s,e,d,vector_origin,nil,false,false,true) end
    if not d.broken then recharge(s,e,d); open(e) end
end
local function arm(s,e,d,broken,p)
    if d.broken or d.normal then return end
    if d.spent then
        if broken then collapse(s,e,d,vector_origin,nil,false,false,true) else toggle(e,p) end
        return
    end
    local now=CurTime(); local due=now+(broken and C.TrapBreakDelay or C.TrapUseDelay)
    if d.fuse and (not broken or d.fuse<=due) then if broken then d.breakFuse=true end; return end
    d.breakFuse=d.breakFuse or broken; d.fuse=due
    if validActor(p) then d.fuseSide=(p:GetPos()-d.g.center):Dot(d.g.normal)>=0 and 1 or -1 end
    if not d.fuseSound then
        -- Use the actual thrown pipebomb fuse, plus the SWEP ignition layer (both owned).
        local path=C.Sounds.warning
        e:EmitSound('weapons/molotov/handling/molotov_ignite.wav',95,100,1)
        if file and not file.Exists('sound/'..path,'GAME') then path=C.Sounds.ignite end
        if file and not file.Exists('sound/'..path,'GAME') then path='ambient/fire/fire_small_loop1.wav' end
        d.fuseSound=CreateSound(e,path)
        if d.fuseSound then d.fuseSound:SetSoundLevel(110); d.fuseSound:PlayEx(1,100) end
        if path~=C.Sounds.ignite and (not file or file.Exists('sound/'..C.Sounds.ignite,'GAME')) then
            d.igniteSound=CreateSound(e,C.Sounds.ignite)
            if d.igniteSound then d.igniteSound:SetSoundLevel(100); d.igniteSound:PlayEx(1,100) end
        end
    end
    later(s,e,d,'fuse',due-now,function() if not d.spent then detonate(s,e,d) end end)
end
local function steal(s,e,d,p)
    if protected(p) then return end
    local w=p:GetActiveWeapon(); if not IsValid(w) or w:GetClass()=='weapon_hands_sh' then return end
    local class=w:GetClass()
    -- Next engine tick: don't remove a SWEP while its own PrimaryAttackAdd is still running.
    later(s,e,d,'confiscate',0,function()
        if protected(p) or not IsValid(w) or w:GetOwner()~=p then return end
        if not p:HasWeapon('weapon_hands_sh') then p:Give('weapon_hands_sh') end
        p:SelectWeapon('weapon_hands_sh'); p:StripWeapon(class); p:SelectWeapon('weapon_hands_sh')
    end)
end
local function swing(s,e,d,p)
    if d.swinging then return end
    if doorOpen(e) then fire(e,'Close'); return end
    d.swinging=true
    local direction=p:GetPos()-d.g.center; direction.z=0
    if direction:LengthSqr()<1 then direction=d.g.normal end
    direction=direction:GetNormalized()
    -- Prop doors open away from a target on the opposite side, i.e. toward the player.
    -- The temporary marker exists only for this actual swing.
    if e:GetClass()=='prop_door_rotating' then
        local marker=ents.Create('info_target')
        if IsValid(marker) then
            marker:SetName(s.id..'.swing.'..e:EntIndex()); marker:SetPos(d.g.center-direction*90); marker:Spawn()
            s.markers[e]=marker; fire(e,'Unlock'); fire(e,'OpenAwayFrom',marker:GetName(),marker)
        else open(e,p) end
    else open(e,p) end
    local ends=CurTime()+C.SwingDuration
    local function finishSwing()
        local marker=s.markers[e]; s.markers[e]=nil; if IsValid(marker) then marker:Remove() end
        d.swinging=nil
    end
    local function checkSwing()
        if d.broken or not validActor(p) or not IsValid(BZ.Body(p)) or CurTime()>=ends then finishSwing(); return end
        local center=BZ.Body(p):WorldSpaceCenter()
        if center:DistToSqr(d.g.center)>160*160 then finishSwing(); return end
        -- Check the moving leaf, not the closed doorway. No push if the player dodges the swing.
        if doorOpen(e) and center:DistToSqr(e:NearestPoint(center))<=C.SwingContact*C.SwingContact then
            finishSwing(); knockback(p,direction,C.SwingPush,true); e:EmitSound(C.Sounds.slam,70,100)
        else later(s,e,d,'swing',0.05,checkSwing) end
    end
    later(s,e,d,'swing',0.05,checkSwing)
end
local function reject(s,e,d,p)
    if d.rejecting then return end
    if doorOpen(e) then fire(e,'Close'); return end
    open(e,p)
    -- Each player must first make four unsuccessful opening attempts at this door.
    -- Sparse per-door counters are allocated only on first actual use.
    local attempts=d.rejectAttempts or setmetatable({},{__mode='k'}); d.rejectAttempts=attempts
    local n=(attempts[p] or 0)+1
    attempts[p]=math.min(n,5)
    if n>4 and math.random(100)<=15 then attempts[p]=nil; return end
    d.rejecting=true
    later(s,e,d,'slam',math.Rand(0.10,0.20),function()
        d.rejecting=nil; if d.broken or d.normal then return end
        fire(e,'Close'); e:EmitSound(C.Sounds.slam,75,100)
    end)
end
local function demonAttack(e,p)
    if protected(p) or not BZ.ZCity.Ready(p) then return end
    local org=p.organism
    e:EmitSound(C.Sounds.scream,105,95,1)
    if hg.ExplosionDisorientation and type(org.disorientation)=='number' then hg.ExplosionDisorientation(p,0.75,3) elseif p.AddTinnitus then p:AddTinnitus(0.75,true) end
    net.Start('BZ.Door.Demon'); net.Send(p)
    local arms={}
    for _,limb in ipairs({'larm','rarm'}) do if org[limb..'amputated']==false then arms[#arms+1]=limb end end
    if #arms>0 then BZ.ZCity.Amputate(p,{arms[math.random(#arms)]})
    elseif org.larmamputated==true and org.rarmamputated==true then hg.ExplodeHead(p); return end
    if p.organism==org and type(org.brain)=='number' then org.brain=math.Clamp(org.brain+0.10,0,1); p.fullsend=true end
end
local function demon(s,e,d,p)
    if doorOpen(e) then clearInvert(s,d,true); fire(e,'Close'); return end
    open(e,p)
    if (d.safeUntil or 0)<=CurTime() then
        d.exorcised=nil; d.lastAttack=CurTime(); recharge(s,e,d); startInvert(s,d,p,true); demonAttack(e,p)
    elseif d.exorcised then startInvert(s,d,p) end
end
-- Hysteria impostor: identical ambient motion, one ambush per 40 seconds.
-- The crossing path uses the original doorway plane, not the current swung leaf.
local function mimicSwing(s,e,d,p,through)
    if d.mimicSwing then return end
    if (d.safeUntil or 0)>CurTime() then toggle(e,p); return end
    d.safeUntil=CurTime()+C.DemonReturn; d.mimicSwing=true
    local dir=p:GetPos()-d.g.center; dir.z=0
    if dir:LengthSqr()<1 then dir=d.g.normal end
    dir=dir:GetNormalized()
    local initial=s.initial[e]
    if initial and type(initial.speed)=='number' and e.SetSaveValue then e:SetSaveValue('m_flSpeed',C.MimicSpeed) end
    local function finish()
        d.mimicSwing=nil
        if initial and type(initial.speed)=='number' and e.SetSaveValue then e:SetSaveValue('m_flSpeed',initial.speed) end
        local marker=s.markers[e]; s.markers[e]=nil; if IsValid(marker) then marker:Remove() end
        d.nextNear=CurTime()+0.8
    end
    -- Direct crossing is already a contact with the doorway. E requires proximity to the leaf.
    if through then knockback(p,dir,C.MimicPush,true) end
    fire(e,'Close'); e:EmitSound(C.Sounds.slam,78,95)
    later(s,e,d,'mimic_open',0.18,function()
        if d.broken then finish(); return end
        local marker=ents.Create('info_target')
        if IsValid(marker) then marker:SetName(s.id..'.mimic.'..e:EntIndex()); marker:SetPos(d.g.center-dir*90); marker:Spawn(); s.markers[e]=marker; open(e,marker) else open(e,p) end
        if not through and validActor(p) and IsValid(BZ.Body(p)) and BZ.Body(p):WorldSpaceCenter():DistToSqr(d.g.center)<95*95 then knockback(p,dir,C.MimicPush,true) end
        later(s,e,d,'mimic_close',0.32,function()
            fire(e,'Close')
            later(s,e,d,'mimic_reverse',0.24,function()
                if IsValid(marker) then marker:SetPos(d.g.center+dir*90); open(e,marker) else open(e,p) end
                later(s,e,d,'mimic_finish',0.35,finish)
            end)
        end)
    end)
end
local function knock(p,key)
    local s=state; if not s or key~=IN_RELOAD or not canWalk(p) then return end
    local tr=hg.eyeTrace(p,110); local e=tr and tr.Entity; local d=s.entries[e]
    if not d or d.kind~='demon' or d.broken or d.normal or not intact(e) then return end
    local w=p:GetActiveWeapon()
    -- Knock with hands, not when reloading a gun. Do not suppress the native reload hook.
    if not IsValid(w) or w:GetClass()~='weapon_hands_sh' then return end
    if (d.safeUntil or 0)>CurTime() then return end
    recharge(s,e,d); d.exorcised=true
    e:EmitSound(C.Sounds.knock,65,100,0.65)
    e:EmitSound(C.Sounds.scream,55,100,0.25)
end
-- Rituals have no listeners or repeating timer until an actual E interaction.
-- One owner per door and one ritual per player; completion/abort removes both references.
local ritualID=ID..'.ritual'
local function ritualClose(s,e,d,fast)
    if not live(s,e,d) or d.broken then return end
    if fast then
        setSpeed(e,math.max(600,(s.initial[e].speed or 100)*5))
        d.ritualClosing=true
        later(s,e,d,'ritual_close',0.6,function()
            d.ritualClosing=nil; setSpeed(e,s.initial[e].speed)
        end)
    end
    fire(e,'Close')
end
local function endRitual(s,r,close,fast)
    if not r or s.rituals[r.p]~=r then return end
    s.rituals[r.p]=nil; r.d.ritual=nil; s.ritualCount=s.ritualCount-1
    if close and r.opening then ritualClose(s,r.e,r.d,fast) end
    if s.ritualCount==0 then
        timer.Remove(s.id..'.ritual'); hook.Remove('KeyPress',ritualID); hook.Remove('KeyRelease',ritualID); hook.Remove('Fake',ritualID)
    end
end
local function ritualInRange(r)
    return canWalk(r.p) and r.p:EyePos():DistToSqr(r.e:NearestPoint(r.p:EyePos()))<=C.RitualRange*C.RitualRange
        and r.p:GetPos():DistToSqr(r.d.g.center)<(C.RitualRange+45)^2
end
local function finishRitual(s,r)
    endRitual(s,r,false)
    local e,d=r.e,r.d
    setSpeed(e,s.initial[e].speed); d.ritualOpen=true
    if not r.opening then open(e,r.p) end
    e:EmitSound(C.Sounds.knock,65,112,0.65)
    later(s,e,d,'ritual_return',C.RestoreDelay,function()
        d.ritualOpen=nil; fire(e,'Close')
    end)
end
local function lookAtDoor(r)
    local delta=r.d.g.center-r.p:EyePos()
    local a=r.p:EyeAngles()
    -- Compare with the stable doorway center, not the moving leaf.
    local pitch,yaw=math.rad(a.p),math.rad(a.y)
    local forward=Vector(math.cos(pitch)*math.cos(yaw),math.cos(pitch)*math.sin(yaw),-math.sin(pitch))
    return delta:LengthSqr()<1 or forward:Dot(delta:GetNormalized())>0.5
end
local function angularSpan(a,b)
    if not (isangle(a) or isvector(a)) or not (isangle(b) or isvector(b)) then return nil end
    local function diff(x,y) return math.abs(math.AngleDifference(x,y)) end
    local ap,ay,ar; if isangle(a) then ap,ay,ar=a.p,a.y,a.r else ap,ay,ar=a.x,a.y,a.z end
    local bp,by,br; if isangle(b) then bp,by,br=b.p,b.y,b.r else bp,by,br=b.x,b.y,b.z end
    return math.max(diff(ap,bp),diff(ay,by),diff(ar,br))
end
local function slowSpeed(e)
    local class=e:GetClass(); local span
    if class=='func_door' then
        local a,b=e:GetInternalVariable('m_vecPosition1'),e:GetInternalVariable('m_vecPosition2')
        if isvector(a) and isvector(b) then span=a:Distance(b) end
    elseif class=='func_door_rotating' then
        span=angularSpan(e:GetInternalVariable('m_vecAngle1'),e:GetInternalVariable('m_vecAngle2'))
    else
        local a=e:GetInternalVariable('m_angRotationClosed')
        span=angularSpan(a,e:GetInternalVariable('m_angRotationOpenForward')) or angularSpan(a,e:GetInternalVariable('m_angRotationOpenBack'))
    end
    return math.max(0.1,(span and span>0 and span or 90)/C.LookDuration)
end
local function ritualTick(s)
    local now=CurTime()
    for _,r in pairs(s.rituals) do
        if not live(s,r.e,r.d) or r.d.broken or not ritualInRange(r) then endRitual(s,r,true,true)
        elseif r.d.kind=='dont_look' then
            local looking=lookAtDoor(r)
            if not r.opening and not looking then
                r.opening=now; setSpeed(r.e,slowSpeed(r.e)); open(r.e,r.p)
                r.e:EmitSound(C.Sounds.knock,65,62,0.8)
            elseif r.opening then
                if looking then
                    endRitual(s,r,true,true); r.e:EmitSound(C.Sounds.slam,75,105)
                    local dir=r.p:GetPos()-r.d.g.center; dir.z=0
                    knockback(r.p,dir:LengthSqr()>0.01 and dir or r.d.g.normal,C.LookPush,false)
                elseif now-r.opening>=C.LookDuration then
                    local e=r.e; local class=e:GetClass()
                    local full=(class=='prop_door_rotating' or class=='prop_door') and e:GetInternalVariable('m_eDoorState')==2
                        or ((class=='func_door' or class=='func_door_rotating') and e:GetInternalVariable('m_toggle_state')==0)
                    if full then finishRitual(s,r)
                    elseif now-r.opening>=C.LookDuration+5 then endRitual(s,r,true,true) end
                end
            end
        end
    end
end
local function ritualUse(s,e,d,p)
    if d.ritualOpen or d.ritualClosing or d.ritual then return end
    if s.rituals[p] then endRitual(s,s.rituals[p],true,true) end
    local r={p=p,e=e,d=d,bows=0,duckReady=not p:KeyDown(IN_DUCK)}
    s.rituals[p]=r; d.ritual=r; s.ritualCount=s.ritualCount+1
    -- Deliberate audible tells: two soft knocks versus a low lock/creak-like double tone.
    e:EmitSound(C.Sounds.knock,70,d.kind=='respect' and 105 or 55,0.9)
    if s.ritualCount~=1 then return end
    hook.Add('KeyPress',ritualID,function(w,key)
        local a=s.rituals[w]; if not a or a.d.kind~='respect' then return end
        if not ritualInRange(a) then endRitual(s,a,true,true); return end
        if key==IN_JUMP then a.bows=0; a.duckReady=not w:KeyDown(IN_DUCK); a.e:EmitSound(C.Sounds.knock,60,65,0.6)
        elseif key==IN_DUCK and a.duckReady and w:OnGround() then
            a.duckReady=false; a.bows=a.bows+1; a.e:EmitSound(C.Sounds.knock,65,100+a.bows*10,0.8)
            -- Count completed bows on release rather than accepting a held key twice.
        end
    end)
    hook.Add('KeyRelease',ritualID,function(w,key)
        local a=s.rituals[w]; if not a or a.d.kind~='respect' or key~=IN_DUCK then return end
        if not ritualInRange(a) then endRitual(s,a,true,true); return end
        a.duckReady=true
        if a.bows>=2 and w:OnGround() then finishRitual(s,a) end
    end)
    hook.Add('Fake',ritualID,function(w) if s.rituals[w] then endRitual(s,s.rituals[w],true,true) end end)
    timer.Create(s.id..'.ritual',C.RitualStep,0,function() if state==s then ritualTick(s) end end)
end
local onUse={
    paradox=function(s,e,d,p) teleport(s,p,e) end,
    hysteria=function(s,e,d,p) toggle(e,p) end,
    booby_trap=function(s,e,d,p) arm(s,e,d,false,p) end,
    personal_space=swing,
    falling_door=function(s,e,d,p) launchFlight(s,e,d,p,false,vector_origin,true) end,
    hysteria_swing=function(s,e,d,p) mimicSwing(s,e,d,p,false) end,
    hysteria_falling=function(s,e,d,p) launchFlight(s,e,d,p,false,vector_origin,true) end,
    rejection=reject, demon=demon, respect=ritualUse, dont_look=ritualUse
}
local onBreak={
    paradox=function(s,e,d,p,vel) steal(s,e,d,p); collapse(s,e,d,vel,nil,false,false,true) end,
    hysteria=function(s,e,d,p,vel) collapse(s,e,d,vel,nil,false,false,true) end,
    booby_trap=function(s,e,d,p,vel) arm(s,e,d,true,p) end,
    personal_space=function(s,e,d,p,vel) collapse(s,e,d,vel,p,true,true,true) end,
    falling_door=function(s,e,d,p,vel) launchFlight(s,e,d,p,false,vel) end,
    hysteria_swing=function(s,e,d,p,vel) cancelDoorTimers(s,e); collapse(s,e,d,vel,p,true,true,true) end,
    hysteria_falling=function(s,e,d,p,vel) launchFlight(s,e,d,p,false,vel) end,
    rejection=function(s,e,d,p,vel) d.rejecting=nil; cancelDoorTimers(s,e); launchFlight(s,e,d,p,true,vel) end,
    demon=function(s,e,d,p,vel)
        if d.invertAttack and d.invertUntil then
            local remaining=d.invertUntil-CurTime()
            if remaining>0 then
                d.attackTimer=later(s,e,d,'attack_invert',remaining,function() d.attackTimer=nil; clearInvert(s,d) end)
            else clearInvert(s,d) end
        else clearInvert(s,d) end
        d.exorcised=nil; d.lastAttack=CurTime(); demonAttack(e,p); collapse(s,e,d,vel,nil,false,false,true)
    end,
    respect=function(s,e,d,p,vel)
        if collapse(s,e,d,vel,nil,false,false,true) and validActor(p) then
            local org=p.organism
            later(s,e,d,'respect_backhit',0.5,function()
                if protected(p) or p.organism~=org or not IsValid(BZ.Body(p)) then return end
                local body=BZ.Body(p)
                local yaw=math.rad(p:EyeAngles().y); local forward=Vector(math.cos(yaw),math.sin(yaw),0)
                -- One ordinary blunt hit through the native Z-City damage router.
                -- Prefer the lower torso; never target the head or force an organ injury.
                local point=body:WorldSpaceCenter()
                local bone=body.LookupBone and body:LookupBone('ValveBiped.Bip01_Spine')
                if bone then local bp=body:GetBonePosition(bone); if isvector(bp) then point=bp end end
                local rear=point-forward*24
                local tr=util.TraceLine({start=rear,endpos=point+forward*8,mask=MASK_SHOT,ignoreworld=true,
                    filter=function(v) return v==body end})
                local hit=tr.Hit and tr.Entity==body and tr.HitPos or point-forward*8
                local dmg=DamageInfo(); dmg:SetAttacker(e); dmg:SetInflictor(e)
                dmg:SetDamage(C.RespectBreakDamage); dmg:SetDamageType(DMG_CLUB)
                dmg:SetDamagePosition(hit); dmg:SetDamageForce(forward*60)
                body:EmitSound('physics/body/body_medium_impact_hard1.wav',75,95)
                body:TakeDamageInfo(dmg)
                if validActor(p) and p.organism==org then knockback(p,forward,C.RespectBreakPush,true) end
            end)
        end
    end,
    dont_look=gazeRevenge
}
local function use(p,e)
    local s=state; local d=s and s.entries[e]
    if not d or d.normal then return end
    if d.broken or s.replicas[e] or not intact(e) or not canWalk(p) or not p:KeyDown(IN_USE) or s.held[p] then return false end
    if p:EyePos():DistToSqr(e:NearestPoint(p:EyePos()))>160*160 then return false end
    s.held[p]=true; onUse[d.kind](s,e,d,p); return false
end
local function cell(pos) return math.floor(pos.x/256),math.floor(pos.y/256),math.floor(pos.z/256) end
local function cellKey(x,y,z) return x..':'..y..':'..z end
local function nearStart(s)
    local count=0
    for e,d in pairs(s.entries) do
        if d.kind=='hysteria' or d.kind=='hysteria_swing' or d.kind=='hysteria_falling' or d.kind=='personal_space' then
            local x,y,z=cell(d.g.center); local key=cellKey(x,y,z)
            local bucket=s.grid[key] or {}; s.grid[key]=bucket; bucket[#bucket+1]=d; d.nearRegistered=true; count=count+1
        end
    end
    if count==0 then return end
    s.nearCount=count
    s.nearID=s.id..'.near'
    timer.Create(s.nearID,C.NearInterval,0,function()
        if state~=s then return end
        local now=CurTime(); local seen={}; local previous=s.nearPrevious or {}; local current={}; s.nearPrevious=current
        local contacts={}; local oldContacts=s.personalContacts or {}; s.personalContacts=contacts
        -- Query only buckets neighboring live bodies, not every door or every player/door pair.
        for _,p in ipairs(player.GetAll()) do
            if validActor(p) then
                local body=BZ.Body(p)
                if IsValid(body) then
                    local pos=body:WorldSpaceCenter(); current[p]=pos; local x,y,z=cell(pos)
                    for X=x-1,x+1 do for Y=y-1,y+1 do for Z=z-1,z+1 do
                        local bucket=s.grid[cellKey(X,Y,Z)]
                        if bucket then for _,d in ipairs(bucket) do
                            local e=d.g.ent
                            if d.nearRegistered and live(s,e,d) and not d.broken and not d.normal and intact(e)
                                and pos:DistToSqr(d.g.center)<=C.NearRadius*C.NearRadius then
                                if d.kind=='personal_space' then
                                    if not d.swinging then
                                        local rel=pos-d.g.center; local plane=rel:Dot(d.g.normal)
                                        local direction,contact
                                        if doorOpen(e) then
                                            local nearest=e:NearestPoint(pos); direction=pos-nearest; direction.z=0
                                            contact=pos:DistToSqr(nearest)<=C.PersonalContact*C.PersonalContact
                                        else
                                            direction=d.g.normal*(plane>=0 and 1 or -1)
                                            contact=math.abs(plane)<=d.g.halfDepth+C.PersonalContact and math.abs(rel:Dot(d.g.tangent))<=d.g.halfWidth+10 and math.abs(rel.z)<60
                                        end
                                        if contact then
                                            local pc=contacts[p] or {}; contacts[p]=pc; pc[e]=true
                                            if canWalk(p) and not (oldContacts[p] and oldContacts[p][e]) then
                                                knockback(p,direction:LengthSqr()>0.01 and direction or d.g.normal,C.SwingPush,true)
                                                e:EmitSound(C.Sounds.slam,70,100)
                                            end
                                        end
                                    end
                                elseif (d.kind=='hysteria_swing' or d.kind=='hysteria_falling') and not d.mimicSwing and (d.safeUntil or 0)<=now and canWalk(p) and previous[p] then
                                    local from=previous[p]-d.g.center; local to=pos-d.g.center
                                    local a,b=from:Dot(d.g.normal),to:Dot(d.g.normal)
                                    if a*b<=0 and math.abs(a-b)>0.01 and previous[p]:DistToSqr(pos)<180*180 then
                                        local cross=from+(to-from)*(a/(a-b))
                                        if math.abs(cross:Dot(d.g.tangent))<=d.g.halfWidth+8 and math.abs(cross.z)<64 then
                                            if d.kind=='hysteria_falling' then launchFlight(s,e,d,p,false,vector_origin,true) else mimicSwing(s,e,d,p,true) end
                                        end
                                    end
                                end
                                if not seen[d] then
                                    seen[d]=true
                                    if d.kind~="personal_space" and not d.broken and not d.mimicSwing and now>=(d.nextNear or 0) then toggle(e); d.nextNear=now+math.Rand(0.65,1.5) end
                                end
                            end
                        end end
                    end end end
                end
            end
        end
    end)
end
local denied={use=true,open=true,openawayfrom=true,close=true,toggle=true,unlock=true,lock=true,['break']=true,kill=true,killhierarchy=true}
local motionInput={open=true,openawayfrom=true,close=true,unlock=true,lock=true}
local function guardedInput(e,input,activator,caller)
    local d=state and state.entries[e]; local name=string.lower(input or '')
    if d and not d.normal and denied[name] then
        if caller==e and motionInput[name] then if name=='close' and d.kind=='demon' then clearInvert(state,d,true) end; return end
        return true
    end
end
local function protect(s)
    local original=(hook.GetTable().AcceptInput or {}).StealthOpenDoors
    if isfunction(original) then
        s.inputOriginal=original; s.inputWrapper=function(e,input,...)
            if state==s and guardedInput(e,input,...) then return true end
            return original(e,input,...)
        end
        hook.Add('AcceptInput','StealthOpenDoors',s.inputWrapper)
    end
    hook.Add('AcceptInput',ID,guardedInput)
    hook.Add('CanProperty',ID,function(p,property,e) if state==s and ((s.entries[e] and not s.entries[e].normal) or s.props[e]) then return false end end)
    for _,ev in ipairs({'PhysgunPickup','GravGunPickupAllowed','AllowPlayerPickup'}) do
        hook.Add(ev,ID,function(p,e) if state==s and ((s.entries[e] and not s.entries[e].normal) or s.props[e]) then return false end end)
    end
    hook.Add('EntityTakeDamage',ID,function(e,dmg)
        if state~=s then return end
        if not s.entries[e] then return end
        local p=actor(dmg:GetAttacker()); if validActor(p) then s.lastHit[e]={p=p,time=CurTime()} end
        return true -- keep the engine's own break from bypassing native Z-City reactions
    end)
    hook.Add('hg_CanDestroyDoor',ID,function(e) local d=s.entries[e]; if state==s and d and (not s.revenge or not d.g.breakable) then return false end end)
    for _,key in ipairs({'FastOpenDoor','NormalOpenDoor','StealthOpenDoor'}) do
        wrap(s,FindMetaTable('Entity'),key,function(old) return function(e,...)
            if state==s and s.entries[e] and not s.entries[e].normal then return end
            return old(e,...)
        end end)
    end
    wrap(s,_G,'hgBlastThatDoor',function(old) return function(e,vel,...)
        local d=s.entries[e]
        if state~=s or not d then return old(e,vel,...) end
        if s.trapBlast or d.broken or s.replicas[e] then return end
        if not d.g.breakable then
            local initial=s.initial[e]; e.HP=initial.hp; e.Clawed=initial.clawed; return
        end
        local hit=s.lastHit[e]; local p=s.actor
        if not validActor(p) and hit and CurTime()-hit.time<=0.35 then p=hit.p end
        s.lastHit[e]=nil
        if s.revenge then
            if d.ritual then endRitual(s,d.ritual,false) end
            if d.kind=='respect' or d.kind=='dont_look' then
                cancelDoorTimers(s,e); d.ritualOpen=nil; d.ritualClosing=nil; setSpeed(e,s.initial[e].speed)
            end
            if d.normal then d.normal=nil; collapse(s,e,d,vel,nil,false,false,true)
            else onBreak[d.kind](s,e,d,p,vel) end
        end
        local initial=s.initial[e]; if initial and IsValid(e) then e.HP=initial.hp; e.Clawed=initial.clawed end
    end end)
    if s.revenge then
        wrap(s,_G,'hgBlastDoors',function(old) return function(blaster,...) return withActor(s,actor(blaster),old,blaster,...) end end)
        local hands=weapons.GetStored('weapon_hands_sh')
        wrap(s,hands,'AttackFront',function(old) return function(w,...) return withActor(s,actor(w),old,w,...) end end)
        -- These native attacks may call hgBlastThatDoor before DamageInfo exists.
        for _,class in ipairs({'weapon_tomahawk','weapon_hg_axe','weapon_ram','weapon_hg_sledgehammer','weapon_hg_crowbar','weapon_hg_crowbar_gordon','weapon_hg_hatchet'}) do
            wrap(s,weapons.GetStored(class),'PrimaryAttackAdd',function(old) return function(w,...) return withActor(s,actor(w),old,w,...) end end)
        end
        local charge=scripted_ents.GetStored('ent_hg_breachcharge')
        wrap(s,charge and charge.t,'Detonate',function(old) return function(e,...) return withActor(s,actor(e),old,e,...) end end)
    end
    for e,d in pairs(s.entries) do
        if d.kind=='respect' or d.kind=='dont_look' or d.kind=='rejection' or d.kind=='demon' then
            if type(s.initial[e].wait)=='number' then setWait(e,-1) end
            fire(e,'Close')
        elseif d.kind=='paradox' or d.kind=='booby_trap' then fire(e,'Close') end
    end
end
local function removeDoor(e)
    local s=state; if not s then return end
    local original=s.props[e]
    if original then restoreReplica(s,original); return end
    local d=s.entries[e]; if not d then return end
    if d.ritual then endRitual(s,d.ritual,false) end
    clearInvert(s,d); stopFuse(d); restoreReplica(s,e); cancelDoorTimers(s,e)
    local marker=s.markers[e]; s.markers[e]=nil; if IsValid(marker) then marker:Remove() end
    stopNear(s,d); unlink(s,e); s.entries[e]=nil; s.lastHit[e]=nil; s.initial[e]=nil; s.count=s.count-1
    if s.count<1 then D.Stop() end
end
function D.Stop()
    local s=state; if not s then return true,'Door Paradox уже выключен.' end
    state=nil
    timer.Remove(s.id..'.ritual'); hook.Remove('KeyPress',ritualID); hook.Remove('KeyRelease',ritualID); hook.Remove('Fake',ritualID)
    for _,ev in ipairs(events) do hook.Remove(ev,ID) end
    if s.nearID then timer.Remove(s.nearID) end
    for _,d in pairs(s.entries) do clearInvert(s,d); stopFuse(d) end
    hook.Remove('StartCommand',invertID)
    for id in pairs(s.timers) do timer.Remove(id) end
    for p in pairs(s.debuggers) do if IsValid(p) then net.Start('BZ.Door.Debug'); net.WriteBool(false); net.Send(p) end end
    local tab=hook.GetTable().PlayerUse or {}
    if s.wrapper and tab.DoorClose==s.wrapper then hook.Add('PlayerUse','DoorClose',s.original) end
    local inputs=hook.GetTable().AcceptInput or {}
    if s.inputWrapper and inputs.StealthOpenDoors==s.inputWrapper then hook.Add('AcceptInput','StealthOpenDoors',s.inputOriginal) end
    for i=#s.wrappers,1,-1 do local w=s.wrappers[i]; if w.t[w.key]==w.new then w.t[w.key]=w.old end end
    local pending={}; for e in pairs(s.replicas) do pending[#pending+1]=e end
    for _,e in ipairs(pending) do restoreReplica(s,e) end
    for _,marker in pairs(s.markers) do if IsValid(marker) then marker:Remove() end end
    for e in pairs(s.initial) do restoreOriginal(s,e) end
    activeFlag(s.mode,false); SetGlobalBool('BZ.Event.door_paradox',false)
    SetGlobalString('BZ.EventOption.door_paradox.mode',''); SetGlobalString('BZ.EventOption.door_paradox.revenge','')
    return true,'Door Paradox остановлен. Двери снова обычные.'
end
function D.Start(mode,revengeMode)
    if not modes[mode] then return false,'Неизвестный режим.' end
    D.Stop()
    local list=collect(); if #list<2 then return false,'На карте меньше двух подходящих дверей.' end
    local s=build(list,mode); state=s; s.revenge=revengeMode==true
    s.original=(hook.GetTable().PlayerUse or {}).DoorClose
    if isfunction(s.original) then
        s.wrapper=function(p,e,...)
            if state==s then local r=use(p,e); if r~=nil then return r end end
            return s.original(p,e,...)
        end
        hook.Add('PlayerUse','DoorClose',s.wrapper)
    end
    hook.Add('PlayerUse',ID,use); hook.Add('KeyPress',ID,knock)
    hook.Add('KeyRelease',ID,function(p,key) if state==s and key==IN_USE then s.held[p]=nil end end)
    for _,ev in ipairs({'PlayerDisconnected','PlayerDeath'}) do hook.Add(ev,ID,function(p)
        s.held[p]=nil; s.forceAmbush[p]=nil; clearPlayerInvert(s,p)
        if s.rituals[p] then endRitual(s,s.rituals[p],true,true) end
        if ev=='PlayerDisconnected' then s.debuggers[p]=nil end
        local pending={}; for e,r in pairs(s.replicas) do
            if r.target==p then
                if s.entries[e].kind=='dont_look' then
                    if r.motion then cancel(s,r.motion); r.motion=nil end
                    if r.flying then stopGazeFlight(r) end
                elseif not r.permanent then pending[#pending+1]=e end
            end
        end
        for _,e in ipairs(pending) do restoreReplica(s,e) end
        for e,h in pairs(s.lastHit) do if h.p==p then s.lastHit[e]=nil end end
    end) end
    hook.Add('EntityRemoved',ID,removeDoor)
    for _,ev in ipairs({'PreCleanupMap','PostCleanupMap','ShutDown'}) do hook.Add(ev,ID,D.Stop) end
    local ok,err=pcall(function() protect(s); nearStart(s) end)
    if not ok then D.Stop(); ErrorNoHalt('[BZR] Door Paradox: '..tostring(err)..'\n'); return false,'Не удалось запустить Door Paradox.' end
    activeFlag(mode,true); SetGlobalBool('BZ.Event.door_paradox',true)
    SetGlobalString('BZ.EventOption.door_paradox.mode',mode); SetGlobalString('BZ.EventOption.door_paradox.revenge',s.revenge and 'on' or 'off')
    return true,string.format('Door Paradox: %d из %d подходящих дверей.',s.count,s.available)
end
-- Read-only diagnostics; never scans the map while inactive.
concommand.Add('bz_doors_status',function(p)
    if IsValid(p) and not p:IsAdmin() then return end
    local function out(msg) if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,msg..'\n') else print(msg) end end
    local s=state; if not s then out('[BZR] Door Paradox выключен.'); return end
    out(string.format('[BZR] Door Paradox: %s, %d/%d',s.mode..(s.revenge and ' / reactive destruction' or ' / indestructible'),s.count,s.available))
    local assigned={}; for _,d in pairs(s.entries) do assigned[d.kind]=(assigned[d.kind] or 0)+1 end
    for _,v in ipairs(types) do
        local n=assigned[v[1]] or 0; local pool=s.eligibility[v[1]] or 0
        out(string.format('%s: %d / compatible at start: %d%s',v[1],n,pool,n==0 and (pool==0 and ' [no compatible model]' or ' [not allocated: capacity/overlap]') or ''))
    end
    for e,d in pairs(s.entries) do if IsValid(e) then
        local l=s.links[e]; local extra=l and IsValid(l.to.ent) and (' -> '..l.to.ent:EntIndex()) or ''
        if not d.g.breakable then extra=extra..' [use only: no detachable physics]' end
        out(string.format('%d | %s%s%s',e:EntIndex(),d.kind,extra,d.broken and ' [broken]' or d.normal and ' [normal]' or d.fuse and ' [armed]' or (d.safeUntil or 0)>CurTime() and ' [cooldown]' or ''))
    end end
end)

-- Admin-only snapshot, toggled on demand. No networking or rendering unless explicitly requested.
concommand.Add('bz_doors_visualize',function(p)
    if not IsValid(p) or not p:IsAdmin() then return end
    local s=state
    if not s or s.debuggers[p] then
        if s then s.debuggers[p]=nil end
        net.Start('BZ.Door.Debug'); net.WriteBool(false); net.Send(p); return
    end
    local entries={}
    for e,d in pairs(s.entries) do if IsValid(e) then entries[#entries+1]=d end end
    s.debuggers[p]=true
    net.Start('BZ.Door.Debug'); net.WriteBool(true); net.WriteUInt(#entries,16)
    for _,d in ipairs(entries) do
        net.WriteVector(d.g.center); net.WriteString(d.kind)
        net.WriteFloat(d.g.halfWidth); net.WriteFloat(d.g.halfDepth); net.WriteAngle(d.g.normal:Angle())
    end
    net.Send(p)
end)

-- Admin can force the rare roll once, but never bypass availability or safe exits.
concommand.Add('bz_doors_ambush_test',function(p)
    if not IsValid(p) or not p:IsAdmin() or not state then return end
    state.forceAmbush[p]=true
    notify(p,'Следующий PARADOX: попытка переноса к готовой DEMON / BOOBY TRAP.')
end)
