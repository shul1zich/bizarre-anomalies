local S,R=BZ.Schultz,BZ.Revenant
local C=R.C
local id='BZ.Revenant'
local events={}
local function add(name,fn,priority)
    events[name]=true
    hook.Add(name,id,fn,priority)
end
for _,name in ipairs({'state','cycle','assist','return','aspect','grip','cut','visions','marks','shade','aura','ash'}) do util.AddNetworkString('bz_rev_'..name) end

function R.Personal(p,w)
    local s=R.owners[p]
    return s and not s.death and IsValid(w) and s.gun==w and w:GetOwner()==p
end
function R.Sync(s,cue,shift)
    if not IsValid(s.p) then return end
    net.Start('bz_rev_state')
    net.WriteBool(not s.removed)
    if not s.removed then
        net.WriteUInt(s.choice,4)
        net.WriteBool(s.quick)
        net.WriteFloat(s.death and not s.death.blocked and s.death.ends or 0)
        net.WriteUInt(s.mask,5)
        for i=2,#C.order do net.WriteFloat(s.cd[C.order[i]] or 0) end
        net.WriteFloat(s.clone and not s.clone.dead and s.clone.ends or 0)
        net.WriteFloat(s.manual or 0)
        net.WriteUInt(s.souls and s.souls.index or 0,3)
        net.WriteUInt(s.serial or 0,8)
        local d=IsValid(s.gun) and s.gun.Drum or {}
        for i=1,C.chambers do net.WriteInt(d[i] or 0,3) end
        local x=s.clone
        net.WriteUInt(cue or 0,3)
        net.WriteUInt(shift or 0,3)
        local a=s.eyes
        net.WriteFloat(a and a.ends or 0)
        net.WriteUInt(a and a.phase or 0,2)
        net.WriteUInt(a and a[1] and a[1].state or 0,3)
        net.WriteUInt(a and a[2] and a[2].state or 0,3)
        net.WriteFloat(s.finalEnd or 0)
        net.WriteUInt(x and x.aim or 0,2)
        net.WriteUInt(x and not x.dead and IsValid(x.entity) and math.Clamp(x.entity:Health(),0,127) or 0,7)
        s.drum=table.concat(d,',')
    end
    net.Send(s.p)
end
function R.Align(s,step)
    local old=s.special
    local w=s.gun
    s.mask,s.special=S.Align(s.mask,IsValid(w) and w.Drum or {},step or 0,C.chambers)
    if old>0 and s.special==0 then s.cd.ricochet=CurTime()+C.cooldown.ricochet end
    if IsValid(w) then w:SetNWInt('BZ.R.Mask',s.mask) end
end
function R.Commit(s,cue)
    local w=s.gun
    local n=S.Count(w.Drum)
    w:SetClip1(n)
    w:SetNWInt('Clip1',n)
    w.drawBullet=n>0
    w:SendDrum()
    R.Align(s)
    R.Sync(s,cue)
end
function R.Clean(s)
    local w=s.gun
    s.gun=nil
    if IsValid(w) then w:Remove() end
    R.Align(s)
    local p=s.p
    if IsValid(p) and p.inventory and p.inventory.Weapons then
        p.inventory.Weapons[C.class]=nil
        p:SetNetVar('Inventory',p.inventory)
    end
end
function R.Issue(s,drum)
    local p=s.p
    if not p:HasWeapon(S.C.hands) then p:Give(S.C.hands,true) end
    local w=p:GetWeapon(C.class)
    if not IsValid(w) then
        s.giving=true
        w=p:Give(C.class,true)
        s.giving=nil
    end
    if not IsValid(w) or not w.SendDrum then return false end
    w.DontEquipInstantly=true
    w.PenetrationMultiplier=C.penetrationMultiplier
    w.Drum=drum or {1,1,1,1,1}
    s.gun=w
    R.Commit(s)
    hg.RenewInv(p)
    return true
