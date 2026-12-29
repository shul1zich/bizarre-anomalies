SWEP.Base='weapon_revolver357'
SWEP.CooldownDeploy=0.27
SWEP.RecoilMul=0.4
SWEP.addSprayMul=0.5
SWEP.PrintName='SCHULTZ • .357 Magnum'
SWEP.Category='Bizarre Anomalies'
SWEP.Spawnable=false
SWEP.AdminSpawnable=false
SWEP.NoDrop=true
SWEP.BZVirtualReserve=true
SWEP.AutoSwitchTo=false
SWEP.CantFireFromCollision=true
SWEP.BZInstructions='weapon.schultz'
if CLIENT and BZ and BZ.L then SWEP.Instructions=BZ.L(SWEP.BZInstructions) end
function SWEP:ShouldDropOnDie() return false end

-- Keep the native timing, animations, ejection and ReloadEnd. Only the
-- reserve check and transfer at the end of the animation are personal.
function SWEP:CanReload()
    local p=self:GetOwner()
    if not IsValid(p) then return false end
    local ok=weapons.GetStored('homigrad_base').CanReload(self)
    if ok or p:GetAmmoCount(self:GetPrimaryAmmoType())>0 then return ok end
    local body=hg.GetCurrentCharacter(p)
    local o=p.organism
    return not (IsValid(body) and body:IsRagdoll() and IsValid(body.ConsLH))
        and not (o and (o.larmamputated or o.rarmamputated))
        and self:LastShootTime()+.1<=CurTime() and not self.ReloadNext
        and self:CanUse() and self:Clip1()<self:GetMaxClip1()
end
function SWEP:InsertAmmo()
    local p=self:GetOwner()
    if not IsValid(p) or not p:Alive() then return end
    local S=BZ.Schultz
    if SERVER and not S.Personal(p,self) then return end
    if SERVER then S.Reconcile(S.owners[p]) end
    self.Drum={1,1,1,1,1,1}
    self:SetClip1(6)
    if SERVER then
        self:SetNWInt('Clip1',6)
        self:SendDrum()
        S.Sync(S.owners[p])
    end
end

-- sh_options checks CanUse immediately before crediting the player. Keep
-- that exchange disabled on this SWEP even for an out-of-band menu request.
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
-- The native revolver owns all gates, dry fire and rotation. B32 has its
-- own confirmed effect packet so hgwep shoot cannot replay a .357 report.
function SWEP:Shoot(override)
    local S=BZ.Schultz
    local p=self:GetOwner()
    if CLIENT and p==LocalPlayer() and (S.sixReady or self:GetNWBool('BZ.S.Six',false)) then return false end
    local s=SERVER and S.owners[p]
    local six
    if s and s.gun==self then
        if s.releaseSix then return false end
        S.AuditDrum(s)
        six=s.six
        if s.six and not p:KeyDown(IN_ATTACK) then return false end
        if s.six or (S.Charged(s.mask,1) and BZ.Body(p)~=p) then
            self.BZChargedPose=S.ChargedPose(s)
            if not self.BZChargedPose then return false end
        end
    end
    local fired=weapons.GetStored('weapon_revolver2').Shoot(self,override)
    self.BZChargedPose=nil
    if six then return false end
    return BZ.Schultz.DrumFeedback(self,fired,override)
end

-- Preserve round identity across the native rotation before PrimaryShoot.
function SWEP:ShiftDrum(val)
    local S=BZ.Schultz
    local s=SERVER and S.owners[self:GetOwner()]
    local mask=s and s.gun==self and s.mask or self:GetNWInt('BZ.S.Charges',0)
    self.BZShotSpecial=self.Drum[1]==-1 and S.Charged(mask,1)
    local six=self.Drum[1]==-1 and s and s.six and self.BZChargedPose
    weapons.GetStored('weapon_revolver2').ShiftDrum(self,val)
    if six then
        self.BZShotSix=six
        return
    end
    local step=math.max(1,math.Round(val%6))
    if s and s.gun==self then
        S.Sync(s,false,step)
    elseif CLIENT and mask~=0 then
        local rotated=S.Align(mask,self.Drum,step)
        self:SetNWInt('BZ.S.Charges',rotated)
    end
end
-- Scope native PrimarySpread to this instance and just this call. In
-- particular, PrimarySpread writes Force2 into Primary, so copy it first.
function SWEP:BZSixSpread()
    local base=weapons.GetStored('homigrad_base')
    local ptrs=weapons.GetStored('weapon_ptrs')
    local primary,recoil,mul,rand=self.Primary,self.RecoilMul,self.addSprayMul,self.SprayRand
    local profile=ptrs and ptrs.Primary
    self.Primary=table.Copy(primary)
    self.Primary.Ammo=BZ.Schultz.C.sixAmmo
    self.Primary.Damage=profile and profile.Damage or 320
    self.Primary.Force=profile and profile.Force or 320
    self.RecoilMul=base.RecoilMul or .8
    self.addSprayMul=base.addSprayMul or 1
    self.SprayRand=ptrs and ptrs.SprayRand or {Angle(.02,-.02,0),Angle(-.02,.02,0)}
    local ok,err=pcall(base.PrimarySpread,self)
    self.Primary,self.RecoilMul,self.addSprayMul,self.SprayRand=primary,recoil,mul,rand
    if not ok then ErrorNoHalt('[SCHULTZ] B32 recoil '..tostring(err)..'\n') end
end

function SWEP:PrimaryShoot()
    local pose=self.BZShotSix
    if not pose then return weapons.GetStored('homigrad_base').PrimaryShoot(self) end
    self.BZShotSix=nil
    self.BZShotSpecial=nil
    local S=BZ.Schultz
    local s=S.owners[self:GetOwner()]
    S.FireSix(s,pose)
end

function SWEP:FireBullet()
    local S=BZ.Schultz
    local charged=self.BZShotSpecial
    self.BZShotSpecial=nil
    if SERVER then
        local p=self:GetOwner()
        if not S.Personal(p,self) then return end
        if charged then return S.FireSpecial(S.owners[p],self.BZChargedPose) end
    elseif charged then return end
    return weapons.GetStored('homigrad_base').FireBullet(self)
end
