-- A compact stand-style HUD, installed only on a granted client.
local C=BZ.DebtConfig; local ID='BZ.Debt'; local granted=false; local down=false
local key=CreateClientConVar('bz_debt_key',tostring(KEY_K),true,false,BZ.L('settings.bz_debt_key'),0,159)
local gold=Color(243,204,128); local red=Color(239,120,133); local purple=Color(190,153,232)
local white=Color(250,237,240); local muted=Color(178,155,165); local dark=Color(24,12,20,232); local edge=Color(112,53,70,230)
local inner=Color(53,24,36,225); local track=Color(69,35,48); local black=Color(30,14,22)
local coolEdge=Color(61,58,78,230); local coolDark=Color(18,17,26,232); local coolInner=Color(33,31,44,225)
local scale,bucket; local heat=0
local fonts={Title={36,1000,true},Tag={12,800},State={17,800},Number={29,900},Small={14,600},Key={16,900}}
local function sizing()
    local n=math.floor(math.Clamp(math.min(ScrH()/1080,ScrW()/1280),0.48,1.4)*100+0.5)
    if n~=bucket then
        bucket=n; scale=n/100
        for k,f in pairs(fonts) do surface.CreateFont(ID..'.'..k,{font='Roboto',size=math.max(8,math.floor(f[1]*scale+0.5)),weight=f[2],italic=f[3] or false,extended=true,antialias=true}) end
    end
    return scale
end
local function hud()
    local p=LocalPlayer(); if not granted or not IsValid(p) then return end
    local s=sizing(); local w,h=352*s,157*s
    local x=ScrW()-w-24*s; local y=math.min(ScrH()*0.49,ScrH()-h-28*s)
    -- Above MANDOM, so both abilities can be equipped without overlapping.
    if BZ.AnomalyActive(p,'mandom') then y=math.min(y,ScrH()*0.70-h-10*s) end
    local phase=p:GetNWInt('BZ.Debt.Phase',0); local left=math.max(0,p:GetNWFloat('BZ.Debt.End',0)-CurTime())
    local amount=p:GetNWFloat('BZ.Debt.Amount',0); local hits=p:GetNWInt('BZ.Debt.Hits',0); local parts=p:GetNWInt('BZ.Debt.Parts',0)
    heat=heat+((phase==1 and 1 or 0)-heat)*(1-math.exp(-math.Clamp(RealFrameTime(),0,0.1)*7))
    local function cool(a,b) return Color(a.r+(b.r-a.r)*heat,a.g+(b.g-a.g)*heat,a.b+(b.b-a.b)*heat,a.a or 230) end
    local accent=phase==1 and red or phase==0 and gold or purple
    local status=phase==0 and BZ.L('debt.idle') or phase==1 and BZ.L('debt.accruing') or phase==2 and BZ.L('debt.collect') or BZ.L('debt.cd')
    local fraction=phase==1 and math.Clamp(left/C.Window,0,1) or phase==3 and math.Clamp(1-left/C.Cooldown,0,1) or phase==0 and 1 or 0
    local function poly(points,c)
        local t={}; for i,v in ipairs(points) do t[i]={x=x+v[1]*s,y=y+v[2]*s} end
        draw.NoTexture(); surface.SetDrawColor(c); surface.DrawPoly(t)
    end
    local function rect(a,b,c,d,col) surface.SetDrawColor(col); surface.DrawRect(x+a*s,y+b*s,c*s,d*s) end
    local function label(str,f,a,b,col,align) BZ.DrawLabel((a==185 and 150 or 320)*s,str,ID..'.'..f,x+a*s,y+b*s,col,align or TEXT_ALIGN_LEFT,TEXT_ALIGN_TOP) end
    poly({{12,0},{352,0},{352,144},{339,157},{0,157},{0,12}},cool(coolEdge,edge))
    poly({{13,2},{350,2},{350,143},{338,155},{2,155},{2,13}},cool(coolDark,dark))
    poly({{10,8},{342,8},{342,57},{4,57}},cool(coolInner,inner))
    rect(13,1,86,3,accent)
    label(BZ.L('debt.ledger'),'Tag',17,12,muted)
    label('DEBT','Title',15,24,white)
    label((phase==1 or phase==3) and string.format('%04.1f',left) or '--', 'Number',336,24,accent,TEXT_ALIGN_RIGHT)
    label(status,'State',15,62,accent)
    label(string.format('%.1f',amount),'Number',15,83,white)
    label(BZ.L('debt.damage'),'Tag',15,112,muted)
    label(BZ.L('debt.hits')..hits,'Small',185,88,white)
    label(BZ.L('debt.zones')..parts,'Small',185,106,muted)
    local name=key:GetInt()>0 and string.upper(input.GetKeyName(key:GetInt()) or '?') or BZ.L('debt.bind')
    local detail=phase==0 and ('['..name..BZ.L('debt.activate')) or phase==1 and (hits>0 and ('['..name..BZ.L('debt.pass')) or BZ.L('debt.death')) or phase==2 and (BZ.L('debt.target')..string.sub(p:GetNWString('BZ.Debt.Target',''),1,35)) or BZ.L('debt.next')
    label(detail,'Small',15,131,accent)
    rect(13,149,326,3,track); if fraction>0 then rect(13,149,326*fraction,3,accent) end
end
local function inputThink()
    local pressed=key:GetInt()>0 and input.IsKeyDown(key:GetInt()); local p=LocalPlayer()
    if pressed and not down and IsValid(p) and p:Alive()
        and not gui.IsGameUIVisible() and not gui.IsConsoleVisible() and not IsValid(vgui.GetKeyboardFocus())
        and not (chat and chat.IsChatOpen and chat.IsChatOpen()) then
        local phase=p:GetNWInt('BZ.Debt.Phase',0)
        if phase==0 then RunConsoleCommand('bz_debt_activate')
        elseif phase==1 and p:GetNWInt('BZ.Debt.Hits',0)>0 then RunConsoleCommand('bz_debt_transfer') end
    end
    down=pressed
end
net.Receive('bz_debt_owner',function()
    granted=net.ReadBool(); down=key:GetInt()>0 and input.IsKeyDown(key:GetInt()); heat=0
    if granted then hook.Add('Think',ID..'.Input',inputThink); hook.Add('PostRenderVGUI',ID..'.HUD',hud)
        hook.Add('CreateMove',ID..'.Lock',function(cmd)
            local p=LocalPlayer(); if not IsValid(p) then return end
            local phase=p:GetNWInt('BZ.Debt.Phase',0)
            if phase==1 or phase==2 then
                cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2)
                local w=p:GetWeapon('weapon_hands_sh'); if not IsValid(w) then w=p:GetWeapon('weapon_hg_coolhands') end
                if IsValid(w) and p:GetActiveWeapon()~=w then cmd:SelectWeapon(w) end
            end
        end)
    else if BZ.Audio then BZ.Audio.Stop('debt') end; hook.Remove('Think',ID..'.Input'); hook.Remove('PostRenderVGUI',ID..'.HUD'); hook.Remove('CreateMove',ID..'.Lock') end
end)
