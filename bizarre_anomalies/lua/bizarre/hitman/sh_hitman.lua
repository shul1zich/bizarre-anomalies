-- Only declarations run at startup. Both realms install movement callbacks
-- on demand. No key binding, velocity impulse or change to jump power.
BZ.Hitman={id='BZ.Hitman',class='weapon_bz_hitman',duration=15,cooldown=35,
    supply=60,recognition=.25,range=4200,flash='weapon_hg_flashbang_tpik',
    sounds={enter='bizarre_anomalies/hitman/vanish_in.wav',leave='bizarre_anomalies/hitman/vanish_out.wav',
        notice='bizarre_anomalies/hitman/notice.wav',pulse='bizarre_anomalies/hitman/pulse.wav',
        pressure='bizarre_anomalies/hitman/pressure.wav'}}
local H=BZ.Hitman
local function smooth(v)
    v=math.Clamp(v,0,1)
    return v*v*(3-2*v)
end
H.Smooth=smooth
function H.Bonus(x) return 1-smooth((x-20)/20) end
function H.Speed(x,sprint)
    return 1+(sprint and .65 or .35)*H.Bonus(x)-.4*smooth((x-40)/20)
end
local function grounded(p)
    return p:OnGround() and p:GetMoveType()==MOVETYPE_WALK and not p:InVehicle()
        and not IsValid(p.FakeRagdoll) and not p:IsFrozen()
        and not p:GetNWBool('BZ.Hidden') and not p:GetNWBool('TauntStopMoving')
end
function H.Slow(p)
    return p:KeyDown(IN_WALK) and p:GetVelocity():Length2D()<=p:GetSlowWalkSpeed()+3
end
function H.Movement(state)
    for _,k in ipairs({'HG_MovementCalc_2','StartCommand','Move'}) do hook.Remove(k,H.id..'.Speed') end
    if not state then return end
    hook.Add('StartCommand',H.id..'.Speed',function(p,cmd)
        local s=state(p)
        if s and not s.mask and s.vanish and cmd:KeyDown(IN_WALK) then cmd:RemoveKey(IN_SPEED) end
    end)
    hook.Add('HG_MovementCalc_2',H.id..'.Speed',function(mul,p,cmd)
        local s=state(p)
        if not s or s.mask or not grounded(p) or mul[1]<=.01 then return end
        local x=s.x
        if cmd:KeyDown(IN_WALK) then
            mul[1]=mul[1]*math.min(1,H.Speed(x,false))
            return
        end
        local run=cmd:KeyDown(IN_SPEED) and cmd:KeyDown(IN_FORWARD)
        local duck=p:Crouching()
        local k=H.Speed(x,run and not duck)
        if duck and run then
            -- HG sh_inertia uses crouch *units/sec*, not the Sandbox ratio.
            local crouch=p:GetCrouchedWalkSpeed()
            if crouch>1 then
                k=Lerp(H.Bonus(x),math.min(1,k),p:GetRunSpeed()/crouch*1.65)
            end
        end
        mul[1]=mul[1]*k
    end)
    hook.Add('Move',H.id..'.Speed',function(p,mv)
        local s=state(p)
        if not s or s.mask or not s.vanish or not mv:KeyDown(IN_WALK) or not grounded(p) then return end
        -- HG has already applied inertia, crouch, class and equipment modifiers.
        -- Never erase knockback. Remaining momentum is audible until it decays.
        local cap=p:GetSlowWalkSpeed()
        mv:SetMaxClientSpeed(math.min(cap,mv:GetMaxClientSpeed()))
        mv:SetMaxSpeed(math.min(cap,mv:GetMaxSpeed()))
    end)
end

-- weapon_melee itself is Z-City's Combat Knife. Its children include
-- everything from a bat to a modified spear, so inheritance or a mesh
-- path alone is never evidence that a swing was made with a knife.
local blades={weapon_melee=true,weapon_sogknife=true,weapon_buck200knife=true,
    weapon_pocketknife=true,weapon_ssdagger=true}
function H.Knife(w)
    return IsValid(w) and (blades[w:GetClass()] or w.IsKnife==true and H.Melee(w)) or false
end
function H.Melee(w)
    if not IsValid(w) then return false end
    local c=w:GetClass()
    if blades[c] or w.Base=='weapon_melee' or w.ismelee2==true or w.ismelee==true
        or w.IsMelee==true or w.Base=='tfa_melee_base' then return true end
    if w.ishgweapon or w.ishgwep or w.Base=='homigrad_base' or w.Base=='arc9_base'
        or w.Base=='arccw_base' or w.Base=='tfa_gun_base' then return false end
    return w.Category=='Weapons - Melee' or w.HoldType=='melee' or w.HoldType=='melee2' or w.HoldType=='knife'
        or weapons and weapons.IsBasedOn and weapons.IsBasedOn(c,'weapon_melee')
        or BZ.Schultz.Kind(w)=='melee'
