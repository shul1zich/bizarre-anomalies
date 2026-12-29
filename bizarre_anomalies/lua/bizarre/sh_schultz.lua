if BZ.Schultz and BZ.Schultz.Reset then BZ.Schultz.Reset() end
local S={}
BZ.Schultz=S
S.C={
    class='weapon_bz_schultz',base='weapon_revolver357',ammo='.357 Magnum',
    hands='weapon_hands_sh',scan=.065,budget=24,range=56756,drawRange=1050,
    closeRange=172,approachSpeed=24,
    eyeInterval=.05,eyeBudget=10,eyeRange=6000,eyeLength=8000,eyeBatch=6,eyeSync=.1,
    doubleTap=.3,bloodTime=.5,assistTime=.65,
    triggerSound='schultz/quickdraw_trigger.wav',
    sixAmmo='14.5x114mm B32',sixNear='weapons/easternfront/ptrd41/ptrd41_fp.wav',sixFar='mosin/mosin_dist.wav',
    -- Optional paths relative to sound/. Empty slots keep the native audio.
    cues={blood='',sixCharge=''},
    bombRadius=850,bombCandidates=10,bombContacts=14,
    lifetime=5,contacts=96,perTick=4,globalHits=96,
    metal='physics/metal/metal_grenade_impact_hard1.wav',
    grantSound='sound/schultz/ejah_music-western-sting-electric-guitar-474221.mp3',
    cycleSound='sound/schultz/394500__mobeyee__metal-click.wav',
    click='weapons/357/357_spin1.wav'
}
S.Forms={
    [1]={name='FORM I',title='THE GUNSLINGER',passive='HAWK EYE',
        order={'quick','pipe','ricochet','disarm','six'},
        names={quick='QUICK DRAW',pipe='PIPE BOMB',ricochet='RICOCHET',disarm='NOT SO FAST',six='SIX IN ONE'},
        cooldown={quick=0,pipe=40,ricochet=40,disarm=20,six=30}}
}
function S.Live(p)
    return IsValid(p) and p:IsPlayer() and type(p.BZPocket)~='number' and p:Alive() and p.organism and p.organism.owner==p
end
local guns={pistol=true,ar2=true,shotgun=true,smg=true,crossbow=true,rpg=true,revolver=true,duel=true}
local melee={melee=true,melee2=true,knife=true}
function S.Kind(w)
    if not IsValid(w) then return end
    local name=w:GetClass()
    if name==S.C.hands or name=='weapon_hg_coolhands' or w.Heal or w.ScrappersSlot=='Medicine'
        or w.Category=='ZCity Medicine' or w.Base=='weapon_bandage_sh' or w.Base=='weapon_hg_medicine_base'
        or w.ScrappersSlot=='Food' or w.Food or w.Eat then return end
    local hold=w.GetHoldType and w:GetHoldType()
    if w.ENT and w.Throw or hold=='grenade' or w.Category=='Weapons - Explosive'
        or name=='weapon_slam' or name=='weapon_frag'
        or name:find('grenade',1,true) or name:find('bomb',1,true) or name:find('_c4',1,true) then return 'explosive' end
    if w.ismelee2 or w.ismelee or w.IsMelee or w.Base=='weapon_melee' or melee[hold] or name=='weapon_crowbar' then return 'melee' end
    if name==S.C.class or w.ishgweapon or w.ishgwep or guns[hold] or w.FireBullet and w.Primary and w.Primary.Ammo~='none' then return 'gun' end
end
function S.Hidden(p)
    return p:GetNoDraw() or p:GetMaterial()=='NULL' or p.Abnormalties_Invisible==true
        or (p.GetNetVar and p:GetNetVar('disappearance',false)) or BZ.Erasure.IsActive(p)
