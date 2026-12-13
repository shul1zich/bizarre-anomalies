local W,C=BZ.WOU,BZ.WOUConfig
local function moving(x)
    return x.ground and x.speed>C.MinSpeed and x.p:GetMoveType()==MOVETYPE_WALK
        and x.p:WaterLevel()<2
end
local function slow(x,scale,time)
    x.v.slow={owner=x.a.owner,scale=scale,ends=x.now+time}
    W.Effect(x.p,'slow',x.now+time,scale)
    return true
end
function W.Move(mul,p)
    local v=W.victims[p]
    local s=v and v.slow
    if s and s.ends>CurTime() then mul[1]=mul[1]*s.scale end
end
local function fall(x)
    if not hg.Fake or x.p:IsBerserk() then return false end
    hg.Fake(x.p,nil,true)
    return IsValid(x.p.FakeRagdoll)
end
local function event(id,check,run,cd,trigger)
    W.Register{id=id,category='body',check=check,run=run,cooldown=cd,trigger=trigger}
end

function W.Stumble(p,v,a,now)
    p:ViewPunch(Angle(1.7,0,1.1))
    return slow({p=p,v=v,a=a,now=now},0.42,C.Stumble)
end
event('stumble',function(x)
    return moving(x),'not walking',x.speed>180 and 2 or 1
end,function(x) return W.Stumble(x.p,x.v,x.a,x.now) end)

-- Only one short symptom per victim. No organ field is borrowed for
-- a temporary screen effect or for aiming.
function W.StopSymptom(v,owner)
    local s=v.symptom
    if not s or owner and s.a.owner~=owner then return end
    v.symptom=nil
    if s.kind~='cough' then W.Effect(v.q,s.kind,0,0) end
end
local function symptom(x,kind,duration)
    W.StopSymptom(x.v)
    x.v.symptom={kind=kind,a=x.a,ends=x.now+duration,force=x.force}
    if kind~='cough' then W.Effect(x.p,kind,x.now+duration,duration) end
    return true
end
local function canCough(p,now)
    local m=hg.organism.module and hg.organism.module.random_events
    local class=p.GetPlayerClass and p:GetPlayerClass()
    return m and isfunction(m.TriggerRandomEvent) and (not class or class.CanEmitRNDSound~=false)
        and p:WaterLevel()<3 and (p.phrCld or 0)<=now and not p.organism.otrub
end
function W.StepSymptom(v,now)
    local s=v.symptom
    if not s then return end
    local a=s.a
    if now>=s.ends or not W.Live(a.owner) or not W.owners[a.owner] or W.Forced(a.owner,now)
        or not s.force and (not a.active or W.Window(a,now)) then W.StopSymptom(v); return end
    if s.kind=='cough' and s.left>0 and now>=s.next and canCough(v.q,now) then
        s.left=s.left-1; s.next=now+s.pause
        hg.organism.module.random_events.TriggerRandomEvent(v.q,'Cough')
    end
end
event('cough',function(x)
    return canCough(x.p,x.now),'unable to cough'
end,function(x)
    symptom(x,'cough',2.6)
    local s=x.v.symptom
    s.left=math.random(2,3); s.pause=2.1/s.left; s.next=x.now+s.pause
    hg.organism.module.random_events.TriggerRandomEvent(x.p,'Cough')
    return true
end,22)

event('dizziness',function(x)
    return type(x.o.disorientation)=='number' and x.o.disorientation<0.25,'already dizzy'
end,function(x) return symptom(x,'dizziness',3.6) end,20)

event('hand_spasm',function(x)
    return W.Gun(x.w) and (x.a.aim>0 or x.w.IsZoom and x.w:IsZoom()),'not aiming',2
end,function(x) return symptom(x,'hand_spasm',2) end)

event('loss_of_balance',function(x)
    -- A real committed close swing shifts the centre of balance even at rest.
    if x.reaction=='melee' then
        return x.ground and x.p:GetMoveType()==MOVETYPE_WALK and x.p:WaterLevel()<2 and not x.p:IsBerserk(),'no footing'
    end
    return moving(x) and (x.speed>115 or x.director.melee) and not x.p:IsBerserk(),'not running',x.speed>210 and 2 or 1
end,fall,23)

event('leg_failure',function(x)
    if not moving(x) then return false,'not moving' end
    local step=util.TraceLine({start=x.pos+Vector(0,0,24)+x.vel:GetNormalized()*24,
        endpos=x.pos-Vector(0,0,24)+x.vel:GetNormalized()*24,mask=MASK_PLAYERSOLID,filter=x.p})
    local stairs=step.Hit and math.abs(step.HitPos.z-x.pos.z)>4
    local weak=math.max(x.o.lleg or 0,x.o.rleg or 0)>0.25
    local high=x.speed>=155 or x.p.GetWalkSpeed and x.speed>x.p:GetWalkSpeed()+10
    return true,high,(high or weak or stairs) and 2.2 or 0.5
end,function(x,high)
    if high and not x.p:IsBerserk() then return fall(x) end
    x.p:ViewPunch(Angle(2,0,1))
    return slow(x,0.18,C.Leg)
end,23)