end
function R.Use(s,key,t)
    if s.death or s.souls or BZ.Suppressed(s.p) or not R.Personal(s.p,s.gun) or not S.Control(s.p,t) or key~='souls' and t<(s.cd[key] or 0) then return false end
    local org=s.p.organism
    if key=='quick' then
        if not R.Stance(s,t) then return false end
    elseif key=='pipe' then
        if org.rarmamputated and org.larmamputated or not R.Triple(s,t) then return false end
        s.cd.pipe=t+C.cooldown.pipe
    elseif key=='ricochet' then
        if org.rarmamputated or s.special>0 or s.gun.reload or S.Rounds(s.gun)==0
            or not hg.PhysBullet or not hg.PhysBullet.CreateBullet then return false end
        s.mask=31
        R.Align(s)
    elseif key=='disarm' then
        if not R.Disarm(s,t) then return false end
        s.cd.disarm=t+C.cooldown.disarm
    elseif key=='souls' then
        return R.Judge(s,t)
    elseif key=='abyss' then
        return R.Seek(s,t)
    elseif key=='scapegoat' or key=='final' then
        if key=='scapegoat' and not R.Scapegoat(s,t) then return false end
        if key=='final' and not R.Final(s,t) then return false end
        s.cd[key]=t+C.cooldown[key]
    else return false end
    R.Sync(s)
    return true
end
for _,file in ipairs({'life','reaction','triple','actors','eyes','marks','souls','suppression'}) do include('bizarre/revenant/sv_'..file..'.lua') end

-- Selecting a slot and willing a return need consciousness, not working hands.
function R.Conscious(s,t)
    local p=s.p
    if s.death or not S.Live(p) or BZ.Suppressed(p) then return false end
    if BZ.Body(p)==p then return S.Control(p,t) end
    local o=p.organism
    return o.alive and not o.otrub and not o.incapacitated and not p:InVehicle()
        and not BZ.WOU.Forced(p,t) and not BZ.WOU.FateLocked(p)
end
local function control(s,t)
    if s.death then return false end
    local b=BZ.Body(s.p)
    local free=S.Control(s.p,t)
    if s.body~=b or not free or s.tap and t-s.tap>S.C.doubleTap then s.tap=nil end
    s.body=b
    if s.quick and (not free or b~=s.p) then R.Cancel(s); R.Sync(s) end
    return free
end
net.Receive('bz_rev_aspect',function(bits,p)
    local s=R.owners[p]
    if s and bits==10 then s.aspect=math.Clamp(net.ReadUInt(10)/100,.75,2.5) end
end)
net.Receive('bz_rev_cycle',function(bits,p)
    local s=R.owners[p]
    local t=CurTime()
    if not s or bits~=1 or t<(s.nextCycle or 0) or not R.Conscious(s,t) then return end
    if s.souls then return end
    if s.eyes and s.eyes.phase==1 then R.StopEyes(s) end
    s.nextCycle=t+.04
    s.choice=(s.choice-1+(net.ReadBool() and -1 or 1))%#C.order+1
    s.tap=nil
    R.Sync(s)
end)
local function keypress(p,key)
    local s=R.owners[p]
    local t=CurTime()
    if not s or key~=IN_USE and key~=IN_RELOAD or not control(s,t) then return end
    if s.souls then return end
    if key==IN_RELOAD then
        if not s.quick and S.Held(p)~=s.gun and s.body==p and S.Rounds(s.gun)<5 then
            p:SelectWeapon(C.class)
            s.reloadRequest=t+1
        end
        return
    end
    if s.lastKey==engine.TickCount() then return end
    s.lastKey=engine.TickCount()
    if s.body~=p and not s.tap then s.tap=t; return end
    s.tap=nil
    if s.usedTick~=s.lastKey then s.useTick=s.lastKey; s.useBody=s.body; s.useChoice=s.choice end
