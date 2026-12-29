local I=BZ.Inverse
local C=I.config
local id='BZ.Inverse'
local colors={
    [0]=Color(47,255,212),Color(255,245,163),Color(255,200,69),Color(255,147,54),
    Color(255,96,50),Color(255,57,61),Color(253,38,104),Color(255,26,126)
}
local dark=Color(15,11,29,226)
local header=Color(60,40,78,90)
local green,red=Color(78,247,150),Color(255,68,91)
local tint=Color(255,255,255)
local ink=Color(251,246,255)
local dim=Color(185,173,206)
local aqua,crash=colors[0],colors[7]
local atlas=Material('bizarre_anomalies/inverse/arsenal.png','smooth mips')
local brand=Material('bizarre_anomalies/inverse/wordmark.png','smooth mips')
local sin,max,min,floor=math.sin,math.max,math.min,math.floor
local function sat(x) return math.Clamp(x,0,1) end
local function ease(x) x=sat(x); return x*x*(3-2*x) end
local mult,nums={},{}
local function formatNumbers()
    for i=1,8 do nums[i]=('%02d'):format(i) end
    for i=0,7 do
        local n=tostring(C.multipliers[i])
        if BZ.Language()=='ru' then n=n:gsub('%.',',') end
        mult[i]='×'..n
    end
end
local fonts={'BZI.Name','BZI.Number','BZI.Small','BZI.Mult','BZI.Timer'}
local fontSize={16,21,12,16,14}
local screenW,screenH,k
local function layout()
    screenW,screenH=ScrW(),ScrH()
    k=min(screenW/850,screenH/740,math.Clamp(min(screenH/1030,screenW/1530),.73,1.75))
    for i,name in ipairs(fonts) do
        surface.CreateFont(name,{font='Roboto',size=math.Round(fontSize[i]*k),weight=i==2 and 950 or 800,extended=true})
    end
end
local poly={{},{},{},{}}
local function point(i,x,y) poly[i].x=x; poly[i].y=y end
local function strip(x,y,w,h,slant,c,a)
    if w<.1 or h<=0 then return end
    draw.NoTexture()
    surface.SetDrawColor(c.r,c.g,c.b,a or c.a)
    point(1,x+slant,y); point(2,x+slant+w,y)
    point(3,x+w,y+h); point(4,x,y+h)
    surface.DrawPoly(poly)
