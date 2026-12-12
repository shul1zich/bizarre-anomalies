local W,C=BZ.WOU,BZ.WOUConfig
local doorClasses={prop_door_rotating=true,func_door=true,func_door_rotating=true}
local props={prop_physics=true,prop_physics_multiplayer=true}
local playerProps=CreateConVar('bz_wou_player_props','0',FCVAR_ARCHIVE,'Allow loose props with explicit CPPI permission',0,1)
local function fixed(e,loose)
    return not IsValid(e) or e:GetNoDraw() or not e:IsSolid() or IsValid(e:GetParent())
        or W.reserved[e] and W.reserved[e]>CurTime() or BZ.Doors.Manages(e)
        or BZ.Mandom.IsProtected(e) or IsValid(e:GetOwner()) or IsValid(e.owner) or e.BZWOUTemp
        or not loose and (IsValid(e:GetCreator()) or (e.CPPIGetOwner and IsValid(e:CPPIGetOwner()))
            or not e:CreatedByMap())
end
local function nearby(e,x)
    if fixed(e) then return end
    local center=e:WorldSpaceCenter()
    if center:DistToSqr(x.pos)>C.WorldRadius^2 then return end
    local tr=util.TraceLine({start=x.p:WorldSpaceCenter(),endpos=center,mask=MASK_SOLID,filter=x.p})
    return (not tr.Hit or tr.Entity==e) and center
end
local function movable(e)
    if not props[e:GetClass()] or e:IsPlayerHolding() or e:GetPhysicsObjectCount()~=1
        or (hg.expItems and hg.expItems[e:GetModel()]) or e.organism or e.inventory
        or constraint.HasConstraints(e) or IsValid(e:GetPhysicsAttacker(5)) then return end
    local ph=e:GetPhysicsObject()
    if IsValid(ph) and ph:IsMotionEnabled() and ph:IsGravityEnabled()
        and ph:GetVelocity():LengthSqr()<35^2 and ph:GetMass()>=0.5 then return ph end
end
local function slope(e,center)
    local tr=util.TraceLine({start=center,endpos=center-Vector(0,0,e:BoundingRadius()+12),filter=e,mask=MASK_SOLID})
    if tr.Hit and tr.HitNormal.z>0.6 then return tr.HitNormal end
end
local function clearPath(e,a,b,size)
    local ext=Vector(size,size,size)
    local tr=util.TraceHull({start=a,endpos=b,mins=-ext,maxs=ext,filter=e,mask=MASK_SOLID})
    return not tr.StartSolid and not tr.Hit
end

