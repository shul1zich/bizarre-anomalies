-- Z-City finishes TPIK before CoolPostDrawAppearance and calls
-- PostDrawAppearance after drawing the player and clothing. A local
-- adjustment in that interval never changes the saved bone manipulations.
local id='BZ.Inverse.Grip'
local I=BZ.Inverse
local ready=setmetatable({},{__mode='kv'})
local applied={}
local function restore(p)
    local g=applied[p]
    if not g then return end
    applied[p]=nil
    if not IsValid(p) or p:GetModel()~=g.model then return end
    for j=1,3 do p:SetBoneMatrix(g.little[j],g.original[j]) end
end
function I.ReleaseGrip(w)
    local g=w.BZIGrip
    if not g then return end
    if ready[g.owner]==w then
        restore(g.owner)
        ready[g.owner]=nil
    end
    w.BZIGrip=nil
    w.BZIFrame=nil
end
local function chain(p,wrist,number)
    local ids={}
    local parent=wrist
    for j=1,3 do
        local bone=p:LookupBone('ValveBiped.Bip01_R_Finger'..number..(j==1 and '' or j-1))
        if not bone or bone<0 or p:GetBoneParent(bone)~=parent then return end
        ids[j]=bone
        parent=bone
    end
    return ids
end
function I.PrepareGrip(w,p)
    local g=w.BZIGrip
    if not g or g.owner~=p or g.model~=w.BZIModel then
        local wrist=w.BZIBones[2]
        g={owner=p,model=w.BZIModel,wrist=wrist,original={},corrected={}}
        if wrist and wrist>=0 then
            g.little=chain(p,wrist,4)
            g.ring=chain(p,wrist,3)
        end
        w.BZIGrip=g
    end
    if g.little and g.ring then ready[p]=w end
end

-- Express every bend relative to its own parent, so the reference follows
-- the ring finger through the magic hold, locomotion and wrist rotation.
-- Leave natural splay alone. Clamp only the excess on the little finger.
local function bend(cur,near,limit)
    return near+math.Clamp(math.AngleDifference(cur,near),-limit,limit)
end
local function pose(p,g,fraction)
    local wrist=p:GetBoneMatrix(g.wrist)
    if not wrist then return end
    local previous,adjacent,output=wrist,wrist,wrist
    local changed=false
    for j=1,3 do
        local pinky=p:GetBoneMatrix(g.little[j])
        local ring=p:GetBoneMatrix(g.ring[j])
        if not pinky or not ring then return end
        local inv=previous:GetInverse()
        local neighborInv=j==1 and inv or adjacent:GetInverse()
        if not inv or not neighborInv then return end
        local joint=inv*pinky
        local a=joint:GetAngles()
        local b=(neighborInv*ring):GetAngles()
        local allowance=j==1 and 8 or 5
        local aim=Angle(bend(a.p,b.p,allowance),bend(a.y,b.y,allowance),bend(a.r,b.r,allowance))
        if not a:IsEqualTol(aim,.05) then
            local scale=joint:GetScale()
            joint:SetAngles(LerpAngle(fraction,a,aim))
            joint:SetScale(scale)
            changed=true
        end
        output=output*joint
        g.original[j]=pinky
        g.corrected[j]=output
        previous,adjacent=pinky,ring
    end
    if not changed then return end
    -- Commit only after validating the entire chain. Keep local lengths,
    -- root position, scale, both wrists and all nine other fingers intact.
    applied[p]=g
    for j=1,3 do p:SetBoneMatrix(g.little[j],g.corrected[j]) end
end
hook.Add('CoolPostDrawAppearance',id,function(ent,p)
    local w=ready[ent]
    if not w or ent~=p or not IsValid(w) or w.BZIFrame~=FrameNumber() then return end
    local g=w.BZIGrip
    if not g or not p:Alive() or p:GetActiveWeapon()~=w or p:GetModel()~=g.model
        or IsValid(p.FakeRagdoll) or IsValid(p.FakeRagdollOld) or IsValid(p.OldRagdoll)
        or p.organism and p.organism.rarmamputated or p:GetNetVar('handcuffed',false)
        or hg and hg.ShouldTPIK and not hg.ShouldTPIK(p) then return end
    if applied[p] then restore(p) end
    local now=RealTime()
    if not g.last or now-g.last>.35 then g.start=now end
    g.last=now
    local f=math.Clamp((now-g.start)/.16,0,1)
    if f>0 then pose(p,g,f*f*(3-2*f)) end
end)
hook.Add('PostDrawAppearance',id,restore)
local function clear()
    for p in pairs(applied) do restore(p) end
    for p in pairs(ready) do ready[p]=nil end
end
hook.Add('PostCleanupMap',id,clear)
hook.Add('OnReloaded',id,clear)
