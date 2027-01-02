local A=BZ.Axis
local function report(p,text)
    if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,text..'\n') else print(text) end
end
local function bind(name,run)
    concommand.Add('bz_axis_'..name,function(admin,_,args)
        if IsValid(admin) and not admin:IsAdmin() then return end
        local p=tonumber(args[1]) and Player(tonumber(args[1])) or admin
        if not IsValid(p) or not p:IsPlayer() then report(admin,'bz_axis_'..name..' <userid>'); return end
        local result=run(p,A.owners[p])
        if result~=nil then report(admin,'OFF AXIS '..tostring(result)) end
    end)
end
bind('give',A.Apply)
bind('remove',function(p) return A.Remove(p,'admin remove') end)
bind('reset',function(_,s) if not s then return false end A.World(s,'admin reset'); return true end)
-- Inspect the server skeleton, independently of the first-person camera.
local function skeleton(p,n)
    local body=BZ.Body(p)
    local function bone(name)
        local k=body:LookupBone('ValveBiped.Bip01_'..name)
        local m=k and body:GetBoneMatrix(k)
        return m and m:GetTranslation()
    end
    local h,b=bone('Head1'),bone('Pelvis')
    if not h or not b then return 'no model data' end
    return string.format('head=%s pelvis=%s spine/up=%.1f deg',tostring(h),tostring(b),A.Angle((h-b):GetNormalized(),n))
end
-- Read only HG's last cached muzzle, without forcing a trace or updating IK.
local function barrel(p,s)
    local w=s.gunLink and s.gunLink.weapon
    if not IsValid(w) then return '' end
    local tr=w.cache_trace
    if not tr or not tr[2] or not tr[3] then return ' muzzle=pending' end
    local dir=tr[3]:Forward()
    return (' gun=%s cached_muzzle=%s forward=%s eye_delta=%.2fdeg'):format(
        w:GetClass(),tostring(tr[2]),tostring(dir),A.Angle(p:EyeAngles():Forward(),dir))
end
bind('status',function(p,s)
    if not s then return 'inactive' end
    local n=A.Up(s,CurTime())
    local r=s.turn
    local mode=not s.active and 'off' or r and (r.free and 'release' or r.catch and 'catch' or r.outer and 'convex' or 'concave')
        or p:OnGround() and 'ground' or 'air'
    return string.format('up=%s gravity=%s angle=%.1f state=%s speed=%.1f rag=%s paused=%s duck=%s hull=%s target=%s last=%s changes=%d steps=%d material=%s event=%s lastStop=%s debug=%s %s',
        tostring(n),tostring(-n*A.Gravity(p)),A.Angle(n,vector_up),mode,p:GetVelocity():Length(),
        tostring(IsValid(p.FakeRagdoll)),tostring(s.paused~=nil),tostring(s.duck==true),
        A.Fits(s,p:GetPos(),n,s.duck) and 'clear' or 'blocked',tostring(r and r.to),
        s.reason or 'ok',s.transitions or 0,s.steps or 0,tostring(s.surface),s.event or '-',s.lastStop or '-',tostring(s.debug==true),skeleton(p,n))..barrel(p,s)
end)
concommand.Add('bz_axis_debug',function(p,_,args)
    if IsValid(p) and not p:IsAdmin() then return end
    local target=p
    if args[2] then target=tonumber(args[2]) and Player(tonumber(args[2])) end
    local s=IsValid(target) and A.owners[target]
    if not s then report(p,'bz_axis_debug 1|0 [owner UserID]'); return end
    s.debug=args[1]=='1'
    if target==p then
        net.Start('bz_axis_debug'); net.WriteBool(s.debug); net.Send(p)
    end
    report(p,'OFF AXIS debug='..tostring(s.debug)..' lastStop='..(s.lastStop or '-'))
end)

-- Read-only server diagnostic. Exercise the same shot mask as HG physical
-- bullets, including cover. Never deal damage or move/rewind the subject.
local function hitGroup(body,i,bone)
    local g=body.GetHitBoxHitGroup and body:GetHitBoxHitGroup(i,0)
    if g and g~=HITGROUP_GENERIC then return g end
    return hg.bonetohitgroup and hg.bonetohitgroup[body:GetBoneName(bone)]
end
local function probe(body,pos,dirs,want,hull)
    local result='miss'
    for _,d in ipairs(dirs) do
        local q={start=pos+d*48,endpos=pos,mask=MASK_SHOT}
        local tr
        if hull then
            q.mins=Vector(-3,-3,-3); q.maxs=-q.mins; q.mask=MASK_SHOT_HULL
            tr=util.TraceHull(q)
        else tr=util.TraceLine(q) end
        if tr.StartSolid then
            if result=='miss' then result='solid' end
        elseif tr.Entity==body then
            if hull or tr.HitGroup==want then return 'hit' end
            if body:IsRagdoll() and tr.PhysicsBone then
                local b=body:TranslatePhysBoneToBone(tr.PhysicsBone)
                if b and b>=0 and hg.bonetohitgroup and hg.bonetohitgroup[body:GetBoneName(b)]==want then return 'hit' end
            end
            result='group-'..tostring(tr.HitGroup)
        elseif tr.Hit and result=='miss' then result='blocked' end
    end
    return result
end
bind('probe',function(p,s)
    local body=BZ.Body(p)
    local n=s and s.active and A.Up(s,CurTime()) or vector_up
    local f=A.Flat(p:EyeAngles():Forward(),n)
    local right=f:Cross(n)
    local dirs={f,-f,right,-right}
    local groups={HITGROUP_HEAD,HITGROUP_CHEST,HITGROUP_STOMACH,HITGROUP_LEFTARM,HITGROUP_RIGHTARM,HITGROUP_LEFTLEG,HITGROUP_RIGHTLEG}
    local names={'head','chest','abdomen','leftArm','rightArm','leftLeg','rightLeg'}
    local centers={}
    for i=0,(body:GetHitBoxCount(0) or 0)-1 do
        local bone=body:GetHitBoxBone(i,0)
        if bone and bone>=0 then
            local g=hitGroup(body,i,bone)
            if g and not centers[g] then
                local mat=body:GetBoneMatrix(bone)
                local a,b=body:GetHitBoxBounds(i,0)
                if mat and a and b then centers[g]=LocalToWorld((a+b)*.5,angle_zero,mat:GetTranslation(),mat:GetAngles()) end
            end
        end
    end
    local log={body==p and 'player' or 'ragdoll',skeleton(p,n)}
    -- A hit on an upright skeleton is not proof of correct orientation.
    -- Compare actual head hitbox to the foot pivot and expected body axis.
    local head=centers[HITGROUP_HEAD]
    if head and body==p then
        local delta=head-p:GetPos()
        log[#log+1]=string.format('foot/up=%s headHeight=%.1f lateral=%.1f axisError=%.1fdeg',
            tostring(n),delta:Dot(n),A.Plane(delta,n):Length(),A.Angle(delta:GetNormalized(),n))
    end
    for i,g in ipairs(groups) do
        local pos=centers[g]
        log[#log+1]=names[i]..'='..(pos and probe(body,pos,dirs,g) or 'n/a')
    end
    local chest=centers[HITGROUP_CHEST]
    log[#log+1]='hull='..(chest and probe(body,chest,dirs,nil,true) or 'n/a')
    return table.concat(log,' ')
end)
