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
-- sv_control uses just these two factors for the costs of gripping
-- and pulling with a ragdoll hand. Zero is truthy in GLua. Never refund
-- or reset the shared stamina accumulator (pain, attacks, etc.).
local function releaseHand(r,s,key)
    local hold=s[key]
    if not hold then return end
    if hold.free and IsValid(r) and r[key]==0 then r[key]=hold.cost end
    s[key]=nil
end
local left,right='staminaLeftModifyer','staminaRightModifyer'
local function restoreGrip(s)
    releaseHand(s.rag,s,left)
    releaseHand(s.rag,s,right)
end
A.RestoreGrip=restoreGrip
local function hand(s,r,key,weld)
    local old=s[key]
    if not IsValid(weld) then releaseHand(r,s,key);return end
    if old and old.weld==weld then return end
    releaseHand(r,s,key)
    -- Classify only on a fresh grip. Carrying a prop, holding someone
    -- or choking them must still cost stamina, even on a ceiling.
    local e=weld.Ent2
    local free=not IsValid(weld.choking) and (e==game.GetWorld() or A.Stable({Hit=true,Entity=e}))
    s[key]={weld=weld,cost=r[key],free=free}
    if free then r[key]=0 end
end
local function crawl(s,p,r)
    local o=p.organism
    if s.up.z>.5 or s.paused or not o or o.otrub or o.needotrub or o.canmove==false
        or not (p:KeyDown(IN_FORWARD) or p:KeyDown(IN_BACK) or p:KeyDown(IN_SPEED) or p:KeyDown(IN_WALK)) then
        restoreGrip(s)
        return
    end
    hand(s,r,left,r.ConsLH)
    hand(s,r,right,r.ConsRH)
end
local function track(s,rag)
    restoreGrip(s)
    A.ReleaseGun(s)
    s.rag=rag; tracked[s.p]=s
    if not bridge and hg and hg.GetUpPos then
        original=hg.GetUpPos
        local previous=original
        bridge=function(p,pos,...)
            local state=tracked[p]
            if state and state.active and state.up.z<.99999 and IsValid(state.rag) and p.FakeRagdoll==state.rag then
                return stand(state,pos)
            end
            return previous(p,pos,...)
        end
        hg.GetUpPos=bridge
    end
end
function A.Untrack(s)
    restoreGrip(s)
    tracked[s.p]=nil; s.rag=nil
    if not next(tracked) and bridge then
        if hg and hg.GetUpPos==bridge then hg.GetUpPos=original end
        bridge=nil; original=nil
    end
end
A.OnWalker('Ragdoll_Create',id,function(p,rag)
    local s=A.owners[p]
    if not s or not s.active or not IsValid(rag) or p:InVehicle() then return end
    -- hg.Ragdoll_Create translated every part by world up * 36 relative
    -- to the pelvis. Undo only this translation. Preserve pose, forces,
    -- amputations, angular velocities and the velocity inherited from p.
    local n=A.Up(s,CurTime())
    local _,offset=A.Box(s,n,s.duck)
    local actual=rag:GetPhysicsObjectNum(0)
    if not IsValid(actual) then return end
    local pelvis=actual:GetPos()
    local delta=p:GetPos()+offset-pelvis
    if delta:LengthSqr()>96*96 then return end
    -- Source can reset the player's render angles between animation and
    -- ragdoll creation. Only transport an actually world-upright skeleton.
    local head=rag:LookupBone('ValveBiped.Bip01_Head1')
    local bone=head and rag:TranslateBoneToPhysBone(head)
    local crown=bone and bone>=0 and rag:GetPhysicsObjectNum(bone)
    local spine=IsValid(crown) and (crown:GetPos()-pelvis):GetNormalized()
    local fix=spine and spine.z>.82 and spine:Dot(n)<.45 and n.z<.35
        and A.Turn(vector_up,n,p:EyeAngles():Forward(),CurTime())
    for i=0,rag:GetPhysicsObjectCount()-1 do
        local b=rag:GetPhysicsObjectNum(i)
        if IsValid(b) then
            local pt=b:GetPos()
            if fix then
                pt=pelvis+A.Rotate(pt-pelvis,fix.axis,math.rad(fix.angle))
                -- Z-City has already aligned the head to the eye angles.
                if i~=bone then
                    local a=b:GetAngles()
                    a:RotateAroundAxis(fix.axis,fix.angle)
                    b:SetAngles(a)
                end
            end
            b:SetPos(pt+delta)
        end
    end
end)
A.OnWalker('Fake',id,function(p,rag)
    local s=A.owners[p]
    if not s or s.exiting or not s.active or not IsValid(rag) then return end
    if s.turn and s.turn.free then A.Suppress(p,'ragdoll during release'); return end
    s.up=A.Up(s,CurTime()); s.turn=nil; A.Forget(s)
    track(s,rag)
    A.Record(s,'Fake')
    A.Sync(s)
end)
A.OnWalker('Fake Up',id,function(p)
    local s=tracked[p]
    if not s then return end
    A.Untrack(s)
    A.Record(s,'Fake Up')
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
    if rag~=s.rag then
        s.up=A.Up(s,CurTime()); s.turn=nil; A.Forget(s)
        track(s,rag)
        A.Record(s,'ragdoll recovered')
        A.Sync(s)
    end
    if not p:Alive() or BZ.Mandom.IsProtected(rag) then restoreGrip(s);return end
    crawl(s,p,rag)
    -- ApplyForceCenter is an impulse. Cancel only this skeleton's gravity,
    -- not constraints, grab forces, bleeding, or gravity on dropped objects.
    local dv=(-s.up*A.Gravity(p)-physenv.GetGravity())*engine.TickInterval()
    if dv:LengthSqr()<.000001 then return end
    for i=0,rag:GetPhysicsObjectCount()-1 do
        local part=rag:GetPhysicsObjectNum(i)
        if IsValid(part) and part:IsMotionEnabled() and part:IsGravityEnabled() then
            part:ApplyForceCenter(dv*part:GetMass())
        end
    end
end
