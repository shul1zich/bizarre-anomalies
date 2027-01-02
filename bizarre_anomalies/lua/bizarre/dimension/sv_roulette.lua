-- One private, six-slot MR-96 cylinder and one transferable SWEP per room.
-- No state here is keyed by a bare player index or an individual client clock.
local D=BZ.Dimension
local R=D.RR
local B={size=384,spacing=R.distance*2,opening=R.wake,locked=true,stakes=true}
D.Trial=B
D.hands='weapon_hands_sh'
util.AddNetworkString('bz_pd_turn')
util.AddNetworkString('bz_pd_play')

-- ShiftDrum also publishes the complete chamber string and rewrites a
-- zero shift to one. Use the actual HG step on a private receiver, and
-- select an absolute random stop (including no shift) for a full spin.
local Cylinder={}
Cylinder.__index=Cylinder
function Cylinder:GetNWInt() return self.index end
function Cylinder:SetNWInt(_,v) self.index=v%6 end
function Cylinder:SetNWString() end -- never replicate the chamber contents
function B.Cylinder()
    local t=setmetatable({Drum={0,0,0,0,0,0},index=0,shift=weapons.GetStored(R.base).ShiftDrum},Cylinder)
    t.Drum[math.random(6)]=1
    return t
end
function Cylinder:Spin()
    local n=(math.random(6)-1-self.index)%6
    if n>0 then self:shift(n) end
end
function Cylinder:Pull()
    if self.spent then error('spent cylinder') end
    self.spent=self.Drum[1]==1
    if self.spent then self.Drum[1]=-1 end
    self:shift(1)
    return self.spent
end
function B.Ready()
    local base=weapons.GetStored(R.base)
    return base and base.ShiftDrum and weapons.GetStored(R.weapon) and weapons.GetStored(D.hands)
end
function B.CanSelect(m,w)
    if m.issuing==w:GetClass() then return true end
    local g=m.session.game
    if g and g.holder==m then return w==g.gun end
    return w==m.hands
end
function B.Equipped(m)
    return IsValid(m.hands) and m.p:GetActiveWeapon()==m.hands
end
function B.Arm(m)
    local p=m.p
    m.hands=p:GetWeapon(D.hands)
    if not IsValid(m.hands) then m.hands=D.Issue(m,D.hands) end
    p:SelectWeapon(D.hands)
    -- HG's voluntary fake checks fakecd. MOVETYPE_NONE also prevents
    -- collisions, impulses and command replay from walking a seat away.
    p.fakecd=math.huge
    p:SetMoveType(MOVETYPE_NONE)
    p:SetPos(m.spawn-vector_up*3.9)
    p:SetEyeAngles(Angle(R.pitch,m.angle.y,0))
end
local function rest(s)
    local g=s.game
    local gun=g.gun
    local side=g.owner==1 and -1 or 1
    gun:SetNoDraw(false)
    gun:SetMoveType(MOVETYPE_NONE)
    gun:AddSolidFlags(FSOLID_NOT_SOLID)
    gun:SetPos(s.center+Vector(g.state==R.pass and side*27 or 0,0,R.tableZ+1.25))
    gun:SetAngles(Angle(0,side*90,90))
    gun:DrawShadow(false)
    D.RefreshPrivacy(s,gun)
    gun:SetNWVector('pdCenter',s.center)
    gun:SetNWInt('pdSide',side)
    gun:SetNWInt('pdPose',g.state)
    gun:SetNWFloat('pdTime',g.started or 0)
end
function B.Prepare(s)
    s.game={owner=1,seq=0,cylinder=B.Cylinder(),state=R.table,used=false}
    local w=ents.Create(R.weapon)
    if not IsValid(w) then error('MR-96 creation failed') end
    s.game.gun=w
    D.Mark(s,w)
    w:SetPos(s.center+vector_up*(R.tableZ+1.25))
    w:Spawn()
    w:Activate()
    if not IsValid(w) then error('MR-96 spawn failed') end
    w:SetClip1(1)
    w:SetNWInt('Clip1',1)
    rest(s)
end
function B.Check(m)
    local s,p=m.session,m.p
    local g=s.game
    if not g or not IsValid(m.hands) or IsValid(p.FakeRagdoll) then return 'actor_lost' end
    if not IsValid(g.gun) or g.holder and g.gun:GetOwner()~=g.holder.p
        or not g.holder and IsValid(g.gun:GetOwner()) then return 'revolver_lost' end
    return B.CheckSeat(m,g.gun,g.holder==m)
end
function B.CheckSeat(m,gun,armed)
    local p=m.p
    if m.extra then
        for w in pairs(m.extra) do
            if IsValid(w) and w:GetOwner()==p and w~=gun and w~=m.hands then w:Remove() end
        end
        m.extra=nil
    end
    if p:GetMoveType()~=MOVETYPE_NONE then p:SetMoveType(MOVETYPE_NONE) end
    local wanted=armed and gun or m.hands
    if p:GetActiveWeapon()~=wanted then p:SelectWeapon(wanted:GetClass()) end
