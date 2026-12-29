-- 18 · INVERSE. All intervals are server game time, in seconds.
local C={
    class='weapon_bz_inverse',up=3,down=1.5,decay=9,warning=2,
    multipliers={[0]=0,1.25,1.6,2.1,2.8,4,6,10},
    impactInterval=.065,burstVelocity=745,burstLift=265,
    limbs={'larm','rarm','lleg','rleg'},
    names={'inverse.fists','inverse.lightMelee','inverse.heavyMelee','inverse.lightGun',
        'inverse.mediumGun','inverse.heavyGun','inverse.shotguns','inverse.explosives'},
    short={'inverse.hands','inverse.blunt','inverse.axe','inverse.pistol',
        'inverse.smg','inverse.rifle','inverse.pump','inverse.frag'}
}
BZ.Inverse={config=C}
local I=BZ.Inverse
function I.Multiplier(selected,incoming)
    return C.multipliers[math.abs(selected-incoming)]
end
function I.Duration(direction) return direction>0 and C.up or C.down end
if CLIENT then return end

-- Only a completed step buys a new decay interval. The button at the
-- upper stop must be released before it can start another charge.
function I.Set(s,segment,now)
    s.segment=segment
    s.expire=segment>1 and (now+C.decay) or nil
    s.dir=0; s.since=nil; s.limit=nil
end
local function drive(s,dir,now)
    if s.limit~=dir then s.limit=nil end
    if dir==1 and s.segment==8 or dir==-1 and s.segment==1 then s.limit=dir end
    if s.limit then dir=0 end
    if dir~=s.dir then
        s.dir=dir
        s.since=dir~=0 and now or nil
        return true
    end
end
function I.Advance(s,now,dir)
    local changed,rises=false,0
    -- Merge both clocks in timestamp order. A step due exactly on the
    -- deadline wins. Do not bank partial charge across an automatic drop.
    local held=s.limit or s.dir
    while true do
        local step=s.since and s.since+I.Duration(s.dir)
        if step and step<=now and (not s.expire or step<=s.expire) then
            if s.dir>0 then rises=rises+1 end
            s.segment=s.segment+s.dir
            s.expire=s.segment>1 and step+C.decay or nil
            s.since=step
            drive(s,held,step)
        elseif s.expire and s.expire<=now then
            local at=s.expire
            s.segment=s.segment-1
            s.expire=s.segment>1 and at+C.decay or nil
            if s.since then s.since=at end
            drive(s,held,at)
        else break end
        changed=true
    end
    if dir~=nil and drive(s,dir,now) then changed=true end
    return changed,rises
end
