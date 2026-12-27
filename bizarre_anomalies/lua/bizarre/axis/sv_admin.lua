local A=BZ.Axis
local function report(p,text)
    if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,text..'\n') else print(text) end
end
local function bind(name,run)
    concommand.Add('bz_axis_'..name,function(admin,_,args)
        if IsValid(admin) and not admin:IsAdmin() then return end
        local p=tonumber(args[1]) and Player(tonumber(args[1])) or admin
        if not IsValid(p) or not p:IsPlayer() then report(admin,'bz_axis_'..name..' <userid>'); return end
        local result=run(p,A.owners[p])
        if result~=nil then report(admin,'OFF AXIS '..tostring(result)) end
    end)
end
bind('give',A.Apply)
bind('remove',A.Remove)
bind('reset',function(_,s) if not s then return false end A.World(s); return true end)
-- Inspect the server skeleton, independently of the first-person camera.
local function skeleton(p,n)
    local body=BZ.Body(p)
    local function bone(name)
        local k=body:LookupBone('ValveBiped.Bip01_'..name)
        local m=k and body:GetBoneMatrix(k)
        return m and m:GetTranslation()
    end
    local h,b=bone('Head1'),bone('Pelvis')
    if not h or not b then return 'no model data' end
    return string.format('head=%s pelvis=%s spine/up=%.1f deg',tostring(h),tostring(b),A.Angle((h-b):GetNormalized(),n))
end
bind('status',function(p,s)
    if not s then return 'inactive' end
    local n=A.Up(s,CurTime())
    local r=s.turn
    local mode=not s.active and 'off' or r and (r.free and 'release' or r.catch and 'catch' or r.outer and 'convex' or 'concave')
        or p:OnGround() and 'ground' or 'air'
    return string.format('up=%s gravity=%s angle=%.1f state=%s speed=%.1f rag=%s paused=%s duck=%s hull=%s target=%s last=%s changes=%d steps=%d material=%s %s',
        tostring(n),tostring(-n*A.Gravity(p)),A.Angle(n,vector_up),mode,p:GetVelocity():Length(),
        tostring(IsValid(p.FakeRagdoll)),tostring(s.paused~=nil),tostring(s.duck==true),
        A.Fits(s,p:GetPos(),n,s.duck) and 'clear' or 'blocked',tostring(r and r.to),
        s.reason or 'ok',s.transitions or 0,s.steps or 0,tostring(s.surface),skeleton(p,n))
end)
concommand.Add('bz_axis_debug',function(p,_,args)
    if not IsValid(p) or not p:IsAdmin() then return end
    net.Start('bz_axis_debug'); net.WriteBool(args[1]=='1'); net.Send(p)
end)
