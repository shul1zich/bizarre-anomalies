if BZ.Schultz and BZ.Schultz.Reset then BZ.Schultz.Reset() end
local S={}; BZ.Schultz=S
S.C={
    class='weapon_bz_schultz',hands='weapon_hands_sh',scan=.085,budget=28,range=16000,
    drawRange=1050,attackMemory=7,rebirthMin=420,rebirthMax=787,finalTime=6,
    cooldown={quick=30,swap=25,instinct=12,pipe=40,disarm=20,curtain=40},
    unlock={quick=1,swap=2,instinct=3,pipe=3,disarm=4,curtain=5},
    names={quick='QUICK DRAW',swap='WRONG SIDE',instinct="GUNSLINGER’S INSTINCT",
        pipe='PIPE BOMB',disarm='NOT SO FAST',curtain='BULLET CURTAIN'},
    order={'quick','swap','instinct','pipe','disarm','curtain'},
    sounds={
        grant='weapons/357/357_spin1.wav',rebirth='ambient/levels/citadel/weapon_disintegrate2.wav',
        unlock='weapons/357/357_reload4.wav',mark='buttons/lever7.wav',spurs='physics/metal/chain_impact_soft1.wav',
        quick='weapons/357/357_reload1.wav',swap='weapons/357/357_spin1.wav',instinct='buttons/lightswitch2.wav',
        bounce='physics/metal/metal_grenade_impact_hard1.wav',disarm='physics/metal/metal_solid_impact_bullet2.wav',
        stop='weapons/physcannon/physcannon_claws_close.wav',volley='weapons/357/357_reload3.wav',
        trigger='weapons/357/357_reload1.wav',last='weapons/357/357_spin1.wav',death='ambient/levels/canals/windchime2.wav'
    }
}
function S.Live(p) return IsValid(p) and p:IsPlayer() and p:Alive() and p.organism and p.organism.owner==p end
local function utility(w)
    local name=w:GetClass()
    return name==S.C.hands or name=='weapon_hg_coolhands' or w.Heal or w.ScrappersSlot=='Medicine'
        or w.ScrappersSlot=='Food' or w.Food or w.Eat
end
function S.Gun(w)
    return IsValid(w) and not utility(w) and not w.ismelee2 and (w.ishgweapon or w.FireBullet and w.Primary and w.Primary.Ammo~='none'
        or w.GetHoldType and S.gunTypes[w:GetHoldType()])
end
S.gunTypes={pistol=true,ar2=true,shotgun=true,smg=true,crossbow=true,rpg=true,revolver=true,duel=true}
local melee={melee=true,melee2=true,knife=true,grenade=true,slam=true,physgun=true}
function S.Combat(w)
    if not IsValid(w) then return false end
    local name=w:GetClass()
    if utility(w) then return false end
    return name==S.C.class or S.Gun(w) or w.ismelee2 or w.IsMelee or w.ENT and w.Throw
        or w.GetHoldType and melee[w:GetHoldType()] or name=='weapon_crowbar' or name=='weapon_frag'
        or name:find('grenade',1,true) or name:find('pipebomb',1,true) or name:find('_c4',1,true)
end
function S.Ready(s,id,t)
    return s.stage>=S.C.unlock[id] and (s.cd[id] or 0)<=t and not s.pending and not s.final
end
