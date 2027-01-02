-- Session-local, private until the same server deadline for both seats.
local D=BZ.Dimension
local W={}
D.Stakes=W
util.AddNetworkString('bz_pd_bid')

local function publish(s,reveal)
    local w=s.stakes
    net.Start('bz_pd_bid')
    net.WriteUInt(s.id,32)
    net.WriteBool(reveal)
    net.WriteFloat(w.untilTime)
    if reveal then
        net.WriteUInt(w[1],3)
        net.WriteUInt(w[2],3)
    end
    net.Send({s.pair[1].p,s.pair[2].p})
end

function W.Open(s,t)
    s.stakes={1,1,untilTime=t+D.bidSeconds}
    publish(s,false)
end

net.Receive('bz_pd_bid',function(_,p)
    local m=D.actors[p]
    if not m then return end
    local s=m.session
    local w=s.stakes
    if not w or s.phase~='entering' and s.phase~='betting' or w.first or CurTime()>=w.untilTime then return end
    if net.ReadUInt(32)~=s.id then return end
    local k=net.ReadUInt(3)
    if k>=1 and k<=D.stakeCount then w[s.pair[1]==m and 1 or 2]=k end
end)

-- Keep the existing admission and both organism checks. No independent
-- timers, no polling of inventory, no disclosure in public status snapshots.
function W.Advance(s,t)
    local w=s.stakes
    if not w or t<w.untilTime then return end
    if s.phase=='betting' then
        w.first=w[1]>=w[2] and 1 or 2
        w.advantage=w[1]~=w[2]
        s.phase,s.stage='reveal','reveal'
        w.untilTime=t+D.revealSeconds
        publish(s,true)
    elseif s.phase=='reveal' then
        w.untilTime=nil
        s.phase,s.stage='fight','fight'
        s.trial.Begin(s,w.first,w.advantage)
    end
end

-- Only a trial may certify a decisive result. Losing an actor, a panel,
-- an original body, a weapon, or a connection is never a verdict.
function W.Decide(s,m)
    local w=s.stakes
    if not w or w.loser or not w.first or s.phase~='fight' and s.reason~='temporary_death' then return end
    if m==s.pair[1] or m==s.pair[2] then w.loser=m end
end
function W.Settle(s)
    local w=s.stakes
    s.stakes=nil
    if not w or not w.loser or (s.reason~='temporary_death' and s.reason~='word_timeout') or s.failedReturn then return end
    local m=w.loser
    local p=m.p
    if not IsValid(p) or not p:Alive() or p.organism~=m.real or not m.real.alive or p.BZPocketLink then return end
    D.Penalties.Apply(p,w[s.pair[1]==m and 1 or 2])
end
