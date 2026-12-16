-- Z-City lifecycle + the public GV/VK and Union contracts. Keep ordinary
-- radios, homework participants and space/ship state out of this adapter.
local R=BZ.Revenant
local id='BZ.Revenant.OOSD'
local held={}
local hands,book='weapon_vihorkov_hands','weapon_oosd_book'
local function role(p)
    local c=p.PlayerClassName
    if c=='gladvalakas' or c=='vihorkov' then return c end
end
local function special(w)
    return IsValid(w) and (w:GetClass()==hands or w:GetClass()==book)
end
local function locked(p,_,w)
    if held[p] and held[p].class=='vihorkov' and special(w) then return true end
end
local function member(e,p)
    return e and (e.val==p or e.vih==p)
end
local function land(p)
    if not IsValid(p) then return end
    p.OOSD_LevDone=true
    if not p:GetNWBool('OOSD_Levitating',false) then return end
    p:SetNWBool('OOSD_Levitating',false)
    if p:Alive() then
        p:SetMoveType(MOVETYPE_WALK)
        if p.OOSD_LevBase then p:SetPos(p.OOSD_LevBase) end
    end
    p.OOSD_LevBase=nil
end
local function interrupt(p)
    local u=OOSDUnion
    if not u then return end
    local offer=u.Offer
    if member(offer,p) then
        u.Offer=nil
        if IsValid(offer.val) then offer.val:SetNWBool('OOSD_OfferPending',false) end
        if IsValid(offer.vih) and util.NetworkStringToID('oosd_union_offer_close')~=0 then
            net.Start('oosd_union_offer_close'); net.Send(offer.vih)
        end
    end
    local e=u.Event
    if member(e,p) then
        u.Event=nil
        land(e.val); land(e.vih)
        R.EndRitual(e)
    elseif p:GetNWBool('OOSD_Levitating',false) and not e then
        land(p)
    end
    if u.Active and u.IsMember and u.EndUnion and u.Active() and u.IsMember(p) then
        if not e or member(e,p) and GetGlobalEntity('OOSD_UnionVal')==e.val
            and GetGlobalEntity('OOSD_UnionVih')==e.vih then u.EndUnion() end
    end
end
local function stopTrack(p)
    local gv=GladValakas
    if not gv or not gv.Session or gv.Session.val~=p then return end
    if gv.OnValakasOff then gv.OnValakasOff(p)
    elseif gv.FinishTrack then gv.FinishTrack(false,'Трек остановлен.') end
    if gv.Unlock and gv.Locked and gv.Locked[p] then gv.Unlock(p) end
end
local function releaseGrip(p,x,off)
    local w=p:GetWeapon(hands)
    if IsValid(w) and IsValid(w.VK_Victim) then x.victim=w.VK_Victim end
    if off and Vihorkov and Vihorkov.OnClassOff then
        Vihorkov.OnClassOff(p) -- also calls VK_Stop(true) before Class.Off
    elseif IsValid(w) and w.VK_Stop then w:VK_Stop(true) end
    if IsValid(x.victim) and x.victim.VK_HeldBy==p then x.victim.VK_HeldBy=nil end
end
local function suspend(p,x)
    local c=role(p)
    if not c or not p.SetPlayerClass then return end
    x.class=c
    if c=='vihorkov' then
        releaseGrip(p,x,true)
        R.RecheckSuppression(p)
        x.checkGrip=true -- VK_Grab and CLASS.On each use timer.Simple(0).
    end
    -- The native homework Think cancels only the removed initiator's task.
    -- Class.Off must run even when no special weapon is currently held.
    p:SetPlayerClass()
    x.vacant=p.PlayerClassName
end
local function update(p,x)
    interrupt(p)
    stopTrack(p)
    local changed=role(p)~=nil
    if changed then suspend(p,x)
    elseif x.class and p.PlayerClassName~=x.vacant then
        x.class=nil -- an unrelated class change takes precedence
    end
    if x.class~='vihorkov' then return end
    local w=p:GetWeapon(hands)
    if not changed and (x.checkGrip or IsValid(w) and (w.VK or w.VK_Victim or w.CarryEnt)) then
        releaseGrip(p,x,false)
        x.checkGrip=nil; x.victim=nil
    end
    if special(p:GetActiveWeapon()) then
        if p:HasWeapon(BZ.Schultz.C.hands) then p:SelectWeapon(BZ.Schultz.C.hands) end
        if special(p:GetActiveWeapon()) then p:SetActiveWeapon(NULL) end
    end
end
local function equipped(w,p)
    local x=held[p]
    if x and x.class=='vihorkov' and special(w) then
        x.checkGrip=true
        R.RecheckSuppression(p)
    end
end
local function begin(p)
    if not (GladValakas or Vihorkov or OOSDUnion or role(p)) then return end
    R.WatchUnion()
    local x={}
    update(p,x)
    held[p]=x
    hook.Add('PlayerSwitchWeapon',id,locked)
    hook.Add('WeaponEquip',id,equipped)
    return x
end
local function finish(p,x,reason)
    held[p]=nil
    if not next(held) then
        hook.Remove('PlayerSwitchWeapon',id)
        hook.Remove('WeaponEquip',id)
    end
    if not IsValid(p) or reason=='disconnect' or reason=='death' or reason=='spawn' or not p:Alive() then return end
    if not x.class or p.PlayerClassName~=x.vacant or not player.classList or not player.classList[x.class] then return end
    -- Let the native On handler own issuance. Never give a second SWEP
    -- here or restore the captured attack, track or union.
    p:SetPlayerClass(x.class)
end
R.RegisterSuppression('oosd',begin,finish,update)
