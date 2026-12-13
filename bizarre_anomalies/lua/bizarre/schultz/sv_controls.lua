local S=BZ.Schultz
local C=S.C
local function cycle(s)
    local f=S.Forms[s.form]
    s.choice=s.choice%#f.order+1
    S.Sync(s)
end
local function activate(s,t)
    if t<(s.nextPress or 0) then return end
    s.nextPress=t+.12
    S.Use(s,S.Forms[s.form].order[s.choice],t)
end
net.Receive('bz_schultz_cycle',function(_,p)
    local s=S.owners[p]
    local t=CurTime()
    if not s or t<(s.nextCycle or 0) or not S.Free(p,t) then return end
    s.nextCycle=t+.08
    cycle(s)
end)
net.Receive('bz_schultz_activate',function(_,p)
    local s=S.owners[p]
    if s and not p:KeyDown(IN_USE) then activate(s,CurTime()) end
end)
local function interacting(p)
    local e=p:GetUseEntity()
    if IsValid(e) then return true end
    local tr=hg.eyeTrace(p,100)
    if not tr then return false end
    if tr.MatType==MAT_SNOW then return true end
    local q=tr.Entity
    return IsValid(q) and not q:IsWorld() and not q:IsPlayer()
end
-- Wait for PlayerUse on this command. Never eat IN_USE or veto a native use.
hook.Add('PlayerUse','BZ.Schultz',function(p)
    local s=S.owners[p]
    if s then s.usedTick=engine.TickCount(); s.useTick=nil end
end)
hook.Add('KeyPress','BZ.Schultz',function(p,key)
    local s=S.owners[p]
    if not s or not S.Free(p,CurTime()) then return end
    if key==IN_USE and not interacting(p) then s.useTick=engine.TickCount() end
    if key==IN_RELOAD and S.Rounds(s.gun)<6 and p:GetActiveWeapon()~=s.gun and not S.Kind(p:GetActiveWeapon()) then
        local w=p:GetActiveWeapon()
        if not IsValid(w) or w:GetClass()==C.hands then
            if S.Draw(s,CurTime()) then s.reloadRequest=true end
        end
    end
end)
function S.InputTick(s,t)
    if s.useTick and engine.TickCount()>s.useTick then
        local at=s.useTick
        s.useTick=nil
        if at>(s.usedTick or -1) and not interacting(s.p) then activate(s,t) end
    end
    if s.reloadRequest then
        s.reloadRequest=nil
        if S.Free(s.p,t) and S.Personal(s.p,s.gun) and s.p:GetActiveWeapon()==s.gun and not s.gun.reload then
            s.gun:Reload()
        end
    end
end
hook.Add('StartCommand','BZ.Schultz',function(p,cmd)
    local s=S.owners[p]
    if not s or s.giving then return end
    local w=p:GetActiveWeapon()
    if S.Kind(w) and (w~=s.gun or not s.drawn) then
        cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2)
        local hands=p:GetWeapon(C.hands)
        if IsValid(hands) then cmd:SelectWeapon(hands) end
    end
end)