event('bad_landing',function(x)
    if x.trigger=='landing' then return x.v.landing~=nil,'landing' end
    return not x.ground and x.p:GetMoveType()==MOVETYPE_WALK and x.p:WaterLevel()==0,'landing',3
end,function(x)
    if not x.v.landing or x.p:IsBerserk() then return false end
    -- Leave high impacts to Z-City's own fallStun, do not apply a second hit.
    if x.v.landing>=600 then return false end
    return fall(x)
end,22,'landing')

function W.Landing(p,water,floater,speed)
    local v=W.victims[p]
    if not v or not v.pending or v.pending.e.trigger~='landing' then return end
    if water or floater or speed<165 or speed>=600 then W.Cancel(v.pending.a,'unsuitable landing'); return end
    v.landing=speed
    W.Trigger(p,'landing')
    v.landing=nil
end

event('wound_reopening',function(x)
    if BZ.Rage.ServerLevel(x.p)>0 then return false,'rage support' end
    local wound
    for _,w in ipairs(x.o.wounds or {}) do
        if type(w[1])=='number' and w[1]>0 and w[4] and (not wound or w[1]>wound[1]) then wound=w end
    end
    return wound~=nil,wound or 'no existing external wound',1.6
end,function(x,wound)
    wound[1]=wound[1]+math.min(1.5,wound[1]*0.22)
    x.p:SetNetVar('wounds',x.o.wounds)
    return true
end,32)

event('loss_of_grip',function(x)
    if x.p:GetMoveType()==MOVETYPE_LADDER then return true,'ladder',3 end
    if IsValid(x.w) and x.w.GetCarrying and x.w.SetCarrying and IsValid(x.w:GetCarrying()) then
        return true,x.w:GetCarrying(),3
    end
    local held=x.p:GetNetVar('carryent2')
    if IsValid(held) and hg.SetCarryEnt2 and not x.p:GetNW2Bool('FloorReloading',false) then return true,held,3 end
    return false,'need a ladder or a physical object carried with hands (not an equipped weapon)'
end,function(x,obj)
    if obj=='ladder' then return fall(x) end
    if x.p:GetNetVar('carryent2')==obj then hg.SetCarryEnt2(x.p)
    else x.w:SetCarrying() end
    return true
end,25)

event('blackout',function(x)
    if BZ.Rage.ServerLevel(x.p)>0 or x.p:IsBerserk() or not hg.Fake then return false,'unsupported physiology' end
    if not x.ground or x.vehicle then return false,'need ground' end
    local o=x.o
    if (o.blood or 5000)>=3600 and (o.pain or 0)<45 and (o.shock or 0)<20 then
        return false,'no blood loss, pain or shock'
    end
    return true
end,function(x)
    local o=x.o
    symptom(x,'blackout',1.25)
    if hg.organism.paincheck and o.shock_turn and o.shock and o.analgesia and o.blood and o.pain then
        local threshold=o.shock_turn*4*(1+4*o.analgesia)
        if (o.blood<2900 or o.pain>65) and o.shock>=threshold-4 and o.shock<=threshold and threshold<68 then
            o.shock=math.min(70,o.shock+6)
            if hg.organism.paincheck(o) then
                -- Same request consumed by Z-City as in sv_pain.
                o.needotrub=true
                x.a.path='blackout / shock threshold reached'
                return true
            end
        end
    end
    x.a.path='blackout / balance collapse fallback'
    return fall(x)
end,45)

W.Register{id='steering_slip',category='vehicle',vehicle=true,cooldown=24,
    check=function(x)
        if not x.vehicle then return false,'not driving' end
        local car=x.p:GetVehicle():GetParent()
        local cv=GetConVar('hg_glide_steering_realism')
        if not IsValid(car) or not car.GetDriver or car:GetDriver()~=x.p or not car.UpdateSteering
            or not cv or not cv:GetBool() or not scripted_ents.IsBasedOn(car:GetClass(),'base_glide_car')
            or (car.steeringNeedNoise or 0)>x.now or math.abs(car.forwardSpeed or 0)<100 then
            return false,'not driving supported Glide car'
        end
        return true,car
    end,
    run=function(x,car)
        local ends=x.now+C.Steer
        x.v.steer={owner=x.a.owner,car=car,old=car.steeringNeedNoise,ends=ends}
        car.steeringNeedNoise=ends
        return true
    end}
