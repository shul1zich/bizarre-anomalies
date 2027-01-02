local A=BZ.Axis
local id='BZ.Axis'
local con=CreateClientConVar('bz_axis_key',tostring(KEY_O),true,false,BZ.L('settings.bz_axis_key'))
local lastKey,cachedCode
local function keyCode()
    local str=con:GetString()
    if str==lastKey then return cachedCode end
    lastKey=str
    local raw=str:lower():match('^%s*(.-)%s*$')
    local code=tonumber(raw) or input.GetKeyCode((raw:gsub('^key_','')))
    cachedCode=code and code>=1 and code<=KEY_LAST and code%1==0 and code or KEY_O
    return cachedCode
end
-- v0.20.0 archived numeric H. Respect an explicit Source command on H
-- and any new remap, including choosing H again after this migration.
local function migrate()
    local name='bz_axis_key_v2'
    if cookie.GetString(name)=='1' then return end
    if tonumber(con:GetString())==KEY_H then
        local bind=input.LookupKeyBinding(KEY_H)
        if not (type(bind)=='string' and bind:lower():find('bz_axis_toggle',1,true)) then
            con:SetInt(KEY_O)
        end
    end
    cookie.Set(name,'1')
end
local function vec() return Vector(net.ReadFloat(),net.ReadFloat(),net.ReadFloat()) end
local function drop(p)
    local s=A.owners[p]
    if not s then return end
    A.Restore(s)
    A.owners[p]=nil
    A.WalkersChanged()
    A.ClearFX(p)
    if p==LocalPlayer() then
        hook.Remove('Think',id)
        A.debug=false
        A.ClearView(s)
    end
end
function A.Key()
    return string.upper(input.GetKeyName(keyCode()) or 'O')
end
function A.ClaimsKey(k)
    return A.owners[LocalPlayer()]~=nil and k==keyCode()
end
local function blocked()
    if gui.IsGameUIVisible() or gui.IsConsoleVisible() or vgui.CursorVisible() or not system.HasFocus() then return true end
    if chat and chat.IsChatOpen and chat.IsChatOpen() then return true end
    local z=hg and hg.chat
    if IsValid(z) and z.GetActive and z:GetActive() then return true end
    local f=vgui.GetKeyboardFocus()
    return IsValid(f) and f.GetCaretPos and f.GetText and (not f.IsEditable or f:IsEditable())
        and (not f.IsVisible or f:IsVisible())
end
local function request(s)
    if not s.p:Alive() or s.p:InVehicle() then return end
    net.Start('bz_axis_intent'); net.SendToServer()
end
-- The physical edge and a Source bind can arrive in either order. Latch
-- the press in both paths. Never replace or execute other bindings.
concommand.Add('bz_axis_toggle',function()
    local s=A.owners[LocalPlayer()]
    if not s then return end
    if input.IsKeyDown(keyCode()) then
        if s.key or blocked() then return end
        s.key=true
    end
    request(s)
end)
local function inputFrame()
    local p=LocalPlayer()
    local s=A.owners[p]
    if not s then return end
    if s.verify and CurTime()>=s.verify then
        net.Start('bz_axis_verify'); net.SendToServer()
        s.verify=nil
    end
    if IsValid(p.FakeRagdoll) then s.camera=nil end
    local down=input.IsKeyDown(keyCode())
    if down and not s.key and not blocked() then request(s) end
    s.key=down
end
local function readTurn()
    if not net.ReadBool() then return end
    local from,to,axis=vec(),vec(),vec()
    local r=A.Turn(from,to,axis,net.ReadFloat())
    r.axis=axis; r.duration=net.ReadFloat()
    r.free=net.ReadBool(); r.duck=net.ReadBool()
    r.outer=net.ReadBool(); r.catch=net.ReadBool(); r.curve=net.ReadBool()
    r.reverse=net.ReadBool()
    if net.ReadBool() then r.hold=net.ReadFloat() end
    if net.ReadBool() then
        r.origin=vec(); r.contact=vec(); r.carry=vec(); r.drift=vec(); r.exit=vec()
        r.base=game.GetWorld()
        if r.outer then r.edge=vec(); r.forward=A.Flat(r.to,r.from)
        elseif not r.catch then
            r.forward=vec(); r.height=net.ReadFloat(); r.radius=net.ReadFloat()
            local depth=net.ReadFloat()
            if r.angle<=32 then r.plane=r.origin-r.from*depth end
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
    local s=A.owners[p]
    if not s then s=A.New(p); A.owners[p]=s; A.WalkersChanged() end
    local previous=s.turn
    local active,paused,duck=net.ReadBool(),net.ReadBool(),net.ReadBool()
    local up=vec()
    if paused then paused=net.ReadFloat() end
    local full=net.ReadBool()
    if full then
        s.lo=vec(); s.hi=vec(); s.dl=vec(); s.dh=vec(); s.eye=vec(); s.lowEye=vec()
        s.radius=math.max(1,math.abs(s.lo.x),math.abs(s.lo.y),s.hi.x,s.hi.y)
    end
    local r=readTurn()
    s.verify=nil
    if p==LocalPlayer() and active and s.active and not paused and not s.paused and not full and predicted(s,r) then return end
    if p~=LocalPlayer() then
        -- Source interpolates observer positions. Retain a short sequence
        -- of rotations for the same time window, without moving the player.
        if active and not full and not paused and not s.paused and r and previous
            and not r.hold and not r.reverse and not previous.hold and not previous.reverse
            and r.start>previous.start
            and previous.to:Dot(r.from)>.9999 then
            local recent=s.recent or {}
            if #recent>=6 then table.remove(recent,1) end
            recent[#recent+1]=previous
            s.recent=recent
        else s.recent=nil end
    end
    -- Do not replay a rejected path over a fresh server correction.
    A.Forget(s)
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
        if s.key==nil then
            migrate()
            s.key=input.IsKeyDown(keyCode())
            hook.Add('Think',id,inputFrame)
        end
    end
end)
net.Receive('bz_axis_debug',function() A.debug=net.ReadBool() end)
local function observe(p)
    if not IsValid(p) or p==LocalPlayer() or not p:IsPlayer() then return end
    net.Start('bz_axis_observe'); net.WriteEntity(p); net.SendToServer()
end
hook.Add('EntityNetworkedVarChanged',id,function(p,k,_,on)
    if k=='BZ.Axis.active' and on and not (A.owners[p] and A.owners[p].active) then observe(p) end
end)
hook.Add('NotifyShouldTransmit',id,function(p,on)
    if not on then
        local s=A.owners[p]
        if s then A.ReleaseBounds(s) end
    elseif p:IsPlayer() and p:GetNW2Bool('BZ.Axis.active',false) then observe(p) end
end)
hook.Add('EntityRemoved',id,function(p) if A.owners[p] then drop(p) end end)
function A.Reset()
    for p in pairs(A.owners) do drop(p) end
end
hook.Add('PreCleanupMap',id,A.Reset)
hook.Add('OnReloaded',id,A.Reset)
include('bizarre/axis/cl_view.lua')
include('bizarre/axis/cl_effects.lua')
include('bizarre/axis/cl_hud.lua')