end
local function tick()
    local t=CurTime()
    R.StartBudget()
    R.searchBudget=64
    R.actorBudget=48
    R.Expire(t)
    for p,s in pairs(R.owners) do
        if not IsValid(p) then R.Remove(p)
        elseif not s.death and BZ.TimeStop and BZ.TimeStop.Frozen(p) then
            if s.verify then R.VerifySpawn(s,t) end
        else
            R.BombTick(s,t)
            S.BulletTick(s,t)
            if s.death then
                R.LifeTick(s,t)
                -- The technical Spawn hook can be vetoed by the gamemode.
                if not s.death and BZ.TimeStop and BZ.TimeStop.world then BZ.TimeStop.world.fresh[p]=true end
            elseif S.Live(p) and not R.Blackout(s) then
                if s.verify then R.VerifySpawn(s,t) end
                if not BZ.Suppressed(p) then R.Pain(s) end
                if s.souls then R.SoulsTick(s,t) end
                if s.clone then R.Actors(s,t) end
                if s.eyes then R.EyeTick(s,t) end
                R.MarkTick(s,t)
                local ready=control(s,t)
                if s.useTick and engine.TickCount()>s.useTick then
                    local valid=ready and s.useBody==s.body and s.choice==s.useChoice
                    s.useTick,s.useBody=nil,nil
                    if valid then R.Use(s,C.order[s.choice],t) end
                end
                if s.kick then S.ShotTick(s,t) end
                local w=s.gun
                if not R.Personal(p,w) and S.Free(p,t) then
                    local drum=IsValid(w) and w.Drum and table.Copy(w.Drum) or {0,0,0,0,0}
                    R.Clean(s)
                    if not R.Issue(s,drum) then R.Remove(p) end
                elseif IsValid(w) then
                    if w.Drum and table.concat(w.Drum,',')~=s.drum then R.Align(s); R.Sync(s) end
                    if s.reloadRequest then
                        if t>s.reloadRequest or s.quick or not S.Free(p,t) then s.reloadRequest=nil
                        elseif S.Held(p)==w and not w.deploy then s.reloadRequest=nil; w:Reload() end
                    end
                    if s.assist then R.Track(s,t) end
                end
            end
        end
    end
    R.Scan(t)
end
local function enable()
    add('Tick',tick)
    add('KeyPress',keypress)
    add('HG_MovementCalc_2',R.GroundSpeed)
    add('PlayerUse',function(p,e)
        local s=R.owners[p]
        if s and IsValid(e) and (hgIsDoor(e) or s.choice==5 and not e:IsPlayer() and not e:IsRagdoll()) then
            if s.eyes and s.eyes.phase==1 then R.StopEyes(s) end
            s.usedTick=engine.TickCount()
            s.useTick,s.useBody,s.tap=nil,nil,nil
        end
    end,HOOK_HIGH or -1)
    add('PlayerDroppedWeapon',function(p,w)
        for _,s in pairs(R.owners) do
            if s.kick and s.kick.p==p and s.kick.w==w then s.kick.released=true end
        end
    end)
    add('PlayerCanPickupWeapon',function(p,w)
        if w:GetClass()==C.class and not (R.owners[p] and R.owners[p].giving) then return false end
    end)
    add('WeaponEquip',function(w,p)
        if w:GetClass()==C.class and not R.Personal(p,w) and not (R.owners[p] and R.owners[p].giving) then w:Remove() end
    end)
    add('PlayerSwitchWeapon',function(p,_,w)
        local s=R.owners[p]
        if s and s.quick and not s.drawing and IsValid(w) and w:GetClass()~=S.C.hands then return true end
    end)
    add('PostEntityFireBullets',R.Contact,HOOK_HIGH or -1)
    add('Should Fake Up',R.HoldBody,HOOK_HIGH or -1)
    add('SetupPlayerVisibility',R.MarkPVS)
    add('HomigradDamage',R.Wound)
    add('PostEntityTakeDamage',R.SoulsDamage)
    add('KeyRelease',function(p,k)
        local s=R.owners[p]
        if k==IN_USE and s and s.eyes and s.eyes.phase==1 then R.StopEyes(s) end
    end)
    add('PlayerDeath',R.Died)
    add('PlayerSilentDeath',R.Died)
    add('PlayerSpawn',function(p)
        if OverrideSpawn then return end
        R.ForgetLocks(p)
        R.DropTarget(p,'spawn')
    end)
    add('PostPostPlayerDeath',R.Corpse)
    add('PlayerDeathThink',function(p) if R.owners[p] and R.owners[p].death and not R.owners[p].death.blocked then return false end end,HOOK_HIGH or -1)
    add('PlayerDisconnected',function(p)
        R.ForgetLocks(p)
        R.DropTarget(p,'disconnect')
        R.Forget(p)
        R.Remove(p)
    end)
    add('EntityFireBullets',function(ent,b)
        -- Entity metatable dispatch can bypass the per-instance wrapper.
        if b.AmmoType=='Metal Debris' then R.FilterFragments(ent,b); return end
        if b.AmmoType~=C.ammo then return end
        local s=R.owners[b.Attacker]
        if s and s.gun==ent then
            b.DontUsePhysBullets=true
            b.Inflictor=ent
        end
    end,HOOK_HIGH or -1)
    add('EntityTakeDamage',R.OwnBlast,HOOK_HIGH or -1)
    for _,k in ipairs({'ZB_EndRound','ZB_PreRoundStart','PreCleanupMap','PostCleanupMap','ShutDown','OnReloaded'}) do add(k,R.Reset) end
    S.GuardChambers(true)
