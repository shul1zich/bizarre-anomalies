local S=BZ.Schultz
local C=S.C
include('bizarre/cl_schultz_hawk.lua')
include('bizarre/schultz/cl_blood.lua')
local state,layout,deadline
-- Only play on transitions in the reliable owner state, never predicted input.
local session=0
local channels={}
local function cue(path,volume)
    local current=session
    local function loaded(ch)
        if current~=session then
            if IsValid(ch) then ch:Stop() end
            return
        end
        if not IsValid(ch) then
            if path==C.cycleSound then surface.PlaySound(C.click) end
            return
        end
        channels[path]=ch
        ch:SetVolume(volume)
        ch:Play()
    end
    if sound and sound.PlayFile then sound.PlayFile(path,'noplay',loaded)
    else loaded(nil) end
end
local function reset()
    session=session+1
    for _,ch in pairs(channels) do if IsValid(ch) then ch:Stop() end end
    channels={}
    state=nil
    deadline=nil
    hook.Remove('Think','BZ.Schultz.Draw')
    S.ClearSight()
    S.Hawk(false)
end
local function aspect()
    if not state then return end
    net.Start('bz_schultz_aspect')
    net.WriteUInt(math.min(1023,math.floor(ScrW()/math.max(1,ScrH())*100+.5)),10)
    net.SendToServer()
end
hook.Add('OnScreenSizeChanged','BZ.Schultz',aspect)
-- Weapon selection can arrive a frame after the reliable owner packet.
-- Consume the event once, never change the normal predicted deploy speed.
local function finishDraw()
    local p=LocalPlayer()
    if state and deadline and CurTime()<deadline and IsValid(p) and p:Alive() then
        local w=p:GetActiveWeapon()
        if not IsValid(w) or w:GetClass()~=C.class then return end
        S.FinishDraw(w)
    end
    deadline=nil
    hook.Remove('Think','BZ.Schultz.Draw')
end
hook.Add('PreCleanupMap','BZ.Schultz',reset)
hook.Add('OnReloaded','BZ.Schultz',reset)
net.Receive('bz_schultz_state',function()
    local form=net.ReadUInt(3)
    if form==0 then reset(); return end
    local f=S.Forms[form]
    if not f then return end
    local s={form=form,choice=net.ReadUInt(3),cd={},drum={}}
    for _,id in ipairs(f.order) do s.cd[id]=net.ReadFloat() end
    s.mask=net.ReadUInt(6)
    s.quick=net.ReadBool()
    s.six=net.ReadBool()
    local instant=net.ReadBool()
    local notice=net.ReadString()
    if notice~='' then
        s.notice=notice; s.untilTime=CurTime()+1.25
    end
    if state and s.quick~=state.quick then s.pulse=CurTime()
    elseif state then s.pulse=state.pulse end
    s.bomb=net.ReadBool()
    for i=1,6 do s.drum[i]=net.ReadInt(3) end
    if state and s.choice~=state.choice then
        cue(C.cycleSound,.50)
        s.change=CurTime()
    elseif state then s.change=state.change end
    if s.six and state and not state.six and C.cues.sixCharge~='' then cue('sound/'..C.cues.sixCharge,.45) end
    local first=not state
    local _,n=S.Align(s.mask,s.drum,0)
    s.special=n
    state=s
    if first then aspect(); cue(C.grantSound,.35) end
    S.Hawk(true)
    if s.quick then deadline=nil end
    if instant then
        deadline=CurTime()+.45
        hook.Add('Think','BZ.Schultz.Draw',finishDraw)
        finishDraw()
    end
end)
net.Receive('bz_schultz_blood',function()
    if not state then return end
    local id,uid,ends=net.ReadUInt(8),net.ReadUInt(32),net.ReadFloat()
    if ends<=CurTime() then return end
    S.Reveal(id,uid,ends)
    if C.cues.blood~='' then cue('sound/'..C.cues.blood,.4) end
end)
net.Receive('bz_schultz_turn',function()
    local a=net.ReadAngle()
    if state and IsValid(LocalPlayer()) then LocalPlayer():SetEyeAngles(a) end
end)
local function send(id)
    if not state or not LocalPlayer():Alive() or gui.IsGameUIVisible() or vgui.CursorVisible() then return end
    net.Start('bz_schultz_'..id)
    net.SendToServer()
end
hook.Add('PlayerButtonDown','BZ.Schultz',function(p,b)
    if p==LocalPlayer() and b==MOUSE_MIDDLE and not game.SinglePlayer() and IsFirstTimePredicted() then send('cycle') end
end)
-- PlayerButtonDown is not predicted on the client in single player.
if game.SinglePlayer() then
    local down=false
    hook.Add('Think','BZ.Schultz.Middle',function()
        if not state then down=false; return end
        local held=input.IsMouseDown(MOUSE_MIDDLE)
        if held and not down then send('cycle') end
        down=held
    end)
