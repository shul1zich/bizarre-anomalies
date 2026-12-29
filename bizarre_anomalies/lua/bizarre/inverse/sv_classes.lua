-- Editable overrides for known families. Ammo overrides are evaluated
-- before weapon defaults so alternate loads have their own classification.
local I=BZ.Inverse
local C=I.config
C.weapons={}
local function group(n,names)
    for name in names:gmatch('%S+') do C.weapons['weapon_'..name]=n end
end
group(1,'hands_sh hg_coolhands fists')
group(2,[[brick chair_leg table_leg hg_bottle hg_bottlebroken hg_mug hg_glassshard
    hg_glassshard_taped gymnasticstick hg_tonfa hg_stunstick pocketknife hg_vilka
    hg_can hg_shuriken]])
group(3,[[bat ballistic_shield hammer hatchet hg_axe hg_crowbar hg_crowbar_gordon
    hg_extinguisher hg_machete hg_shovel hg_sledgehammer hg_spear hg_spear_knife
    hg_spear_pro leadpipe pan ram sogknife buck200knife tomahawk tomahawkasspocket ssdagger]])
group(4,[[ab10 cz75 cz75sp01 glock17 glock26 glock19gena5 grach hk_usp hkp7 m9beretta
    makarov makarovpistolpb m70zastavapist mauserred9 minebeap220 p220 p250 p320alligator
    p38 p99 pl15 ppk px4beretta swmp9 vp9hk tokarev nailgun hg_bow taser tranquilizer tranqrifle]])
group(5,[[apsss ar5767 ar6951 armaguera bechowiec bizon blyskawichka browninghp bz_schultz
    colt9mm cz75a deagle delisle devochkaump fivsevn fn45 glock18c glock22 goshan18
    grizzlymkv hg_crossbow helsing hla_gruntsmg kp31 m12beret m1911 m3greasegun m45
    m712 m9berettacommando mac11 mat49 microuzi minebea miniuzi mk23 mp18smg mp2ger mp34smg
    mp40 mp41r mp5 mp510mm mp5sd mp7 mpi81 mpl mx4berettastorm p320fluxchassis p90
    pernachots pm63rak pm9 ppd ppk42 pps ppsh ppshboss sam180 scorpievo3 scp9lollolo
    skorpion stenmk2 stenmk5 sterling tec9 thebignine thompson thompsonm1928 tmp tti2011
    tticglock type79smg uzi uzicarbine vector vityaz winchester yellowboy]])
group(6,[[bz_schultz_ii revolverequiem revolversh12 revolve50bmg magnumbfr
    flamezsisi gaussssrifffle combinesniper osipr hla_ordrifle hla_ordrifle_type2 hla_suppmg]])
group(8,[[breachcharge claymore traitor_ied hg_slam hg_grenade_tpik hg_molotov_tpik
    hg_smokenade_tpik hg_rudg1_tpik hg_stilya_tpik hg_rpg40 frag slam rpg]])
-- A medicine, utility or control SWEP isn't a weak pistol just because
-- weapon_base supplies Primary.Ammo. Keep unrelated damage unclassified.
group(0,[[base melee tpik_base tpik1_base hg_snowball hg_bugbait bz_inverse bz_rage bz_mirror
    bz_puppet bz_erasure bz_wou needle adrenaline handcuffs walkie_talkie medkit_sh
    bandage_sh bigbandage_sh bloodbag tourniquet painkillers painkillers_tpik]])
C.projectiles={arrow_projectile=4,crossbow_projectile=5}
C.ammo={
    ['metal debris']=8,['rpg_round']=8,['buckshot']=7,['pulse buckshot']=7,
    ['armature']=5,['arrow']=4,['nails']=4,['taser cartridge']=4,
    ['tranquilizer darts']=4,['heated oil']=6,['gauss']=6,['pulse']=6,
    ['ar2']=6,['357']=5,['smg1']=5,['pistol']=4
}
local function ammoName(a)
    if type(a)=='number' then a=a>=0 and game.GetAmmoName(a) or nil end
    return type(a)=='string' and a:lower() or ''
