local S=BZ.Schultz
local C=S.C
function S.Muzzle(p,w)
    if S.Kind(w)~="gun" or not w.GetTrace then return end
    local ok,_,src,ang=pcall(w.GetTrace,w,true)
    if not ok or not isvector(src) or not isangle(ang) or p:EyePos():DistToSqr(src)>160^2 then return end
    local filter={p,w,BZ.Body(p)}
    for _,e in pairs({w.worldModel,w.fakeGun,w.GetWeaponEntity and w:GetWeaponEntity()}) do
        if IsValid(e) then filter[#filter+1]=e end
    end
    local tr=util.TraceLine({start=src,endpos=src+ang:Forward()*C.range,mask=MASK_SHOT,filter=filter})
    if tr.StartSolid or tr.AllSolid then return end
    local target=BZ.PlayerOfBody(tr.Entity)
    if target then
        local wall=util.TraceLine({start=p:EyePos(),endpos=src,filter=filter,mask=MASK_SHOT})
        if wall.StartSolid or wall.Hit and BZ.PlayerOfBody(wall.Entity)~=target then return end
    end
    return target,src,tr
end
local function front(s,a)
    local delta=BZ.Body(a):WorldSpaceCenter()-s.p:EyePos()
    return delta:LengthSqr()<=C.drawRange^2 and s.p:GetAimVector():Dot(delta:GetNormalized())>=.65
end
function S.React(s,id,a,t)
    if s.p==a or not S.Free(s.p,t) or not S.Free(a,t) then return false end
    local kind=S.Kind(a:GetActiveWeapon())
    if not kind then return S.Reject(s,'target unarmed') end
    if id=='quick' and not front(s,a) then return S.Reject(s,'outside draw cone') end
    local shot,why=S.Anatomy(s,a,'Head1')
    if not shot then return S.Reject(s,why) end
    s.threat=a; s.reaction=id
    if id=='quick' then return S.Precise(s,a,shot,t) end
    if not S.Draw(s,t) then return false end
    S.Turn(s,shot)
    return true
end

-- Sample actual held entities every tick. A cancelled PlayerSwitchWeapon or
-- an already armed player on initial grant is not a draw event.
function S.Draws(t)
    for _,a in ipairs(player.GetAll()) do
        local w=a:GetActiveWeapon()
        local old=S.observed[a]
        if IsValid(w) then
            S.observed[a]=w
            if old~=nil and old~=w and w:GetClass()~=C.class and S.Kind(w) and S.Free(a,t) then
                for p,s in pairs(S.owners) do
                    if a~=p and S.Free(p,t) and front(s,a) and #s.queue<6 then
                        s.queue[#s.queue+1]={a=a,w=w,at=t}
                    end
                end
            end
        end
    end
    for _,s in pairs(S.owners) do
        while #s.queue>0 do
            local q=table.remove(s.queue,1)
            if t-q.at<.35 and S.Live(q.a) and q.a:GetActiveWeapon()==q.w then
                local fired=S.React(s,'quick',q.a,t)
                if fired and S.Kind(q.w)=='melee' then s.close[q.a]=true end
                break
            end
        end
    end
end
local function aimed(s,a,t)
    local p=s.p
    S.Activity(s,t)
    if s.aim[a] then return end
    if p:GetForward():Dot((a:GetPos()-p:GetPos()):GetNormalized())<-.15 then
        if not S.React(s,'instinct',a,t) then return end
    else
        -- An existing gun pointed from the front only permits a manual shot.
        s.threat=a
        if not s.drawn then S.Draw(s,t) end
    end
    s.aim[a]=true
end
local function approach(s,a,t)
    local d=s.p:GetPos()-a:GetPos()
    local v=a:GetVelocity()
    if d:LengthSqr()>C.closeRange^2 or v:Dot(d:GetNormalized())<C.approachSpeed
        or (v-s.p:GetVelocity()):Dot(d:GetNormalized())<=0 then s.close[a]=nil; return end
    if not s.close[a] and S.React(s,'approach',a,t) then s.close[a]=true end
    if s.close[a] then S.Activity(s,t) end
end
local cursor=0
function S.Scan(t)
    local all=player.GetAll()
    local traced=0
    for i=1,#all do
        cursor=cursor%#all+1
        local a=all[cursor]
        local w=a:GetActiveWeapon()
        local kind=S.Kind(w)
        local ready=kind and S.Free(a,t)
        local target
        if ready and kind=='gun' and (w:GetClass()~=C.class or a:KeyDown(IN_ATTACK2)) and w.GetTrace then
            for p in pairs(S.owners) do
                if p~=a and a:GetPos():DistToSqr(p:GetPos())<=C.range^2 then
                    target=S.Muzzle(a,w)
                    traced=traced+1
                    break
                end
            end
        end
        for p,s in pairs(S.owners) do
            if a~=p then
                if target==p and S.Free(p,t) then aimed(s,a,t) else s.aim[a]=nil end
                if ready and kind=='melee' and a:GetPos():DistToSqr(p:GetPos())<=C.closeRange^2 and S.Free(p,t) then approach(s,a,t) else s.close[a]=nil end
            end
        end
        if traced>=C.budget then break end
    end
end
