local D=BZ.Dimension
-- Keep absolute deadlines and the original power tables. No serum, grant,
-- BZR removal/reissue, or Org Clear on a participant's real organism.
local keys={'TB','TBSaved','TBRevive','TBAT','TBNoAmp','TBBlastT','TBSnap','IsRadiatedSoldier',
    'JumpPowerMul','move','CurrentSpeed','SpeedGainMul','InertiaBlend','lastFake','fakecd',
    'HitBones','AddForceRag','ActiveWeapon','bleeding','bleed','willsuicide','suiciding','startsuicide','DrumCD','posture'}
local network={
    String={'Ability','Drug'}, Int={'Tier','Mode'},
    Bool={'Invisible','Shrunk','Virus','Broken','Radiated'},
    Float={'Withdrawal','Boost','TempVEnds','Cancer','Radiation','Stress','Dose'}
}
local props={'Health','MaxHealth','Armor','WalkSpeed','RunSpeed','SlowWalkSpeed','JumpPower',
    'CrouchedWalkSpeed','LaggedMovementValue','ModelScale','Gravity','ViewOffset','ViewOffsetDucked'}
-- A class Off/On can replace the live appearance or edit it in place.
-- Keep it separate from the temporary rag, without touching saved profiles
-- or copying any bone manipulations from a wounded temporary body.
local function appearance(p)
    local x={model=p:GetModel(),skin=p:GetSkin(),tint=p:GetColor(),
        playerColor=p:GetPlayerColor(),material=p:GetMaterial(),groups={},materials={},
        original=p.CurAppearance}
    for i=0,p:GetNumBodyGroups()-1 do x.groups[i]=p:GetBodygroup(i) end
    for i=0,math.min(31,#p:GetMaterials()-1) do x.materials[i]=p:GetSubMaterial(i) or '' end
    return x
end
local function dress(p,x)
    if not x then return end
    p.CurAppearance=x.original
    if x.model and x.model~=p:GetModel() then p:SetModel(x.model) end
    if x.skin~=p:GetSkin() then p:SetSkin(x.skin) end
    for i,v in pairs(x.groups) do if v~=p:GetBodygroup(i) then p:SetBodygroup(i,v) end end
    for i,v in pairs(x.materials) do
        if v~=(p:GetSubMaterial(i) or '') then p:SetSubMaterial(i,v) end
    end
    if p:GetMaterial()~=x.material then p:SetMaterial(x.material) end
    p:SetColor(x.tint)
    p:SetPlayerColor(x.playerColor)
end
function D.Remember(m)
    local p=m.p
    local view=p:EyeAngles()
    m.original=Angle(math.Clamp(math.NormalizeAngle(view.p),-89,89),math.NormalizeAngle(view.y),0)
    m.weapon=p:GetActiveWeapon()
    m.pos=p:GetPos()
    m.wasDown=IsValid(p.FakeRagdoll)
    m.wasOut=m.real.otrub
    local x={fields={},net={},role=p.PlayerClassName,god=p:HasGodMode(),team=p:Team(),
        speed=p:GetNWInt('SpeedGainClassMul',1),invisible=p:GetNoDraw(),frozen=p:IsFrozen(),
        hull={p:GetHull()},duck={p:GetHullDuck()},levitating=p:GetNWBool('OOSD_Levitating',false)}
    for _,k in ipairs(props) do x[k]=p['Get'..k] and p['Get'..k](p) or nil end
    x.look=appearance(p)
    x.Health=p:Health()
    x.Armor=p:Armor()
    for _,k in ipairs(keys) do x.fields[k]=p[k] end
    local tb=THEBOYS
    if tb and tb.NW and (p.TB or p.TBSaved) then
        for typ,names in pairs(network) do
            for _,name in ipairs(names) do
                local key=tb.NW[name]
                if key then x.net[key]={typ,p['GetNW'..typ](p,key)} end
            end
        end
    end
    m.saved=x
end
local function neutral(p)
    if p.PlayerClassName and p.PlayerClassName~='none' then p:SetPlayerClass() end
    if p:GetNWBool('OOSD_Levitating',false) then p:SetNWBool('OOSD_Levitating',false) end
    if p:HasGodMode() then p:GodDisable() end
    p.organism.godmode=nil
    p.organism.superfighter=false
    p:SetNWInt('SpeedGainClassMul',1)
    p.JumpPowerMul=nil
end
function D.Suspend(m)
    local p,x=m.p,m.saved
    m.suspended=true
    if x.look.original then p.CurAppearance=table.Copy(x.look.original) end
    if BZ.Hitman and BZ.Hitman.Suppress then BZ.Hitman.Suppress(p) end
    if BZ.Axis and BZ.Axis.Suppress then BZ.Axis.Suppress(p,'pocket dimension') end
    local S,R=BZ.Schultz,BZ.Revenant
    local first=S and S.owners[p]
    if first then
        if first.assist then S.EndAssist(first) end
        first.quick=false;first.useTick=nil;first.tap=nil
        S.Sync(first)
    end
    local second=R and R.owners[p]
    if second then R.Cancel(second);second.useTick=nil;second.tap=nil;R.Sync(second) end
    if THEBOYS and p.TB and THEBOYS.StopStates then THEBOYS.StopStates(p) end
    for _,k in ipairs(keys) do p[k]=nil end
    -- HomelanderPunchAndDurability / Butcher both check for team 1.
    if zb and (zb.CurMode=='HomelanderMode' or zb.CurMode=='ButcherMode') and x.team==1 then
        p:SetTeam(2)
    end
    neutral(p)
end
local function speed(k,default)
    local cv=GetConVar('hg_movement_'..k..'speed')
    return cv and cv:GetInt() or default
end
function D.Standard(m)
    local p=m.p
    neutral(p)
    p:SetMaxHealth(100);p:SetHealth(100);p:SetArmor(0)
    p:SetModelScale(1,0)
    p:SetGravity(1);p:SetLaggedMovementValue(1)
    p:SetWalkSpeed(speed('walk',85));p:SetRunSpeed(speed('run',280))
    p:SetSlowWalkSpeed(speed('slowwalk',40));p:SetCrouchedWalkSpeed(speed('crouchwalk',60))
    p:SetJumpPower(DEFAULT_JUMP_POWER or 200)
    p:SetHull(Vector(-10,-10,0),Vector(10,10,72))
    p:SetHullDuck(Vector(-10,-10,0),Vector(10,10,36))
    p:SetViewOffset(Vector(0,0,64));p:SetViewOffsetDucked(Vector(0,0,38))
    p:Freeze(false)
    p:SetNoDraw(false)
end
-- Check only the two current players, on the room integrity cadence.
function D.CheckPowers(m)
    local p=m.p
    local t=p.TB
    if p.TBSaved or p.TBRevive or t and (t.ability or t.proto or t.v1 or t.hasV or t.guardUntil or t.boostEnds) then
        if THEBOYS and THEBOYS.Clear then THEBOYS.Clear(p) end
        p.TB,p.TBSaved,p.TBRevive,p.TBAT=nil,nil,nil,nil
    end
    if p.PlayerClassName and p.PlayerClassName~='none' or p:HasGodMode() or p.organism.godmode
        or p.organism.superfighter or p:GetNWBool('OOSD_Levitating',false) then neutral(p) end
    if p:GetMaxHealth()~=100 then p:SetMaxHealth(100) end
    if p:Health()>100 then p:SetHealth(100) end
    if p:Armor()>0 then p:SetArmor(0) end
    if next(p.armors or {}) then p.armors,p.armors_health={},{};p:SyncArmor() end
end
function D.RestorePowers(m,dead)
    local p,x=m.p,m.saved
    if not m.suspended then return end
    if p:Team()~=x.team then p:SetTeam(x.team) end
    if not dead and x.role and x.role~='none' and p.PlayerClassName~=x.role then
        D.Protect(p.SetPlayerClass,p,x.role)
    end
    for _,k in ipairs(keys) do p[k]=x.fields[k] end
    -- A real death must not queue Kimiko's PostPostPlayerDeath revival.
    if dead then
        p.TBRevive=nil
        if p.TBSaved and p.TBSaved.ability=='kimiko' then p.TBSaved=nil end
    elseif IsValid(m.rag) and m.rag:Health()>0 then
        -- sv_input bills a fakePlayer's Health directly for this class.
        x.Health=m.rag:Health()
    end
    for k,v in pairs(x.net) do p['SetNW'..v[1]](p,k,v[2]) end
    if not dead and x.levitating and OOSDUnion and OOSDUnion.Event then
        local e=OOSDUnion.Event
        if (e.val==p or e.vih==p) and not p.OOSD_LevDone then p:SetNWBool('OOSD_Levitating',true) end
    end
    p:SetNWInt('SpeedGainClassMul',x.speed)
    for _,k in ipairs(props) do
        if x[k]~=nil then p['Set'..k](p,x[k]) end
    end
    D.Protect(dress,p,x.look)
    p:SetHull(unpack(x.hull));p:SetHullDuck(unpack(x.duck))
    p:SetNoDraw(x.invisible)
    p:Freeze(x.frozen)
    if x.god and not dead then p:GodEnable() else p:GodDisable() end
end
