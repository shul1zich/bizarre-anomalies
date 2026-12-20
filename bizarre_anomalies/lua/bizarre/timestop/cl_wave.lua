local T=BZ.TimeStop
local sin,cos,pi=math.sin,math.cos,math.pi
local glow=Material('sprites/light_glow02_add')
local beam=Material('trails/laser')
local cream=Color(255,235,184)
local gold=Color(225,152,58)
local ring={}
for i=0,64 do ring[i]=Vector(cos(i*pi/32),sin(i*pi/32),0) end
local function ease(x) x=math.Clamp(x,0,1); return x*x*(3-2*x) end

-- Add a short torso twist and a sweeping arm over the native gait.
-- No view manipulation, server bone mutation or changes to the physical ragdoll.
local pose={
    Spine2=Angle(4,-14,-7),Spine4=Angle(5,-11,-8),Head1=Angle(-9,17,5),
    R_Clavicle=Angle(-4,8,-8),R_UpperArm=Angle(-26,-55,35),R_Forearm=Angle(2,-32,-14),
    R_Hand=Angle(8,-5,19),L_UpperArm=Angle(10,22,-18),L_Forearm=Angle(0,-14,0)
}
function T.EndPose(q)
    local p=q.model
    if IsValid(p) and p:GetModel()==q.mesh then
        for bone,a in pairs(q.bones or {}) do
            if p:GetManipulateBoneAngles(bone)==a.last then p:ManipulateBoneAngles(bone,a.base,false) end
        end
    end
    q.bones=nil; q.model=nil
end
function T.Pose(q,t)
    local p=Entity(q.owner)
    if not IsValid(p) or not p:IsPlayer() or p:IsDormant() or not p:Alive() or BZ.Body(p)~=p then T.EndPose(q); return end
    if q.model~=p or p:GetModel()~=q.mesh then
        T.EndPose(q)
        q.bones={}; q.model=p; q.mesh=p:GetModel()
        for key,a in pairs(pose) do
            local i=p:LookupBone('ValveBiped.Bip01_'..key)
            if i then q.bones[i]={base=p:GetManipulateBoneAngles(i),delta=a} end
        end
    end
    local u=(t-q.start)/T.C.preparation
    local v=ease(u*1.65)*(1-ease((u-.8)*5))
    for bone,a in pairs(q.bones) do
        local current=p:GetManipulateBoneAngles(bone)
        if a.last and current~=a.last then a.base=current end
        a.last=a.base+a.delta*v
        p:ManipulateBoneAngles(bone,a.last,false)
        a.last=p:GetManipulateBoneAngles(bone)
    end
    q.center=p:WorldSpaceCenter()
end
local function ripple(pos,r,tilt,fade)
    local c=Color(255,222,149,220*fade)
    render.SetMaterial(beam); render.StartBeam(65)
    for i=0,64 do
        local unit=ring[i]
        render.AddBeam(pos+Vector(unit.x,unit.y,unit.x*tilt)*r,2+9*fade,i*.125,c)
    end
    render.EndBeam()
end
function T.Scene(q,t)
    if q.prep then
        local u=ease((t-q.start)/T.C.preparation)
        ripple(q.center,85-60*u,.26,u*.74)
        return
    end
    local u=(t-q.start)/.64
    if u>=0 and u<1 then
        local radius=24+1250*u*u
        ripple(q.center,radius,.14,1-u)
        ripple(q.center,radius*.92,-.27,(1-u)*.55)
        render.SetMaterial(glow)
        render.DrawSprite(q.center,150*(1-u),150*(1-u),cream)
    end
    for _,b in ipairs(q.traces) do
        render.SetMaterial(beam); render.DrawBeam(b.p-b.v*10,b.p,1.3,0,1,gold)
        render.DrawBeam(b.p-b.v*2,b.p,.85,0,1,cream)
        render.SetMaterial(glow); render.DrawSprite(b.p,2,2,cream)
    end
end
local grade={['$pp_colour_addr']=0,['$pp_colour_addg']=0,['$pp_colour_addb']=0,
    ['$pp_colour_mulr']=0,['$pp_colour_mulg']=0,['$pp_colour_mulb']=0}
local function repaint(ent)
    if not IsValid(ent) or ent:IsDormant() or ent:GetNoDraw() or ent:GetMaterial()=='NULL' then return end
    if ent==LocalPlayer() and not ent:ShouldDrawLocalPlayer() then return end
    ent:DrawModel()
end
function T.Grade(q,t)
    if q.prep then return end
    local age=t-q.start
    local out=q.release and ease((t-q.release)/.52) or 0
    local inv=ease(age/.055)*(1-ease((age-.075)/.19))*(1-out)
    local warning=not q.release and q.ends-t<=1 and .5+.5*cos((q.ends-t)*4*pi) or 0
    local flash=out*(1-out)*.52
    grade['$pp_colour_addr']=warning*.045+flash*.2
    grade['$pp_colour_addg']=warning*.018
    grade['$pp_colour_brightness']=-inv+flash-.045*(1-out)
    grade['$pp_colour_contrast']=1-2*inv+.08*(1-out)
    grade['$pp_colour_colour']=1-ease(age/.24)*(1-out)*.98
    DrawColorModify(grade)
    if inv>.06 or out>.985 then return end
    cam.Start3D()
    for i,ends in pairs(q.mobile) do
        local p=Entity(i)
        if IsValid(p) and p:IsPlayer() and p:Alive() and (ends>t or i==q.owner) then
            T.Safe(repaint,BZ.Body(p))
        end
    end
    cam.End3D()
end