end
concommand.Add('bz_schultz_cycle',function() send('cycle') end)
concommand.Add('bz_schultz_activate',function() send('activate') end)

local coal=Color(22,18,16,243)
local deep=Color(14,12,11,245)
local bronze=Color(168,115,66)
local rim=Color(98,69,42)
local sand=Color(249,218,162)
local muted=Color(208,178,139)
local ivory=Color(255,235,195)
local brass=Color(218,161,76)
local green=Color(178,199,144)
local function poly(points,c)
    draw.NoTexture()
    surface.SetDrawColor(c)
    surface.DrawPoly(points)
end
local function plate(x,y,w,h,r,c)
    poly({{x=x+r,y=y},{x=x+w-r,y=y},{x=x+w,y=y+r},{x=x+w,y=y+h-r},
        {x=x+w-r,y=y+h},{x=x+r,y=y+h},{x=x,y=y+h-r},{x=x,y=y+r}},c)
end
local circle={}
for i=1,36 do
    local a=math.rad(i*10)
    circle[i]={math.cos(a),math.sin(a)}
end
local function disk(x,y,r,c)
    -- Same centers and radii at this resolution. Reuse the polygons when
    -- changing chamber colors instead of allocating vertices every frame.
    local cache=layout.disks
    cache[x]=cache[x] or {}
    cache[x][y]=cache[x][y] or {}
    local pts=cache[x][y][r]
    if not pts then
        pts={}
        for i,v in ipairs(circle) do pts[i]={x=x+r*v[1],y=y+r*v[2]} end
        cache[x][y][r]=pts
    end
    poly(pts,c)
end
local function rect(x,y,w,h,c)
    surface.SetDrawColor(c)
    surface.DrawRect(x,y,w,h)
end
local function size()
    local width,height=ScrW(),ScrH()
    if layout and layout.width==width and layout.height==height then return layout end
    local scale=math.Clamp(math.min(width/1510,height/880),.72,1.48)
    scale=math.min(scale,width/410,height/260)
    local l={width=width,height=height,k=scale,disks={}}
    for _,item in ipairs({{'name',24,'Georgia',900},{'number',33,'Georgia',850},
        {'ability',19,'Roboto',900},{'label',15,'Roboto',700},{'small',13,'Roboto',600},
        {'tiny',11,'Roboto',700},{'symbol',23,'DejaVu Sans',700}}) do
        local id='BZ.S132.'..item[1]
        surface.CreateFont(id,{font=item[3],size=math.floor(item[2]*scale+.5),weight=item[4],antialias=true})
        l[item[1]]=id
    end
    layout=l
    return l
end
-- Every caption has a measured cell. Keep a gap even with a substituted
-- system font or a wide Cyrillic fallback.
local function field(str,x,y,w,h,font,col,right)
    local l=layout
    str=tostring(str)
    local id=l[font]
    surface.SetFont(id)
    local tw,th=surface.GetTextSize(str)
    if tw>w or th>h then
        id=l.tiny; surface.SetFont(id); tw,th=surface.GetTextSize(str)
    end
    if tw>w then
        local i=utf8.len(str)
        repeat
            i=i-1
            if i<1 then return end
            local sub=str:sub(1,utf8.offset(str,i+1)-1)..'…'
            tw,th=surface.GetTextSize(sub)
            if tw<=w then str=sub end
        until tw<=w
    end
    draw.SimpleText(str,id,math.floor(x+(right and w or 0)),math.floor(y+(h-th)*.5),col,
        right and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT,TEXT_ALIGN_TOP)
end
local ember=Color(227,124,70)
local function wheel(cx,cy,k,drum,mask,six)
    disk(cx,cy,50*k,deep)
    disk(cx,cy,48*k,bronze)
    disk(cx,cy,46*k,coal)
    disk(cx,cy,43*k,rim)
    disk(cx,cy,42*k,deep)
    for i=1,6 do
        local a=math.rad(i*60-150)
        local x,y=cx+math.cos(a)*29*k,cy+math.sin(a)*29*k
        disk(x,y,13*k,six and ember or S.Charged(mask,i) and ivory or rim)
        disk(x,y,11.6*k,deep)
        if drum[i]~=0 then
            local live=drum[i]==1
            disk(x,y,10*k,live and brass or rim)
            disk(x,y,8.5*k,live and bronze or coal)
            disk(x,y,7.6*k,live and sand or rim)
            disk(x,y,4.4*k,rim)
            disk(x,y,3.2*k,live and brass or deep)
        end
    end
    disk(cx,cy,12*k,rim); disk(cx,cy,10*k,coal); disk(cx,cy,5*k,bronze)
    rect(cx-3*k,cy-k,6*k,2*k,deep)
