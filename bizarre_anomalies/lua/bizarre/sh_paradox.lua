if BZ.Paradox and BZ.Paradox.Reset then BZ.Paradox.Reset() end
local P={owners={}}
BZ.Paradox=P
BZ.Config.ParallelParadox={
    lastChance={cooldown=300,blood=2000},targetRange=2400,aimRadius=44,aimSlack=2.4,
    invasion={cd=45,fusion=.7,pull=42,sight=2400,observe=.12,hysteresis=.30,
        warningRange=1400,warningSound='bizarre_anomalies/paradox/pursuit.wav'},
    double={hp=60,warning=.48,kickCD=5,diveMin=12,diveMax=15,diveDistance=225},
    swap={cd=8,identity=2.5},
    fall=2.25,mark=2,step=.08,pathBudget=3,traceBudget=96,refresh=.55,retry=1.6
}
P.C=BZ.Config.ParallelParadox
P.names={'PARALLEL INVASION','DEAD DOUBLE','DIMENSIONAL SWAP'}
P.orders={'FOLLOW','HOLD','MOVE','HUNT','ENGAGE','MIMIC'}
P.dismiss,P.replace,P.frag,P.flash=7,8,9,10
P.events={birth=1,fall=2,warning=3,fusion=4,breakup=5,explode=6,merge=7,dismiss=8}
P.sounds={'rift','dissolve','warning','fusion','breakup',nil,'collapse','dissolve'}
-- Shared prediction only during the latch. Leave aiming and the trigger alone.
function P.PullMove(move,point)
    local v=point-move:GetOrigin()
    v.z=0
    local dz=move:GetVelocity().z
    v=v:GetNormalized()*math.min(295,math.max(0,v:Length2D()-24)*10)
    v.z=dz
    move:SetForwardSpeed(0); move:SetSideSpeed(0); move:SetUpSpeed(0)
    move:SetVelocity(v)
end
P.class='bz_parallel_echo'
P.mins=Vector(-15,-15,0)
P.maxs=Vector(15,15,71)
-- The same angular ranking is used for the HUD and for the authoritative swap.
-- Aim at the closest point on the clone's vertical centreline, not just its feet.
function P.Select(slots,src,dir,all)
    local winner,best=0,-2
    for i=1,2 do
        local x=slots[i]
        if x and (all or not x.inv) and IsValid(x.e) then
            local rag=x.e:GetNWEntity('BZ.PP.Dive')
            local foot=IsValid(rag) and rag:GetPos() or x.e:GetPos()
            local dist=math.sqrt((src.x-foot.x)^2+(src.y-foot.y)^2)
            local z=math.Clamp(src.z+dir.z*dist/math.max(.001,dir:Length2D()),foot.z+7,foot.z+66)
            local delta=Vector(foot.x,foot.y,z)-src
            local len=math.max(delta:Length(),.01)
            local dot=dir:Dot(delta)/len
            local tolerance=P.C.aimRadius+math.tan(math.rad(P.C.aimSlack))*len
            if dot>0 and dot>best and (1-dot*dot)*len*len<=tolerance*tolerance then
                winner,best=i,dot
            end
        end
    end
    return winner
end
function P.FreeSlot(s)
    for i=1,2 do if not s.slots[i] then return i end end
end
local actor={Type='nextbot',Base='base_nextbot',PrintName='Parallel Echo',Spawnable=false,RenderGroup=RENDERGROUP_OPAQUE}
if SERVER then
    function actor:Initialize()
        self:SetCollisionBounds(P.mins,P.maxs)
        self:SetLagCompensated(true)
        self.loco:SetDesiredSpeed(0)
        self.loco:SetAcceleration(810)
        self.loco:SetDeceleration(930)
        self.loco:SetStepHeight(23)
        self.loco:SetDeathDropHeight(80)
        self.loco:SetMaxYawRate(225)
        self.loco:SetJumpGapsAllowed(false)
    end
    -- The base_nextbot coroutine drives native locomotion between decisions.
    function actor:RunBehaviour()
        while IsValid(self) do
            local x=self.BZParallel
            if x and x.drive and not x.frozen then P.Drive(x,CurTime()) end
            coroutine.yield()
        end
    end
    function actor:BodyUpdate()
        local x=self.BZParallel
        if not x or x.frozen or x.dive then return end
        P.Animate(x)
        self:FrameAdvance()
    end
    function actor:OnTakeDamage(d)
        if self.BZParallel then P.Hurt(self.BZParallel,d) end
        return 0
    end
    function actor:OnKilled(d)
        local x=self.BZParallel
        if not x then return end
        if x.inv then self:SetHealth(self:GetMaxHealth()) else P.Broken(x,d) end
    end
    function actor:OnRemove()
        if self.BZParallel then P.Destroy(self.BZParallel,'lost') end
    end
else
    include('bizarre/paradox/cl_actor.lua')(actor)
end
scripted_ents.Register(actor,P.class)
