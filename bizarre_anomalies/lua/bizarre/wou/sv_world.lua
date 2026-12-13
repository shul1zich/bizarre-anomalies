local W,C=BZ.WOU,BZ.WOUConfig
local doorClasses={prop_door_rotating=true,func_door=true,func_door_rotating=true}
local props={prop_physics=true,prop_physics_multiplayer=true}
local playerProps=CreateConVar('bz_wou_player_props','0',FCVAR_ARCHIVE,'Allow loose props with explicit CPPI permission',0,1)
local function fixed(e,loose)
    return not IsValid(e) or e:GetNoDraw() or (not e:IsSolid() and not doorClasses[e:GetClass()]) or IsValid(e:GetParent())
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
-- Cache entity references only. Every candidate gets fresh checks before use.
function W.World(v,now,boost)
    local pos=v.q:GetPos()
    local c=v.cache
    if c and c.expires>now and pos:DistToSqr(c.pos)<72^2 then return c.list end
    if W.scans>=C.MaxWorldScans then return {},'scan budget' end
    W.scans=W.scans+1
    -- Keep a bounded, sorted shortlist even in a large pile of props.
    -- Calculate each distance once. Map entities sort before loose props.
    local list,rank,loose={},{},{}
    for _,e in ipairs(ents.FindInSphere(pos,C.WorldRadius)) do
        local class=e:GetClass()
        if #loose<C.MaxChecks and e:IsWeapon() and W.Gun(e) and not IsValid(e:GetOwner()) then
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
                local pt=k==kind and nearby(e,x)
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

