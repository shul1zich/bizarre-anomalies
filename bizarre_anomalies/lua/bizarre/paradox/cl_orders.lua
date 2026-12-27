-- Centre click / RMB cancels. A second wheel click designates the world
-- point or person, leaving both weapon buttons out of targeting.
local P=BZ.Paradox
local ring,point,held,back
local id='BZ.Parallel.Orders'
local ink,rose,cream=Color(22,14,35,244),Color(242,164,193),Color(250,229,199)
-- A depth-tested chevron on the hit plane. Smooth only small movements
-- across one face so the pointer never drifts across door frames.
local marker,chevron
local function removeMarker()
    if not marker then return end
    marker=nil
    hook.Remove('PostDrawTranslucentRenderables',id)
end
local function fadeMarker(confirm)
    if not marker or marker.finish then return end
    marker.finish=RealTime()+(confirm and .43 or .19)
end
local function drawMarker(depth,sky,sky3D)
    if depth or sky or sky3D or not marker then return end
    local m,t=marker,RealTime()
    if m.finish and t>=m.finish then removeMarker(); return end
    local f=math.min(1,(t-m.start)/.09,m.finish and (m.finish-t)/.19 or 1)
    local alpha=f*f*(3-2*f)
    local normal=m.normal
    local v=m.forward
    local side=normal:Cross(v)
    local k=m.size
    local tip=m.pos+normal*.55+v*(k*.36)
    local right,left=tip+side*k-v*k,tip-side*k-v*k
    chevron=chevron or CreateMaterial('bz_pp_waypoint','UnlitGeneric',{
        ['$basetexture']='vgui/white',['$vertexcolor']='1',['$vertexalpha']='1',
        ['$nocull']='1',['$translucent']='1',['$ignorez']='0'
    })
    render.SetMaterial(chevron)
    local function stroke(width,col)
        local d=v*(width*k)
        render.DrawQuad(left,tip,tip-d,left-d,col)
        render.DrawQuad(tip,right,right-d,tip-d,col)
    end
    stroke(.53,Color(25,17,42,197*alpha))
    tip=tip+normal*.06
    stroke(.36,Color(170,134,225,230*alpha))
    tip=tip+normal*.06
    stroke(.19,Color(249,242,255,255*alpha))
end
local function updateMarker(s,p)
    local src=BZ.Body(p)==p and p:EyePos() or s.aimFrom or p:EyePos()
    local tr,door=P.MoveRay(p,s.slots,src)
    if not tr then fadeMarker(); return end
    local t,n,pos=RealTime(),tr.HitNormal,tr.HitPos
    local m=marker
    if not m or m.finish then
        m={start=t}; marker=m
        hook.Add('PostDrawTranslucentRenderables',id,drawMarker)
    elseif tr.Entity==m.entity and n:Dot(m.normal)>.999 and pos:DistToSqr(m.pos)<10^2 then
        local shift=m.pos-pos
        pos=pos+(shift-n*shift:Dot(n))*math.exp(-65*(t-m.last))
    end
    local forward=n.z<.65 and Vector(0,0,-1) or Angle(0,p:EyeAngles().y,0):Forward()
    m.forward=(forward-n*forward:Dot(n)):GetNormalized()
    m.size=math.Clamp(src:Distance(pos)*.013,3.8,14)
    m.last=t; m.pos=pos; m.normal=n; m.entity=tr.Entity
    m.index=door and door:EntIndex() or 0
    return m
end
local function send(item,action,hit)
    net.Start('bz_pp_order')
    net.WriteUInt(item.slot,2); net.WriteUInt(item.index,16); net.WriteUInt(item.serial,16); net.WriteUInt(action,4)
    if hit then
        net.WriteFloat(hit.pos.x); net.WriteFloat(hit.pos.y); net.WriteFloat(hit.pos.z)
        net.WriteUInt(hit.index,16)
    end
    net.SendToServer()
end
local function current(s,item)
    local x=s.slots[item.slot]
    return not s.suppressed and x and x.id==item.index and x.serial==item.serial
end
local function clear()
    fadeMarker()
    if IsValid(ring) then ring:Remove() end
    ring=nil; point=nil
end
function P.OrdersOpen() return IsValid(ring) end

