local A=BZ.Axis
local id='BZ.Axis'
local con=CreateClientConVar('bz_axis_key',tostring(KEY_H),true,false,BZ.L('settings.bz_axis_key'),1,KEY_LAST)
local function vec() return Vector(net.ReadFloat(),net.ReadFloat(),net.ReadFloat()) end
local function drop(p)
    local s=A.owners[p]
    if not s then return end
    A.Restore(s)
    A.owners[p]=nil
    A.ClearFX(p)
    if p==LocalPlayer() then
        hook.Remove('Think',id)
        A.debug=false
        A.ClearView(s)
    end
end
local function send(reset)
    net.Start('bz_axis_intent'); net.WriteBool(reset); net.SendToServer()
end
local function inputFrame()
    local p=LocalPlayer()
    local s=A.owners[p]
    if not s then return end
    local t=CurTime()
    if not p:Alive() or p:InVehicle() or gui.IsGameUIVisible() or gui.IsConsoleVisible()
        or vgui.CursorVisible() or IsValid(vgui.GetKeyboardFocus()) or system.HasFocus()==false then
        s.key=nil; s.tap=nil; s.preview=nil; s.held=nil
        return
    end
    local down=input.IsKeyDown(con:GetInt())
    if down and not s.key then
        if s.tap and t<=s.tap then
            s.tap=nil; s.held=nil; send(true)
        else s.held=t end
    elseif not down and s.held then
        if t-s.held>=A.hold or s.preview then
            send(false); s.preview=nil
        else
            s.tap=t+A.double
        end
        s.held=nil
    end
    s.key=down
    if s.tap and t>=s.tap then s.tap=nil; send(false) end
    if IsValid(p.FakeRagdoll) then s.preview=nil; s.camera=nil end
    local preview=s.held and t-s.held>=A.hold and not IsValid(p.FakeRagdoll) and not s.paused
    if preview and not s.preview then A.Sound('preview'); s.preview=true; s.sample=0 end
    if (preview or A.debug) and t>=(s.sample or 0) then
        s.sample=t+.065
        s.plan,s.reason,s.hit=A.Select(s,p:EyeAngles():Forward(),t)
        if t<s.next or s.turn then s.reason='interval'; s.plan=nil end
    end
end
function A.Key()
    return string.upper(input.GetKeyName(con:GetInt()) or 'H')
end
net.Receive('bz_axis_state',function()
    local p=net.ReadEntity()
    if not IsValid(p) or not p:IsPlayer() then return end
    if not net.ReadBool() then drop(p); return end
    local s=A.owners[p] or A.New(p)
    A.owners[p]=s
    local previous=s.turn
    s.active=net.ReadBool(); s.paused=net.ReadBool(); s.duck=net.ReadBool()
    s.up=vec(); s.next=net.ReadFloat()
    if s.paused then s.paused=net.ReadFloat() end
    if net.ReadBool() then
        s.lo=vec(); s.hi=vec(); s.dl=vec(); s.dh=vec(); s.eye=vec(); s.lowEye=vec()
        s.radius=math.max(1,math.abs(s.lo.x),math.abs(s.lo.y),s.hi.x,s.hi.y)
    end
    s.turn=nil
    if net.ReadBool() then
        local from,to,axis=vec(),vec(),vec()
        local r=A.Turn(from,to,axis,net.ReadFloat())
        r.axis=axis; r.travel=net.ReadFloat()
        r.free=net.ReadBool(); r.duck=net.ReadBool()
        if net.ReadBool() then
            r.origin=vec(); r.target=vec(); r.feet=vec(); r.inertia=vec(); r.carry=vec()
            r.speed=net.ReadFloat(); r.distance=net.ReadFloat(); r.grounded=net.ReadBool()
            A.Frame(s,r)
        end
        s.turn=r
    end
    if not s.active then
        A.Restore(s)
        if previous and previous.free then A.ClearFX(p) end
        if p==LocalPlayer() then A.ClearView(s) end
    elseif p==LocalPlayer() then
        if not s.camera then s.camera=s.turn and s.turn.from or s.up end
        if previous and not s.turn then s.lastAxis=previous.axis end
    end
    if p==LocalPlayer() then hook.Add('Think',id,inputFrame) end
end)
net.Receive('bz_axis_debug',function() A.debug=net.ReadBool() end)
hook.Add('EntityRemoved',id,function(p) if A.owners[p] then drop(p) end end)
function A.Reset()
    for p in pairs(A.owners) do drop(p) end
end
hook.Add('PreCleanupMap',id,A.Reset)
hook.Add('OnReloaded',id,A.Reset)
include('bizarre/axis/cl_view.lua')
include('bizarre/axis/cl_effects.lua')
include('bizarre/axis/cl_hud.lua')
