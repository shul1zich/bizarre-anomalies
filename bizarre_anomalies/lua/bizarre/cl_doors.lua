-- Door-only feedback; hooks exist only during an active effect or explicit admin debug.
local debugID='BZ.Door.Debug'
local demonID='BZ.Door.Demon'
local palette={paradox=Color(174,123,238),hysteria=Color(93,220,138),hysteria_swing=Color(255,209,71),hysteria_falling=Color(255,153,69),booby_trap=Color(245,79,66),personal_space=Color(96,196,243),falling_door=Color(236,161,219),rejection=Color(255,246,170),demon=Color(202,67,113),respect=Color(164,210,182),dont_look=Color(120,130,220)}
local names={paradox='PARADOX',hysteria='HYSTERIA',hysteria_swing='HYSTERIA / SWING',hysteria_falling='HYSTERIA / FALLING',booby_trap='BOOBY TRAP',personal_space='PERSONAL SPACE',falling_door='FALLING DOOR',rejection='REJECTION',demon='DEMON',respect='RESPECT',dont_look="DON'T LOOK"}
local function clearDebug()
    hook.Remove('PostDrawTranslucentRenderables',debugID)
    hook.Remove('HUDPaint',debugID)
end
net.Receive(debugID,function()
    clearDebug()
    if not net.ReadBool() then return end
    local doors={}
    for i=1,net.ReadUInt(16) do
        local pos=net.ReadVector(); local kind=net.ReadString(); local width=net.ReadFloat(); local depth=net.ReadFloat(); local ang=net.ReadAngle()
        doors[i]={pos=pos,label=names[kind] or kind,color=palette[kind] or color_white,ang=ang,mins=Vector(-depth-2,-width,-40),maxs=Vector(depth+2,width,40)}
    end
    hook.Add('PostDrawTranslucentRenderables',debugID,function(depth,sky)
        if depth or sky then return end
        if not GetGlobalBool('BZ.Event.door_paradox',false) or not LocalPlayer():IsAdmin() then clearDebug(); return end
        cam.IgnoreZ(true)
        for _,d in ipairs(doors) do render.DrawWireframeBox(d.pos,d.ang,d.mins,d.maxs,d.color,true) end
        cam.IgnoreZ(false)
    end)
    hook.Add('HUDPaint',debugID,function()
        local p=LocalPlayer(); if not IsValid(p) then return end
        local origin=p:EyePos()
        for _,d in ipairs(doors) do
            local dist=origin:DistToSqr(d.pos)
            if dist<4000*4000 then
                local screen=d.pos:ToScreen()
                if screen.visible and screen.x>=0 and screen.x<=ScrW() and screen.y>=0 and screen.y<=ScrH() then
                    draw.SimpleTextOutlined(d.label,'DermaDefaultBold',screen.x,screen.y,d.color,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,color_black)
                end
            end
        end
        draw.SimpleTextOutlined('DOOR PARADOX  /  '..#doors..' doors  /  bz_doors_visualize','DermaDefaultBold',20,20,color_white,TEXT_ALIGN_LEFT,TEXT_ALIGN_TOP,1,color_black)
    end)
end)
local finish=0
local function clearDemon() hook.Remove('RenderScreenspaceEffects',demonID) end
net.Receive(demonID,function()
    finish=RealTime()+2.8
    hook.Add('RenderScreenspaceEffects',demonID,function()
        local p=LocalPlayer(); local remaining=finish-RealTime()
        if remaining<=0 or not IsValid(p) or not p:Alive() then clearDemon(); return end
        local a=math.Clamp(remaining/2.8,0,1)^1.5
        DrawColorModify({['$pp_colour_addr']=0.18*a,['$pp_colour_addg']=0,['$pp_colour_addb']=0,
            ['$pp_colour_brightness']=-0.16*a,['$pp_colour_contrast']=1-0.25*a,['$pp_colour_colour']=1-0.8*a,
            ['$pp_colour_mulr']=0.35*a,['$pp_colour_mulg']=0,['$pp_colour_mulb']=0})
        DrawMotionBlur(0.13,0.5*a,0.015)
    end)
end)

-- Raw input, not a second camera renderer. Z-City's own mouse pipeline consumes the
-- modified deltas; movement is inverted once, before the command is sent to server.
local invertID='BZ.Door.Invert'
local function clearInvert()
    hook.Remove('HG.InputMouseApply',invertID)
    hook.Remove('CreateMove',invertID)
end
clearInvert()
net.Receive(invertID,function()
    clearInvert()
    if not net.ReadBool() then return end
    local function active()
        local p=LocalPlayer()
        return IsValid(p) and p:Alive() and not p:InVehicle() and not p:GetNWBool('BZ.Puppet.Busy',false)
    end
    hook.Add('HG.InputMouseApply',invertID,function(tbl)
        if active() then tbl.x=-tbl.x; tbl.y=-tbl.y end
    end)
    hook.Add('CreateMove',invertID,function(cmd)
        if not active() then return end
        cmd:SetForwardMove(-cmd:GetForwardMove()); cmd:SetSideMove(-cmd:GetSideMove())
        local f,b,l,r=cmd:KeyDown(IN_FORWARD),cmd:KeyDown(IN_BACK),cmd:KeyDown(IN_MOVELEFT),cmd:KeyDown(IN_MOVERIGHT)
        cmd:RemoveKey(IN_FORWARD); cmd:RemoveKey(IN_BACK); cmd:RemoveKey(IN_MOVELEFT); cmd:RemoveKey(IN_MOVERIGHT)
        if f then cmd:AddKey(IN_BACK) end; if b then cmd:AddKey(IN_FORWARD) end
        if l then cmd:AddKey(IN_MOVERIGHT) end; if r then cmd:AddKey(IN_MOVELEFT) end
    end)
end)
