if BZ.Schultz and BZ.Schultz.Reset then BZ.Schultz.Reset() end
local S={}
BZ.Schultz=S
S.C={
    class='weapon_bz_schultz',base='weapon_revolver357',ammo='.357 Magnum',
    hands='weapon_hands_sh',scan=.065,budget=24,range=56756,drawRange=1050,
    closeRange=172,approachSpeed=24,idle=5,disarmCone=9,
    bombRadius=850,bombCandidates=10,bombContacts=14,
    lifetime=5,contacts=96,perTick=4,globalHits=96,
    metal='physics/metal/metal_grenade_impact_hard1.wav',
    click='weapons/357/357_spin1.wav'
}
S.Forms={
    [1]={name='FORM I',title='THE GUNSLINGER',passive='QUICK DRAW',
        order={'pipe','ricochet','disarm'},
        names={pipe='PIPE BOMB',ricochet='RICOCHET',disarm='NOT SO FAST'},
        cooldown={pipe=40,ricochet=40,disarm=20}}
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
    if name==S.C.class or w.ishgweapon or guns[hold] or w.FireBullet and w.Primary and w.Primary.Ammo~='none' then return 'gun' end
end
function S.Count(drum)
    local n=0
    for i=1,6 do if drum[i]==1 then n=n+1 end end
    return n
end