end
local function status(s,id,t)
    if id=='quick' then
        if s.rag then return 'RAGDOLL LOCKED',muted end
        if s.quick then return 'ACTIVE',green end
        return 'INACTIVE',muted
    end
    if id=='six' and s.special>0 or id=='ricochet' and s.six then return 'AMMO MODE CONFLICT',brass end
    if id=='six' and s.six then return 'CHARGED',ember end
    if s.six and id=='disarm' then return 'SIX IN ONE CHARGED',ember end
    local left=s.cd[id]-t
    if left>0 then return ('COOLDOWN  %.1fs'):format(left),muted end
    if id=='six' and S.Count(s.drum)~=6 then return 'FULL DRUM REQUIRED',brass end
    if id=='pipe' and s.bomb then return 'IN FLIGHT',sand end
    if id=='ricochet' and s.special>0 then
        return ('ACTIVE · %d SHOT%s'):format(s.special,s.special==1 and '' or 'S'),sand
    end
    if id~='pipe' and S.Count(s.drum)==0 then return 'RELOAD REQUIRED',brass end
    return 'READY',green
end
hook.Add('HUDPaint','BZ.Schultz',function()
    local s=state
    if not s or not LocalPlayer():Alive() then return end
    s.rag=BZ.Body(LocalPlayer())~=LocalPlayer()
    local l=size()
    local k=l.k
    local w,h=344*k,204*k
    local x,y=math.floor(l.width-w-24*k),math.floor(l.height*.46-h*.5)
    local f=S.Forms[s.form]
    local id=f.order[s.choice]
    local t=CurTime()
    local fade=math.Clamp((t-(s.change or -1))/.16,0,1)
    local slide=6*(1-fade)^2
    local function label(str,ax,ay,aw,ah,font,col,right)
        field(str,x+ax*k,y+ay*k,aw*k,ah*k,font,col,right)
    end
    plate(x+2*k,y+4*k,w,h,13*k,Color(0,0,0,112))
    plate(x,y,w,h,13*k,bronze)
    plate(x+k,y+k,w-2*k,h-2*k,12*k,coal)
    plate(x+5*k,y+5*k,w-10*k,h-10*k,10*k,rim)
    plate(x+6*k,y+6*k,w-12*k,h-12*k,9*k,coal)
    for i=1,18 do
        rect(x+(12+i*73%275)*k,y+(9+i*19%98)*k,(5+i%13)*k,1,Color(220,190,144,9))
    end
    wheel(x+64*k,y+69*k,k,s.drum,s.mask,s.six)
    label('SCHULTZ',123,11,135,28,'name',ivory)
    label(s.rag and 'RAGDOLL' or f.name,262,13,64,23,'label',bronze,true)
    rect(x+123*k,y+40*k,203*k,1,rim)
    label(S.Count(s.drum),123,42,27,36,'number',sand)
    label('/ 6',152,48,30,26,'label',muted)
    label('∞',185,44,33,31,'symbol',brass)
    disk(x+222*k,y+60*k,2.7*k,green)
    label(f.passive,229,48,96,24,'small',muted,true)
    local pulse=math.Clamp(1-(t-(s.pulse or -1))/.35,0,1)
    if pulse>0 then rect(x+120*k,y+78*k,209*k,22*k,Color(232,175,84,66*pulse)) end
    for i,slot in ipairs({'quick',s.six and 'six' or 'ricochet'}) do
        local value,col=status(s,slot,t)
        local y0=78+(i-1)*23
        label(f.names[slot],123,y0,85,21,'small',s.rag and slot=='quick' and bronze or muted)
        label(value,209,y0,117,21,'small',col,true)
    end
    plate(x+12*k,y+133*k,320*k,35*k,5*k,Color(72,46,26,252))
    rect(x+14*k,y+139*k,3*k,23*k,brass)
    label(f.names[id],26+slide,135,145,30,'ability',s.rag and id=='quick' and bronze or Color(255,230,182,155+100*fade))
    local value,col=status(s,id,t)
    label(value,178,136,143,28,'label',col,true)
    for i=1,#f.order do rect(x+(17+(i-1)*16)*k,y+182*k,12*k,3*k,i==s.choice and brass or rim) end
    if s.notice and t<s.untilTime then
        label(s.notice,103,172,220,22,'label',sand,true)
    else
        label('СКМ   ВЫБОР',101,172,92,22,'small',muted)
        label(s.rag and 'E ×2 — ПРИМЕНИТЬ' or 'E — ПРИМЕНИТЬ',196,172,127,22,'small',muted,true)
    end
end)
