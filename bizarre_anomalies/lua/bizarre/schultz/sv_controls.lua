local S=BZ.Schultz
local C=S.C
-- Only screen shape comes from the client. Aim, FOV, line of sight,
-- equipped item and the choice of player are derived on the server.
net.Receive('bz_schultz_aspect',function(_,p)
    local s=S.owners[p]
    if s then s.aspect=math.Clamp(net.ReadUInt(10)/100,.75,2.50) end
end)
local function posture(s,t)
    local body=BZ.Body(s.p)
    local changed=s.body~=body
    local control=S.Control(s.p,t)
    if changed or not control then
        s.tap=nil
        s.useTick=nil
        s.body=body
    end
    if body~=s.p and s.quick then
        s.quick=false
        s.observed=nil
        S.Sync(s)
    end
    if s.tap and t-s.tap>C.doubleTap then s.tap=nil end
    return control,body~=s.p
end
local function cycle(s,previous)
    s.tap=nil
    s.useTick=nil
    local f=S.Forms[s.form]
    s.choice=(s.choice-1+(previous and -1 or 1))%#f.order+1
    S.Sync(s)
end
local function activate(s,t)
    local id=S.Forms[s.form].order[s.choice]
    if s.lastPress==engine.TickCount() or id~='quick' and t<(s.nextPress or 0) then return end
    s.lastPress=engine.TickCount()
    if id~='quick' then s.nextPress=t+.12 end
    S.Use(s,id,t)
end
net.Receive('bz_schultz_cycle',function(bits,p)
    local s=S.owners[p]
    local t=CurTime()
    if not s or t<(s.nextCycle or 0) or not posture(s,t) then return end
    s.nextCycle=t+.04
    cycle(s,bits>0 and net.ReadBool())
end)
net.Receive('bz_schultz_activate',function(_,p)
    local s=S.owners[p]
    if s and BZ.Body(p)==p and not p:KeyDown(IN_USE) then activate(s,CurTime()) end
end)
local function interacting(p)
    local e=p:GetUseEntity()
    if IsValid(e) and not e:IsPlayer() then return true end
    local tr=hg.eyeTrace(p,100)
    if not tr then return false end
    if tr.MatType==MAT_SNOW then return true end
    local q=tr.Entity
    return IsValid(q) and not q:IsWorld() and not q:IsPlayer()
end
-- Wait for PlayerUse on this command. Never eat IN_USE or veto a native use.
hook.Add('PlayerUse','BZ.Schultz',function(p,e)
    if IsValid(e) and e:IsPlayer() then return end
    local s=S.owners[p]
    if s then s.usedTick=engine.TickCount(); s.useTick=nil end
end)
hook.Add('KeyPress','BZ.Schultz',function(p,key)
    local s=S.owners[p]
    if not s or (key~=IN_USE and key~=IN_RELOAD) then return end
    local t=CurTime()
    local control,rag=posture(s,t)
    if not control then return end
    if key==IN_USE then
        -- KeyPress reports rising edges only. Leave IN_USE to Z-City.
        if rag then
            if not s.tap then s.tap=t
            elseif t>s.tap then s.tap=nil; activate(s,t) end
        elseif not interacting(p) then s.useTick=engine.TickCount() end
        return
    end
    if rag then return end
    if key==IN_RELOAD and not s.quick and S.Rounds(s.gun)<6 then
        local w=p:GetActiveWeapon()
        if not IsValid(w) or w:GetClass()==C.hands then
            p:SelectWeapon(C.class)
            if p:GetActiveWeapon()==s.gun then s.reloadRequest=CurTime()+3 end
        end
    end
end)
function S.InputTick(s,t)
    if s.tap or s.useTick or s.body~=BZ.Body(s.p) then posture(s,t) end
    if s.useTick and engine.TickCount()>s.useTick then
        local at=s.useTick
        s.useTick=nil
        if at>(s.usedTick or -1) and not interacting(s.p) then activate(s,t) end
    end
    if s.reloadRequest then
        local w=s.gun
        if t>=s.reloadRequest or s.quick or not S.Free(s.p,t) or not S.Personal(s.p,w)
            or s.p:GetActiveWeapon()~=w or w.reload then
            s.reloadRequest=nil
        elseif not w.deploy and w:GetDeploy()==0 then
            s.reloadRequest=nil
            w:Reload()
        end
    end
end
hook.Add('StartCommand','BZ.Schultz',function(p,cmd)
    local s=S.owners[p]
    if not s or s.giving then return end
    if s.releaseSix and not cmd:KeyDown(IN_ATTACK) then s.releaseSix=nil end
    local w=p:GetActiveWeapon()
    if S.Kind(w) and (w~=s.gun or s.quick) then
        cmd:RemoveKey(IN_ATTACK); cmd:RemoveKey(IN_ATTACK2)
        local hands=p:GetWeapon(C.hands)
        if IsValid(hands) then cmd:SelectWeapon(hands) end
    end
end)
