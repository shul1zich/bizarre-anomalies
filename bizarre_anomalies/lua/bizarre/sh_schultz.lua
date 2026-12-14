if BZ.Schultz and BZ.Schultz.Reset then BZ.Schultz.Reset() end
local S={}
BZ.Schultz=S
S.C={
    class='weapon_bz_schultz',base='weapon_revolver357',ammo='.357 Magnum',
    hands='weapon_hands_sh',scan=.065,budget=24,range=56756,drawRange=1050,
    closeRange=172,approachSpeed=24,
    eyeInterval=.05,eyeBudget=10,eyeRange=6000,eyeLength=8000,
    bombRadius=850,bombCandidates=10,bombContacts=14,
    lifetime=5,contacts=96,perTick=4,globalHits=96,
    metal='physics/metal/metal_grenade_impact_hard1.wav',
    grantSound='sound/schultz/ejah_music-western-sting-electric-guitar-474221.mp3',
    cycleSound='sound/schultz/394500__mobeyee__metal-click.wav',
    click='weapons/357/357_spin1.wav'
}
S.Forms={
    [1]={name='FORM I',title='THE GUNSLINGER',passive='HAWK EYE',
        order={'quick','pipe','ricochet','disarm'},
        names={quick='QUICK DRAW',pipe='PIPE BOMB',ricochet='RICOCHET',disarm='NOT SO FAST'},
        cooldown={quick=0,pipe=40,ricochet=40,disarm=20}}
}
function S.Live(p)
    return IsValid(p) and p:IsPlayer() and p:Alive() and p.organism and p.organism.owner==p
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
function S.Count(drum)
    local n=0
    for i=1,6 do if drum[i]==1 then n=n+1 end end
    return n
end

-- Bit zero follows Drum[1], the next chamber to be fired. The Z-City
-- revolver treats a full manual spin (6 % 6) as one step too.
function S.Charged(mask,i)
    return math.floor(mask/2^(i-1))%2==1
end
function S.Align(mask,d,step)
    local result,n=0,0
    for i=1,6 do
        if d[i]==1 and S.Charged(mask,(i-1+step)%6+1) then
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