end
function R.Remove(p)
    local s=R.owners[p]
    if not s then return false end
    R.owners[p]=nil
    s.removed=true
    s.death=nil
    R.Cancel(s)
    R.Abort(s)
    R.ClearActors(s)
    R.DropSource(s)
    R.ClearMarks(s)
    R.ClearBombs(s)
    S.ClearBullets(s)
    R.Clean(s)
    R.Undress(s)
    if IsValid(p) then BZ.SetAnomalyActive(p,'schultz_ii',false); R.Sync(s) end
    if not next(R.owners) then
        for name in pairs(events) do hook.Remove(name,id) end
        S.GuardChambers(false)
    end
    return true
end
function R.Reset()
    for p in pairs(R.owners) do R.Remove(p) end
end
function R.Apply(p)
    if BZ.Paradox and BZ.Paradox.owners[p] then return false end
    if R.owners[p] or S.owners[p] or not S.Live(p) or not weapons.GetStored(C.base)
        or not hg.ammotypeshuy or not hg.ammotypeshuy[C.ammo] then return false end
    if not next(R.owners) then enable() end
    local s={p=p,marks={},reflection=C.reflection,choice=1,mask=0,special=0,quick=false,cd={},bullets={},bombs={},ricochets=0,reasons={}}
    R.owners[p]=s
    if not R.Issue(s) then R.Remove(p); return false end
    R.Dress(s)
    R.Pain(s)
    BZ.SetAnomalyActive(p,'schultz_ii',true)
    return true
end

local function admin(name,run)
    concommand.Add('bz_rev_'..name,function(p,_,args)
        if IsValid(p) and not p:IsAdmin() then return end
        local uid=tonumber(args[1])
        if not uid then return end
        local target=Player(uid)
        if not IsValid(target) then return end
        local s=R.owners[target]
        local message=run(target,s,args[2])
        local result='[REVENANT] '..tostring(message or 'refused')
        if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,result..'\n') else print(result) end
    end)
end
admin('give',function(p) return R.Apply(p) end)
admin('remove',function(p) return R.Remove(p) end)
admin('force',function(_,s,key)
    if not s then return end
    if key=='reincarnation' then return R.Return(s) end
    return R.Use(s,key,CurTime())
end)
admin('status',function(p,s)
    if not s then return 'no SCHULTZ II' end
    local d=s.death
    return ('cycle=%s remaining=%.2f slot=%s stance=%s reaction=%s drum=%s mask=%d bombs=%d pipe=%.2f ricochet=%.2f clone=%s eyes=%s souls=%s final=%.2f suppressed=%s alive=%s observer=%s organism=%s otrub=%s hands=%s requiem=%s form2=%s'):format(
        d and d.id or '-',d and math.max(0,d.ends-CurTime()) or 0,C.order[s.choice],tostring(s.quick),
        s.reaction or '-',s.drum,s.mask,#s.bombs,math.max(0,(s.cd.pipe or 0)-CurTime()),math.max(0,(s.cd.ricochet or 0)-CurTime()),
        tostring(s.clone~=nil),s.eyes and s.eyes.phase or '-',s.souls and s.souls.index or '-',
        math.max(0,(s.cd.final or 0)-CurTime()),tostring(BZ.Suppressed(s.p)),
        tostring(p:Alive()),tostring(p:GetObserverMode()),tostring(p.organism and p.organism.alive),
        tostring(p.organism and p.organism.otrub),tostring(p:HasWeapon(S.C.hands)),tostring(R.Personal(p,s.gun)),
        tostring(p:GetModel()=='models/skum/player/scurvy.mdl'))
end)
admin('compat',function(p)
    local classes=player.classList or {}
    local tb=THEBOYS
    return ('suppressed=%s CompoundV_API=%s gladvalakas=%s vihorkov=%s class=%s OOSD=class+sessions'):format(
        tostring(BZ.Suppressed(p)),tostring(tb and tb.StopStates and tb.Clear and tb.Restore~=nil or false),
        tostring(classes.gladvalakas~=nil),tostring(classes.vihorkov~=nil),tostring(p.PlayerClassName))
end)
