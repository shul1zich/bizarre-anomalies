if BZ.Paradox and BZ.Paradox.Reset then BZ.Paradox.Reset() end
local P={owners={}}
BZ.Paradox=P
BZ.Config.ParallelParadox={
    lastChance={cooldown=300,blood=2000},targetRange=2400,aimRadius=44,aimSlack=2.4,
    invasion={cd=45,fusion=.7,pull=42},
    double={hp=60,warning=.48,radius=94,grenade='ent_hg_grenade_m67'},
    swap={cd=8,identity=2.5},
    fall=2.25,mark=2,step=.08,pathBudget=3,traceBudget=96,refresh=.55,retry=1.6
}
P.C=BZ.Config.ParallelParadox
P.names={'PARALLEL INVASION','DEAD DOUBLE','DIMENSIONAL SWAP'}
P.orders={'FOLLOW','HOLD','MOVE','HUNT','ENGAGE','MIMIC'}
P.dismiss,P.replace=7,8
P.locale={
    ru={full='Освободите слот через СКМ',hunt='Отменить погоню',remove='Убрать',replace='Пересоздать',
        noPath='Нет пути',free='Свободно',immortal='Бессмертен',orders='СКМ   ·   ПРИКАЗЫ',point='СКМ — точка',enemy='СКМ — противник',back='ПКМ — отмена',
        echo='Эхо',ordersHelp={'Идти следом','Ждать на месте','Бежать к точке','Атаковать взрывом','Имитировать огонь','Вести себя обычно'},
        ready='ГОТОВО',use='Применить',target='Нужна цель',empty='Нет двойника',space='Нет безопасного места',
        aim='Выберите двойника',chase='Погоня',idle='Ожидает',focus='Выбран',cancel='Отзыв',
        fusion='Слияние',busy='Недоступно',warning='Подрыв',paused='Пауза',wheel='Выбор',
        redirect='Цель / отзыв',bound='Цель изменена',lock='Подавлено',},
    en={full='Free a slot via MMB',hunt='Cancel pursuit',remove='Dismiss',replace='Recreate',
        noPath='No route',free='Free',immortal='Immortal',orders='MMB   ·   ORDERS',point='MMB — location',enemy='MMB — target',back='RMB — cancel',
        echo='Echo',ordersHelp={'Follow me','Stay here','Move to point','Detonate near target','Simulate gunfire','Blend in'},
        ready='READY',use='Use',target='Target required',empty='No double',space='Unsafe position',
        aim='Aim at a double',chase='Pursuit',idle='Idle',focus='Selected',cancel='Recalled',
        fusion='Fusion',busy='Unavailable',warning='Detonating',paused='Paused',wheel='Cycle',
        redirect='Target / recall',bound='Target changed',lock='Suppressed',}
}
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
            local foot=x.e:GetPos()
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
        self.loco:SetStepHeight(20)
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
        if not x or x.frozen then return end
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
