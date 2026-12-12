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
local function event(id,tier,min,check,run,cd,trigger)
    W.Register{id=id,category='body',tier=tier,min=min,check=check,run=run,cooldown=cd,trigger=trigger}
end

event('stumble',1,20,function(x)
    return moving(x),'not walking',x.speed>180 and 2 or 1
end,function(x)
    x.p:ViewPunch(Angle(1.25,0,0.65))
    return slow(x,0.52,C.Stumble)
end)

event('cough',1,20,function(x)
    local m=hg.organism.module.random_events
    local class=x.p.GetPlayerClass and x.p:GetPlayerClass()
    return m and isfunction(m.TriggerRandomEvent) and (not class or class.CanEmitRNDSound~=false)
        and x.p:WaterLevel()<3 and (x.p.phrCld or 0)<=x.now,'unable to cough'
end,function(x)
    hg.organism.module.random_events.TriggerRandomEvent(x.p,'Cough')
    return true
end,22)

event('dizziness',1,20,function(x)
    return type(x.o.disorientation)=='number' and x.o.disorientation<0.25,'already dizzy'
end,function(x)
    -- sv_pain decays disorientation by 0.2 per second.
    x.o.disorientation=x.o.disorientation+0.25
    x.p:ViewPunch(Angle(0.3,0,1.1))
    return true
end,20)

event('hand_spasm',1,20,function(x)
    return W.Gun(x.w) and x.w.IsZoom and x.w:IsZoom(),'not aiming',2
end,function(x)
    x.p:ViewPunch(Angle(-1.6,math.random(2)==1 and -2.3 or 2.3,0.6))
    return true
end)

event('loss_of_balance',2,30,function(x)
    -- A real committed close swing shifts the centre of balance even at rest.
    if x.reaction=='melee' then
        return x.ground and x.p:GetMoveType()==MOVETYPE_WALK and x.p:WaterLevel()<2 and not x.p:IsBerserk(),'no footing'
    end
    return moving(x) and x.speed>115 and not x.p:IsBerserk(),'not running',x.speed>210 and 2 or 1
end,fall,23)

event('leg_failure',2,30,function(x)
    if not moving(x) then return false,'not moving' end
    local step=util.TraceLine({start=x.pos+Vector(0,0,24)+x.vel:GetNormalized()*24,
        endpos=x.pos-Vector(0,0,24)+x.vel:GetNormalized()*24,mask=MASK_PLAYERSOLID,filter=x.p})
    local stairs=step.Hit and math.abs(step.HitPos.z-x.pos.z)>4
    local weak=math.max(x.o.lleg or 0,x.o.rleg or 0)>0.25
    local high=weak or stairs or x.speed>185
    return true,high,high and 2.2 or 0.5
end,function(x,high)
    if high and x.a.score>=60 and not x.p:IsBerserk() then return fall(x) end
    x.p:ViewPunch(Angle(2,0,1))
    return slow(x,0.4,C.Leg)
end,23)

event('bad_landing',2,35,function(x)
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

event('wound_reopening',3,55,function(x)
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

event('loss_of_grip',3,50,function(x)
    if x.p:GetMoveType()==MOVETYPE_LADDER then return true,'ladder',3 end
    if IsValid(x.w) and x.w.GetCarrying and x.w.SetCarrying and IsValid(x.w:GetCarrying()) then
        return true,x.w:GetCarrying(),3
    end
    local held=x.p:GetNetVar('carryent2')
    if IsValid(held) and hg.SetCarryEnt2 and not x.p:GetNW2Bool('FloorReloading',false) then return true,held,3 end
    return false,'empty hands'
end,function(x,obj)
    if obj=='ladder' then return fall(x) end
    if x.p:GetNetVar('carryent2')==obj then hg.SetCarryEnt2(x.p)
    else x.w:SetCarrying() end
    return true
end,25)

event('blackout',4,90,function(x)
    if BZ.Rage.ServerLevel(x.p)>0 or x.p:IsBerserk() or not hg.Fake then return false,'unsupported physiology' end
    if not x.ground or x.vehicle then return false,'need ground' end
    local o=x.o
    if (o.blood or 5000)>=3600 and (o.pain or 0)<45 and (o.shock or 0)<20 then
        return false,'no blood loss, pain or shock'
    end
    return true
end,function(x)
    local o=x.o
    if hg.organism.paincheck and o.shock_turn and o.shock and o.analgesia and o.blood and o.pain then
        local threshold=o.shock_turn*4*(1+4*o.analgesia)
        if (o.blood<2900 or o.pain>65) and o.shock>=threshold-4 and o.shock<=threshold and threshold<68 then
            o.shock=math.min(70,o.shock+6)
            if hg.organism.paincheck(o) then x.a.path='blackout / shock threshold reached'; return true end
        end
    end
    if type(o.disorientation)=='number' then o.disorientation=math.max(o.disorientation,0.45) end
    x.a.path='blackout / balance collapse fallback'
    return fall(x)
end,45)

W.Register{id='steering_slip',category='vehicle',vehicle=true,tier=2,min=45,cooldown=24,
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
