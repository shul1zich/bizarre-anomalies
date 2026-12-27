local A=BZ.Axis
local id='BZ.Axis'
local con=CreateClientConVar('bz_axis_key',tostring(KEY_O),true,false,BZ.L('settings.bz_axis_key'),1,KEY_LAST)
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
function A.Key()
    return string.upper(input.GetKeyName(con:GetInt()) or 'O')
end
function A.ClaimsKey(k)
    return A.owners[LocalPlayer()]~=nil and k==con:GetInt()
end
local function toggle()
    local p=LocalPlayer()
    if not A.owners[p] or not p:Alive() or p:InVehicle() then return end
    net.Start('bz_axis_intent'); net.SendToServer()
end
concommand.Add('bz_axis_toggle',toggle)
local function inputFrame()
    local p=LocalPlayer()
    local s=A.owners[p]
    if not s then return end
    if s.verify and CurTime()>=s.verify then
        net.Start('bz_axis_verify'); net.SendToServer()
        s.verify=nil
    end
    if IsValid(p.FakeRagdoll) then s.camera=nil end
    local k=con:GetInt()
    local down=input.IsKeyDown(k)
    if down and not s.key and p:Alive() and not p:InVehicle() and not gui.IsGameUIVisible()
        and not gui.IsConsoleVisible() and not vgui.CursorVisible() and not IsValid(vgui.GetKeyboardFocus())
        and not (chat and chat.IsChatOpen and chat.IsChatOpen()) and system.HasFocus()~=false then
        local bind=input.LookupKeyBinding(k)
        -- A console bind, if present, sends the command itself. Never bind,
        -- unbind, or execute another player's command string here.
        if not bind or bind=='' then toggle()
        elseif bind~='bz_axis_toggle' and s.warnKey~=k then
            chat.AddText(BZ.L('axis.bind')); s.warnKey=k
        end
    end
    s.key=down
end
local function readTurn()
    if not net.ReadBool() then return end
    local from,to,axis=vec(),vec(),vec()
    local r=A.Turn(from,to,axis,net.ReadFloat())
    r.axis=axis; r.duration=net.ReadFloat()
    r.free=net.ReadBool(); r.duck=net.ReadBool()
    r.outer=net.ReadBool(); r.catch=net.ReadBool()
    r.reverse=net.ReadBool()
    if net.ReadBool() then r.hold=net.ReadFloat() end
    if net.ReadBool() then
        r.origin=vec(); r.contact=vec(); r.carry=vec(); r.drift=vec(); r.exit=vec()
        r.base=game.GetWorld()
        if r.outer then r.edge=vec(); r.forward=A.Flat(r.to,r.from)
        elseif not r.catch then
            r.forward=vec(); r.height=net.ReadFloat(); r.radius=net.ReadFloat()
            r.curve=r.from:Dot(r.to)>.90
        end
    end
    return r
end
local function predicted(s,r)
    if not r or r.free or not r.origin or not s.history then return false end
    -- A packet acknowledging an earlier corner must not pull the camera
    -- back to it, especially on a chain of narrow facets.
    local dt=engine.TickInterval()
    local index=math.floor(r.start/dt+.5)
    for k=0,math.min(95,math.ceil(.35/dt)) do
        local h=s.history[(index+k)%96]
        local q=h and h[3]
        if q and q.origin and (q.hold~=nil)==(r.hold~=nil) and (q.reverse==true)==r.reverse
            and math.abs(q.start-r.start)<.35 and q.to:Dot(r.to)>.9999
            and q.origin:DistToSqr(r.origin)<36 and math.abs(q.duration-r.duration)<.035 then return true end
    end
end
net.Receive('bz_axis_state',function()
    local p=net.ReadEntity()
    if not IsValid(p) or not p:IsPlayer() then return end
    if not net.ReadBool() then drop(p); return end
    local s=A.owners[p] or A.New(p)
    A.owners[p]=s
    local previous=s.turn
    local active,paused,duck=net.ReadBool(),net.ReadBool(),net.ReadBool()
    local up=vec()
    if paused then paused=net.ReadFloat() end
    if net.ReadBool() then
        s.lo=vec(); s.hi=vec(); s.dl=vec(); s.dh=vec(); s.eye=vec(); s.lowEye=vec()
        s.radius=math.max(1,math.abs(s.lo.x),math.abs(s.lo.y),s.hi.x,s.hi.y)
    end
    local r=readTurn()
    s.verify=nil
    if p==LocalPlayer() and active and s.active and not paused and not s.paused and predicted(s,r) then return end
    -- Do not replay a rejected path over a fresh server correction.
    A.Forget(s)
    if p==LocalPlayer() and active~=(s.active==true) then s.fade=CurTime() end
    s.active=active; s.paused=paused or nil; s.duck=duck
    s.up=up; s.turn=r
    if not active then
        A.Restore(s)
        A.ClearFX(p)
        if p==LocalPlayer() then A.ClearView(s) end
    elseif p==LocalPlayer() then
        if not s.camera then s.camera=r and r.from or s.up end
        if previous and not r then s.lastAxis=previous.axis end
    end
    if p==LocalPlayer() then
        if s.key==nil then s.key=input.IsKeyDown(con:GetInt()) end
        hook.Add('Think',id,inputFrame)
    end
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
