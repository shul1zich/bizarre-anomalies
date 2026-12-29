local D=BZ.Dimension
local bor,band=bit.bor,bit.band
local edge=bor(IN_ATTACK,IN_ATTACK2,IN_JUMP,IN_RELOAD,IN_USE)
local function clear(cmd)
    cmd:ClearButtons()
    cmd:ClearMovement()
    cmd:SetImpulse(0)
end

-- HG can clear movement on unconscious players before StartCommand.
-- Receive pre-prediction input from that user only, never a body ID or a
-- position. Missing/reordered packets cannot leave a movement key down.
net.Receive('bz_pd_input',function(_,p)
    local m=D.members[p]
    if not m or not m.link or m.session.phase~='fight' or net.ReadUInt(32)~=m.session.id then return end
    local seq=net.ReadUInt(16)
    if m.seq and ((seq-m.seq)%65536>=32768 or m.seq==seq) then return end
    m.seq=seq
    local v=m.input
    v.at=CurTime()
    v.angle=Angle(math.Clamp(net.ReadInt(16)*.01,-89,89),math.NormalizeAngle(net.ReadInt(16)*.01),0)
    v.forward=math.Clamp(net.ReadInt(16),-10000,10000)
    v.side=math.Clamp(net.ReadInt(16),-10000,10000)
    local buttons=band(net.ReadUInt(32),D.mask)
    v.edge=bor(v.edge or 0,band(buttons,edge))
    v.buttons=buttons
end)

local function action(m,kind)
    local b=m.bot
    if not IsValid(b) or not b:Alive() or not b.organism or b.organism.otrub then return end
    if kind==1 then
        if b.organism.canmove and not IsValid(b.FakeRagdoll) then b:LegAttack() end
    elseif (b.fakecd or 0)<=CurTime() and not b:IsFrozen() then
        if IsValid(b.FakeRagdoll) then hg.FakeUp(b) else hg.Fake(b) end
    end
end
net.Receive('bz_pd_action',function(_,p)
    local m=D.members[p]
    if m and m.link and m.session.phase=='fight' and net.ReadUInt(32)==m.session.id then
        local kind=net.ReadUInt(2)
        if kind==1 or kind==2 then D.Guard(m.session,action,m,kind) end
    end
end)

function D.Command(p,cmd)
    local m=D.members[p]
    if m and m.link then
        clear(cmd)
        cmd:SetViewAngles(m.original)
        return
    end
    m=D.actors[p]
    if not m then return end
    clear(cmd)
    local v=m.input
    if m.session.phase~='fight' or not v.at or CurTime()-v.at>.25 or not p:Alive()
        or not p.organism or p.organism.otrub then
        v.edge=0
        return
    end
    cmd:SetViewAngles(v.angle)
    p:SetEyeAngles(v.angle)
    local keys=bor(v.buttons,v.edge or 0)
    v.edge=0
    cmd:SetButtons(keys)
    cmd:SetForwardMove(v.forward)
    cmd:SetSideMove(v.side)
end
