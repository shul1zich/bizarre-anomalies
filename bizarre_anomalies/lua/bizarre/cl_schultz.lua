local S=BZ.Schultz
local C=S.C
local state,menu
local brass,ghosts={},{}
local key=CreateClientConVar('bz_schultz_key',tostring(KEY_G),true,false,'SCHULTZ menu (ButtonCode)',0,159)
local sand,bronze,ash,ink=Color(250,220,165),Color(186,128,73),Color(159,133,109),Color(28,18,14,231)
local ivory=Color(255,244,211)
local roman={'I','II','III','IV','V','VI'}
surface.CreateFont('BZ.S.West',{font='Georgia',size=22,weight=900})
surface.CreateFont('BZ.S.Small',{font='Roboto',size=14,weight=650})
local function close()
    if IsValid(menu) then menu:Remove() end
    menu=nil
end
local function reset()
    for _,g in pairs(ghosts) do if IsValid(g.model) then g.model:Remove() end end
    state=nil; brass={}; ghosts={}; close()
end
hook.Add('PreCleanupMap','BZ.Schultz',reset)
hook.Add('OnReloaded','BZ.Schultz',reset)
net.Receive('bz_schultz_state',function()
    local stage,cue=net.ReadUInt(3),net.ReadString()
    if C.sounds[cue] then
        local path='schultz/'..cue..'.wav'
        surface.PlaySound(file.Exists('sound/'..path,'GAME') and path or C.sounds[cue])
    end
    if stage==0 then state=nil; close(); return end
    local s={stage=stage,cd={},pulse=state and state.pulse}
    for _,id in ipairs(C.order) do s.cd[id]=net.ReadFloat() end
    s.final=net.ReadFloat(); s.disarm=net.ReadBool(); s.bomb=net.ReadBool()
    s.sectors=net.ReadUInt(8); s.deadline=net.ReadFloat(); s.goals=net.ReadUInt(3); s.count=net.ReadUInt(3)
    if cue=='last' or cue=='swap' or cue=='unlock' then s.pulse=CurTime()+.34 end
    if not state or stage~=state.stage or s.final>0 or s.count>0 then close() end
    state=s
end)
net.Receive('bz_schultz_turn',function()
    local a=net.ReadAngle()
    if state and IsValid(LocalPlayer()) then LocalPlayer():SetEyeAngles(a) end
end)
net.Receive('bz_schultz_brass',function()
    local id,n=net.ReadUInt(16),net.ReadUInt(3)
    if n==0 then brass[id]=nil; return end
    local v={deadline=net.ReadFloat()}
    for i=1,n do v[i]=net.ReadVector() end
    brass[id]=v
end)
net.Receive('bz_schultz_ghost',function()
    local rag,goal,at=net.ReadEntity(),net.ReadVector(),net.ReadFloat()
    if not IsValid(rag) or ghosts[rag] or at+.22<=CurTime() then return end
    local def=weapons.GetStored('weapon_revolver2')
    local model=def and ClientsideModel(def.WorldModel,RENDERGROUP_OPAQUE)
    if not IsValid(model) then return end
    model:SetNoDraw(true)
    ghosts[rag]={goal=goal,at=at,model=model,bone=rag:LookupBone('ValveBiped.Bip01_R_Hand')}
end)
hook.Add('Think','BZ.Schultz.Ghosts',function()
    for rag,g in pairs(ghosts) do
        if not IsValid(rag) or CurTime()>g.at+.22 or not IsValid(g.model) then
            if IsValid(g.model) then g.model:Remove() end
            ghosts[rag]=nil
        end
    end
end)
local glow=Material('sprites/light_glow02_add')
hook.Add('PostDrawTranslucentRenderables','BZ.Schultz',function(depth,sky)
    if depth or sky then return end
    for rag,g in pairs(ghosts) do
        local m=IsValid(rag) and g.bone and rag:GetBoneMatrix(g.bone)
        if m and IsValid(g.model) then
            local pt=m:GetTranslation()
            local ang=(g.goal-pt):Angle()
            ang.p=ang.p+math.Clamp((g.at-CurTime())/.24,0,1)*37
            g.model:SetPos(pt); g.model:SetAngles(ang)
            g.model:SetupBones(); g.model:DrawModel()
        end
    end
    if not next(brass) then return end
    for id,v in pairs(brass) do
        if v.deadline<CurTime() then brass[id]=nil
        else
            render.SetMaterial(glow)
            for _,pt in ipairs(v) do
                render.DrawSprite(pt,7,7,bronze)
                render.DrawSphere(pt,.58,8,6,ivory)
            end
        end
    end
end)
local function text(str,x,y,col,align,font)
    draw.SimpleText(str,font or 'BZ.S.Small',x,y,col or sand,align or TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
end
local function line(x,y,w)
    surface.SetDrawColor(bronze)
    surface.DrawRect(x,y,w,1)
end
local function status(id)
    if id=='disarm' and state.disarm then return 'ВЗВЕДЁН' end
    if id=='pipe' and state.bomb then return 'В ПОЛЁТЕ' end
    local left=state.cd[id]-CurTime()
    return left>0 and math.ceil(left)..' с' or 'ГОТОВ'
end
local function toggle()
    if IsValid(menu) then close(); return end
    if not state or state.stage<3 or state.final>0 or state.count>0 or not LocalPlayer():Alive() then return end
    menu=vgui.Create('DPanel')
    menu:SetSize(304,46+math.min(3,state.stage-2)*40)
    menu:Center(); menu:MakePopup(); menu:SetKeyboardInputEnabled(false)
    menu.Paint=function(_,w,h)
        draw.RoundedBox(5,0,0,w,h,ink)
        line(12,33,w-24)
        text('SCHULTZ    /    ПРИЁМЫ',16,18)
        text('×',w-19,17,bronze,TEXT_ALIGN_CENTER,'BZ.S.West')
    end
    menu.OnMousePressed=close
    for i=4,6 do
        local id=C.order[i]
        if C.unlock[id]<=state.stage then
            local b=vgui.Create('DButton',menu)
            b:SetText(''); b:SetSize(280,36); b:SetPos(12,39+(i-4)*40)
            b.Paint=function(self,w,h)
                if self:IsHovered() then draw.RoundedBox(3,0,0,w,h,Color(106,62,32,220)) end
                text(C.names[id],6,18,ivory); text(status(id),w-6,18,bronze,TEXT_ALIGN_RIGHT)
            end
            b.DoClick=function()
                net.Start('bz_schultz_use'); net.WriteUInt(i,3); net.SendToServer()
                close()
            end
        end
    end
end
concommand.Add('bz_schultz_menu',toggle)
hook.Add('PlayerButtonDown','BZ.Schultz',function(p,b)
    if state and p==LocalPlayer() and b==key:GetInt() and IsFirstTimePredicted() then toggle() end
end)
hook.Add('CreateMove','BZ.Schultz',function(cmd)
    if not state then return end
    if state.final>0 then
        cmd:RemoveKey(IN_RELOAD)
        local w=LocalPlayer():GetWeapon(C.class)
        if IsValid(w) and w.reload then w.reload=nil; w.countevent=nil end
    end
    -- Do not strip curtain mouse buttons here. The server needs their edges.
end)
local function disk(x,y,r,col)
    local verts={}
    for i=0,23 do
        local a=i*math.pi/12
        verts[#verts+1]={x=x+r*math.cos(a),y=y+r*math.sin(a)}
    end
    draw.NoTexture()
    surface.SetDrawColor(col)
    surface.DrawPoly(verts)
end
hook.Add('HUDPaint','BZ.Schultz',function()
    local s=state
    if not s then return end
    local p=LocalPlayer()
    if not p:Alive() then close(); return end
    local t=CurTime()
    local x,y=ScrW()-352,math.floor(ScrH()*.51)
    local rows=math.min(s.stage+((s.stage>=3) and 1 or 0),6)
    draw.RoundedBox(5,x,y,330,107+rows*16,ink)
    line(x+8,y+5,314)
    disk(x+49,y+49,38,bronze); disk(x+49,y+49,36,ink)
    for i=1,6 do
        local a=math.rad(i*60-150)
        local cx,cy=x+49+math.cos(a)*25,y+49+math.sin(a)*25
        disk(cx,cy,9,bronze)
        disk(cx,cy,7,i<s.stage and ink or sand)
        disk(cx,cy,3,i<s.stage and ash or bronze)
        if i<s.stage then disk(cx,cy,2,ink) end
    end
    text(7-s.stage,x+49,y+49,ivory,TEXT_ALIGN_CENTER,'BZ.S.West')
    text('ЖИЗНИ',x+49,y+99,ash,TEXT_ALIGN_CENTER)
    text('SCHULTZ   '..roman[s.stage],x+102,y+23,sand,nil,'BZ.S.West')
    local w=p:GetWeapon(C.class)
    text('ПАТРОНЫ   '..(IsValid(w) and math.max(0,w:Clip1()) or '–')..' / 6',x+103,y+45,ivory)
    local marks={}
    for i=0,7 do
        if bit.band(s.sectors,bit.lshift(1,i))~=0 then
            local index=math.floor((i*45-p:EyeAngles().y)/45+.5)%8+1
            marks[#marks+1]=({'↑','↖','←','↙','↓','↘','→','↗'})[index]
        end
    end
    text('VENDETTA   '..(#marks>0 and table.concat(marks,' ') or '—'),x+103,y+64,bronze)
    if s.stage>=3 then text('['..string.upper(input.GetKeyName(key:GetInt()) or '?')..']   ПРИЁМЫ',x+103,y+83,ash) end
    line(x+102,y+95,216)
    for i,id in ipairs(C.order) do
        if C.unlock[id]<=s.stage then
            text(C.names[id],x+14,y+91+i*16,sand)
            text(status(id),x+314,y+91+i*16,ash,TEXT_ALIGN_RIGHT)
        end
    end
    local msg
    if s.final>0 then msg=('DEATH CAN WAIT    %.1f'):format(math.max(0,s.final-t))
    elseif s.count>0 then
        msg=('ЛКМ   %d / %d      ПКМ   ЗАЛП      %.1f'):format(s.goals,s.count,math.max(0,s.deadline-t))
    end
    if msg then
        draw.RoundedBox(3,ScrW()/2-180,ScrH()*.68-20,360,40,ink)
        text(msg,ScrW()/2,ScrH()*.68,ivory,TEXT_ALIGN_CENTER,'BZ.S.West')
    end
    if (s.pulse or 0)>t then
        surface.SetDrawColor(224,149,76,(s.pulse-t)*85)
        surface.DrawRect(0,0,ScrW(),ScrH())
    end
end)
