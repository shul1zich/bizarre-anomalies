local S=BZ.Schultz
local C=S.C
function S.Muzzle(p,w)
    if S.Kind(w)~="gun" or not w.GetTrace then return end
    local ok,_,src,ang=pcall(w.GetTrace,w,true)
    if not ok or not isvector(src) or not isangle(ang) or S.Eyes(p):DistToSqr(src)>160^2 then return end
    local filter={p,w,BZ.Body(p)}
    for _,e in pairs({w.worldModel,w.fakeGun,w.GetWeaponEntity and w:GetWeaponEntity()}) do
        if IsValid(e) then filter[#filter+1]=e end
    end
    local tr=util.TraceLine({start=src,endpos=src+ang:Forward()*C.range,mask=MASK_SHOT,filter=filter})
    if tr.StartSolid or tr.AllSolid then return end
    local target=BZ.PlayerOfBody(tr.Entity)
    if target then
        local wall=util.TraceLine({start=S.Eyes(p),endpos=src,filter=filter,mask=MASK_SHOT})
        if wall.StartSolid or wall.Hit and BZ.PlayerOfBody(wall.Entity)~=target then return end
    end
    return target,src,tr
end
local function front(s,a)
    local delta=BZ.Body(a):WorldSpaceCenter()-s.p:EyePos()
    return delta:LengthSqr()<=C.drawRange^2 and s.p:GetAimVector():Dot(delta:GetNormalized())>=.65
end
S.active.quick=function(s)
    if s.quick then
        s.quick=false
        s.observed=nil
        return true
    end
    if S.Rounds(s.gun)==0 then return S.Reject(s,'empty drum') end
    if s.gun.reload then return S.Reject(s,'drawing or reloading') end
    s.p:SelectWeapon(C.hands)
    local held=s.p:GetActiveWeapon()
    if not IsValid(held) or held:GetClass()~=C.hands then return S.Reject(s,'hands unavailable') end
    s.reloadRequest=nil
    s.quick=true
    s.observed={}
    -- A weapon already in someone's hands on entering the stance is not a draw.
    for _,q in ipairs(player.GetAll()) do s.observed[q]=S.Held(q) or false end
    return true
end
function S.React(s,id,a,t)
    if not s.quick then return S.Reject(s,'QUICK DRAW inactive') end
    if s.p==a or not S.Free(s.p,t) or not S.Live(a) or S.Hidden(a) then return false end
    if BZ.Body(a)==a then
        if not S.Free(a,t) then return false end
    elseif BZ.WOU.Forced(a,t) then return false end
    if S.Rounds(s.gun)==0 then return S.Reject(s,'empty drum') end
    if not S.Kind(S.Held(a)) then return S.Reject(s,'target unarmed') end
    if id=='quick' and not front(s,a) then return S.Reject(s,'outside draw cone') end
    local shot,why=S.Anatomy(s,a,'Head1')
    if not shot then return S.Reject(s,why) end
    s.threat=a; s.reaction=id
    if s.six then
        s.notice='SIX IN ONE CHARGED'
        S.Sync(s)
        return S.Reject(s,'six charged')
    end
    if id=='quick' then return S.Precise(s,a,shot,t) end
    if not S.Draw(s,t) then return false end
    S.Turn(s,shot)
    return true
end

function S.Draws(t)
    for _,a in ipairs(player.GetAll()) do
        local w=S.Held(a)
        local other=S.owners[a]
        for p,s in pairs(S.owners) do
            if s.quick and a~=p then
                local old=s.observed[a]
                s.observed[a]=w or false
                if old~=nil and old~=w and IsValid(w)
                    and not (other and other.gun==w and other.autoDraw and t-other.autoDraw<.1)
                    and S.Kind(w) and front(s,a) then
                    S.React(s,'quick',a,t)
                end
            end
        end
    end
end
local function closing(p,a)
    local d=p:GetPos()-BZ.Body(a):GetPos()
    if d:LengthSqr()>C.closeRange^2 then return false end
    local v=BZ.Body(a):GetVelocity()
    local dir=d:GetNormalized()
    return v:Dot(dir)>=C.approachSpeed and (v-p:GetVelocity()):Dot(dir)>0
end
local cursor=0
function S.Scan(t)
    local watching={}
    for p,s in pairs(S.owners) do
        if s.quick and not s.six and S.Free(p,t) then watching[p]=s end
    end
    if not next(watching) then return end
    local all=player.GetAll()
    local traced=0
    for i=1,#all do
        cursor=cursor%#all+1
        local a=all[cursor]
        local w=S.Held(a)
        local kind=S.Kind(w)
        if (kind=='gun' or kind=='melee') and S.Control(a,t) then
            for p,s in pairs(watching) do
                if s.quick and a~=p then
                    if kind=='melee' then
                        if closing(p,a) then S.React(s,'approach',a,t) end
                    elseif w.GetTrace and (w:GetClass()~=C.class or a:KeyDown(IN_ATTACK2)) then
                        local delta=BZ.Body(a):GetPos()-p:GetPos()
                        if delta:LengthSqr()<=C.range^2 and p:GetForward():Dot(delta:GetNormalized())<-.15 then
                            -- One muzzle trace per attacker, including multiple owners.
                            local target=S.Muzzle(a,w)
                            traced=traced+1
                            local victim=target and watching[target]
                            if victim and victim.quick and target~=a and
                                target:GetForward():Dot((BZ.Body(a):GetPos()-target:GetPos()):GetNormalized())<-.15 then
                                S.React(victim,'instinct',a,t)
                            end
                            break
                        end
                    end
                end
            end
        end
        if traced>=C.budget then break end
    end
end