end
local function label(str,index,x,y,width,c,align)
    BZ.DrawLabel(width,str,fonts[index],floor(x+.5),floor(y+.5),c,align or TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
end
local tiers={}
for i=1,8 do
    local u,v=(i-1)%4*.25,floor((i-1)/4)*.5
    tiers[i]={u+.001,v+.004,u+.249,v+.496}
end
local s
-- All centre-bottom overlays outrank the passive gauge. Side panels
-- (PUPPET's notebook prompt, SCHULTZ, OFF AXIS, etc.) can coexist.
local foreground={weapon_bz_wou=true,weapon_bz_erasure=true,weapon_bz_mirror=true}
local function occupied(p,class,top)
    if foreground[class] or p:GetNWBool('BZ.Puppet.Busy',false)
        or p:GetNWBool('BZ.Erasure.Active',false) then return true end
    if BZ.DuelHUDVisible and BZ.DuelHUDVisible() then return true end
    return top<screenH*.85 and BZ.Evade and BZ.Evade.CaptureHUDVisible and BZ.Evade.CaptureHUDVisible()
end

local function dock(p,width,height)
    local y=floor(screenH-height-23*k)
    local left,right=12*k,screenW-12*k
    local chat=hg and hg.chat
    if IsValid(chat) and chat.GetPos and chat.GetWide and chat.GetTall then
        local cx,cy=chat:GetPos()
        if cy+chat:GetTall()+6*k>y and cy<y+height and cx<screenW/2 then
            left=max(left,cx+chat:GetWide()+10*k)
        end
    end
    -- Reserve the right edge only when a dial really reaches this row.
    if BZ.AnomalyActive(p,'mandom') then
        local s=math.Clamp(min(screenH/1080,screenW/1280),.48,1.45)
        if y<screenH*.70+154*s then right=min(right,screenW-404*s) end
    end
    if BZ.AnomalyActive(p,'time_stop') then
        local s=min(screenW/1060,math.Clamp(screenH/1550,.52,1.08))
        if y<screenH*.72+132*s then right=min(right,screenW-608*s) end
    end
    if right-left<width then return end
    return floor(math.Clamp((screenW-width)*.5,left,right-width)),y
end

-- The same deadlines as I.Advance. When an unfinished manual step would
-- be interrupted by decay, show the real next event, never a second bar.
local function progress(t)
    local dir=s.dir
    if dir~=0 then
        local length=I.Duration(dir)
        local due=s.since+length
        if s.expire==0 or due<=s.expire then
            local left=math.Clamp(due-t,0,length)
            local remaining=sat(left/length)
            if dir>0 then return 1-remaining,s.segment+1,green,'inverse.upTime',left end
            return remaining,s.segment,red,'inverse.downTime',left
        end
    end
    if s.expire>0 then
        local left=math.Clamp(s.expire-t,0,C.decay)
        return sat(left/C.decay),s.segment,red,'inverse.auto',left
    end
    return 1,s.segment,aqua,'inverse.fixed',0
end

-- Split only the live glyph. Trim transparent padding when calculating
-- the advancing edge, especially for the narrow fist and grenade masks.
local bounds={{74,193},{39,223},{42,226},{30,218},{10,232},{11,243},{9,247},{84,177}}
local function icon(i,cx,cy,size,col,amount,brightness)
    local uv=tiers[i]
    local w=floor(size*.5+.5)*2
    local h=w*.5
    local x,y=floor(cx-h+.5),floor(cy-h*.5+.5)
    local cut=w
    if amount<=0 then cut=0
    elseif amount<1 then
        local b=bounds[i]
        cut=floor(w*Lerp(amount,b[1],b[2])/256+.5)
    end
    local edge=Lerp(cut/w,uv[1],uv[3])
    surface.SetMaterial(atlas)
    if cut>0 then
        surface.SetDrawColor(col.r*brightness,col.g*brightness,col.b*brightness,255)
        surface.DrawTexturedRectUV(x,y,cut,h,uv[1],uv[2],edge,uv[4])
    end
    if cut<w then
        surface.SetDrawColor(col.r*.46,col.g*.46,col.b*.46,255)
        surface.DrawTexturedRectUV(x+cut,y,w-cut,h,edge,uv[2],uv[3],uv[4])
    end
end

local function off()
    s=nil
    hook.Remove('HUDPaint',id)
    hook.Remove('BZRLanguageChanged',id)
end
local function hud()
    if not s then return end
    local t=CurTime()
    if s.closing and t>=s.closing then off(); return end
    local p=LocalPlayer()
    if not IsValid(p) then return end
    if screenW~=ScrW() or screenH~=ScrH() then layout() end
    local w=p:GetActiveWeapon()
    local class=IsValid(w) and w:GetClass() or ''
    local target=not s.muted and class==C.class and 1 or 0
    local frame=FrameTime()
    s.open=math.Approach(s.open,target,frame*4.5)
    local f=ease(s.open)
    local cell=(55+28*f)*k
    local width=cell*8+32*k
    local row=(39+34*f)*k
    local height=(94+57*f)*k
    local x,y=dock(p,width,height)
    if not x or occupied(p,class,y) then s.visible=0; return end
    s.visible=min(1,s.visible+frame*7)
    local alpha=ease(s.visible)*(s.closing and sat((s.closing-t)/.32) or s.muted and .48 or 1)
    local value,moving,barColor,clockKey,remain=progress(t)
    local stable=clockKey=='inverse.fixed'
    local warn=clockKey=='inverse.auto' and remain<C.warning and (.5+.5*sin(t*9)) or 0
    local left=x+16*k
    local active=s.segment
    local dt=t-s.change
    local wave=ease(dt/.26)
    local kick=sin(math.pi*sat(dt/.32))
    local broken=s.fracture and sat(1-(t-s.fracture)/.72) or 0
    local detail=ease((f-.57)/.43)
    local r=y+36*k
    surface.SetAlphaMultiplier(alpha)

    -- Short opposed cuts and an inset header leave the icons in one row.
    draw.NoTexture()
    surface.SetDrawColor(dark.r,dark.g,dark.b,dark.a)
    point(1,x+16*k,y); point(2,x+width,y)
    point(3,x+width-7*k,y+height); point(4,x,y+height)
    surface.DrawPoly(poly)
    strip(x+16*k,y,width-23*k,32*k,-5*k,header)
    strip(x+17*k,y,64*k,2*k,-1*k,crash)
    strip(x+85*k,y,18*k,2*k,-1*k,aqua)
    surface.SetMaterial(brand)
    surface.SetDrawColor(249,244,255,255)
    surface.DrawTexturedRect(left+7*k,y+8*k,89*k,17.8*k)
    strip(left+104*k,y+10*k,2*k,14*k,5*k,crash)
    label(nums[active],2,left+126*k,y+17*k,29*k,aqua)
    local compact=f<.40 and not s.muted and not stable
    local clockWidth=(compact and 54 or 142)*k
    label(BZ.L(C.names[active]),1,left+146*k,y+17*k,width-189*k-clockWidth,ink,TEXT_ALIGN_LEFT)
    local clock=s.muted and BZ.L('inverse.muted') or stable and BZ.L(clockKey)
        or BZ.L(compact and 'inverse.seconds' or clockKey,math.ceil(remain*10)*.1)
    if BZ.Language()=='ru' then clock=clock:gsub('%.',',') end
    label(clock,5,x+width-16*k,y+17*k,clockWidth,s.muted and crash or warn>.55 and colors[1] or ink,TEXT_ALIGN_RIGHT)

    for i=1,8 do
        local gap=math.abs(i-active)
        local c=colors[gap]
        if wave<1 then
            local old=colors[math.abs(i-s.from)]
            tint.r=Lerp(wave,old.r,c.r); tint.g=Lerp(wave,old.g,c.g); tint.b=Lerp(wave,old.b,c.b)
            c=tint
        end
        local blink=gap==7 and (.5+.5*sin(t*4)) or 0
        local hit=s.hits[i]
        local pulse=hit and sat(1-(t-hit.time)/.32)^2 or 0
        local flash=hit and hit.block and aqua or crash
        local selected=i==active
        local lift=selected and (2+kick*2) or 0
        local scatter=broken*broken
        local center=left+(i-.5)*cell+(i-4.5)*scatter*4*k
        local base=r+(scatter*((i%2==0 and -1 or 1)*(12+i%3*6))-lift)*k
        local tx=center-cell*.5+1*k
        local tw=cell-6*k
        strip(tx,base,tw,row,4*k,c,selected and 49+24*kick+warn*20 or 19+blink*19)
        if selected then
            strip(tx+4*k,base,tw,2*k,-.24*k,aqua,230)
            strip(tx,base+row-2*k,tw,2*k,-.24*k,aqua,145)
        end
        if pulse>0 then
            strip(tx,base,tw,row,4*k,flash,135*pulse)
            strip(tx+4*k,base,tw,2*k,0,ink,255*pulse)
        end
        if broken>0 then
            strip(tx+2*k,base+row*.77,tw*.8,3*k,8*k,crash,200*broken)
        end
        local size=(44+19*f)*k*(1+(selected and .06+kick*.07 or 0)+pulse*.07)
        icon(i,center,base+(19.5+1.5*f)*k,size,c,i==moving and value or 1,1-.22*blink)
        if detail>0 then
            surface.SetAlphaMultiplier(alpha*detail)
            label(BZ.L(C.short[i]),3,center,base+row-27*k,cell-12*k,ink)
            label(mult[gap],4,center,base+row-11*k,cell-10*k,c)
            surface.SetAlphaMultiplier(alpha)
        end
    end

    -- The header, highlighted silhouette and this one rail share a clock.
    local bar=r+row+7*k
    local length=8*cell-2*k
    strip(left,bar,length,5*k,1*k,dim,55)
    strip(left,bar,length*value,5*k,1*k,barColor,stable and 95 or 236+19*warn)
    if detail>0 then
        local yy=bar+19*k
        surface.SetAlphaMultiplier(alpha*detail)
        label(BZ.L('inverse.lower'),5,left,yy,145*k,clockKey=='inverse.downTime' and red or dim,TEXT_ALIGN_LEFT)
        label(BZ.L('inverse.raise'),5,x+width-16*k,yy,145*k,clockKey=='inverse.upTime' and green or dim,TEXT_ALIGN_RIGHT)
    end
    surface.SetAlphaMultiplier(1)
end
net.Receive('bz_inverse_state',function()
    local n=net.ReadUInt(4)
    if n<1 or n>8 then
        -- The fatal collapse and the removal can arrive in one packet.
        if s and s.fracture and CurTime()<s.fracture+.46 then
            s.closing=s.fracture+.46
        else off() end
        return
    end
    if not s or s.closing then
        s={open=0,visible=0,hits={},segment=n,change=-1,from=n}
        formatNumbers()
        hook.Add('BZRLanguageChanged',id,formatNumbers)
        hook.Add('HUDPaint',id,hud)
    end
    if s.segment~=n then
        s.change=CurTime(); s.from=s.segment; s.segment=n
    end
    s.dir=net.ReadInt(3); s.since=net.ReadFloat(); s.expire=net.ReadFloat()
    s.muted=net.ReadBool()
end)
net.Receive('bz_inverse_feedback',function()
    local n,dist=net.ReadUInt(4),net.ReadUInt(3)
    if not s or not tiers[n] then return end
    s.hits[n]={time=CurTime(),block=dist==0}
    if dist==7 then s.fracture=CurTime() end
end)

-- Small inverse orbits follow the actual hand bones after HG animation.
-- DrawWorldModel is called only for this weapon, including other owners.
include('bizarre/inverse/cl_grip.lua')
local wire=Material('cable/white')
function I.Hands(w)
    local p=w:GetOwner()
    if not IsValid(p) or p:GetActiveWeapon()~=w or IsValid(p.FakeRagdoll) or w.BZIFrame==FrameNumber() then return end
    w.BZIFrame=FrameNumber()
    if not w.BZIBones or w.BZIModel~=p:GetModel() then
        w.BZIModel=p:GetModel()
        w.BZIBones={p:LookupBone('ValveBiped.Bip01_L_Hand'),p:LookupBone('ValveBiped.Bip01_R_Hand')}
    end
    I.PrepareGrip(w,p)
    render.SetMaterial(wire)
    for side=1,2 do
        local bone=w.BZIBones[side]
        local mat=bone and p:GetBoneMatrix(bone)
        if mat then
            local a=mat:GetAngles()
            local center=mat:GetTranslation()+a:Forward()*1.2
            local right,up=a:Right(),a:Up()
            local phase=CurTime()*(side==1 and -1 or 1)*1.3
            local col=side==1 and crash or aqua
            for i=1,5 do
                local f=phase+i*1.25664
                local start=center+(right*math.cos(f)+up*sin(f))*2.6
                local finish=center+(right*math.cos(f+.85)+up*sin(f+.85))*2.6
                render.DrawBeam(start,finish,.14,0,1,col)
            end
        end
    end
end
include('bizarre/inverse/cl_impact.lua')
hook.Add('PostCleanupMap',id,off)
hook.Add('OnReloaded',id,off)
