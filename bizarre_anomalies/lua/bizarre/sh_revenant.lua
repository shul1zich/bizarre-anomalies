if BZ.Revenant and BZ.Revenant.Reset then BZ.Revenant.Reset() end
local R={owners={}}
BZ.Revenant=R
R.C={
    class='weapon_bz_schultz_ii',base='weapon_revolverequiem',ammo='12.7x55 mm',
    order={'quick','pipe','ricochet'},
    names={quick='QUICK DRAW II',pipe='TRIPLE PIPE BOMB',ricochet='RICOCHET II'},
    cooldown={quick=0,pipe=40,ricochet=10},
    chambers=5,assist=.6,scan=.065,scanBudget=24,drawBudget=24,range=BZ.Schultz.C.range,
    spreadAngle=40,contacts=6,candidates=18,
    excluded={},respawn=3,radius=300,blast=225,rings={370,460,565,700},
    -- Only read by the personal WFA subclass. Z-City multiplies the registered
    -- ammo value by this field inside homigrad_base:FireBullet.
    penetrationMultiplier=6,
    poisons={weapon_traitor_poison1=true,weapon_traitor_poison2=true,weapon_traitor_poison3=true,
        weapon_traitor_poison4=true,weapon_traitor_poison_consumable=true},
    appearance={AModel='Male 07',AColor=Color(7,7,8),AAttachments={'bz_revenant_stetson'},
        ABodygroups={},AClothes={main='formal',pants='normal',boots='normal',hands='normal'},
        AFacemap='Default',face=''}
}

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
