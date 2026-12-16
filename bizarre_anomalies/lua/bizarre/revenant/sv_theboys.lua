-- Z-City: Compound V (Workshop 3847399037). Only touch the affected
-- player's grant. Never call Wipe, BurnSerum, Revoke or Grant.
local R=BZ.Revenant
local id='BZ.Revenant.CompoundV'
local special={weapon_supe_power=true,weapon_supe_hands=true,weapon_supe_cindy=true,
    weapon_soldier_shield=true,weapon_supe_shrink=true,weapon_tempv_teleport=true}
local held,waiting={},{}
local function compatible(tb)
    return tb and tb.NW and tb.Abilities and tb.StopStates and tb.Data and tb.Restore and tb.Clear
end
local function powered(t)
    return t and (t.ability or t.hasV or t.proto or t.v1 or t.tempEnds or t.boostEnds)
end
local function specialWeapon(w)
    return IsValid(w) and special[w:GetClass()]
end
local function lock(p,_,w)
    if held[p] and specialWeapon(w) then return true end
end
local function ordinary(p)
    local w=p:GetActiveWeapon()
    if not specialWeapon(w) then return end
    if w:GetClass()=='weapon_supe_hands' and IsValid(w.CarryEnt) and w.SetCarrying then w:SetCarrying(nil) end
    -- Let the original Holster release Cindy's hold, laser and shield.
    if p:HasWeapon(BZ.Schultz.C.hands) then p:SelectWeapon(BZ.Schultz.C.hands)
    else
        if w.Holster then w:Holster() end
        p:SetActiveWeapon(NULL)
    end
end
local function releaseHooks()
    if not next(held) then hook.Remove('PlayerSwitchWeapon',id) end
    if next(waiting) then return end
    for _,k in ipairs({'PlayerSpawn','PlayerDisconnected','ZB_EndRound','ZB_PreRoundStart','PreCleanupMap','OnReloaded'}) do
        hook.Remove(k,id)
    end
end
local function forget(p)
    waiting[p]=nil
    releaseHooks()
end
local function clear()
    waiting={}
    releaseHooks()
end
local function spawned(p)
    if OverrideSpawn then return end
    local x=waiting[p]
    if not x then return end
    -- Only a real, independent spawn can expose the grant to TB_Respawn.
    -- The addon's tb_persist setting still decides whether to restore it.
    if p.TBSaved and not powered(p.TBSaved) and not powered(p.TB) then p.TBSaved=x.saved end
    forget(p)
end
local function suspend(p,x)
    local tb=THEBOYS
    local t,s=p.TB,p.TBSaved
    if not powered(t) and not powered(s) then return end
    local nw=tb.NW
    x.saved=s
    x.access=nil; x.train=nil
    if t and powered(t) then
        x.access={ability=t.ability,tier=t.tier,v1=t.v1,proto=t.proto,hasV=t.hasV,drug=t.drug,
            radiated=t.radiated,noWithdrawal=t.noWithdrawal,addiction=t.addiction,
            rageNext=t.rageNext,ptsdNext=t.ptsdNext}
        if p.TBAT then
            local a=p.TBAT
            x.train={stam=a.stam,charge=0,slowCd=a.slowCd,passCd=a.passCd}
        end
        if p.TBExec and p.TBExec.snd then p.TBExec.snd:Stop() end
        p.TBExec=nil
        ordinary(p)
        tb.StopStates(p)
        if p.TBAT and tb.ATrainReset then tb.ATrainReset(p) end
        if t.invis and tb.SetInvisible then tb.SetInvisible(p,false) end
        if p:GetNWBool(nw.Shrunk,false) and tb.Shrink then tb.Shrink(p,false) end
        if t.tempEnds and tb.TempEnd then tb.TempEnd(p,true) end
        -- Keep disease, withdrawal and weapon-local cooldowns. TB.Clear
        -- would erase this entire structure, including negative conditions.
        for _,k in ipairs({'ability','hasV','v1','proto','boostEnds','tempEnds','kdown','guardUntil',
            'guardHP','holdFake','impUntil','radiated','shockEnds','rage1At','flyOff'}) do t[k]=nil end
        t.tier=0
        p.IsRadiatedSoldier=nil
        p:SetNWString(nw.Ability,''); p:SetNWInt(nw.Tier,0)
        p:SetNWBool(nw.Radiated,false); p:SetNWFloat(nw.Boost,0)
        p.TBNoAmp=nil; p.TBBlastT=nil; p.TBSnap=nil
        if p.organism then p.organism.superfighter=nil end
    end
    -- TB_KimikoRevive checks this synchronously in PostPostPlayerDeath.
    -- Use a neutral marker: a real TB.Wipe/BurnSerum clears it to nil.
    p.TBSaved={}
    p.TBRevive=nil
end
local function begin(p)
    if not compatible(THEBOYS) then return end
    local x={}
    suspend(p,x)
    held[p]=x
    hook.Add('PlayerSwitchWeapon',id,lock)
    return x
end
local function update(p,x)
    if not compatible(THEBOYS) then return end
    if specialWeapon(p:GetActiveWeapon()) then ordinary(p) end
    -- A new dose / an outside grant can arrive during an existing window.
    if powered(p.TB) or powered(p.TBSaved) then suspend(p,x) end
end
local function finish(p,x,reason)
    held[p]=nil
    releaseHooks()
    local tb=THEBOYS
    if reason=='disconnect' or not IsValid(p) or not compatible(tb) or not p.TBSaved or not (x.saved or x.access)
        or powered(p.TB) or powered(p.TBSaved) then return end
    if reason=='death' or not p:Alive() then
        if not x.saved then return end
        waiting[p]=x
        hook.Add('PlayerSpawn',id,spawned)
        hook.Add('PlayerDisconnected',id,forget)
        for _,k in ipairs({'ZB_EndRound','ZB_PreRoundStart','PreCleanupMap','OnReloaded'}) do hook.Add(k,id,clear) end
        return
    end
    p.TBSaved=x.saved
    if reason=='spawn' then return end
    local a=x.access
    if not a then return end
    -- Restore only access. TB.Restore/Grant could grant an absent weapon
    -- and re-enable invisibility. Never restart flight, guard or kdown.
    local t=tb.Data(p)
    for k,v in pairs(a) do t[k]=v end
    p:SetNWString(tb.NW.Ability,t.ability or '')
    p:SetNWInt(tb.NW.Tier,t.tier or 0)
    p:SetNWString(tb.NW.Drug,t.drug or '')
    if t.radiated then p.IsRadiatedSoldier=true; p:SetNWBool(tb.NW.Radiated,true) end
    if a.ability=='a_train' and x.train then p.TBAT=x.train end
end
R.RegisterSuppression('theboys',begin,finish,update)
