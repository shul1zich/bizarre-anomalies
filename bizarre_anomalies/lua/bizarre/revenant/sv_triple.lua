local S,R=BZ.Schultz,BZ.Revenant
local C=R.C
local budget={}
local function detach(b)
    local e=b.bomb
    if not IsValid(e) then return end
    e.PhysicsCollide=b.metal
    if e.Exploded then
        -- Z-City already queued its coroutine with timer.Simple(0). Removing
        -- the entity now would leave that callback with a NULL entity.
        e.Explode=nil; e.FireLuaBullets=nil; e.BZRevenantBlast=nil
        return
    end
    if e.snd then e:StopLoopingSound(e.snd) end
    e:Remove()
end
function R.ClearBombs(s)
    for _,b in ipairs(s.bombs) do detach(b) end
    s.bombs={}
end
function R.OwnBlast(ent,info)
    local e=info:GetInflictor()
    local s=IsValid(e) and e.BZRevenantBlast
    if s and s==R.owners[s.p] and (ent==s.p or ent==BZ.Body(s.p)) then
        info:SetDamage(0)
        info:SetDamageForce(vector_origin)
        return true
    end
end
function R.FilterFragments(e,b)
    local s=IsValid(e) and e.BZRevenantBlast
    if not s or R.owners[s.p]~=s or not IsValid(s.p) or b.BZFilteredBy==e then return end
    b.BZFilteredBy=e
    b.DontUsePhysBullets=true
    b.Filter=b.Filter or {e}
    table.insert(b.Filter,s.p)
    local body=BZ.Body(s.p)
    if body~=s.p then table.insert(b.Filter,body) end
    b.TraceFilter=b.Filter
    b.Inflictor=e
end
local function protect(e,s)
    e.BZRevenantBlast=s
    local native=e.Explode
    e.Explode=function(self,...)
        -- ent_hg_grenade applies stun and disorientation directly, outside
        -- DamageInfo. Only exclude this owner from that synchronous query.
        local center=self:GetPos()+self:OBBCenter()
        local sphere=ents.FindInSphere
        local function filtered(pos,r)
            local found=sphere(pos,r)
            if r==6/.01905 and center:DistToSqr(pos)<.01 and IsValid(s.p) then
                local body=BZ.Body(s.p)
                for i=#found,1,-1 do
                    if found[i]==s.p or found[i]==body then table.remove(found,i) end
                end
            end
            return found
        end
        ents.FindInSphere=filtered
        local ok,err=pcall(native,self,...)
        ents.FindInSphere=sphere
        if not ok then ErrorNoHalt('[REVENANT] '..tostring(err)..'\n') end
    end
    -- Fragmentation runs later in Z-City's own coroutine. Bind filters
    -- to this grenade, never to a weapon, caliber or shared player flag.
    local fire=e.FireLuaBullets
    e.FireLuaBullets=function(self,b,...)
        if b.AmmoType=='Metal Debris' then R.FilterFragments(self,b) end
        return fire(self,b,...)
    end
end
-- Use the native Z-City entity once, including its own delayed fragmentation.
-- Native cleanup removes the entity when its coroutine has completed.
function R.CorpseBlast(s,pos)
    local e=ents.Create(C.blastClass)
    if not IsValid(e) then return false end
    e:SetPos(pos)
    e:SetOwner(s.p)
    e.owner=s.p
    e.shouldBoom=true
    e:Spawn()
    if not e.Explode then e:Remove(); return false end
    e:SetNoDraw(true)
    e:SetSolid(SOLID_NONE)
    e:SetMoveType(MOVETYPE_NONE)
    e.timer=CurTime()-(e.timeToBoom or 0) -- prevent a second Arm from the native Think
    e.PoopBomb=function() return false end
    protect(e,s)
    e:Explode()
    if IsValid(e) and not e.Exploded then e:Remove(); return false end
    return true
end
function R.Triple(s,t)
    if #s.bombs>0 then return false end
    for _,yaw in ipairs({0,-C.spreadAngle,C.spreadAngle}) do
        local ang=s.p:EyeAngles()
        ang.y=ang.y+yaw
        local b={p=s.p,gun=s.gun,budget=budget}
        if not S.ThrowPipe(b,t,ang:Forward()) then R.ClearBombs(s); return false end
        protect(b.bomb,s)
        s.bombs[#s.bombs+1]=b
    end
    return true
end
function R.StartBudget()
    budget.contacts=C.contacts
    budget.candidates=C.candidates
end
function R.BombTick(s,t)
    for i=#s.bombs,1,-1 do
        local b=s.bombs[i]
        local e=b.bomb
        if not IsValid(e) then table.remove(s.bombs,i)
        elseif e.Exploded then
            -- A live shrapnel coroutine must retain its per-instance filter.
            -- Native duds have no coroutine and remain inert map props.
            e.PhysicsCollide=b.metal
            if not e.ShrapnelDone and not timer.Exists('GrenadeCheck_'..e:EntIndex()) then
                b.expired=b.expired or t+.2
                if t>=b.expired then
                    e.Explode=nil; e.FireLuaBullets=nil; e.BZRevenantBlast=nil
                    table.remove(s.bombs,i)
                end
            end
        elseif b.contact and budget.contacts>0 then
            budget.contacts=budget.contacts-1
            S.BombTick(b,t)
        end
    end
end