local function world(id,kind,valid,apply,cd,weight)
    W.Register{id=id,category='world',cooldown=cd,weight=weight,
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

local function doorState(e)
    if fixed(e) or e.LockedDoor or e.LockedDoorNail or e.DuctTape or type(e.Nails)=='table' and next(e.Nails) then return end
    local locked,brush=e:GetInternalVariable('m_bLocked'),e:GetInternalVariable('m_bIsLocked')
    if locked==true or locked==1 or brush==true or brush==1 then return end
    local prop=e:GetClass()=='prop_door_rotating'
    local n=e:GetInternalVariable(prop and 'm_eDoorState' or 'm_toggle_state')
    if n==nil then return end
    if prop then return ({[0]='closed','opening','open','closing','open'})[n] end
    return ({[0]='open','closed','opening','closing'})[n]
end

local function doorCandidate(x,e)
    if not IsValid(e) or not doorClasses[e:GetClass()] or W.doorJobs[e]
        or x.v.doorCD and (x.v.doorCD[e] or 0)>x.now then return false end
    local state=doorState(e)
    if not state or state=='closing' then return false end
    local pos=x.p:WorldSpaceCenter()
    local delta=e:NearestPoint(pos)-pos
    if delta:Length()>106 then return false end
    local used=x.v.door==e and x.v.useUntil>x.now
    if not used and not x.force and (state~='open' or x.vel:Length2D()<35
        or x.vel:GetNormalized():Dot(delta:GetNormalized())<0.1) then return false end
    local tr=util.TraceLine({start=pos,endpos=pos+delta,filter=x.p,mask=MASK_SOLID})
    return not tr.StartSolid and (not tr.Hit or tr.Entity==e)
end
W.Register{id='door_slam',category='world',cooldown=0,short=true,
    check=function(x)
        if x.v.slam and W.doorJobs[x.v.slam] then return false,'door already moving' end
        if doorCandidate(x,x.v.door) then return true,x.v.door end
        for _,e in ipairs(W.World(x.v,x.now,false)) do
            if doorCandidate(x,e) then return true,e end
        end
        return false,'waiting for approach or use'
    end,
    run=function(x,e)
        local dir=x.vel:Length2D()>35 and Vector(x.vel.x,x.vel.y,0) or e:WorldSpaceCenter()-x.p:WorldSpaceCenter()
        dir.z=0
        W.doorJobs[e]={a=x.a,v=x.v,ends=x.now+3,dir=dir:GetNormalized(),force=x.force}
        x.v.slam=e
        x.a.doorStatus='waiting / '..tostring(doorState(e))
        return true
    end}
function W.CheckDoors(now)
    for _,s in pairs(W.owners) do
        for _,a in pairs(s.pairs) do
            if a.active and a.score>=20 and W.Live(a.q) then
                local v=W.Victim(a.q)
                if v.door or a.q:GetVelocity():Length2D()>35 then W.Attempt(a,v,now,'door_slam',false,'door') end
            end
        end
    end
    W.StepDoors(now)
end
function W.StepDoors(now)
    for e,j in pairs(W.doorJobs) do
        local a,v=j.a,j.v
        local state=doorState(e)
        if not state or now>=j.ends or not W.Allowed(a,v,now,j.force,'door')
            or e:NearestPoint(a.q:WorldSpaceCenter()):DistToSqr(a.q:WorldSpaceCenter())>135^2 then
            a.doorStatus='cancelled / '..tostring(state); W.doorJobs[e]=nil; v.slam=nil
        elseif j.sent and (state=='closing' or state=='closed') then
            W.doorJobs[e]=nil; v.slam=nil
            v.doorCD=v.doorCD or setmetatable({},{__mode='k'})
            v.doorCD[e]=now+C.DoorGap
            -- Same native body handoff as DOOR PARADOX. Physics is
            -- touched here in Tick only after a confirmed closing transition.
            local approach=a.q:GetVelocity():Dot(j.dir)
            local impulse=j.dir*(-math.Clamp(approach+125,0,350))+Vector(0,0,28)
            local body
            if not a.q:IsBerserk() and BZ.ZCity then
                body=BZ.ZCity.Fake(a.q)
                if not IsValid(body) and hg.Fake and W.Live(a.q) and not W.Immobile(a.q,now) then
                    hg.Fake(a.q,nil,true)
                    body=a.q.FakeRagdoll
                end
            end
            if IsValid(body) then
                for i=0,body:GetPhysicsObjectCount()-1 do
                    local ph=body:GetPhysicsObjectNum(i)
                    if IsValid(ph) then ph:AddVelocity(impulse) end
                end
                W.Protect(a.q,now,true)
                a.doorStatus='closing / native fall'
            elseif BZ.Body(a.q)==a.q then
                a.q:SetVelocity(impulse)
                a.doorStatus='closing / push'
            end
            W.RecordOutcome(v,'balance',now)
            W.Stat(a,'success')
        elseif (state=='open' or state=='opening') and (not j.sent or now>=j.retry) then
            -- A rotating door may ignore Close while opening. Retry only
            -- until the state changes or the bounded job expires.
            j.sent=true; j.retry=now+0.25
            a.doorStatus='close requested / '..state
            e:Fire('Close','',0)
        end
    end
end

local function magnitude(e)
    local kv=e:GetKeyValues() or {}
    return tonumber(kv.explodemagnitude or kv.ExplodeMagnitude or e:GetInternalVariable('m_iExplodeMagnitude')) or 0
end
world('breaking_glass','glass',function(x,e,pt)
    if pt:DistToSqr(x.p:WorldSpaceCenter())>95^2 or magnitude(e)>0 then return false end
    if e:GetClass()=='func_breakable_surf' then return e:GetInternalVariable('m_bIsBroken')==false end
    local mat=tonumber(e:GetKeyValues().material or e:GetInternalVariable('m_Material'))
    return e:GetClass()=='func_breakable' and mat==0 and e:Health()>0
end,function(_,e)
    if e:GetClass()=='func_breakable_surf' then e:Fire('Shatter','0.5 0.5 32',0)
    else e:Fire('Break','',0) end
    return true
end,28)

function W.Carried(x,e)
    if not x.carried then
        x.carried={}
        for _,p in ipairs(player.GetAll()) do
            local w=p:GetActiveWeapon()
            local one=IsValid(w) and (w.CarryEnt or w.GetCarrying and w:GetCarrying())
            local two=p:GetNetVar('carryent2')
            if IsValid(one) then x.carried[one]=true end
            if IsValid(two) then x.carried[two]=true end
        end
    end
    return x.carried[e]
end

-- A loose prop is not necessarily public. Unknown ownership is not permission.
function W.FreeObject(e,x)
    if fixed(e,true) or not props[e:GetClass()] or magnitude(e)>0 or e:GetName()~=''
        or e:WorldSpaceCenter():DistToSqr(x.pos)>C.WorldRadius^2 then return end
    local name=string.lower(e:GetModel() or '')
    if name:find('explos',1,true) or name:find('propane',1,true) or name:find('gascan',1,true)
        or name:find('bomb',1,true) or name:find('grenade',1,true) then return end
    if W.Carried(x,e) then return end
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
W.Register{id='explosive_accident',category='world',cooldown=60,weight=0.12,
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
    if not IsValid(e) or not doorClasses[e:GetClass()] then return end
    local v=W.Victim(p)
    v.door=e; v.useUntil=CurTime()+1.5
end
