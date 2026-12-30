-- All rules specific to the current trial live here. The carrier, HG
-- physiology and room renderer do not need to understand melee weapons.
local D=BZ.Dimension
local valid=IsValid
local B={}
D.Trial=B
D.bat,D.hands='weapon_bat','weapon_hands_sh'
function B.Ready()
    return weapons.GetStored(D.bat) and weapons.GetStored(D.hands)
end
function B.CanSelect(m,w)
    return w==m.bat or m.issuing==w:GetClass()
end
function B.Equipped(m)
    return valid(m.bat) and m.p:GetActiveWeapon()==m.bat
end
-- The native bat would place a permanent world decal and send a
-- PAS-wide impact on a panel. Only those six hard surfaces need a
-- private sound instead. Keep all player hits and blocks native.
local function privateBat(w)
    -- HG traces and applies physical impulses before TakeDamageInfo. A
    -- cross-room hit must be discarded before PunchPlayer/BreakGlass.
    local attack=w.Attack
    if attack then
        w.Attack=function(self,...)
            local tr=attack(self,...)
            if tr and tr.Hit and D.RoomOf(tr.Entity)~=D.RoomOf(self) then return end
            return tr
        end
    end
    -- HG creates a prop with fakeOwner, not an engine owner or parent.
    -- Mark it immediately, even when both participants fall on one tick.
    local set=w.SetFakeGun
    if set then
        w.SetFakeGun=function(self,e,...)
            local room=D.RoomOf(self)
            if room and valid(e) then D.Mark(room,e) end
            return set(self,e,...)
        end
    end
    local play=w.PlayEffects
    if not play then return end
    w.PlayEffects=function(self,tr,...)
        local e=tr.Entity
        if valid(e) and e:GetClass()==D.panel and e.BZPocket==self.BZPocket then
            if not self.AttackHitPlayed then
                self.AttackHitPlayed=true
                local owner=self:GetOwner()
                if valid(owner) and self.AttackHit then owner:EmitSound(self.AttackHit,50) end
            end
            return
        end
        return play(self,tr,...)
    end
end
function B.Arm(m)
    local p=m.p
    -- LegAttack uses this SWEP as the kick inflictor even while holding a bat.
    if not p:HasWeapon(D.hands) then m.hands=D.Issue(m,D.hands) end
    if p:HasWeapon(D.bat) then error('original bat did not leave inventory') end
    m.bat=D.Issue(m,D.bat)
    m.bat.NoDrop,m.bat.bigNoDrop=true,true
    privateBat(m.bat)
    p:SelectWeapon(D.bat)
end
function B.Check(m)
    local p=m.p
    if not valid(m.bat) or m.bat:GetOwner()~=p then return 'bat_lost' end
    if valid(m.bat.fakeGun) then D.Mark(m.session,m.bat.fakeGun) end
    if m.extra then
        for w in pairs(m.extra) do
            if valid(w) and w:GetOwner()==p and w~=m.bat and w~=m.hands then w:Remove() end
        end
        m.extra=nil
    end
    if p:GetActiveWeapon()~=m.bat and not valid(p.FakeRagdoll) and not valid(p.OldRagdoll)
        and m.temporary.canmove and not m.temporary.otrub then p:SelectWeapon(D.bat) end
end
