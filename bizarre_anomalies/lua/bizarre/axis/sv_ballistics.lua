local A=BZ.Axis
local H=A.Hits
local id='BZ.Axis.Combat'
local nextWarning=0
local function warn(err)
    if CurTime()<nextWarning then return end
    nextWarning=CurTime()+1
    ErrorNoHalt('[OFF AXIS combat] '..tostring(err)..'\n')
end

-- Z-City obtains fresh bone and organ boxes using ShootMatrix, then does
-- another QuickTrace from the impact. Supply the same coordinate system to
-- both queries for the duration of this one native damage callback.
local function anatomy(native,p,d)
    local s=H.targets[p]
    if not s or not A.Oriented(p) or not hg.organism or not hg.organism.ShootMatrix
        or not d:IsDamageType(bit.bor(DMG_BULLET,DMG_BUCKSHOT,DMG_SLASH,DMG_CLUB,DMG_BLAST)) then
        return native(p,d)
    end
    local blast=d:IsDamageType(DMG_BLAST)
    local pos=d:GetDamagePosition()
    local contact=s.contact
    if not contact or blast or contact.time~=CurTime() or contact.trace.HitPos:DistToSqr(pos)>.25
        or (IsValid(contact.shooter) and d:GetAttacker()~=contact.shooter) then contact=nil end
    local frame
    if contact then
        frame=contact.frame
        s.contact=nil
        if H.Watching(p) then H.Registered(p,contact.trace) end
    else
        local ok,boxes=pcall(H.Boxes,s)
        if ok then frame=boxes else warn(boxes) end
    end
    if not frame or frame.up.z>=.99999 or (not frame.rotate and not contact) then return native(p,d) end
    local org=hg.organism
    local matrix,quick=org.ShootMatrix,util.QuickTrace
    local function aligned(e,organs)
        local boxes,center,radius=matrix(e,organs)
        if e~=p or not boxes or not frame.rotate then return boxes,center,radius end
        -- HG returns newly allocated records. Keep organ names, indexes,
        -- armour decisions, penetration and wound logic untouched.
        local sum=vector_origin
        for _,box in ipairs(boxes) do
            box[1],box[2]=H.Map(frame,box[1],box[2])
            box[5]=LocalToWorld((box[3]+box[4])*.5,angle_zero,box[1],box[2])
            sum=sum+box[5]
        end
        if #boxes>0 then
            center=sum*(1/#boxes)
            radius=0
            for _,box in ipairs(boxes) do
                radius=math.max(radius,(center-box[5]):Length()+(box[4]-box[3]):Length()*.5)
            end
        end
        return boxes,center,radius
    end
    local function atImpact(start,dir,filter,...)
        if contact and not filter and start:DistToSqr(pos)<.0001 and dir:LengthSqr()>0 then
            return contact.trace
        end
        return quick(start,dir,filter,...)
    end
    -- AddWound converts its world inputs into local coordinates using
    -- GetBonePosition (native frame). Transform only its private inputs
    -- back to that frame. Keep the public damage position and blood spray
    -- in the world frame and leave bleed amounts and timers to Z-City.
    local addWound=org.AddWound
    local function rawVector(v)
        local rel=WorldToLocal(v,angle_zero,vector_origin,frame.target)
        local raw=LocalToWorld(rel,angle_zero,vector_origin,frame.source)
        return raw
    end
    local function rawHoles(points)
        if not points or not points[1] then return points end
        local copy={}
        for i,v in ipairs(points) do copy[i]=frame.origin+rawVector(v-frame.origin) end
        return copy
    end
    local function wound(e,tr,bone,info,at,amount,entry,exit,...)
        if e~=p or not tr or not tr.Normal or not tr.HitNormal then
            return addWound(e,tr,bone,info,at,amount,entry,exit,...)
        end
        local nativeTrace=setmetatable({Normal=rawVector(tr.Normal),HitNormal=rawVector(tr.HitNormal)}, {__index=tr})
        return addWound(e,nativeTrace,bone,info,at,amount,rawHoles(entry),rawHoles(exit),...)
    end
    org.ShootMatrix=aligned
    if frame.rotate and addWound and not blast then org.AddWound=wound end
    if contact then util.QuickTrace=atImpact end
    local ok,result=pcall(native,p,d)
    if org.ShootMatrix==aligned then org.ShootMatrix=matrix end
    if org.AddWound==wound then org.AddWound=addWound end
    if util.QuickTrace==atImpact then util.QuickTrace=quick end
    if not ok then error(result,0) end
    return result
end

-- Scope the adapters to the actual synchronous weapon calls. No permanent
-- util override, duplicate bullet, damage reinjection or second rewind.
function H.Trace(fn,q,hull,shooter)
    local raw=fn(q)
    local ok,hit=pcall(H.Resolve,fn,q,raw,hull,shooter)
    if ok then return hit end
    warn(hit)
    return raw
end
local parent
local function run(original,kind,self,arg,...)
    if not H.live then return original(self,arg,...) end
    local actor,info
    if kind=='physical' then actor=self.Shooter;info=self
    elseif kind=='lua' then
        info=arg
        actor=IsValid(info.Attacker) and info.Attacker or self:GetOwner()
        if not IsValid(actor) then actor=self end
    else actor=self:GetOwner() end
    local function match(q,hull)
        if not q or not q.start or not q.endpos or q.output or q.ignoreworld then return false end
        if kind=='physical' then
            -- Do not process reverse penetration probes or CalcHit helpers.
            return not info.PenetratingMaterial and q.start==info.Pos
                and q.filter==info.TraceFilter and q.mask==info.TraceMask
        elseif kind=='lua' then
            return q.mask==(info.Mask or MASK_SHOT) and q.filter==(info.Filter or actor)
        elseif kind=='fists' then
            return hull and type(q.filter)=='table' and q.filter[1]==actor and q.mins~=nil
        end
        return not hull and q.mins and q.maxs and q.filter~=nil
    end
    local outer=parent
    local scope={line=util.TraceLine,hull=util.TraceHull}
    parent=scope
    local function line(q)
        if parent==scope and match(q,false) then return H.Trace(scope.line,q,false,actor) end
        return scope.line(q)
    end
    local function hull(q)
        if parent==scope and match(q,true) then return H.Trace(scope.hull,q,true,actor) end
        return scope.hull(q)
    end
    util.TraceLine,util.TraceHull=line,hull
    local ok,a,b,c=pcall(original,self,arg,...)
    if util.TraceLine==line then util.TraceLine=scope.line end
    if util.TraceHull==hull then util.TraceHull=scope.hull end
    parent=outer
    if not ok then error(a,0) end
    return a,b,c
end

local bindings={}
local function adapt(target,key,kind,storage)
    if not target then return end
    storage=storage or target
    if bindings[storage] or not isfunction(target[key]) then return end
    local original=target[key]
    local function fn(self,...)
        -- Keep the projectile as local #1 in Class_Bullet.Think. INVERSE
        -- inspects this frame when HG omits the inflictor and ammo ID.
        local a,b,c=run(original,kind,self,...)
        return a,b,c
    end
    bindings[storage]={key=key,fn=fn,prior=rawget(storage,key)}
    storage[key]=fn
end
local function melee(w)
    if not IsValid(w) then return end
    local class=w:GetClass()
    if class=='weapon_hands_sh' or class=='weapon_hg_coolhands' then
        adapt(w,'AttackFront','fists',w:GetTable())
    elseif class=='weapon_melee' or weapons.IsBasedOn(class,'weapon_melee') then
        adapt(w,'Attack','melee',w:GetTable())
    end
end
local function enable()
    H.live=true
    BZ.Damage.Acquire('axis',anatomy)
    adapt(hg.PhysBullet and hg.PhysBullet.Class_Bullet,'Think','physical')
    adapt(FindMetaTable('Entity'),'FireLuaBullets','lua')
    -- One enumeration when the first target changes orientation. Further
    -- switches are event driven, including WFA melee subclasses.
    for _,p in ipairs(player.GetAll()) do melee(p:GetActiveWeapon()) end
    hook.Add('PlayerSwitchWeapon',id,function(_,_,w) melee(w) end)
    hook.Add('WeaponEquip',id,melee)
    hook.Add('EntityRemoved',id,function(e)
        if e:IsWeapon() then
            local storage=e:GetTable()
            if storage then bindings[storage]=nil end
        end
    end)
    BZ.Evade.SetErasureKickGuard(true,'axis')
end
local function disable()
    H.live=nil
    hook.Remove('PlayerSwitchWeapon',id)
    hook.Remove('WeaponEquip',id)
    hook.Remove('EntityRemoved',id)
    for storage,b in pairs(bindings) do
        if storage[b.key]==b.fn then storage[b.key]=b.prior end
        bindings[storage]=nil
    end
    BZ.Evade.SetErasureKickGuard(false,'axis')
    BZ.Damage.Release('axis')
end
function H.Track(s)
    if not BZ.Damage then return end
    local p=s.p
    local n=s.active and IsValid(p) and A.Oriented(p) and A.Up(s,CurTime())
    if (n and (n.z<.99999 or s.turn)) or (s.active and IsValid(p) and H.Watching(p)) then
        H.targets[p]=s
        if n then H.Remember(s,n) else s.axisPath,s.axisBoxes,s.contact=nil,nil,nil end
        if not H.live then enable() end
    elseif H.targets[p] then
        H.targets[p]=nil
        s.contact,s.axisPath,s.axisBoxes=nil,nil,nil
        if not next(H.targets) then disable() end
    end
end
