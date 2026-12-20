local P,S=BZ.Paradox,BZ.Schultz
local C=P.C
local sequences={
    run={'run_all_01','run_all','run_melee','walk_all'},
    idle={'idle_all_01','idle_subtle','idle'},crouch={'cidle_all','crouchidle','cidle_pistol'},
    rifle={'idle_ar2','idle_smg1','idle_all_01'},pistol={'idle_pistol','idle_revolver','idle_all_01'}
}
function P.Animate(x,key,rate)
    local e=x.e
    if x.seq~=key then
        local seq=x.seqs[key]
        if not seq then
            for _,name in ipairs(sequences[key]) do
                seq=e:LookupSequence(name)
                if seq>=0 then break end
            end
            seq=math.max(0,seq); x.seqs[key]=seq
        end
        x.seq=key
        e:SetSequence(seq); e:SetCycle(0)
    end
    e:SetPlaybackRate(rate)
end
local function match(e,p)
    e:SetModel(p:GetModel()); e:SetSkin(p:GetSkin())
    e:SetMaterial(p:GetMaterial()); e:SetColor(p:GetColor())
    e:SetModelScale(p:GetModelScale(),0)
    for _,b in ipairs(p:GetBodyGroups()) do e:SetBodygroup(b.id,p:GetBodygroup(b.id)) end
    for i=0,#p:GetMaterials()-1 do e:SetSubMaterial(i,p:GetSubMaterial(i)) end
    e:SetNWVector('PlayerColor',p:GetPlayerColor())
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
local function held(x)
    local w=S.Held(x.original)
    if w==x.weapon then return end
    x.weapon=w
    local e=x.e
    local model=IsValid(w) and (w.WorldModelFake or w.WorldModel)
    if not isstring(model) or model=='' or not util.IsValidModel(model) or w:GetClass()=='weapon_hands_sh' then
        e:SetNWString('BZ.PP.Model',''); x.hold=nil; return
    end
    local offset,rot=w.WorldPos or vector_origin,w.WorldAng or angle_zero
    if w.WorldModelFake and w.FakePos and w.FakeAng then
        rot=Angle(rot.p,rot.y,rot.r)
        rot:RotateAroundAxis(rot:Forward(),180)
        offset,rot=LocalToWorld(w.FakePos,w.FakeAng,offset,rot)
    end
    e:SetNWVector('BZ.PP.Offset',offset)
    e:SetNWAngle('BZ.PP.Angle',rot)
    e:SetNWFloat('BZ.PP.Scale',w.FakeScale or 1)
    e:SetNWString('BZ.PP.Groups',isstring(w.FakeBodyGroups) and w.FakeBodyGroups or '')
    e:SetNWString('BZ.PP.Model',model)
    local h=w:GetHoldType()
    x.hold=(h=='ar2' or h=='smg' or h=='shotgun' or h=='crossbow') and 'rifle' or 'pistol'
end
local function mimic(x,t,dt)
    local e=x.e
    if t>=x.glance then
        x.glance=t+math.Rand(1.2,3.8)
        x.look=math.Rand(-47,47); x.pitch=math.Rand(-11,11)
        x.yaw=x.base+math.Rand(-32,32)
    end
    if t>=x.duck then
        x.duck=t+math.Rand(6,10); x.up=t+math.Rand(1.1,2.4)
    end
    e:SetAngles(Angle(0,math.ApproachAngle(e:GetAngles().y,x.yaw,dt*78),0))
    x.turn=math.Approach(x.turn,x.look,dt*85)
    x.tilt=math.Approach(x.tilt,x.pitch,dt*36)
    e:SetPoseParameter('head_yaw',x.turn)
    e:SetPoseParameter('head_pitch',x.tilt)
    e:SetPoseParameter('aim_yaw',x.turn*.4)
    e:SetPoseParameter('aim_pitch',x.tilt*.5)
    e:SetPoseParameter('move_x',0)
    e:SetPoseParameter('move_y',0)
    x.crouch=math.Approach(x.crouch or 0,t<x.up and 1 or 0,dt*4)
    e:SetPoseParameter('duck',x.crouch)
    P.Animate(x,x.crouch>.5 and 'crouch' or x.hold or 'idle',1)
end
function P.Spawn(s,slot,target,t)
    local pos=P.SpawnPoint(s.p)
    if not pos then return end
    local original=slot==3 and target or s.p
    local spec=slot==3 and C.invasion or C.double
    local e=ents.Create(P.class)
    if not IsValid(e) then return end
    local yaw=s.p:EyeAngles().y
    e:SetModel(original:GetModel()); e:SetPos(pos); e:SetAngles(Angle(0,yaw,0))
    e:Spawn()
    if not IsValid(e) then return end
    local x={s=s,e=e,slot=slot,original=original,target=target,ends=t+spec.life,hp=spec.hp,
        speed=math.max(1,original:GetRunSpeed())*(spec.speed or 1),side=e:EntIndex()%2==0 and 1 or -1,
        base=yaw,yaw=yaw,turn=0,tilt=0,glance=t,duck=t+math.Rand(3,6),up=0,seqs={},last=t}
    e.BZParallel=x; s.slots[slot]=x
    local ok,err=pcall(function()
        match(e,original)
        e:SetMaxHealth(spec.hp); e:SetHealth(spec.hp)
        e:SetNWEntity('BZ.PP.Master',s.p)
        e:SetNWInt('BZ.PP.Slot',slot)
        P.Animate(x,'idle',1); held(x)
    end)
    if not ok then
        P.Destroy(x,'expired')
        ErrorNoHalt('[PARALLEL] spawn '..tostring(err)..'\n')
        return
    end
    P.FX('birth',x,nil,BZ.Body(original))
    return x