-- All distances are in the same design space for drawing and hit testing.
-- Clockwise from the right. HOLD and the three MIMIC profiles share a branch.
local sectors={6,4,3,1}
local modes={2,11,6,12}
local orbit={}
for i,id in ipairs(sectors) do
    local angle=(i-1)*90
    orbit[i]={id=id,angle=angle,x=math.cos(math.rad(angle)),y=math.sin(math.rad(angle))}
end
local tiles={}
local fontScale
local function prepare(k)
    if not tiles.core then
        for _,asset in ipairs({'orbit','core','glyphs','tab','focus'}) do
            tiles[asset]=Material('bizarre_anomalies/paradox/orders_'..asset..'.png','smooth mips')
        end
    end
    if fontScale==k then return end
    fontScale=k
    for name,size in pairs({Order=19,Caption=16,Mark=14,Life=21}) do
        surface.CreateFont('PP.'..name,{font='Roboto',size=math.max(11,math.Round(k*size)),
            extended=true,weight=name=='Caption' and 600 or 900})
    end
end
local milk=Color(250,247,239)
local iris=Color(204,182,242)
local mid=TEXT_ALIGN_CENTER
local function ease(t)
    t=math.Clamp(t,0,1)
    return t*t*(3-2*t)
end
local function branchX(i) return (i==1 or i==4) and 338 or 358 end
local function branchY(i) return (i-2.5)*67 end
local function open(s,slot)
    local pane=vgui.Create('DPanel')
    ring=pane
    local entry={slot=slot,index=s.slots[slot].id,serial=s.slots[slot].serial}
    local inv=s.slots[slot].inv
    local k,cx,cy,width,height
    local function layout()
        local w,h=ScrW(),ScrH()
        width,height=w,h
        k=math.min(w/990,h/766,1.65)
        cx,cy=math.floor(w/2),math.floor(h/2-12*k)
        pane:SetSize(w,h)
        prepare(k)
    end
    layout()
    pane:MakePopup(); pane:SetKeyboardInputEnabled(false)
    input.SetCursorPos(cx,cy)
    local birth=RealTime()
    local last,untilTime,spread=birth,0,0
    local branch,returning=false,false
    local heat={}
    local function hover(t)
        local x,y=(gui.MouseX()-cx)/k,(gui.MouseY()-cy)/k
        local ax=math.abs(x)
        if inv then
            if ax<110 and math.abs(y-146)<=26 then return P.dismiss end
            return
        end
        local d=x*x+y*y
        local sector
        if d>=106^2 and d<=232^2 then
            sector=sectors[math.floor(math.atan2(y,x)/math.rad(90)+.5)%4+1]
        end
        if sector~=6 then returning=false end
        if sector==6 and not returning then
            branch=true; untilTime=t+.16
        end
        if branch then
            -- Accept diagonal travel and the gaps between moving tabs.
            if x>=177 and x<=471 and math.abs(y)<=144 and (not sector or sector==6) then
                untilTime=t+.16
                for i,op in ipairs(modes) do
                    if math.abs(x-branchX(i))<=108 and math.abs(y-branchY(i))<=30 then
                        return op,i
                    end
                end
            elseif t>=untilTime or sector and sector~=6 then
                branch=false
            end
        end
        if ax>4 and ax<=208 then
            if math.abs(y+268)<=26 then return x<0 and P.frag or P.flash end
            if math.abs(y-268)<=26 then return x<0 and P.replace or P.dismiss end
        end
        return sector
    end
    local function text(str,x,y,width,font,col)
        BZ.DrawLabel(width*k,str,'PP.'..font,math.Round(cx+x*k),math.Round(cy+y*k),col,mid,mid)
    end
    local function glyph(n,x,y,sz,color)
        local u,v=(n-1)%4*.25,math.floor((n-1)/4)*.25
        surface.SetMaterial(tiles.glyphs)
        surface.SetDrawColor(color)
        surface.DrawTexturedRectUV(cx+(x-sz/2)*k,cy+(y-sz/2)*k,sz*k,sz*k,u,v,u+.25,v+.25)
    end
    local function image(mat,x,y,w,h)
        surface.SetMaterial(mat)
        surface.DrawTexturedRectUV(cx+(x-w*.5)*k,cy+(y-h*.5)*k,w*k,h*k,0,0,1,1)
    end
    local function info(x,lang)
        surface.SetDrawColor(255,255,255,251)
        image(tiles.core,0,0,216,216)
        text(inv and 'PARALLEL INVASION' or 'DEAD DOUBLE   /   0'..slot,0,-1,167,'Caption',milk)
        local mode=x.order==6 and lang['mode'..x.mode] or lang['order'..x.order]
        text(inv and lang.immortal or mode,0,21,155,'Order',iris)
        if inv then glyph(16,0,53,43,milk); return end
        local hp=math.Clamp(x.hp/P.C.double.hp,0,1)
        local tint=hp<.34 and rose or milk
        text(x.hp..lang.health,0,46,120,'Life',tint)
        surface.SetDrawColor(83,76,98,255)
        surface.DrawRect(cx-55*k,cy+63*k,110*k,4*k)
        surface.SetDrawColor(tint)
        surface.DrawRect(cx-55*k,cy+63*k,110*k*hp,4*k)
    end
    local function tab(op,x,y,w,h,name,chosen,fade)
        local v=heat[op] or 0
        local selected=chosen and 1 or 0
        local alpha=math.floor(255*fade)
        if alpha==0 then return end
        surface.SetDrawColor(49+v*27+selected*60,47+v*20+selected*44,63+v*40+selected*83,alpha)
        image(tiles.tab,x,y,w,h)
        local inkCol=op==P.dismiss and rose or (chosen or v>.5) and milk or iris
        local left=x-w*.5+30
        local label=milk
        if alpha<255 then
            inkCol=Color(inkCol.r,inkCol.g,inkCol.b,alpha)
            label=Color(milk.r,milk.g,milk.b,alpha)
        end
        glyph(op==6 and 13 or op,left+v*2,y,32,inkCol)
        text(name,x+(chosen and 4 or 15)+v*2,y,w-(chosen and 88 or 66),'Caption',label)
        if chosen then glyph(14,x+w*.5-25,y,17,label) end
    end
    function pane:Paint()
        if not current(s,entry) then clear(); return end
        if width~=ScrW() or height~=ScrH() then layout() end
        local lang=BZ.Words('pp')
        local x=s.slots[slot]
        local t=RealTime()
        local dt=math.min(.1,t-last)
        last=t
        local hot,row=hover(t)
        local loaded=(x.grenade or 0)>0
        if loaded and (hot==P.frag or hot==P.flash) then hot=nil end
        spread=math.Approach(spread,branch and 1 or 0,dt*(branch and 5.8 or 7.5))
        local button=hot==6 and not row and 0 or hot
        for i=0,12 do
            heat[i]=math.Approach(heat[i] or 0,i==button and 1 or 0,dt*9)
        end
        self:SetAlpha(255*ease((t-birth)/.14))
        if inv then
            info(x,lang)
            tab(P.dismiss,0,146,224,56,lang.hunt,false,1)
            text(lang.back,0,194,225,'Caption',milk)
            return
        end
        local grouped=x.order==2 or x.order==6
        local profile=x.order==2 and lang.order2 or lang['mode'..x.mode]
        surface.SetDrawColor(255,255,255,245)
        image(tiles.orbit,0,0,512,512)
        for _,item in ipairs(orbit) do
            local op=item.id
            local active=op==x.order or op==6 and grouped
            local hoverValue=op==6 and math.max(heat[0],spread*.44) or heat[op]
            local h=ease(hoverValue)
            local ux,uy=item.x,item.y
            if active or h>0 then
                surface.SetMaterial(tiles.focus)
                surface.SetDrawColor(149+34*h,113+30*h,213+14*h,(active and 155 or 0)+76*h)
                surface.DrawTexturedRectRotated(cx+ux*160*k,cy+uy*160*k,192*k,336*k,-item.angle)
            end
            local d=165+2*h
            local px,py=d*ux,d*uy
            local tone=(active or h>.2) and milk or iris
            glyph(op,px,py-(op==6 and 19 or 12),43+h*4,tone)
            text(lang['order'..op],px,py+(op==6 and 16 or 24),op==6 and 98 or 114,'Order',milk)
            if op==6 then
                glyph(15,211+4*h,0,17,milk)
                if grouped then text(profile,px,py+37,103,'Mark',milk) end
            end
            if active then glyph(14,ux*209+uy*32,op==6 and -35 or uy*200,17,milk) end
        end
        info(x,lang)
        if loaded then
            local frag=x.grenade==1
            tab(frag and P.frag or P.flash,0,-268,288,56,lang.carrying..(frag and lang.frag or lang.flash),true,1)
        else
            tab(P.frag,-105,-268,206,56,lang.giveFrag,false,1)
            tab(P.flash,105,-268,206,56,lang.giveFlash,false,1)
        end
        tab(P.replace,-105,268,206,56,lang.replace,false,1)
        tab(P.dismiss,105,268,206,56,lang.remove,false,1)
        if spread>0 then
            for i,op in ipairs(modes) do
                local value=ease((spread-(i-1)*.055)/.835)
                local chosen=op==2 and x.order==2 or x.order==6 and x.mode==P.variants[op]
                local name=op==2 and lang.order2 or lang['mode'..P.variants[op]]
                tab(op,branchX(i)-14*(1-value),branchY(i),221,64,name,chosen,value)
            end
        end
        local tip
        if row and hot~=2 then tip=lang['hint'..P.variants[hot]]
        elseif hot and hot<=6 then tip=lang['help'..hot] end
        local backText=branch and lang.returnToWheel or lang.back
        local caption=tip and tip..'    /    '..backText or backText
        draw.SimpleTextOutlined(caption,'PP.Caption',cx,cy+320*k,milk,mid,mid,1,ink)
    end
    function pane:OnMousePressed(key)
        if key~=MOUSE_LEFT and key~=MOUSE_RIGHT then return end
        if not current(s,entry) then clear(); return end
        local op,row=hover(RealTime())
        if branch and key==MOUSE_RIGHT then
            branch=false; returning=true
            return
        end
        if op==6 and not row and key==MOUSE_LEFT then
            branch=true; returning=false; untilTime=RealTime()+.2
            return
        end
        if (op==P.frag or op==P.flash) and (s.slots[slot].grenade or 0)>0 and key==MOUSE_LEFT then return end
        clear()
        if not op or key~=MOUSE_LEFT or not current(s,entry) then return end
        -- A short release at the pointer does not delay the command.
        -- The slot pulses separately, only when its server state changes.
        s.press={x=gui.MouseX(),y=gui.MouseY(),time=RealTime(),k=k,icon=op==6 and 13 or op}
        if op>=3 and op<=4 then
            entry.action=op; point=entry
        else send(entry,op) end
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
        if close then clear(); return end
        local hit=point.action==3 and updateMarker(s,p)
        if click and (point.action~=3 or hit) then
            send(point,point.action,hit)
            fadeMarker(true); clear()
        end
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
    local p=s.press
    if p then
        local f=(RealTime()-p.time)/.18
        if f>=1 or s.suppressed then s.press=nil
        else
            local r=(13+23*ease(f))*p.k
            surface.SetMaterial(tiles.glyphs)
            surface.SetDrawColor(232,222,255,210*(1-f))
            local u,v=(p.icon-1)%4*.25,math.floor((p.icon-1)/4)*.25
            surface.DrawTexturedRectUV(p.x-r/2,p.y-r/2,r,r,u,v,u+.25,v+.25)
        end
    end
    acquisition(s,k)
    if point then
        local caption=point.action==3 and (marker and not marker.finish and marker.index>0 and lang.kickDoor or lang.point) or lang.enemy
        draw.SimpleTextOutlined(lang['order'..point.action]..'    /    '..caption..'    ·    '..lang.back,
            'PP.Value',ScrW()*.5,ScrH()*.61,cream,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,ink)
    elseif s.aim and s.aim>0 and not IsValid(ring) then
        draw.SimpleTextOutlined(lang.orders,'PP.Text',ScrW()*.5,ScrH()*.5+40*k,rose,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,ink)
    end
end
function P.StopOrders()
    clear(); removeMarker(); held=nil; back=nil
    hook.Remove('Think',id)
    hook.Remove('PlayerBindPress',id)
end
function P.StartOrders(s)
    hook.Add('Think',id,function() P.OrderInput(s) end)
    hook.Add('PlayerBindPress',id,function(p,bind,pressed,code)
        if bind=='+use' then P.RescueBind(p,pressed) end
        if code==MOUSE_MIDDLE and (point or IsValid(ring) or (s.aim or 0)>0) then return true end
    end)
end
