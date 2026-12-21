include('shared.lua')
local portrait=Material('bizarre_anomalies/mirror/portrait.png','smooth')
SWEP.WepSelectIcon=portrait
SWEP.WepSelectIcon2=portrait
SWEP.WepSelectIcon2box=false
function SWEP:DrawWeaponSelection(x,y,w,h,alpha)
    local width=math.max(1,math.min(w-12,ScrH()*0.28*182/277))
    local height=width*277/182
    local imageX=x+(w-width)*0.5
    -- Preserve the supplied portrait's proportions in both stock and Z-CITY selectors.
    surface.SetDrawColor(31,19,51,alpha); surface.DrawRect(x,y,w,height+12)
    surface.SetMaterial(portrait); surface.SetDrawColor(255,255,255,alpha)
    surface.DrawTexturedRect(imageX,y+6,width,height)
    surface.SetDrawColor(235,194,96,alpha); surface.DrawOutlinedRect(x,y,w,height+12,2)
end
local purple=Color(113,64,178,255)
local gold=Color(244,205,111,255)
local white=Color(250,243,255,255)
local muted=Color(208,190,228,255)
local dark=Color(20,12,35,238)
local violetDark=Color(48,24,76,250)
local scale=1; local lastHeight
local function fonts()
    local h=ScrH(); if h==lastHeight then return end; lastHeight=h
    scale=math.Clamp(ScrH()/1080,0.62,1.35)
    surface.CreateFont('BZ.Mirror.Title',{font='Trebuchet MS',size=math.floor(28*scale),weight=1000,italic=true,extended=true,antialias=true})
    surface.CreateFont('BZ.Mirror.Text',{font='Roboto',size=math.floor(18*scale),weight=700,extended=true,antialias=true})
    surface.CreateFont('BZ.Mirror.Small',{font='Roboto',size=math.floor(15*scale),weight=600,extended=true,antialias=true})
end
local function poly(x,y,w,h,c,cut)
    surface.SetDrawColor(c); draw.NoTexture()
    surface.DrawPoly({{x=x+cut,y=y},{x=x+w,y=y},{x=x+w-cut,y=y+h},{x=x,y=y+h}})
end
local function keycap(x,y,key,label)
    local h=26*scale; local w=(key=='R' and 32 or 58)*scale
    poly(x,y,w,h,gold,5*scale)
    draw.SimpleText(key,'BZ.Mirror.Text',x+w/2,y+h/2,dark,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    BZ.DrawLabel(151*scale,label,'BZ.Mirror.Small',x+w+9*scale,y+h/2,white,TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
end
local function fit(text,font,maxW)
    text=utf8.force(text)
    surface.SetFont(font)
    if surface.GetTextSize(text)<=maxW then return text end
    local out=''
    for _,code in utf8.codes(text) do
        local nextText=out..utf8.char(code)
        if surface.GetTextSize(nextText..'…')>maxW then return out..'…' end
        out=nextText
    end
    return out
end
function SWEP:DrawHUD()
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() or self:GetOwner()~=p or p:GetActiveWeapon()~=self or not BZ or not BZ.Mirror then return end
    fonts(); local s=scale; local w=math.min(520*s,ScrW()-30); local h=142*s
    local x=(ScrW()-w)/2; local y=ScrH()-h-54*s
    local target=self:GetNWEntity('BZ.Mirror.Target')
    local aimed=not IsValid(target) and BZ.Mirror.AimTarget(p) or nil
    local busy=IsValid(aimed) and IsValid(aimed:GetNWEntity('BZ.Mirror.Partner'))
    local ownBusy=not IsValid(target) and IsValid(p:GetNWEntity('BZ.Mirror.Partner'))
    local left=math.max(0,p:GetNWFloat('BZ.Mirror.ReadyAt',0)-CurTime())
    local active=IsValid(target)
    local recall=self:GetNWFloat('BZ.Mirror.RecallStart',0)
    local recalling=active and recall>0
    local elapsed=recalling and math.Clamp(CurTime()-recall,0,BZ.MirrorConfig.Recall) or 0
    poly(x-4*s,y-4*s,w+8*s,h+8*s,purple,19*s)
    poly(x,y,w,h,dark,17*s)
    poly(x+13*s,y+8*s,w-26*s,38*s,violetDark,11*s)
    local text=recalling and BZ.L('mirror.recall') or active and BZ.L('mirror.active') or left>0 and BZ.L('mirror.cd') or (busy or ownBusy) and BZ.L('mirror.busy') or BZ.L('mirror.ready')
    draw.SimpleText('MIRROR DAMAGE','BZ.Mirror.Title',x+26*s,y+12*s,gold)
    BZ.DrawLabel(w*.35,text,'BZ.Mirror.Small',x+w-26*s,y+27*s,active and gold or muted,TEXT_ALIGN_RIGHT,TEXT_ALIGN_CENTER)
    local line=active and (BZ.L('mirror.name')..target:Nick()) or ownBusy and BZ.L('mirror.bound') or left>0 and string.format(BZ.L('mirror.next'),left) or busy and BZ.L('mirror.occupied') or IsValid(aimed) and (BZ.L('mirror.target')..aimed:Nick()) or BZ.L('mirror.aim')
    draw.SimpleText(fit(line,'BZ.Mirror.Text',w-52*s),'BZ.Mirror.Text',x+26*s,y+54*s,white)
    BZ.DrawLabel(w-52*s,recalling and string.format(BZ.L('mirror.recalling'),elapsed,BZ.MirrorConfig.Recall) or active and BZ.L('mirror.transfer') or BZ.L('mirror.motto'),'BZ.Mirror.Small',x+26*s,y+79*s,muted)
    keycap(x+26*s,y+104*s,BZ.L('mirror.lmb'),BZ.L('mirror.set')); keycap(x+w*0.55,y+104*s,'R',BZ.L('mirror.hold'))
    if recalling then
        surface.SetDrawColor(113,64,178,200); surface.DrawRect(x+20*s,y+h-5*s,w-40*s,5*s)
        surface.SetDrawColor(gold); surface.DrawRect(x+20*s,y+h-5*s,(w-40*s)*elapsed/BZ.MirrorConfig.Recall,5*s)
    elseif left>0 and not active then
        surface.SetDrawColor(113,64,178,200); surface.DrawRect(x+20*s,y+h-5*s,w-40*s,3*s)
        surface.SetDrawColor(gold); surface.DrawRect(x+20*s,y+h-5*s,(w-40*s)*math.Clamp(1-left/BZ.MirrorConfig.Cooldown,0,1),3*s)
    end
    -- A small custom diamond indicates that the ray actually hit a selectable player.
    if IsValid(aimed) and not busy and not ownBusy and left<=0 then
        local cx,cy=ScrW()/2,ScrH()/2
        surface.SetDrawColor(gold); surface.DrawLine(cx,cy-8*s,cx+8*s,cy); surface.DrawLine(cx+8*s,cy,cx,cy+8*s)
        surface.DrawLine(cx,cy+8*s,cx-8*s,cy); surface.DrawLine(cx-8*s,cy,cx,cy-8*s)
    end
end