end
function H.Corpse(p)
    if not hg or not hg.eyeTrace or not IsValid(p) or not p:Alive() or BZ.Body(p)~=p then return end
    local tr=hg.eyeTrace(p,96,p)
    local r=tr and tr.Entity
    if not tr or not tr.Hit or tr.StartSolid or tr.AllSolid or not IsValid(r)
        or not r:IsRagdoll() or r:GetClass()~='prop_ragdoll' or r:GetNoDraw() or r.BZPocket then return end
    local owner=r:GetNWEntity('ply')
    if SERVER and not IsValid(owner) then owner=r.ply end
    if not IsValid(owner) or owner==p or not owner:IsPlayer() or owner:GetNWEntity('FakeRagdoll')==r then return end
    local dead=owner:GetNWEntity('RagdollDeath')==r
    if SERVER then
        local o=r.organism
        if not o or o.owner~=r or o.alive~=false or owner.FakeRagdoll==r
            or not dead and r.ply~=owner or owner.BZPocket or owner.BZPocketLink
            or BZ.Dimension and BZ.Dimension.originals and BZ.Dimension.originals[r] then return end
    elseif not dead and not (r.organism and r.organism.alive==false) then return end
    if r:GetNWString('PlayerName','')=='' then return end
    return r
end
-- Z-City melee sends PlayAnim("deploy", seconds) to the PVS. Scale the
-- deploy argument only, including the owner's predicted animation.
function H.Unwrap(s)
    local w=s.drawWeapon
    if IsValid(w) and w.PlayAnim==s.bridge then w.PlayAnim=s.rawAnim end
    if IsValid(w) and s.attackBridge and w.SetInAttack==s.attackBridge then w.SetInAttack=s.rawAttack end
    s.attackBridge,s.rawAttack,s.swing=nil,nil,nil
    s.drawWeapon,s.bridge,s.rawAnim=nil,nil,nil
end
function H.DrawWeapon(s,w)
    if w==s.drawWeapon then return end
    H.Unwrap(s)
    if not H.Melee(w) then return end
    s.drawWeapon=w
    if SERVER and w.SetInAttack and w.GetInAttack and w.GetLastAttack and w.GetAttackLength then
        local set=w.SetInAttack
        s.rawAttack=rawget(w:GetTable(),'SetInAttack')
        s.attackBridge=function(self,on,...)
            local result=set(self,on,...)
            if s.drawWeapon==self then
                if on and self:GetOwner()==s.p and H.Active(s.p)==s then H.BeginSwing(s,self)
                else s.swing=nil end
            end
            return result
        end
        w.SetInAttack=s.attackBridge
    end
    if not w.PlayAnim then return end
    local old=w.PlayAnim
    s.rawAnim=rawget(w:GetTable(),'PlayAnim')
    s.bridge=function(self,anim,time,...)
        if anim=='deploy' and type(time)=='number' and self:GetOwner()==s.p and not s.muted and not s.mask then
            -- Z-City may retry exactly the same client deploy when its
            -- world model is still being built. Never shorten a retry twice.
            if not CLIENT or not self.GetWM or IsValid(self:GetWM()) and s.p:GetActiveWeapon()==self then
                time=time*(1-.45*H.Bonus(s.x))
            end
        end
        return old(self,anim,time,...)
    end
    w.PlayAnim=s.bridge
end
function H.MuteSound(data,hidden,quiet,small)
    local name=(data.SoundName or ''):lower()
    if name:find('bizarre_anomalies/hitman/',1,true) then return end
    if name:find('footstep',1,true) or name:find('player/pl_step',1,true) then
        if quiet then return false end
        return
    end
    if (hidden or quiet or small) and (name:find('breath',1,true) or name:find('panting',1,true)) then return false end
    if hidden and (name:find('^homigrad/player/') or name:find('^vo/') or name:find('^player/')
        or name:find('^zcitysnd/uni/hungry_') or name:find('^vomit/') or name:find('^zcitysnd/real_sonar/') or name:find('^zcitysnd/male/') or name:find('^zcitysnd/female/')
        or name:find('^snd_jack_hmcd_burp') or name:find('^snd_jack_hmcd_fart')
        or name:find('cough',1,true) or name:find('heartbeat',1,true)) then return false end
    if small and (name:find('^player/land') or name:find('^player/pl_fall')
        or name:find('^player/falling_foley/')) then return false end
end
