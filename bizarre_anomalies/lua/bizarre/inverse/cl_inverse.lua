local I=BZ.Inverse
local C=I.config
local id='BZ.Inverse'
local colors={
    [0]=Color(47,255,212),Color(255,245,163),Color(255,200,69),Color(255,147,54),
    Color(255,96,50),Color(255,57,61),Color(253,38,104),Color(255,26,126)
}
local dark=Color(17,12,32,222)
local black=Color(19,16,32)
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
local fontSize={16,20,12,16,13}
local screenW,screenH,k
local function layout()
    screenW,screenH=ScrW(),ScrH()
    k=min(screenW/748,math.Clamp(min(screenH/1010,screenW/1470),.76,1.75))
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
local function arrow(x,y,dir,amount)
    for i=0,2 do
        local xx=x+dir*(i-1)*9*k
        local a=80+175*(.5+.5*sin(amount*10-i*1.5))
        strip(xx,y-5*k,4*k,5*k,-dir*4*k,aqua,a)
        strip(xx-dir*4*k,y,4*k,5*k,dir*4*k,aqua,a)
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
    local tuning=not s.muted and IsValid(w) and w:GetClass()==C.class
    local target=tuning and 1 or 0
    s.open=math.Approach(s.open,target,FrameTime()*4.6)
    local f=ease(s.open)
    local cell=(49+33*f)*k
    local width=cell*8+32*k
    local row=(34+39*f)*k
    local height=(84+69*f)*k
    local top=screenH*.67
    local chatbox=hg and hg.chat
    if IsValid(chatbox) and chatbox.GetPos then
        local _,cy=chatbox:GetPos()
        if cy and cy>0 then top=min(top,cy) end
    end
    local x=floor(28*k)
    if BZ.AnomalyActive(p,'off_axis') then top=top-149*k end
    -- The REQUIEM cylinder occupies the left edge above chat, too.
    if BZ.AnomalyActive(p,'schultz_ii') then top=min(top,screenH*.23) end
    local y=max(8,floor(top-height-16*k))
    local left=x+16*k
    local active=s.segment
    local dt=t-s.change
    local wave=ease(dt/.29)
    local cursor=left+cell*(Lerp(wave,s.from,active)-.5)
    local remain=max(0,s.expire-t)
    local warn=s.expire>0 and remain<C.warning and (.5+.5*sin(t*11)) or 0
    local manual=s.dir~=0 and sat((t-s.since)/I.Duration(s.dir)) or 0
    local broken=s.fracture and sat(1-(t-s.fracture)/.72) or 0
    local alpha=s.closing and sat((s.closing-t)/.32) or s.muted and .48 or 1
    surface.SetAlphaMultiplier(alpha)
    -- Cut corners and the two contrasting registration marks are shared
    -- by both sizes. The same eight cells open up in place.
    local r=y+36*k
    strip(x,y,width-9*k,height,9*k,dark)
    strip(x+10*k,y,60*k,2*k,0,crash)
    strip(x+72*k,y,32*k,2*k,0,aqua)
    strip(x+width-24*k,y+height-4*k,14*k,2*k,2*k,crash)
    surface.SetMaterial(brand)
    surface.SetDrawColor(249,244,255,255)
    surface.DrawTexturedRect(left,y+9*k,93*k,18.6*k)
    strip(left+99*k,y+11*k,2*k,14*k,4*k,crash)
    label(nums[active],2,left+122*k,y+18*k,27*k,aqua)
    local compact=f<.4 and not s.muted and s.expire>0
    local clockWidth=(compact and 47 or 126)*k
    label(BZ.L(C.names[active]),1,left+141*k,y+18*k,width-184*k-clockWidth,ink,TEXT_ALIGN_LEFT)
    local clock=s.muted and BZ.L('inverse.muted') or s.expire==0 and BZ.L('inverse.fixed')
        or BZ.L(compact and 'inverse.seconds' or 'inverse.auto',remain)
    if BZ.Language()=='ru' then clock=clock:gsub('%.',',') end
    label(clock,5,x+width-16*k,y+18*k,clockWidth,s.muted and crash or warn>.45 and colors[1] or dim,TEXT_ALIGN_RIGHT)
    local detail=ease((f-.77)/.23)
    local quake=broken*broken
    for i=1,8 do
        local gap=math.abs(i-active)
        local c=colors[gap]
        local blink=gap==7 and (.5+.5*sin(t*4)) or 0
        local hit=s.hits[i]
        local pulse=hit and sat(1-(t-hit.time)/.32) or 0
        local lifted=gap==0 and sin(math.pi*sat(dt/.38)) or 0
        local dx=(i-4.5)*quake*5*k
        local dy=quake*((i%2==0 and -1 or 1)*(12+i%3*6))*k
        local center=left+(i-.5)*cell+dx
        local base=r+dy
        local activeCell=gap==0
        local glow=sat(1-math.abs(center-cursor)/cell)
        local shade=activeCell and 255-warn*67 or 20+blink*27+glow*56
        strip(center-cell*.5+1*k,base,cell-6*k,row,4*k,c,shade)
        if dt<.29 and glow>0 then
            strip(center-cell*.5+1*k,base,cell-6*k,row,4*k,aqua,118*glow*(1-wave))
        end
        if pulse>0 then
            strip(center-cell*.5+1*k,base,cell-6*k,row,4*k,hit.block and ink or crash,185*pulse)
        end
        if broken>0 then
            strip(center-cell*.37+dx,base+row*.76,cell*.63,3*k,8*k,crash,200*broken)
        end
        local icon=(41+23*f)*k*(1+lifted*.12+pulse*.1)
        local tint=activeCell and black or c
        surface.SetMaterial(atlas)
        surface.SetDrawColor(tint.r,tint.g,tint.b,255-60*blink)
        local uv=tiers[i]
        surface.DrawTexturedRectUV(center-icon*.5,base+(17+4*f)*k-icon*.25,icon,icon*.5,uv[1],uv[2],uv[3],uv[4])
        if detail>0 then
            surface.SetAlphaMultiplier(alpha*detail)
            label(BZ.L(C.short[i]),3,center,base+row-27*k,cell-11*k,activeCell and black or ink)
            label(mult[gap],4,center,base+row-11*k,cell-9*k,tint)
            surface.SetAlphaMultiplier(alpha)
        end
    end
    local bar=r+row+6*k
    strip(left,bar,8*cell,3*k,0,dim,45)
    strip(left,bar,8*cell*(s.expire==0 and 1 or sat(remain/C.decay)),3*k,0,aqua,s.expire==0 and 65 or 225)
    strip(cursor-cell*.28,bar-2*k,cell*.56,6*k,2*k,aqua)
    if detail>0 then
        local mid=x+width*.5
        local yy=bar+18*k
        surface.SetAlphaMultiplier(alpha*detail)
        label(BZ.L('inverse.lower'),5,left,yy,142*k,s.dir<0 and aqua or dim,TEXT_ALIGN_LEFT)
        label(BZ.L('inverse.raise'),5,x+width-16*k,yy,142*k,s.dir>0 and aqua or dim,TEXT_ALIGN_RIGHT)
        local reach=width*.24
        strip(mid-reach,yy-1*k,reach*2,2*k,0,dim,60)
        if s.dir~=0 then
            local length=reach*manual
            strip(mid+(s.dir<0 and -length or 0),yy-2*k,length,4*k,0,aqua)
            arrow(mid+length*s.dir,yy,s.dir,manual)
        else strip(mid-3*k,yy-4*k,5*k,8*k,3*k,ink) end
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
        s={open=0,hits={},segment=n,change=-1,from=n}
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
local wire=Material('cable/white')
function I.Hands(w)
    local p=w:GetOwner()
    if not IsValid(p) or p:GetActiveWeapon()~=w or IsValid(p.FakeRagdoll) or w.BZIFrame==FrameNumber() then return end
    w.BZIFrame=FrameNumber()
    if not w.BZIBones or w.BZIModel~=p:GetModel() then
        w.BZIModel=p:GetModel()
        w.BZIBones={p:LookupBone('ValveBiped.Bip01_L_Hand'),p:LookupBone('ValveBiped.Bip01_R_Hand')}
    end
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
