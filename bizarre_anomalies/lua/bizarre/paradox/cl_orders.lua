-- Centre click / RMB cancels. A second wheel click designates the world
-- point or person, leaving both weapon buttons out of targeting.
local P=BZ.Paradox
local ring,point,held,back
local id='BZ.Parallel.Orders'
local ink,edge,rose,cream=Color(22,14,35,244),Color(149,119,189),Color(242,164,193),Color(250,229,199)
local function send(item,action)
    net.Start('bz_pp_order')
    net.WriteUInt(item.slot,2); net.WriteUInt(item.index,16); net.WriteUInt(item.serial,16); net.WriteUInt(action,4)
    net.SendToServer()
end
local function current(s,item)
    local x=s.slots[item.slot]
    return not s.suppressed and x and x.id==item.index and x.serial==item.serial
end
local function clear()
    if IsValid(ring) then ring:Remove() end
    ring=nil; point=nil
end
local function open(s,slot)
    local pane=vgui.Create('DPanel')
    ring=pane
    local entry={slot=slot,index=s.slots[slot].id,serial=s.slots[slot].serial}
    local inv=s.slots[slot].inv
    local k=math.Clamp(math.min(ScrH()/960,ScrW()/1320),.64,1.35)
    local r=math.floor(227*k)
    local middle=TEXT_ALIGN_CENTER
    pane:SetSize(ScrW(),ScrH()); pane:MakePopup(); pane:SetKeyboardInputEnabled(false)
    input.SetCursorPos(ScrW()/2,ScrH()/2)
    surface.CreateFont('PP.Order',{font='Roboto',size=math.Round(k*20),extended=true,weight=900})
    surface.CreateFont('PP.Caption',{font='Roboto',size=math.Round(k*16),extended=true,weight=600})
    local cx,cy=ScrW()/2,ScrH()/2
    local birth=RealTime()
    local profiles=false
    local rows={11,6,12}
    local slices={}
    local function pos(a,radius)
        return {x=cx+math.sin(a)*radius,y=cy-math.cos(a)*radius}
    end
    local span=math.pi/3
    for i=1,6 do
        local center=(i-1)*span
        local item={center=pos(center,r*.728),tiles={},accent={}}
        for j=0,15 do
            local a=center-span*.48+j*(span*.96)/16
            local b=a+span*.96/16
            item.tiles[j+1]={pos(a,r*.47),pos(a,r),pos(b,r),pos(b,r*.47)}
            item.accent[j+1]={pos(a,r*.973),pos(a,r),pos(b,r),pos(b,r*.973)}
        end
        slices[i]=item
    end
    local barY=inv and r*.14 or r*1.08
    local supply=-r*1.30
    local function hover()
        local x,y=gui.MouseX()-cx,gui.MouseY()-cy
        if profiles then
            if math.abs(x)>r*.94 then return end
            for i,op in ipairs(rows) do
                if math.abs(y-(i-2)*r*.35)<r*.15 then return op end
            end
            return
        end
        if y>=barY and y<=barY+r*.22 then
            if inv and math.abs(x)<r*.7 then return P.dismiss end
            if not inv and math.abs(x)>.025*r and math.abs(x)<r*.91 then
                return x<0 and P.replace or P.dismiss
            end
        end
        if inv then return end
        if y>=supply and y<=supply+r*.22 then
            if (s.slots[entry.slot].grenade or 0)==0 and math.abs(x)>.025*r and math.abs(x)<r*.91 then
                return x<0 and P.frag or P.flash
            end
            return
        end
        local dist=x*x+y*y
        if dist<(r*.43)^2 or dist>(r*1.35)^2 then return end
        return math.floor((math.atan2(x,-y)+span*.5)/span)%6+1
    end
    local selected=Color(83,48,92,249)
    function pane:Paint()
        local lang=BZ.Words('pp')
        if not current(s,entry) then clear(); return end
        local hot=hover()
        local x=s.slots[entry.slot]
        self:SetAlpha(255*math.min(1,(RealTime()-birth)*9))
        local function button(dx,w,action,label,y)
            y=y or barY
            draw.RoundedBox(6,cx+dx-w/2,cy+y,w,r*.22,hot==action and selected or ink)
            BZ.DrawLabel(w-10,label,'PP.Caption',cx+dx,cy+y+r*.11,action==P.dismiss and rose or cream,middle,middle)
        end
        if profiles then
            draw.RoundedBox(9,cx-r,cy-r*.84,r*2,r*1.6,ink)
            draw.SimpleText(lang.profile,'PP.Order',cx,cy-r*.66,cream,middle,middle)
            for i,op in ipairs(rows) do
                local variant=P.variants[op]
                local y=cy+(i-2)*r*.35
                local currentMode=x.order==6 and variant==x.mode
                draw.RoundedBox(6,cx-r*.94,y-r*.15,r*1.88,r*.30,hot==op and selected or ink)
                local label=lang['mode'..variant]
                BZ.DrawLabel(r*1.78,(currentMode and '◆  ' or '')..label,'PP.Order',cx,y-r*.054,currentMode and rose or cream,middle,middle)
                BZ.DrawLabel(r*1.78,lang['hint'..variant],'PP.Caption',cx,y+r*.06,hot==op and cream or edge,middle,middle)
            end
            draw.SimpleText(lang.back,'PP.Caption',cx,cy+r*.62,edge,middle,middle)
            return
        end
        if inv then
            draw.RoundedBox(9,cx-r*.78,cy-r*.44,r*1.56,r*.93,ink)
            draw.SimpleText('PARALLEL INVASION','PP.Order',cx,cy-r*.26,cream,middle,middle)
            draw.SimpleText(lang.immortal..'   /   '..lang.back,'PP.Caption',cx,cy-r*.05,edge,middle,middle)
            button(0,r*1.4,P.dismiss,lang.hunt)
            return
        end
        if (x.grenade or 0)>0 then
            button(0,r*1.82,0,lang.carrying..(x.grenade==1 and lang.frag or lang.flash),supply)
        else
            button(-r*.47,r*.88,P.frag,lang.giveFrag,supply)
            button(r*.47,r*.88,P.flash,lang.giveFlash,supply)
        end
        button(-r*.47,r*.88,P.replace,lang.replace)
        button(r*.47,r*.88,P.dismiss,lang.remove)
        draw.NoTexture()
        for i,item in ipairs(slices) do
            surface.SetDrawColor(hot==i and selected or ink)
            for _,tile in ipairs(item.tiles) do surface.DrawPoly(tile) end
            surface.SetDrawColor(hot==i and rose or x.order==i and cream or edge)
            for _,tile in ipairs(item.accent) do surface.DrawPoly(tile) end
            local at=item.center
            draw.SimpleText(string.format('%02d',i),'PP.Caption',at.x,at.y-15*k,hot==i and cream or edge,middle,middle)
            BZ.DrawLabel(r*.55,lang['order'..i],'PP.Order',at.x,at.y+6*k,hot==i and rose or cream,middle,middle)
        end
        draw.RoundedBox(r*.41,cx-r*.45,cy-r*.45,r*.9,r*.9,ink)
        draw.SimpleText('DEAD DOUBLE  /  '..entry.slot,'PP.Caption',cx,cy-29*k,rose,middle,middle)
        BZ.DrawLabel(r*.86,hot==P.frag and lang.frag or hot==P.flash and lang.flash or hot==P.replace and lang.replace or hot==P.dismiss and lang.remove or hot and lang['help'..hot] or lang['order'..x.order],'PP.Caption',cx,cy,cream,middle,middle)
        draw.SimpleText(lang.back,'PP.Caption',cx,cy+29*k,edge,middle,middle)
    end
    function pane:OnMousePressed(key)
        if key~=MOUSE_LEFT and key~=MOUSE_RIGHT then return end
        if not current(s,entry) then clear(); return end
        local act=hover()
        if profiles and key==MOUSE_RIGHT then profiles=false; return end
        if not profiles and key==MOUSE_LEFT and act==6 then
            profiles=true; input.SetCursorPos(cx,cy); return
        end
        clear()
        if not act or key~=MOUSE_LEFT or not current(s,entry) then return end
        if act>=3 and act<=5 then
            entry.action=act; point=entry
        else send(entry,act) end
    end
