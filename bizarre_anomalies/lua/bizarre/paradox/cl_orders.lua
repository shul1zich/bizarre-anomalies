-- Centre click / RMB cancels. A second wheel click designates the world
-- point or person, leaving both weapon buttons out of targeting.
local P=BZ.Paradox
local ring,point,held,back
local id='BZ.Parallel.Orders'
local ink,edge,rose,cream=Color(22,14,35,244),Color(149,119,189),Color(242,164,193),Color(250,229,199)
local function send(slot,index,action)
    net.Start('bz_pp_order')
    net.WriteUInt(slot,2); net.WriteUInt(index,16); net.WriteUInt(action,3)
    net.SendToServer()
end
local function current(s,item)
    local x=s.slots[item.slot]
    return not s.suppressed and x and x.id==item.index and x.ends>CurTime()
end
local function clear()
    if IsValid(ring) then ring:Remove() end
    ring=nil; point=nil
end
local function open(s,slot,lang)
    local pane=vgui.Create('DPanel')
    ring=pane
    local entry={slot=slot,index=s.slots[slot].id}
    local k=math.Clamp(math.min(ScrH()/960,ScrW()/1320),.64,1.35)
    local r=math.floor(227*k)
    local middle=TEXT_ALIGN_CENTER
    pane:SetSize(ScrW(),ScrH()); pane:MakePopup(); pane:SetKeyboardInputEnabled(false)
    input.SetCursorPos(ScrW()/2,ScrH()/2)
    surface.CreateFont('PP.Order',{font='Roboto',size=math.Round(k*20),weight=900})
    surface.CreateFont('PP.Caption',{font='Roboto',size=math.Round(k*16),extended=true,weight=600})
    local cx,cy=ScrW()/2,ScrH()/2
    local birth=RealTime()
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
    local function hover()
        local x,y=gui.MouseX()-cx,gui.MouseY()-cy
        local dist=x*x+y*y
        if dist<(r*.43)^2 or dist>(r*1.35)^2 then return end
        return math.floor((math.atan2(x,-y)+span*.5)/span)%6+1
    end
    local selected=Color(83,48,92,249)
    function pane:Paint()
        if not current(s,entry) then clear(); return end
        local hot=hover()
        local x=s.slots[entry.slot]
        self:SetAlpha(255*math.min(1,(RealTime()-birth)*9))
        draw.NoTexture()
        for i,item in ipairs(slices) do
            surface.SetDrawColor(hot==i and selected or ink)
            for _,tile in ipairs(item.tiles) do surface.DrawPoly(tile) end
            surface.SetDrawColor(hot==i and rose or x.order==i and cream or edge)
            for _,tile in ipairs(item.accent) do surface.DrawPoly(tile) end
            local at=item.center
            draw.SimpleText(string.format('%02d',i),'PP.Caption',at.x,at.y-15*k,hot==i and cream or edge,middle,middle)
            draw.SimpleText(P.orders[i],'PP.Order',at.x,at.y+6*k,hot==i and rose or cream,middle,middle)
        end
        draw.RoundedBox(r*.41,cx-r*.45,cy-r*.45,r*.9,r*.9,ink)
        draw.SimpleText('DEAD DOUBLE  /  '..entry.slot,'PP.Caption',cx,cy-29*k,rose,middle,middle)
        draw.SimpleText(hot and lang.ordersHelp[hot] or P.orders[x.order],'PP.Order',cx,cy,cream,middle,middle)
        draw.SimpleText(lang.back,'PP.Caption',cx,cy+29*k,edge,middle,middle)
    end
    function pane:OnMousePressed(key)
        if key~=MOUSE_LEFT and key~=MOUSE_RIGHT then return end
        local act=hover()
        clear()
        if not act or key~=MOUSE_LEFT or not current(s,entry) then return end
        if act>=3 and act<=5 then
            entry.action=act; point=entry
        else send(entry.slot,entry.index,act) end
    end
end
function P.OrderInput(s,lang)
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
        elseif click then send(point.slot,point.index,point.action); clear() end
    elseif click and s.aim and s.aim>0 and s.slots[s.aim] then open(s,s.aim,lang) end
end
function P.OrderHint(s,lang,k)
    if point then
        local caption=point.action==3 and lang.point or lang.enemy
        draw.SimpleTextOutlined(P.orders[point.action]..'    /    '..caption..'    ·    '..lang.back,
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
function P.StartOrders(s,lang)
    hook.Add('Think',id,function() P.OrderInput(s,lang()) end)
    hook.Add('PlayerBindPress',id,function(_,_,_,code)
        if code==MOUSE_MIDDLE and (point or IsValid(ring) or (s.aim or 0)>0) then return true end
    end)
end
