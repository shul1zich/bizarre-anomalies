-- BLOOD RAGE: shared state machine and native movement adapter.
BZ.Rage=BZ.Rage or {}
local R=BZ.Rage
BZ.RageConfig={Class='weapon_bz_rage',BloodForPeak=1200,Peak=25,Fade=3.5,Cooldown=40,StableAt=0.20,AwakeHeal=0.80,DoorKickAt=0.75,AwakenAt=0.02,RiseDelay=0.85,PeakRiseDelay=0.45,
    Quiet=15,MaxCharge=45,CriticalBlood=1000,RearmBlood=3000,WoundStrength=64,SacrificeCooldown=2.5,
    HeadBlood=500,StopGrace=1,FastFade=1.5,PerfusionFloor=5000,FatalBlood=1000,EmptyBlood=1,
    Speed=1.2,Punch=5,AttackSpeed=2,Kick=4,Resistance=0.35,KillBlood=1000,KillTime=15,MaxBlood=5000}
local C=BZ.RageConfig
local clamp=function(v,a,b) return math.max(a,math.min(b,v)) end
-- 0 waiting, 1 charging, 2 peak, 3 crash, 4 cooldown.
function R.New(blood,now) return {phase=0,level=0,blood=blood,loss=0,lastLoss=now,deadline=0} end
local function fade(s,now,duration)
    s.phase=3; s.fadeFrom=s.level; s.fadeDuration=duration; s.deadline=now+duration
end
function R.Advance(s,blood,now,bleeding)
    local lost=math.max(0,s.blood-blood); s.blood=blood
    local phase=s.phase
    if blood<=C.EmptyBlood then return 'empty' end
    if phase==4 then
        if now>=s.deadline and blood>=C.RearmBlood then s.phase=0; s.level=0; s.loss=0; s.deadline=0; s.drySince=nil end
        return
    end
    if bleeding==false and lost<=0.01 then s.drySince=s.drySince or now else s.drySince=nil end
    local dry=s.drySince and now-s.drySince>=C.StopGrace
    if phase==0 and lost>0.01 then s.phase=1; s.started=now; s.lastLoss=now; phase=1 end
    if phase==1 then
        s.loss=s.loss+lost
        if lost>0.01 then s.lastLoss=now end
        s.level=clamp(s.loss/C.BloodForPeak,0,1)
        if dry then
            fade(s,now,C.FastFade)
        elseif s.level>=1 then
            s.phase=2; s.level=1; s.deadline=now+C.Peak
        elseif now-s.lastLoss>=C.Quiet or now-s.started>=C.MaxCharge then
            fade(s,now,C.Fade)
        end
    elseif phase==2 then
        if now>=s.deadline then fade(s,s.deadline,C.Fade)
        elseif dry then fade(s,now,C.FastFade) end
    end
    if s.phase==3 then
        s.level=s.fadeFrom*clamp((s.deadline-now)/(s.fadeDuration or C.Fade),0,1)
        if dry and s.deadline-now>C.FastFade then fade(s,now,C.FastFade) end
        if now>=s.deadline then
            s.phase=4; s.level=0; s.loss=0; s.deadline=now+C.Cooldown; s.drySince=nil
            return 'settle'
        end
    end
end
function R.Stats(r)
    r=clamp(r or 0,0,1)
    return 1+C.Speed*r,1+C.Punch*r,1+C.AttackSpeed*r,1+C.Kick*r,(r>=1 and C.Resistance or 0),math.min(1,r*2)
end
function R.Level(p)
    if not IsValid(p) then return 0 end
    if SERVER and R.ServerLevel then return R.ServerLevel(p) end
    local phase=p:GetNWInt('BZ.Rage.Phase',0)
    if phase==3 then return p:GetNWFloat('BZ.Rage.FadeFrom',0)*clamp((p:GetNWFloat('BZ.Rage.End',0)-CurTime())/math.max(0.01,p:GetNWFloat('BZ.Rage.FadeDuration',C.Fade)),0,1) end
    return p:GetNWFloat('BZ.Rage.Level',0)
end
-- Ordinary physiology below 20%; full functional support at and above it.
-- Physical attack and movement bonuses still scale continuously with rage.
function R.SupportFor(level)
    if level<C.StableAt then return 0 end
    return 1
end
function R.Support(p)
    if not IsValid(p) then return 0 end
    if SERVER and R.ServerSupport then return R.ServerSupport(p) end
    if not p:GetNWBool('BZ.Anomaly.rage',false) then return 0 end
    local o=p.organism
    local phase=p:GetNWInt('BZ.Rage.Phase',0)
    if not o or o.headamputated or p:GetNWFloat('BZ.Rage.Blood',0)<=C.EmptyBlood or phase<1 or phase>3 then return 0 end
    return R.SupportFor(R.Level(p))
end
function R.IsHands(w)
    if not IsValid(w) then return false end
    local c=w:GetClass(); return c=='weapon_hands_sh' or c=='weapon_hg_coolhands'
end
-- Native hooks may be proxied by the gamemode's hook library.
function R.SameHook(fn,wanted,depth,seen,budget)
    if fn==wanted and type(wanted)=='function' then return true end
    if type(fn)~='function' or type(wanted)~='function' or (depth or 0)>=4 or not debug or not debug.getupvalue then return false end
    budget=budget or {n=48}; if budget.n<=0 then return false end; budget.n=budget.n-1
    seen=seen or {}; if seen[fn] then return false end; seen[fn]=true
    for i=1,16 do
        local ok,k,v=pcall(debug.getupvalue,fn,i); if not ok or not k then break end
        if type(v)=='function' and R.SameHook(v,wanted,(depth or 0)+1,seen,budget) then return true end
    end
    return false