end
local function blast(p,pos)
    local e=ents.Create(C.double.grenade)
    if not IsValid(e) then return end
    e:SetPos(pos); e:SetOwner(p); e.owner=p; e.shouldBoom=true
    e:Spawn()
    if not e.Explode then e:Remove(); return end
    e:SetNoDraw(true); e:SetSolid(SOLID_NONE); e:SetMoveType(MOVETYPE_NONE)
    e.timer=CurTime()-(e.timeToBoom or 0)
    e.PoopBomb=function() return false end
    e:Explode()
    if IsValid(e) and not e.Exploded then e:Remove() end
end
function P.Destroy(x,why)
    if not x or x.dead then return end
    local s,e=x.s,x.e
    x.dead=true
    s.slots[x.slot]=nil
    if s.focus==x.slot then s.focus=s.slots[1] and 1 or s.slots[2] and 2 or nil end
    if IsValid(e) then
        e.BZParallel=nil
        if why~='lost' then
            if why=='broken' then P.FX('breakup',x) end
            e:Remove()
        end
    end
    if not s.clearing then P.Sync(s) end
end
function P.Hurt(x,d)
    if x.dead or d:GetDamage()<=0 then return end
    x.hp=math.max(0,x.hp-d:GetDamage())
    x.e:SetHealth(math.ceil(x.hp))
    if x.hp<=0 then P.Destroy(x,'broken') else x.s.dirty=true end
end
local function near(e,b,limit,target)
    local p=e:NearestPoint(b:WorldSpaceCenter())
    local q=b:NearestPoint(p)
    if p:DistToSqr(q)>limit*limit then return false end
    local tr=util.TraceLine({start=e:WorldSpaceCenter(),endpos=b:WorldSpaceCenter(),filter={e,b,target},mask=MASK_SHOT})
    return not tr.Hit and not tr.StartSolid
end
function P.Retarget(x,target)
    x.target=target; x.warn=nil; x.check=nil; x.repath=nil; x.route=nil; x.search=nil; x.detour=nil
    if IsValid(x.e) then
        x.e:SetNWFloat('BZ.PP.Fuse',0)
        x.base=x.e:GetAngles().y
    end
    x.glance=0
    x.s.dirty=true
end
local function cancel(x)
    if not x.warn then return end
    x.warn=nil; x.s.dirty=true
    x.e:SetNWFloat('BZ.PP.Fuse',0)
end
function P.Update(x,t)
    local s,e,target=x.s,x.e,x.target
    if not IsValid(e) then P.Destroy(x,'lost'); return end
    local elapsed=math.max(0,t-x.last)
    x.last=t
    if BZ.TimeStop.world or BZ.Mandom.TemporalBusy() then
        x.ends=x.ends+elapsed
        if x.identity then x.identity=x.identity+elapsed end
        if not x.frozen then x.frozen=true; cancel(x); e:SetPlaybackRate(0); s.dirty=true end
        return
    end
    if x.frozen then x.frozen=nil; e:SetPlaybackRate(1); s.dirty=true end
    if t>=x.ends then P.Destroy(x,'expired'); return end
    if target and not S.Live(target) then
        if x.slot==3 then P.Destroy(x,'expired'); return end
        P.Retarget(x,nil); target=nil
    end
    if t>=(x.visual or 0) then held(x); x.visual=t+.25 end
    if x.identity and t<x.identity then return end
    local dt=math.min(.1,elapsed)
    if not target then mimic(x,t,dt); return end
    if P.Protected(target) or P.Protected(s.p) then cancel(x); P.Animate(x,'idle',1); return end
    local b=BZ.Body(target)
    local invade=x.slot==3
    if (invade or not x.warn) and not near(e,b,invade and 3 or C.double.radius,target) then
        cancel(x); P.Chase(x,target,t,dt); return
    end
    if not x.warn then
        x.warn=t+(invade and C.invasion.fusion or C.double.warning)
        s.dirty=true
        e:SetNWFloat('BZ.PP.Fuse',x.warn)
        P.Animate(x,'idle',1)
        P.FX(invade and 'fusion' or 'warning',x,nil,b)
    elseif t>=x.warn then
        local pos=e:WorldSpaceCenter()
        P.FX(invade and 'merge' or 'explode',x)
        P.Destroy(x,'spent')
        if invade then
            if S.Live(target) and not P.Protected(target) then
                BZ.ZCity.Amputate(target,{'larm','rarm','lleg','rleg'})
                if target:Alive() then target:Kill() end
            end
        else blast(s.p,pos) end
    end
end
