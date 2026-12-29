SWEP.Base='weapon_revolverequiem'
SWEP.PrintName='SCHULTZ II • REQUIEM'
SWEP.Category='Bizarre Anomalies'
SWEP.BZInstructions='weapon.schultz_ii'
if CLIENT and BZ and BZ.L then SWEP.Instructions=BZ.L(SWEP.BZInstructions) end
SWEP.Spawnable=false
SWEP.AdminSpawnable=false
SWEP.NoDrop=true
SWEP.bigNoDrop=true
SWEP.DontUsePhysBullets=true
SWEP.BZVirtualReserve=true
SWEP.AutoSwitchTo=false
SWEP.CooldownDeploy=.012
SWEP.RecoilMul=.04
SWEP.addSprayMul=.035
SWEP.AnimShootMul=.12
SWEP.AnimShootHandMul=.12
SWEP.SprayRand={Angle(-.01,-.01,0),Angle(-.01,.01,0)}
SWEP.CantFireFromCollision=true
function SWEP:ShouldDropOnDie() return false end

function SWEP:RevolverPostInit()
    self.PenetrationMultiplier=BZ.Revenant.C.penetrationMultiplier
end
function SWEP:CanReload()
    return self:Clip1()<5 and weapons.GetStored('weapon_bz_schultz').CanReload(self)
end
function SWEP:CanUse()
    -- HG also zeroes the local clip optimistically in hg_unload_ammo.
    -- Block both sides of that exchange for the personal reserve only.
    local unload=SERVER and net.Receivers and net.Receivers.unload_ammo
        or CLIENT and concommand.GetTable().hg_unload_ammo
    if unload then
        local caller=debug.getinfo(2,'f')
        if caller and caller.func==unload then return false end
    end
    return weapons.GetStored('homigrad_base').CanUse(self)
end
function SWEP:InsertAmmo()
    local R=BZ.Revenant
    local p=self:GetOwner()
    if not IsValid(p) or not p:Alive() or SERVER and not R.Personal(p,self) then return end
    if SERVER then R.Align(R.owners[p]) end
    self.Drum={1,1,1,1,1}
    self:SetClip1(5)
    if SERVER then R.Commit(R.owners[p],R.cue.seated) end
end

-- Keep WFA's rotation and animation, including an empty chamber advancing.
function SWEP:ShiftDrum(n)
    local R=BZ.Revenant
    local s=SERVER and R.owners[self:GetOwner()]
    local mask=s and s.mask or self:GetNWInt('BZ.R.Mask',0)
    self.BZRRound=self.Drum[1]==-1 and BZ.Schultz.Charged(mask,1)
    weapons.GetStored(R.C.base).ShiftDrum(self,n)
    if s and s.gun==self then
        local step=math.max(1,math.Round(n%5))
        R.Align(s,step)
        self:SendDrum()
        R.Sync(s,self.LastPrimaryDryFire==CurTime() and R.cue.dry or nil,step)
    end
end
function SWEP:Shoot(override)
    local R=BZ.Revenant
    local p=self:GetOwner()
    if SERVER then
        local s=R.owners[p]
        if not R.Personal(p,self) or s.quick or s.souls and s.souls.index or not BZ.Schultz.Control(p,CurTime()) or p.organism.rarmamputated then return false end
        BZ.Schultz.AuditDrum(s)
        if BZ.Schultz.Charged(s.mask,1) and BZ.Body(p)~=p then
            self.BZRPose=BZ.Schultz.ChargedPose(s)
            if not self.BZRPose then return false end
        end
    end
    local fired=weapons.GetStored(R.C.base).Shoot(self,override)
    self.BZRPose=nil
    return BZ.Schultz.DrumFeedback(self,fired,override)
end
function SWEP:FireBullet()
    local charged=self.BZRRound
    self.BZRRound=nil
    if charged then
        if SERVER then
            local R=BZ.Revenant
            local s=R.owners[self:GetOwner()]
            if s and BZ.Schultz.FireSpecial(s,self.BZRPose,R.C.ammo) then R.Confirmed(s,nil,true) end
        end
        return
    end
    local R=BZ.Revenant
    local silenced=SERVER and BZ.Suppressed(self:GetOwner()) or CLIENT and R.silenced
    self.PenetrationMultiplier=silenced and 1 or R.C.penetrationMultiplier
    local s=SERVER and R.owners[self:GetOwner()]
    if s then s.firing=true end
    local result=weapons.GetStored('homigrad_base').FireBullet(self)
    if s then
        s.firing=nil
        local point=s.confirmed
        s.confirmed=nil
        if point then R.Confirmed(s,point) end
    end
    return result
end