end
local moveNative,moveWrapper
local moveID='HG(StartCommand)'; local ID='BZ.Rage.Move'
local function moving(p)
    return IsValid(p) and p:Alive() and type(p.organism)=='table' and BZ.Body(p)==p and not p:InVehicle()
        and p:GetMoveType()==MOVETYPE_WALK and not p:GetNWBool('BZ.Puppet.Busy',false)
end
function R.InstallMovement()
    local hooks=hook.GetTable().SetupMove or {}; local native=hooks[moveID]
    if R.SameHook(native,moveWrapper) then return true end
    if type(native)~='function' then return false end
    local wrapper
    wrapper=function(p,mv,cmd)
        local supp=R.Support(p); if moveWrapper~=wrapper or supp<=0 or not moving(p) then return native(p,mv,cmd) end
        local o=p.organism; local blood,shock,imm,pain=o.blood,o.shock,o.immobilization,o.pain; local stamina=o.stamina; local st=stamina and stamina[1]
        if type(blood)=='number' then o.blood=math.max(blood,C.PerfusionFloor) end
        if type(shock)=='number' then o.shock=shock*(1-supp) end
        if type(imm)=='number' then o.immobilization=imm*(1-supp) end
        if type(pain)=='number' then o.pain=pain*(1-supp) end
        if type(st)=='number' then stamina[1]=math.max(st,(stamina.max or 180)*0.95) end
        local ok,result=pcall(native,p,mv,cmd)
        o.blood=blood; o.shock=shock; o.immobilization=imm; o.pain=pain; if type(st)=='number' then stamina[1]=st end
        if not ok then ErrorNoHalt('[BZR RAGE movement] '..tostring(result)..'\n'); return end
        return result
    end
    moveNative,moveWrapper=native,wrapper; hook.Add('SetupMove',moveID,wrapper)
    hook.Add('HG_MovementCalc',ID,function(_,_,_,p)
        local r=R.Level(p); if r>0 and moving(p) then p.SpeedGainMul=p.SpeedGainMul*(1+C.Speed*r) end
    end)
    hook.Add('HG_MovementCalc_2',ID,function(mul,p)
        local r=R.Level(p); if r<=0 or not moving(p) or p:GetNWFloat('InLegKick',0)>CurTime() then return end
        mul[1]=mul[1]*(1+C.Speed*r)
    end)
    return true
end
function R.RemoveMovement()
    local current=(hook.GetTable().SetupMove or {})[moveID]
    if R.SameHook(current,moveWrapper) and moveNative then hook.Add('SetupMove',moveID,moveNative) end
    moveNative,moveWrapper=nil,nil
    hook.Remove('HG_MovementCalc',ID); hook.Remove('HG_MovementCalc_2',ID)
end
-- Wrap only a player's own native hand SWEP; restore on expiry/drop/reset.
local handWrappers=setmetatable({},{__mode='k'})
function R.UnwrapHands(w)
    local a=handWrappers[w]; if not a then return end; handWrappers[w]=nil
    if not IsValid(w) then return end
    for k,v in pairs(a) do if w[k]==v.wrapper then w[k]=v.raw end end
end
function R.WrapHands(w)
    if not R.IsHands(w) or handWrappers[w] then return end
    local a={}; handWrappers[w]=a
    if type(w.PrimaryAttack)=='function' then
        local old=w.PrimaryAttack; local raw=w:GetTable().PrimaryAttack
        local wrapped=function(self,...)
            local p=self:GetOwner()
            if SERVER and BZ.Debt and BZ.Debt.IsLocked(p) then return end
            if CLIENT and IsValid(p) then local phase=p:GetNWInt('BZ.Debt.Phase',0); if phase==1 or phase==2 then return end end
            local r=R.Level(p); if r<=0 then return old(self,...) end
            local now=CurTime(); local before=self:GetNextPrimaryFire(); local attacked=self.attacked or 0
            local result=old(self,...); local _,_,speed=R.Stats(r)
            local after=self:GetNextPrimaryFire()
            if after>now and after~=before then self:SetNextPrimaryFire(now+math.max(0.10,(after-now)/speed)) end
            if (self.attacked or 0)>now and self.attacked~=attacked then self.attacked=now+math.max(0.08,(self.attacked-now)/speed) end
            return result
        end
        a.PrimaryAttack={raw=raw,wrapper=wrapped}; w.PrimaryAttack=wrapped
    end
    if SERVER and type(w.AttackFront)=='function' then
        local old=w.AttackFront; local raw=w:GetTable().AttackFront
        local wrapped=function(self,...)
            local p=self:GetOwner(); if not IsValid(p) then return end
            if BZ.Debt and BZ.Debt.IsLocked(p) then return end
            local r=R.Level(p); if r<=0 then return old(self,...) end
            local saved=p.MeleeDamageMul; local _,strength=R.Stats(r); p.MeleeDamageMul=(saved or 1)*strength
            local ok,result=pcall(old,self,...); p.MeleeDamageMul=saved
            if not ok then ErrorNoHalt('[BZR RAGE melee] '..tostring(result)..'\n'); return end
            return result
        end
        a.AttackFront={raw=raw,wrapper=wrapped}; w.AttackFront=wrapped
    end
end