end
-- Same muzzle, collision mask and first obstruction on both realms.
function S.HawkRay(q,w)
    local body=BZ.Body(q)
    local filter={q,w,body}
    -- The NoTrace branch returns TWO values. It includes the client world
    -- model transform, fake-model correction and the native muzzle offsets.
    -- Z-City writes cache_trace[2..3] even for NoTrace. Leave its shot cache intact.
    local cache=w.cache_trace
    w.cache_trace=nil
    local ok,src,ang=pcall(w.GetTrace,w,true,nil,nil,true)
    if IsValid(w) then w.cache_trace=cache end
    if not ok or not IsValid(w) or not isvector(src) or not isangle(ang) or src:DistToSqr(body:WorldSpaceCenter())>160^2 then return nil end
    local gun=w.GetWeaponEntity and w:GetWeaponEntity()
    if IsValid(gun) then filter[#filter+1]=gun end
    local tr=util.TraceLine({start=src,endpos=src+ang:Forward()*S.C.eyeLength,filter=filter,mask=MASK_SHOT})
    if tr.StartSolid or tr.AllSolid or tr.HitPos:DistToSqr(src)<1 then return false end
    return src,tr
end
function S.Count(drum)
    local n=0
    for i=1,6 do if drum[i]==1 then n=n+1 end end
    return n
end

if CLIENT then
    -- The HUD packet carries exactly the same chamber order the server
    -- fired. Do not let a predicted spin mutate the HUD table, or wait
    -- for a possibly stale NWString after HG restores a weapon.
    function S.ReceiveDrum(class,d)
        local p=LocalPlayer()
        if not IsValid(p) then return end
        local w=p:GetWeapon(class)
        if not IsValid(w) or w:GetOwner()~=p or not w.SetDrum then return end
        local copy={}
        for i=1,#d do copy[i]=d[i] end
        w:SetDrum(copy)
        local n=S.Count(copy)
        w:SetClip1(n)
        w.drawBullet=n>0
    end
end

-- Both native revolvers return false on every rejected/dry trigger and nil
-- after PrimaryShoot. Only acknowledge a spent cylinder after that call,
-- never from ShiftDrum (also used by unload, dry fire and scripted shots).
local function shotCommand(p)
    local cmd=p.GetCurrentCommand and p:GetCurrentCommand()
    return cmd and cmd:CommandNumber() or 0
end
function S.DrumFeedback(w,fired,override)
    if fired==false or not IsValid(w) or not w.Drum then return fired end
    local p=w:GetOwner()
    if not IsValid(p) then return fired end
    local empty=S.Count(w.Drum)==0
    if CLIENT then
        if not override and p==LocalPlayer() then
            w.BZPredictedShot={cmd=shotCommand(p),time=CurTime(),empty=empty}
        end
    elseif empty and w:Clip1()==0 then
        -- Replace HG's unreliable 'hgwep shoot' for this round alone. Its
        -- receiver would run Shoot again against an already empty drum.
        w.BZLastSerial=((w.BZLastSerial or 0)+1)%65536
        net.Start('bz_schultz_last')
        net.WriteEntity(w)
        net.WriteUInt(w.BZLastSerial,16)
        net.WriteUInt(shotCommand(p),32)
        net.Broadcast()
        return false
    end
    return fired
end

-- Bit zero follows Drum[1], the next chamber to be fired. The Z-City
-- revolver treats a full manual spin (6 % 6) as one step too.
function S.Charged(mask,i)
    return math.floor(mask/2^(i-1))%2==1
end
function S.Align(mask,d,step,size)
    size=size or 6
    local result,n=0,0
    for i=1,size do
        if d[i]==1 and S.Charged(mask,(i-1+step)%size+1) then
            result=result+2^(i-1)
            n=n+1
        end
    end
    return result,n
end
function S.FinishDraw(w)
    w:Deploy_End()
    -- Step_HolsterDeploy reads the networked deadline back every frame.
    if w:GetDeploy()~=0 then w:SetDeploy(0) end
    w.deploy=nil
end