end
function B.Command(m,cmd)
    local s=m.session
    cmd:ClearButtons()
    cmd:ClearMovement()
    cmd:SetImpulse(0)
    if s.phase=='returning' then return end
    local opening=s.phase=='entering' and m.ack~=1 and 1-(s.enterAt-CurTime())/R.wake or nil
    if not opening and s.stakes and not s.stakes.first then opening=1 end
    cmd:SetViewAngles(R.ClampView(cmd:GetViewAngles(),m.angle.y,opening))
end

local function cue(s,state)
    local g=s.game
    local t=CurTime()
    g.state,g.seq,g.started=state,g.seq+1,t
    g.due=state~=R.ready and t+R.duration[state] or nil
    if IsValid(g.gun) then
        g.gun:SetNWInt('pdPose',state)
        g.gun:SetNWFloat('pdTime',t)
        g.gun:SetNWBool('pdSelf',g.inward==true)
        g.gun:SetNWBool('pdBurst',g.burst==true)
    end
    if D.debug then D.Log(s,B.Status(s)) end
    net.Start('bz_pd_turn')
    net.WriteUInt(s.id,32)
    net.WriteUInt(g.seq,32)
    net.WriteUInt(state,4)
    net.WriteUInt(s.pair[g.owner].uid,32)
    net.WriteBool(g.used)
    net.WriteBool(g.inward==true)
    net.WriteFloat(t)
    net.WriteBool(g.card==g.owner)
    net.Send({s.pair[1].p,s.pair[2].p})
end
function B.Begin(s,first,advantage)
    local g=s.game
    g.owner=first or 1
    g.card=advantage and g.owner or nil
    rest(s)
    cue(s,R.table)
end

local function receiveGun(m,w)
    -- The dropped entity normally has IsSpawned and cannot be picked
    -- up without USE. Authorize this exact handoff synchronously.
    local p=m.p
    local old=p.force_pickup
    p.force_pickup=true
    m.issuing,m.receiving=R.weapon,w
    w:RemoveSolidFlags(FSOLID_NOT_SOLID)
    w.IsSpawned=false
    local ok=D.Protect(p.PickupWeapon,p,w)
    p.force_pickup,m.issuing,m.receiving=old,nil,nil
    return ok and IsValid(w) and w:GetOwner()==p
end
local function take(s)
    local g=s.game
    local m=s.pair[g.owner]
    local w=g.gun
    if not IsValid(w) or IsValid(w:GetOwner()) or m.p:HasWeapon(R.weapon) then return D.End(s,'revolver_ownership') end
    if not receiveGun(m,w) then return D.End(s,'revolver_pickup') end
    g.holder=m
    -- rest() used the sender's side during the slide.
    w:SetNWInt('pdSide',g.owner==1 and -1 or 1)
    D.RefreshPrivacy(s,w)
    m.p:SelectWeapon(R.weapon)
    cue(s,R.take)
end

-- A bounded silhouette accommodates the offset of HG's physical muzzle.
-- There is no freely travelling projectile outside the trial.
local function aimedAt(p,q)
    local eye=p:EyePos()
    local dir=p:EyeAngles():Forward()
    local center=q:GetPos()+vector_up*51
    local along=(center-eye):Dot(dir)
    if along<=0 then return false end
    local impact=eye+dir*along
    local rel=impact-q:GetPos()
    if rel.x^2+rel.y^2>18*18 or rel.z<30 or rel.z>78 then return false end
    local tr=util.TraceLine({start=eye,endpos=center,mask=MASK_SHOT,filter={p,p:GetActiveWeapon()}})
    return not tr.StartSolid and (not tr.Hit or tr.Entity==q)
end
function B.Play(m,seq,action)
    local s=m.session
    local g=s.game
    if s.phase~='fight' or not g or g.seq~=seq or g.state~=R.ready or g.holder~=m
        or m.p:GetActiveWeapon()~=g.gun or not IsValid(g.gun) or g.gun:GetOwner()~=m.p then return end
    for _,v in ipairs(s.pair) do
        if not IsValid(v.p) or not v.p:Alive() or D.RealDead(v) or v.lost
            or not v.temporary.alive or IsValid(v.p.FakeRagdoll) then return end
    end
    if action==R.turn then
        if g.used then return end
        g.used=true
        cue(s,R.spin)
    elseif action==R.double then
        if g.card~=g.owner then return end
        -- The Q action explicitly names the opposite seat. Reuse the
        -- same aim, trigger, chamber advance, pause and live-shot path.
        g.card,g.again,g.burst,g.inward=nil,true,true,false
        cue(s,R.aim)
    elseif action==R.inward or action==R.shot then
        local other=s.pair[3-g.owner]
        if action==R.shot and not aimedAt(m.p,other.p) then
            BZ.Notify(m.p,'pd.aim')
            cue(s,R.ready)
            return
        end
        g.inward=action==R.inward
        cue(s,g.inward and R.self or R.aim)
    end
