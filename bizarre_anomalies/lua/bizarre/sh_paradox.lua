if BZ.Paradox and BZ.Paradox.Reset then BZ.Paradox.Reset() end
local P={owners={}}
BZ.Paradox=P
BZ.Config.ParallelParadox={
    secondChance=true, targetRange=2400, aimRadius=44, aimSlack=2.4,
    invasion={hp=100,life=25,cd=45,fusion=.7,speed=.85},
    double={hp=60,life=20,cd=20,warning=.48,radius=94,grenade='ent_hg_grenade_m67'},
    swap={cd=8,identity=1.5},
    step=.05,navBudget=64,traceBudget=180,navLimit=96,refresh=.65
}
P.C=BZ.Config.ParallelParadox
P.names={'PARALLEL INVASION','DEAD DOUBLE','DIMENSIONAL SWAP'}
P.locale={
    ru={ready='ГОТОВО',use='Применить',target='Нужна цель',empty='Нет двойника',space='Нет безопасного места',
        aim='Выберите двойника',chase='Погоня',idle='Ожидает',focus='Выбран',cancel='Отзыв',
        fusion='Слияние',busy='Недоступно',warning='Подрыв',paused='Пауза',wheel='Выбор',
        redirect='Цель / отзыв',bound='Цель изменена',lock='Подавлено',spent='Исчерпано',none='Выключено'},
    en={ready='READY',use='Use',target='Target required',empty='No double',space='Unsafe position',
        aim='Aim at a double',chase='Pursuit',idle='Idle',focus='Selected',cancel='Recalled',
        fusion='Fusion',busy='Unavailable',warning='Detonating',paused='Paused',wheel='Cycle',
        redirect='Target / recall',bound='Target changed',lock='Suppressed',spent='Spent',none='Disabled'}
}
P.events={birth=1,swap=2,warning=3,fusion=4,breakup=5,explode=6,save=7,merge=8}
P.sounds={'rift','shift','warning','fusion','breakup',nil,'shift','breakup'}
P.class='bz_parallel_echo'
P.mins=Vector(-15,-15,0)
P.maxs=Vector(15,15,71)
-- The same angular ranking is used for the HUD and for the authoritative swap.
-- Aim at the closest point on the clone's vertical centreline, not just its feet.
function P.Select(slots,src,dir)
    local winner,best=0,-2
    for i=1,2 do
        local x=slots[i]
        if x and IsValid(x.e) then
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
function P.Charge(s,t)
    for i=1,2 do if not s.slots[i] and s.charges[i]<=t then return i end end
end
local actor={Type='anim',Base='base_anim',Spawnable=false,AutomaticFrameAdvance=true,RenderGroup=RENDERGROUP_OPAQUE}
if SERVER then
    function actor:Initialize()
        self:SetMoveType(MOVETYPE_NONE)
        self:SetSolid(SOLID_BBOX)
        self:SetCollisionBounds(P.mins,P.maxs)
        self:SetLagCompensated(true)
    end
    function actor:OnTakeDamage(d)
        if self.BZParallel then P.Hurt(self.BZParallel,d) end
    end
    function actor:OnRemove()
        if self.BZParallel then P.Destroy(self.BZParallel,'lost') end
    end
else
    include('bizarre/paradox/cl_actor.lua')(actor)
end
scripted_ents.Register(actor,P.class)
