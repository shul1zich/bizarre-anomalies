if BZ.Revenant and BZ.Revenant.UnwatchUnion then BZ.Revenant.UnwatchUnion() end
if BZ.Revenant and BZ.Revenant.ClearVisions then BZ.Revenant.ClearVisions() end
if BZ.Revenant and BZ.Revenant.Reset then BZ.Revenant.Reset() end
local R={owners={}}
BZ.Revenant=R
-- One-shot presentation hints in the private state packet.
R.cue={dry=1,seated=2,shatter=3,miss=5,death=6}
R.C={
    class='weapon_bz_schultz_ii',base='weapon_revolverequiem',ammo='12.7x55 mm',
    order={'quick','pipe','ricochet','scapegoat','abyss','souls','final','disarm'},
    names={quick='QUICK DRAW II',pipe='TRIPLE PIPE BOMB',ricochet='RICOCHET II',
        scapegoat='SCAPEGOAT',abyss='EYES OF THE ABYSS',souls='FIVE SOULS',final='FINAL REQUIEM',disarm='NOT SO FAST II'},
    cooldown={quick=0,pipe=40,ricochet=10,scapegoat=25,souls=45,final=90,disarm=BZ.Schultz.Forms[1].cooldown.disarm},
    abyss={lock=1.2,range=1800,speed=650,hunt=6,hp=15,pull=4,limit=280,cooldown=35,
        grace=.15,radius=8,stop=86,accel=650,contact=19},
    manual=20,film=6.5,
    reflection={lifetime=10,contacts=192,keep=.99},
    cloneTime=10,cloneHP=100,offset=190,shotInterval=.25,silence=30,
    cues={approach='ambient/levels/citadel/field_loop1.wav',
        whisper='ambient/voices/citizen_beaten3.wav',step='player/footsteps/concrete3.wav',reload='weapons/pistol/pistol_reload1.wav'},
    chambers=5,assist=.6,scan=.065,scanBudget=24,drawBudget=24,range=BZ.Schultz.C.range,
    spreadAngle=40,contacts=6,candidates=18,
    excluded={},respawn=2,rings={220,320,450,150,96,55,26,0},blastClass='ent_hg_grenade_m67',
    -- Only read by the personal WFA subclass. Z-City multiplies the registered
    -- ammo value by this field inside homigrad_base:FireBullet.
    penetrationMultiplier=6,
    poisons={weapon_traitor_poison1=true,weapon_traitor_poison2=true,weapon_traitor_poison3=true,
        weapon_traitor_poison4=true,weapon_traitor_poison_consumable=true},
    appearance={AModel='Male 07',AColor=Color(7,7,8),AAttachments={'bz_revenant_stetson'},
        ABodygroups={},AClothes={main='formal',pants='normal',boots='normal',hands='normal'},
        AFacemap='Default',face=''}
}

R.C.cooldown.abyss=R.C.abyss.cooldown
function R.GroundSpeed(mul,p)
    if SERVER then
        local s=R.owners[p]
        if not s or s.death or BZ.Suppressed(p) then return end
    elseif p~=LocalPlayer() or R.silenced then return end
    if p:Alive() and p:OnGround() and p:GetMoveType()==MOVETYPE_WALK and BZ.Body(p)==p and not p:InVehicle() then
        mul[1]=mul[1]*1.5
    end
end
-- Tint a private descriptor without recolouring ordinary stetsons.
local function hat()
    if not hg or not hg.Accessories or not hg.Accessories.stetson then return end
    local data=table.Copy(hg.Accessories.stetson)
    data.bSetColor=true
    data.disallowinappearance=true
    hg.Accessories.bz_revenant_stetson=data
end
hat()
hook.Add('InitPostEntity','BZ.Revenant.Hat',function()
    hat()
    hook.Remove('InitPostEntity','BZ.Revenant.Hat')
end)
include('bizarre/revenant/sh_oosd_audio.lua')
