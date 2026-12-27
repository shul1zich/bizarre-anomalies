if BZ.Paradox and BZ.Paradox.Reset then BZ.Paradox.Reset() end
local P={owners={}}
BZ.Paradox=P
BZ.Config.ParallelParadox={
    lastChance={cooldown=400,blood=2000},targetRange=2400,aimRadius=44,aimSlack=2.4,
    invasion={cd=45,delay=5,approach=.86,fusion=.7,pull=42,sight=2400,observe=.12,hysteresis=.30,
        warningRange=1400,warningSound='bizarre_anomalies/paradox/pursuit.wav'},
    double={hp=60,warning=.48,kickCD=5,diveMin=12,diveMax=15,diveDistance=225},
    swap={cd=8,identity=2.5},
    shock={threshold=3,visual=7,rise=.65,hold=7,release=3,strength=68,limit=76},
    fall=2.25,mark=5,step=.08,pathBudget=3,traceBudget=96,refresh=.55,retry=1.6
}
P.C=BZ.Config.ParallelParadox
P.names={'PARALLEL INVASION','DEAD DOUBLE','DIMENSIONAL SWAP'}
-- Retain order IDs for protocol compatibility while imitation is suspended.
P.weaponEcho=false
P.orders={'FOLLOW','HOLD','MOVE','HUNT','ENGAGE','MIMIC'}
P.dismiss,P.replace,P.frag,P.flash=7,8,9,10
P.standard,P.shy,P.curious=1,2,3
P.variants={[6]=P.standard,[11]=P.shy,[12]=P.curious}
P.profiles={'STANDARD','SHY','CURIOUS'}
-- Final transient of rift.wav, shared by rendering and collision handoff.
P.lockTime=.82
P.events={birth=1,fall=2,warning=3,fusion=4,breakup=5,explode=6,merge=7,dismiss=8,arrival=9,fracture=10}
P.sounds={'rift','dissolve','warning','fusion','breakup',nil,'collapse','dissolve','rift','fracture'}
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
function P.Ordinary(x)
    return x and not x.dead and not x.inv and x.hp>0 and IsValid(x.e)
        and not (x.e.IsMarkedForDeletion and x.e:IsMarkedForDeletion())
        and (not x.dive or IsValid(x.dive.rag))
end
function P.Select(slots,src,dir,all)
    local winner,best,nearest=0,-2,math.huge
    local second
    for i=1,2 do
        local x=slots[i]
        if P.Ordinary(x) or all and x and x.inv and IsValid(x.e) then
            local rag=x.e:GetNWEntity('BZ.PP.Dive')
            local foot=IsValid(rag) and rag:GetPos() or x.e:GetPos()
            local dist=math.sqrt((src.x-foot.x)^2+(src.y-foot.y)^2)
            local z=IsValid(rag) and rag:WorldSpaceCenter().z or math.Clamp(src.z+dir.z*dist/math.max(.001,dir:Length2D()),foot.z+7,foot.z+66)
            local delta=Vector(foot.x,foot.y,z)-src
            local len=math.max(delta:Length(),.01)
            local dot=dir:Dot(delta)/len
            local tolerance=P.C.aimRadius+math.tan(math.rad(P.C.aimSlack))*len
            if dot>0 and (1-dot*dot)*len*len<=tolerance*tolerance then
                second=winner>0
                if dot>best or dot==best and len<nearest then winner,best,nearest=i,dot,len end
            end
        end
    end
    if second then
        -- Only ambiguous outlines need an exact ray. Ignore the world and
        -- unrelated actors, which must not break selection through walls.
        local a,b=slots[1].e,slots[2].e
        local ar,br=a:GetNWEntity('BZ.PP.Dive'),b:GetNWEntity('BZ.PP.Dive')
        if IsValid(ar) then a=ar end
        if IsValid(br) then b=br end
        local tr=util.TraceLine({start=src,endpos=src+dir*32768,ignoreworld=true,mask=MASK_SHOT,
            filter=function(ent) return ent==a or ent==b end})
        if tr.Entity==a then return 1 elseif tr.Entity==b then return 2 end
    end
    return winner
