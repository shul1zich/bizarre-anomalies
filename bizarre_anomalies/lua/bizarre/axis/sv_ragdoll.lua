local A=BZ.Axis
local id='BZ.Axis'
local tracked={}
local original,bridge
-- GetUpPos is the narrow extension point used by hg.FakeUp after its stun,
-- speed and consciousness checks and before its technical OverrideSpawn.
local function stand(s,center)
    local n=s.up
    local x=A.Flat(s.p:EyeAngles():Forward(),n)
    local y=x:Cross(n)
    local _,c=A.Box(s,n,true)
    local filter={s.p,s.rag}
    for _,v in ipairs({vector_origin,x*16,-x*16,y*16,-y*16}) do
        local pt=center+v
        local tr=util.TraceLine({start=pt,endpos=pt-n*96,mask=MASK_PLAYERSOLID,filter=filter})
        if tr.Hit and not tr.StartSolid and tr.HitNormal:Dot(n)>.72 then
            local feet=tr.HitPos+n*A.skin
            local route=A.Trace(s,center,pt,Vector(3,3,3),filter)
            if not route.Hit and not route.StartSolid and A.Fits(s,feet,n,true,filter) then
                local body=A.Trace(s,pt,feet+c,Vector(3,3,3),filter)
                if not body.Hit and not body.StartSolid then return feet end
            end
        end
    end
end
local function track(s,rag)
    s.rag=rag; tracked[s.p]=s
    if not bridge and hg and hg.GetUpPos then
        original=hg.GetUpPos
        local previous=original
        bridge=function(p,pos,...)
            local state=tracked[p]
            if state and state.active and IsValid(state.rag) and p.FakeRagdoll==state.rag then
                return stand(state,pos)
            end
            return previous(p,pos,...)
        end
        hg.GetUpPos=bridge
    end
end
function A.Untrack(s)
    tracked[s.p]=nil; s.rag=nil
    if not next(tracked) and bridge then
        if hg and hg.GetUpPos==bridge then hg.GetUpPos=original end
        bridge=nil; original=nil
    end
end
hook.Add('Ragdoll_Create',id,function(p,rag)
    local s=A.owners[p]
    if not s or not s.active or not IsValid(rag) or p:InVehicle() then return end
    -- hg.Ragdoll_Create translated every part by world up * 36 relative
    -- to the pelvis. Undo only this translation. Preserve pose, forces,
    -- amputations, angular velocities and the velocity inherited from p.
    local n=A.Up(s,CurTime())
    local _,offset=A.Box(s,n,s.duck)
    local actual=rag:GetPhysicsObjectNum(0)
    if not IsValid(actual) then return end
    local delta=p:GetPos()+offset-actual:GetPos()
    if delta:LengthSqr()>96*96 then return end
    for i=0,rag:GetPhysicsObjectCount()-1 do
        local b=rag:GetPhysicsObjectNum(i)
        if IsValid(b) then b:SetPos(b:GetPos()+delta) end
    end
end)
hook.Add('Fake',id,function(p,rag)
    local s=A.owners[p]
    if not s or s.exiting or not s.active or not IsValid(rag) then return end
    if s.turn and s.turn.free then A.Suppress(p); return end
    s.up=A.Up(s,CurTime()); s.turn=nil; s.floor=nil
    track(s,rag)
    A.Sync(s)
end)
hook.Add('Fake Up',id,function(p)
    local s=tracked[p]
    if not s then return end
    A.Untrack(s)
    s.hull=nil; A.Hull(s,s.up,true)
    A.Sync(s)
end)
function A.RagTick(s)
    local p=s.p
    local rag=p.FakeRagdoll
    if not IsValid(rag) then
        if s.rag then A.Untrack(s) end
        return
    end
    if rag~=s.rag then track(s,rag) end
    if not p:Alive() or BZ.Mandom.IsProtected(rag) then return end
    -- ApplyForceCenter is an impulse. Cancel only this skeleton's gravity,
    -- not constraints, grab forces, bleeding, or gravity on dropped objects.
    local dv=(-s.up*A.Gravity(p)-physenv.GetGravity())*engine.TickInterval()
    for i=0,rag:GetPhysicsObjectCount()-1 do
        local part=rag:GetPhysicsObjectNum(i)
        if IsValid(part) and part:IsMotionEnabled() and part:IsGravityEnabled() then
            part:ApplyForceCenter(dv*part:GetMass())
        end
    end
end