end
I.AmmoName=ammoName
local ammoMemo={}
local function family(a)
    if C.ammo[a] then return C.ammo[a] end
    if ammoMemo[a] then return ammoMemo[a] end
    local k=a:gsub('%s','')
    local n
    if k:find('grenade',1,true) or k:find('rpg',1,true) or k:find('rocket',1,true)
        or k:find('shrapnel',1,true) or k:find('84x245',1,true) then n=8
    elseif k:find('gauge',1,true) or k:find('buckshot',1,true) or k:find('12/70',1,true)
        or k:find('20/70',1,true) or k:find('23x75',1,true) or k:find('12ga',1,true) then n=7
    elseif k:find('14.5x',1,true) or k:find('12.7x',1,true) or k:find('.50bmg',1,true)
        or k:find('5.56x',1,true) or k:find('5.45x',1,true) or k:find('7.62x3',1,true)
        or k:find('7.62x5',1,true) or k:find('7.92x',1,true) or k:find('9x39',1,true)
        or k:find('5.66x',1,true) or k:find('9.3x',1,true) or k:find('20mm',1,true)
        or k:match('^%.3[036]') or k:match('^%.277') or k:match('^%.223') then n=6
    elseif k:find('magnum',1,true) or k:find('.50action',1,true) or k:find('.38special',1,true)
        or k:find('.45acp',1,true) or k:find('5.7x',1,true) or k:find('4.6x',1,true)
        or k:find('10mmauto',1,true) or k:find('.40sw',1,true) then n=5
    elseif k:match('^%.22') or k:find('traumatic',1,true) or k:find('rubber',1,true)
        or k:find('blank',1,true) or k:find('flashdefense',1,true) then n=4 end
    if n then ammoMemo[a]=n end
    return n
end
local function explosiveName(c)
    if c:find('nonexplosive',1,true) then return false end
    return c:find('grenade',1,true) or c:find('rocket',1,true) or c:find('pipebomb',1,true)
        or c:find('explosive',1,true) or c:find('claymore',1,true) or c:find('rpg_',1,true)
        or c:find('breachcharge',1,true) or c:find('c4_',1,true) or c:find('_ied',1,true)
        or c=='bomb' or c=='env_explosion' or c=='at44_projectile' or c=='gustaf_projectile'
        or c=='rshg22_projectile' or c=='panzerfaust_projectile'
end
local explosives={}
local function explosive(c)
    if explosives[c]==nil then explosives[c]=not not explosiveName(c) end
    return explosives[c]
end
I.Explosive=explosive
local function classify(w,c,a,native)
    local override=C.weapons[c]
    if override==0 then return 0 end
    local kind=family(a)
    if kind and a~='pulse' and (kind>=6 or a~=native and override and override>=4 and override<=6) then
        return kind
    end
    if override then return override end
    if explosive(c) or w.Base=='weapon_hg_grenade_tpik' or w.Base=='weapon_hg_stilya_tpik'
        or type(w.ENT)=='string' and explosive(w.ENT) then return 8 end
    if w.Heal or w.Base=='weapon_bandage_sh' or w.Base=='weapon_hg_medicine_base' then return 0 end
    if w.Base=='weapon_hands_sh' or w.HoldType=='fist' then return 1 end
    if w.ismelee2 or w.ismelee or w.IsMelee or w.Base=='weapon_melee'
        or w.HoldType=='melee' or w.HoldType=='melee2' or w.HoldType=='knife' then
        local power=math.max(tonumber(w.DamagePrimary) or 0,tonumber(w.DamageSecondary) or 0)
        return (power>=22 or (tonumber(w.PenetrationPrimary) or 0)>=6 or
            w.HoldType=='melee2' or w.TwoHanded and power>=16) and 3 or 2
    end
    local p=w.Primary or {}
    local pellets=tonumber(w.NumBullet or p.NumShots) or 1
    local dmg=tonumber(p.Damage) or 0
    if w.HoldType=='shotgun' or pellets>=4 or c:find('shotgun',1,true) then return 7 end
    -- 'Pistol' is the stock base's placeholder, even on some custom SMGs.
    if kind and a~='pistol' then return kind end
    if (a=='' or a=='none') and dmg<=0 then return 0 end
    local pen=tonumber(w.Penetration) or 0
    local interval=tonumber(p.Wait or p.Delay) or 1
    if pen>=14 or dmg>=50 or w.HoldType=='ar2' and pen>=9 then return 6 end
    if pen>=9 or dmg>=30 or (interval<=.115 and p.Automatic~=false)
        or w.HoldType=='smg' or w.HoldType=='revolver' then return 5 end
    return 4
end
-- Cache per instance and actual load. Never retain a removed SWEP through
-- the value. Launch-specific rounds (e.g. B32) must not poison the next shot.
local cache=setmetatable({},{__mode='k'})
function I.Weapon(w,round)
    local a=ammoName(round)
    if not IsValid(w) then return family(a) or 0,'-',a end
    local c=w:GetClass()
    local native=ammoName(w.Primary and w.Primary.Ammo)
    if a=='' then a=native end
    local old=cache[w]
    if old and old.ammo==a and old.native==native and old.class==c then return old.n,c,a end
    local n=classify(w,c,a,native)
    cache[w]={ammo=a,class=c,native=native,n=n}
    return n,c,a
end
