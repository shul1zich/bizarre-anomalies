include('shared.lua')
local logo=Material('bizarre_anomalies/inverse/wordmark.png','smooth mips')
SWEP.WepSelectIcon=logo
SWEP.WepSelectIcon2=logo
SWEP.WepSelectIcon2box=false
function SWEP:DrawWeaponSelection(x,y,w,h,alpha)
    local size=math.min(w*.83,h*4)
    surface.SetMaterial(logo)
    surface.SetDrawColor(47,255,212,alpha)
    surface.DrawTexturedRect(x+(w-size)/2,y+(h-size*.2)/2,size,size*.2)
end