end
function P.OrderInput(s)
    local p=LocalPlayer()
    local down=input.IsMouseDown(MOUSE_MIDDLE)
    local cancel=input.IsMouseDown(MOUSE_RIGHT)
    local click=down and not held
    local close=cancel and not back
    held=down; back=cancel
    if not IsValid(p) or not p:Alive() or p:IsTyping() or s.suppressed or gui.IsGameUIVisible()
        or point and not current(s,point) then clear(); return end
    if IsValid(ring) or vgui.CursorVisible() then return end
    if point then
        if close then clear()
        elseif click then send(point,point.action); clear() end
    elseif click and s.aim and s.aim>0 and s.slots[s.aim] then open(s,s.aim) end
end
local function acquisition(s,k)
    if IsValid(ring) or s.suppressed or point and point.action==3 then s.pick=nil; return end
    local p=LocalPlayer()
    if not point and not p:KeyDown(IN_WALK) and (s.choice==3 or s.choice==1 and
        (s.slots[1] and s.slots[1].inv or s.slots[2] and s.slots[2].inv)) then s.pick=nil; return end
    local now=CurTime()
    if now>=(s.inspectAim or 0) then
        s.inspectAim=now+.12
        local b=BZ.Body(p)
        local filter={p,b,p:GetActiveWeapon()}
        if point then
            for _,x in pairs(s.slots) do if IsValid(x.e) then filter[#filter+1]=x.e end end
        end
        local target,_,hit=P.Pick(p,s.aimFrom or p:EyePos(),p:EyeAngles():Forward(),filter,true)
        s.pick=target and hit
    end
    if not s.pick then return end
    local pos=s.pick:ToScreen()
    if not pos.visible then return end
    local d=math.max(4,math.floor(k*6))
    surface.SetDrawColor(rose)
    for side=-1,1,2 do
        surface.DrawRect(pos.x+side*(d+3),pos.y-d*.5,2,d)
    end
end
function P.OrderHint(s,lang,k)
    acquisition(s,k)
    if point then
        local caption=point.action==3 and lang.point or lang.enemy
        draw.SimpleTextOutlined(lang['order'..point.action]..'    /    '..caption..'    ·    '..lang.back,
            'PP.Value',ScrW()*.5,ScrH()*.61,cream,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,ink)
    elseif s.aim and s.aim>0 and not IsValid(ring) then
        draw.SimpleTextOutlined(lang.orders,'PP.Text',ScrW()*.5,ScrH()*.5+40*k,rose,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,ink)
    end
end
function P.StopOrders()
    clear(); held=nil; back=nil
    hook.Remove('Think',id)
    hook.Remove('PlayerBindPress',id)
end
function P.StartOrders(s)
    hook.Add('Think',id,function() P.OrderInput(s) end)
    hook.Add('PlayerBindPress',id,function(_,_,_,code)
        if code==MOUSE_MIDDLE and (point or IsValid(ring) or (s.aim or 0)>0) then return true end
    end)
end