end
net.Receive('bz_pd_play',function(_,p)
    local m=D.actors[p]
    if not m or net.ReadUInt(32)~=m.session.id then return end
    local seq,action=net.ReadUInt(32),net.ReadUInt(2)
    D.Guard(m.session,B.Play,m,seq,action)
end)
function B.AllowDamage(s,victim,d)
    local g=s.game
    return g and g.hit==victim and d:GetInflictor()==g.gun and d:GetAttacker()==g.holder.p
end
local function fatal(s)
    local g=s.game
    local m=s.pair[g.inward and g.owner or 3-g.owner]
    local p=m.p
    g.gun:SetClip1(0)
    g.gun:SetNWInt('Clip1',0)
    cue(s,R.live)
    -- Deliver one localized hit through the existing HG damage router.
    -- The pre-existing carrier guard consumes temporary deaths, so the
    -- actual Player never passes through Source death or score handling.
    p:SetMoveType(MOVETYPE_WALK)
    p.fakecd=nil
    local d=DamageInfo()
    d:SetDamageType(DMG_BULLET)
    d:SetAttacker(g.holder.p)
    d:SetInflictor(g.gun)
    d:SetDamage(120)
    d:SetDamagePosition(p:EyePos()-vector_up*2)
    d:SetDamageForce(g.holder.p:EyeAngles():Forward()*(g.inward and -750 or 750))
    g.hit=p
    local ok=D.Protect(p.TakeDamageInfo,p,d)
    g.hit=nil
    if not ok then return D.End(s,'error') end
    if s.disposing or D.actors[p]~=m then return end
    D.Stakes.Decide(s,m)
    m.lost=true
    m.temporary.brain=1
    m.temporary.needotrub=true
    if not IsValid(p.FakeRagdoll) then D.Protect(hg.Fake,p,nil,true) end
    D.End(s,'temporary_death')
end
function B.Tick(s,t)
    local g=s.game
    if not g or not g.due or t<g.due or s.phase~='fight' then return end
    if not IsValid(g.gun) or g.holder and g.gun:GetOwner()~=g.holder.p then return D.End(s,'revolver_lost') end
    for _,m in ipairs(s.pair) do
        if m.lost or not m.temporary.alive then return D.End(s,'temporary_death') end
        if IsValid(m.p.FakeRagdoll) then return D.End(s,'actor_lost') end
    end
    local state=g.state
    g.due=nil
    if state==R.table then take(s)
    elseif state==R.pass then
        if g.holder then
            local from,w=g.holder,g.gun
            if not IsValid(w) or w:GetOwner()~=from.p then return D.End(s,'revolver_lost') end
            g.holder=nil
            from.p:DropWeapon(w)
            from.p:SelectWeapon(D.hands)
            if not IsValid(w) or IsValid(w:GetOwner()) then return D.End(s,'revolver_drop') end
            rest(s)
            g.due=math.max(g.started+R.duration[R.pass],t+.25)
        else
            g.owner=3-g.owner
            g.used=false
            take(s)
        end
    elseif state==R.spin then
        g.cylinder:Spin()
        cue(s,R.ready)
    elseif state==R.take then
        if g.holder.p:GetActiveWeapon()~=g.gun then return D.End(s,'revolver_equip') end
        cue(s,R.ready)
    elseif state==R.aim or state==R.self then
        if g.cylinder:Pull() then fatal(s) else cue(s,R.dry) end
    elseif state==R.dry and g.again then
        g.again=nil
        cue(s,R.aim)
    elseif state==R.dry then
        local keep=g.inward
        g.inward,g.burst=false,nil
        cue(s,keep and R.ready or R.pass)
        if not keep then g.due=g.started+R.setDown end
    end
end
function B.Finish(s)
    local g=s.game
    if not g then return end
    local w=g.gun
    if IsValid(w) then
        if IsValid(w.fakeGun) then D.Mark(s,w.fakeGun) end
        if w.RemoveFake then D.Protect(w.RemoveFake,w) end
        local p=w:GetOwner()
        if IsValid(p) then D.Protect(p.DropWeapon,p,w) end
        if IsValid(w) then w:Remove() end
    end
    s.game=nil
end
local labels={[R.table]='table',[R.take]='take',[R.ready]='ready',[R.spin]='spin',
    [R.aim]='aim',[R.self]='self',[R.dry]='dry',[R.pass]='pass',[R.live]='live'}
function B.Status(s)
    local g=s.game
    if not g then return end
    if s.stakes and s.stakes.untilTime then
        return ('roulette=table phase=%s remaining=%.2f'):format(s.phase,math.max(0,s.stakes.untilTime-CurTime()))
    end
    return ('roulette=%s turn=%d seq=%d spun=%s gun=%s'):format(
        labels[g.state],s.pair[g.owner].uid,g.seq,tostring(g.used),tostring(g.gun or 'table'))
end