-- Cache entity references only. Every candidate gets fresh checks before use.
function W.World(v,now,boost)
    local pos=v.q:GetPos()
    local c=v.cache
    if c and c.expires>now and pos:DistToSqr(c.pos)<72^2 then return c.list end
    if W.scans>=C.MaxWorldScans then return {} end
    W.scans=W.scans+1
    -- Keep a bounded, sorted shortlist even in a large pile of props.
    -- Calculate each distance once. Map entities sort before loose props.
    local list,rank,loose={},{},{}
    for _,e in ipairs(ents.FindInSphere(pos,C.WorldRadius)) do
        local class=e:GetClass()
        if #loose<C.MaxChecks and e:IsWeapon() and (W.Gun(e) or e.ismelee2) and not IsValid(e:GetOwner()) then
            loose[#loose+1]=e
        end
        if (props[class] or doorClasses[class] or class=='func_breakable' or class=='func_breakable_surf')
            and not fixed(e,props[class]) then
            local key=e:WorldSpaceCenter():DistToSqr(pos)+(e:CreatedByMap() and 0 or C.WorldRadius^2)
            if #list<C.MaxProps or key<rank[C.MaxProps] then
                local lo,hi=1,#list+1
                while lo<hi do
                    local mid=math.floor((lo+hi)/2)
                    if rank[mid]<=key then lo=mid+1 else hi=mid end
                end
                table.insert(list,lo,e); table.insert(rank,lo,key)
                list[C.MaxProps+1]=nil; rank[C.MaxProps+1]=nil
            end
        end
    end
    v.cache={list=list,loose=loose,pos=pos,expires=now+C.WorldCache/(boost and C.Boost or 1)}
    return list
end

local function candidate(x,kind)
    if not x.objects then
        x.objects={}
        local list=W.World(x.v,x.now,W.Boosted(x.a,x.now))
        local checks=0
        for _,e in ipairs(list) do
            if IsValid(e) then
                local class=e:GetClass()
                local k=doorClasses[class] and 'door' or props[class] and 'prop' or 'glass'
                local pt=nearby(e,x)
                if pt then
                    x.objects[k]=x.objects[k] or {}
                    x.objects[k][#x.objects[k]+1]={e=e,pt=pt}
                end
                checks=checks+1
                if checks>=C.MaxChecks then break end
            end
        end
    end
    return x.objects[kind] or {}
end

local function world(id,tier,min,kind,valid,apply,cd,weight)
    W.Register{id=id,category='world',tier=tier,min=min,cooldown=cd,weight=weight,
        check=function(x)
            for _,r in ipairs(candidate(x,kind)) do
                local ok,mul=valid(x,r.e,r.pt)
                if ok then return true,r.e,mul end
            end
            return false,'no suitable '..kind
        end,
        run=function(x,e)
            if not apply(x,e) then return false end
            if IsValid(e) then W.reserved[e]=x.now+(cd or C.RepeatGap) end
            return true
        end}
end

local function doorway(x,e,pt)
    if not hgIsDoor or not hgIsDoor(e) or e:GetInternalVariable('m_bLocked') or e.LockedDoor
        or e:GetInternalVariable('m_bIsLocked') or e.DuctTape or not DoorIsOpen2 then return false end
    local v=e:GetInternalVariable(e:GetClass()=='prop_door_rotating' and 'm_eDoorState' or 'm_toggle_state')
    if e:GetClass()=='prop_door_rotating' then
        if v~=0 and v~=2 then return false end
    elseif v~=0 and v~=1 then return false end
    local rel=pt-x.p:WorldSpaceCenter()
    local used=x.v.door==e and x.v.useUntil>x.now
    return math.abs(rel.z)<54 and rel:Length2D()<105 and (used or
        x.speed>55 and rel:GetNormalized():Dot(x.vel:GetNormalized())>0.32)
end
world('door_slam',1,20,'door',function(x,e,pt)
    return doorway(x,e,pt) and DoorIsOpen2(e) and e:NearestPoint(x.pos):DistToSqr(x.pos)>24^2,3
end,function(_,e) e:Fire('Close','',0); return true end,19)

world('door_impact',2,45,'door',function(x,e,pt)
    return e:GetClass()=='prop_door_rotating' and doorway(x,e,pt)
        and e:NearestPoint(x.p:WorldSpaceCenter()):DistToSqr(x.p:WorldSpaceCenter())<42^2,2.5
end,function(_,e)
    e:Fire(DoorIsOpen2(e) and 'Close' or 'Open','',0)
    return true
end,24)

world('door_collapse',3,80,'door',function(x,e,pt)
    return W.doorReady<=x.now and hgBlastThatDoor and e:GetClass()=='prop_door_rotating'
        and doorway(x,e,pt) and not DoorIsOpen2(e) and util.IsValidProp(e:GetModel())
        and e:GetName()=='' and hook.Run('hg_CanDestroyDoor',e,x.p)~=false
end,function(x,e)
    W.doorReady=x.now+C.DoorGap
    hgBlastThatDoor(e,Vector(0,0,-12))
    return true
end,60,0.3)

local function magnitude(e)
    local kv=e:GetKeyValues() or {}
    return tonumber(kv.explodemagnitude or kv.ExplodeMagnitude or e:GetInternalVariable('m_iExplodeMagnitude')) or 0
end
world('breaking_glass',2,35,'glass',function(x,e,pt)
    if pt:DistToSqr(x.p:WorldSpaceCenter())>95^2 or magnitude(e)>0 then return false end
    if e:GetClass()=='func_breakable_surf' then return e:GetInternalVariable('m_bIsBroken')==false end
    local mat=tonumber(e:GetKeyValues().material or e:GetInternalVariable('m_Material'))
    return e:GetClass()=='func_breakable' and mat==0 and e:Health()>0
end,function(_,e)
    if e:GetClass()=='func_breakable_surf' then e:Fire('Shatter','0.5 0.5 32',0)
    else e:Fire('Break','',0) end
    return true
end,28)

local function impulse(e,dir,amount)
    local ph=movable(e)
    if not ph then return false end
    ph:Wake()
    ph:ApplyForceCenter(dir*ph:GetMass()*amount)
    return true
end
-- A loose prop is not necessarily public. Unknown ownership is not permission.
function W.FreeObject(e,x)
    if fixed(e,true) or not props[e:GetClass()] or magnitude(e)>0 or e:GetName()~=''
        or e:WorldSpaceCenter():DistToSqr(x.pos)>C.WorldRadius^2 then return end
    local name=string.lower(e:GetModel() or '')
    if name:find('explos',1,true) or name:find('propane',1,true) or name:find('gascan',1,true)
        or name:find('bomb',1,true) or name:find('grenade',1,true) then return end
    if not x.carried then
        x.carried={}
        for _,p in ipairs(player.GetAll()) do
            local w=p:GetActiveWeapon()
            local one=IsValid(w) and w.CarryEnt
            local two=p:GetNetVar('carryent2')
            if IsValid(one) then x.carried[one]=true end
            if IsValid(two) then x.carried[two]=true end
        end
    end
    if x.carried[e] then return end
    local ph=movable(e)
    if not ph or (ph.IsCollisionEnabled and not ph:IsCollisionEnabled()) then return end
    local creator=e:GetCreator()
    local owner=e.CPPIGetOwner and e:CPPIGetOwner()
    if IsValid(creator) or IsValid(owner) then
        if not playerProps:GetBool() or not IsValid(owner) or not e.CPPICanPhysgun
            or e:CPPICanPhysgun(x.a.owner)~=true then return end
        return ph,'CPPI'
    end
    if e.CPPIGetOwner and owner and not IsValid(owner) and not isentity(owner) then return end
    return ph,e:CreatedByMap() and 'map' or 'loose'
end

world('tripping_object',2,35,'prop',function(x,e,pt)
    if not x.ground or x.speed<100 or math.abs(pt.z-x.pos.z)>16 then return false end
    local ph=movable(e)
    if not ph or ph:GetMass()>6 or e:BoundingRadius()>18 then return false end
    local aim=x.pos+x.vel:GetNormalized()*34
    local diff=Vector(aim.x-pt.x,aim.y-pt.y,0)
    if diff:Length()<6 or diff:Length()>22 or not clearPath(e,pt,pt+diff,2) then return false end
    x.tripping=diff:GetNormalized()
    return true,1.8
end,function(x,e) return impulse(e,x.tripping,48) end,20)

-- Do not treat arbitrary props as explosives. Accept breakables and
-- physics objects with a real, bounded Source explosion configured by the map.
local function explosive(e)
    if not IsValid(e) then return false end
    local class=e:GetClass()
    if class=='func_breakable' or class=='func_physbox' then
        local power=magnitude(e)
        return power>0 and power<=35
    end
    if not props[class] then return false end
    local kv=e:GetKeyValues() or {}
    local power=tonumber(kv.explodedamage or e:GetInternalVariable('m_explodeDamage')) or 0
    local radius=tonumber(kv.exploderadius or e:GetInternalVariable('m_explodeRadius')) or 0
    return power>0 and power<=35 and radius>0 and radius<=160
end
W.Register{id='explosive_accident',category='world',tier=4,min=100,cooldown=60,weight=0.12,
    check=function(x)
        local e=x.v.struck
        if not IsValid(e) or (x.v.struckUntil or 0)<x.now then return false,'no recent impact on map explosive' end
        if not explosive(e) or fixed(e) or e:Health()<=0 or e:GetName()~=''
            or (hg.expItems and hg.expItems[e:GetModel()]) then return false,'unsafe or unsupported explosive' end
        local pt=nearby(e,x)
        if not pt or pt:DistToSqr(x.pos)>130^2 then return false,'explosive obstructed or distant' end
        for _,other in ipairs(ents.FindInSphere(pt,640)) do
            if other~=e and other~=x.p and (other:IsPlayer() or other:IsNPC() or other:IsVehicle() or other:IsRagdoll()
                or other:GetClass():find('breakable',1,true) or other:GetClass():find('grenade',1,true)
                or other:GetClass()=='func_physbox' or props[other:GetClass()]
                or (hg.expItems and hg.expItems[other:GetModel()]) or BZ.Doors.Manages(other)) then
                return false,'bystander or chain hazard'
            end
        end
        return true,e
    end,
    run=function(x,e)
        W.reserved[e]=x.now+60
        x.v.struck=nil
        e:Fire('Break','',0)
        return true
    end}

function W.Struck(e,d)
    if not IsValid(e) or d:GetDamage()<=0 or BZ.Damage.IsReplaying() then return end
    local p=BZ.PlayerOfBody(d:GetAttacker())
    local v=W.victims[p]
    if v and not W.artificial[p] and W.Live(p) and explosive(e) and not W.Forced(p,CurTime())
        and d:IsDamageType(DMG_CLUB+DMG_SLASH+DMG_BULLET+DMG_BUCKSHOT) then
        v.struck=e; v.struckUntil=CurTime()+1.25
    end
end
function W.Used(p,e)
    local v=W.victims[p]
    if v and IsValid(e) and doorClasses[e:GetClass()] then v.door=e; v.useUntil=CurTime()+1 end
end
