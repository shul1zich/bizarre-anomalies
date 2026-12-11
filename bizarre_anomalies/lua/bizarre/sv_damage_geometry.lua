-- Shared anatomical hit mapping for deferred and mirrored damage.
local G={}; BZ.DamageGeometry=G
local function groupFor(body,bone,box)
    local name=body:GetBoneName(bone)
    local g=hg and hg.bonetohitgroup and hg.bonetohitgroup[name]
    if box~=nil and isfunction(body.GetHitBoxHitGroup) then
        local actual=body:GetHitBoxHitGroup(box,0)
        if actual and actual~=HITGROUP_GENERIC then return actual end
    end
    return g
end
local function boneFrame(ent,bone)
    if not isnumber(bone) or bone<0 then return end
    local mat=ent:GetBoneMatrix(bone)
    if mat then return mat:GetTranslation(),mat:GetAngles() end
end
local function hitBoxes(ent)
    local list={}
    for i=0,(ent:GetHitBoxCount(0) or 0)-1 do
        local b=ent:GetHitBoxBone(i,0)
        local pos,ang=boneFrame(ent,b)
        local mins,maxs=ent:GetHitBoxBounds(i,0)
        if pos and mins and maxs then
            list[#list+1]={index=i,bone=b,name=ent:GetBoneName(b),group=groupFor(ent,b,i),pos=pos,ang=ang,mins=mins,maxs=maxs}
        end
    end
    return list
end
local function closestBox(list,point,wantedGroup,wantedBone)
    local best,dist,localPoint
    for _,b in ipairs(list) do
        if (not wantedGroup or b.group==wantedGroup) and (not wantedBone or b.bone==wantedBone) then
            local lp=WorldToLocal(point,angle_zero,b.pos,b.ang)
            local cl=Vector(math.Clamp(lp.x,b.mins.x,b.maxs.x),math.Clamp(lp.y,b.mins.y,b.maxs.y),math.Clamp(lp.z,b.mins.z,b.maxs.z))
            -- Tie-break overlapping boxes by their center, not by arbitrary bone order.
            local d=lp:DistToSqr(cl)+lp:DistToSqr((b.mins+b.maxs)*0.5)*0.001
            if not dist or d<dist then best,dist,localPoint=b,d,cl end
        end
    end
    return best,localPoint
end
local function physHint(body,pos,force)
    if not body:IsRagdoll() or force:LengthSqr()<0.0001 then return nil end
    local dir=force:GetNormalized()
    local tr=util.TraceLine({start=pos-dir*5,endpos=pos+dir*6,mask=MASK_SHOT,ignoreworld=true,filter=function(e) return e==body end})
    if tr.Entity~=body or not isnumber(tr.PhysicsBone) then return nil end
    local bone=body:TranslatePhysBoneToBone(tr.PhysicsBone)
    return isnumber(bone) and bone>=0 and bone or nil
end
local function fraction(v,lo,hi) return hi-lo>0.0001 and math.Clamp((v-lo)/(hi-lo),0,1) or 0.5 end
local function fitPoint(lp,a,b)
    return Vector(Lerp(fraction(lp.x,a.mins.x,a.maxs.x),b.mins.x,b.maxs.x),
        Lerp(fraction(lp.y,a.mins.y,a.maxs.y),b.mins.y,b.maxs.y),
        Lerp(fraction(lp.z,a.mins.z,a.maxs.z),b.mins.z,b.maxs.z))
end
local function rotateVector(v,a,b)
    local lp=WorldToLocal(v,angle_zero,vector_origin,a)
    return LocalToWorld(lp,angle_zero,vector_origin,b)
end
-- Preserve anatomical location and attack vector, not the victim's world position.
-- Blast origins stay relative to the body (do not clamp the explosion to a limb).
function G.MapHit(source,target,dmg,group)
    local pos,force=dmg:GetDamagePosition(),dmg:GetDamageForce()
    local reported=dmg:GetReportedPosition()
    if pos:LengthSqr()<0.0001 and source:WorldSpaceCenter():DistToSqr(pos)>4096 then pos=source:WorldSpaceCenter() end
    if dmg:IsDamageType(DMG_BLAST) then
        local a,b=source:GetAngles(),target:GetAngles()
        local src,dst=source:WorldSpaceCenter(),target:WorldSpaceCenter()
        local p=dst+rotateVector(pos-src,a,b)
        return p,rotateVector(force,a,b),p+rotateVector(reported-pos,a,b),'blast'
    end
    local aList,bList=hitBoxes(source),hitBoxes(target)
    local bone=physHint(source,pos,force)
    local a,lp=closestBox(aList,pos,group,bone)
    if not a and bone then a,lp=closestBox(aList,pos,nil,bone) end
    if not a and group then a,lp=closestBox(aList,pos,group,nil) end
    if not a then a,lp=closestBox(aList,pos) end
    if not a then return nil end
    local b
    for _,candidate in ipairs(bList) do
        if candidate.name==a.name then
            if not b then b=candidate end
            if candidate.index==a.index and source:GetModel()==target:GetModel() then b=candidate; break end
        end
    end
    -- Different skeletons: still use the same limb/side, never silently map a leg to the head.
    if not b and a.group and a.group~=HITGROUP_GENERIC then
        for _,candidate in ipairs(bList) do if candidate.group==a.group then b=candidate; break end end
    end
    if not b then return nil end
    local p=LocalToWorld(fitPoint(lp,a,b),angle_zero,b.pos,b.ang)
    return p,rotateVector(force,a.ang,b.ang),p+rotateVector(reported-pos,a.ang,b.ang),a.name
end

-- Capture normalized coordinates now; never keep a mutable DamageInfo or old pose.
function G.Capture(body,dmg,group)
    local pos,force,reported=dmg:GetDamagePosition(),dmg:GetDamageForce(),dmg:GetReportedPosition()
    local center,ang=body:WorldSpaceCenter(),body:GetAngles()
    if pos:LengthSqr()<0.0001 and center:DistToSqr(pos)>4096 then pos=center end
    if dmg:IsDamageType(DMG_BLAST) then
        return {name='blast',offset=WorldToLocal(pos,angle_zero,center,ang),force=rotateVector(force,ang,angle_zero),reported=rotateVector(reported-pos,ang,angle_zero)}
    end
    local list=hitBoxes(body); local bone=physHint(body,pos,force)
    local a,lp=closestBox(list,pos,group,bone)
    if not a and bone then a,lp=closestBox(list,pos,nil,bone) end
    if not a and group then a,lp=closestBox(list,pos,group,nil) end
    if not a then a,lp=closestBox(list,pos) end
    if not a then return nil end
    return {name=a.name,group=a.group,index=a.index,model=body:GetModel(),fraction=Vector(fraction(lp.x,a.mins.x,a.maxs.x),fraction(lp.y,a.mins.y,a.maxs.y),fraction(lp.z,a.mins.z,a.maxs.z)),force=rotateVector(force,a.ang,angle_zero),reported=rotateVector(reported-pos,a.ang,angle_zero)}
end
function G.Resolve(body,s)
    if s.name=='blast' then
        local a=body:GetAngles(); local p=LocalToWorld(s.offset,angle_zero,body:WorldSpaceCenter(),a)
        return p,rotateVector(s.force,angle_zero,a),p+rotateVector(s.reported,angle_zero,a)
    end
    local b
    local list=hitBoxes(body)
    for _,v in ipairs(list) do
        if v.name==s.name then
            b=b or v
            if s.model==body:GetModel() and v.index==s.index then b=v; break end
        end
    end
    if not b and s.group and s.group~=HITGROUP_GENERIC then for _,v in ipairs(list) do if v.group==s.group then b=v; break end end end
    if not b then return nil end
    local f=s.fraction; local p=LocalToWorld(Vector(Lerp(f.x,b.mins.x,b.maxs.x),Lerp(f.y,b.mins.y,b.maxs.y),Lerp(f.z,b.mins.z,b.maxs.z)),angle_zero,b.pos,b.ang)
    return p,rotateVector(s.force,angle_zero,b.ang),p+rotateVector(s.reported,angle_zero,b.ang)
end