end
-- Both sides trace the same surface. Reject stale, occluded or replaced
-- panels at confirmation.
P.panels={prop_door=true,prop_door_rotating=true,func_door=true,func_door_rotating=true}
function P.MoveRay(p,slots,src,hint)
    local dir=p:EyeAngles():Forward()
    if hint then
        local delta=hint.pos-src
        local dist=delta:Length()
        if not (dist>0 and dist<=P.C.targetRange+1) then return end
        local ray=delta/dist
        if ray:Dot(dir)<.96 then return end
        dir=ray
    end
    local body=BZ.Body(p)
    local filter={p,body}
    local w=p:GetActiveWeapon()
    if IsValid(w) then filter[#filter+1]=w end
    if IsValid(body.fakeGun) then filter[#filter+1]=body.fakeGun end
    for _,x in pairs(slots) do
        if IsValid(x.e) then
            filter[#filter+1]=x.e
            local rag=x.e:GetNWEntity('BZ.PP.Dive')
            if IsValid(rag) then filter[#filter+1]=rag end
        end
    end
    local tr=util.TraceLine({start=src,endpos=src+dir*P.C.targetRange,filter=filter,mask=MASK_SHOT})
    if not tr.Hit or tr.HitSky or tr.StartSolid or not tr.HitNormal or not tr.HitPos then return end
    local e=tr.Entity
    local door=IsValid(e) and P.panels[e:GetClass()] and not e:GetNoDraw() and e or nil
    if not door and (tr.HitNormal.z<.65 or BZ.PlayerOfBody(e) or IsValid(e) and e.BZParallel) then return end
    if hint and (hint.index~=(door and door:EntIndex() or 0) or hint.pos:DistToSqr(tr.HitPos)>2^2) then return end
    return tr,door
end

-- Only the soft acquisition expands the ray. Movement still needs the
-- exact ground trace. No client-supplied target is ever authoritative.
local pad=Vector(76,76,76)
local function visiblePlayer(p,q)
    if not IsValid(q) or q==p or not q:IsPlayer() or not q:Alive() then return false end
    if CLIENT and q:IsDormant() then return false end
    if SERVER and not BZ.Schultz.Live(q) then return false end
    return not BZ.Schultz.Hidden(q)
end
function P.Pick(p,src,dir,filter,soft)
    local limit=P.C.targetRange
    local dst=src+dir*limit
    local tr=util.TraceLine({start=src,endpos=dst,filter=filter,mask=MASK_SHOT})
    local direct=BZ.PlayerOfBody(tr.Entity)
    if visiblePlayer(p,direct) then return direct,tr,tr.HitPos end
    if not soft or tr.StartSolid then return nil,tr end
    local best,chosen,mark,nearest,checked=0,nil,nil,math.huge,{}
    for _,ent in ipairs(ents.FindAlongRay(src,dst,-pad,pad)) do
        local q=BZ.PlayerOfBody(ent)
        if q and not checked[q] and visiblePlayer(p,q) and (CLIENT or not P.Protected(q)) then
            checked[q]=true
            local body=BZ.Body(q)
            local c=body:WorldSpaceCenter()
            local head=body==q and q:EyePos() or c
            local height=math.Clamp(src.z+dir.z*(c-src):Dot(dir),body:GetPos().z+8,head.z)
            local pt=body==q and Vector(c.x,c.y,height) or c
            for i=1,body==q and 3 or 1 do
                local at=i==1 and pt or i==2 and c or head
                local v=at-src
                local dist=v:Length()
                local dot=dir:Dot(v)/math.max(.001,dist)
                local slack=math.min(76,19+dist*.036)
                if dist<=limit and dot>.966 and (dot>best or dot==best and dist<nearest)
                    and (1-dot*dot)*dist*dist<=slack*slack then
                    local ray=util.TraceLine({start=src,endpos=at,filter=filter,mask=MASK_SHOT})
                    if not ray.StartSolid and (not ray.Hit or ray.Entity==body or ray.Entity==q) then
                        best,chosen,mark,nearest=dot,q,at,dist
                        break
                    end
                end
            end
        end
    end
    return chosen,tr,mark
end
function P.FreeSlot(s)
    for i=1,2 do if not s.slots[i] then return i end end
end
local actor={Type='nextbot',Base='base_nextbot',PrintName='Parallel Echo',Spawnable=false,RenderGroup=RENDERGROUP_OPAQUE}
if SERVER then
    function actor:Initialize()
        self:SetCollisionBounds(P.mins,P.maxs)
        self:SetLagCompensated(true)
        self:SetCustomCollisionCheck(true)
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
            if x and not x.frozen then
                if x.retreat and not BZ.TimeStop.world and not BZ.Mandom.TemporalBusy() then
                    if CurTime()<x.backUntil and self:GetPos():DistToSqr(x.retreat)>6^2 then
                        self.loco:Approach(x.retreat,1)
                    else x.retreat=nil; self.loco:SetDesiredSpeed(0) end
                elseif x.drive then P.Drive(x,CurTime()) end
            end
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
