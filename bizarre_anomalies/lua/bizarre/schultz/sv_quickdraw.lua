local S=BZ.Schultz
local C=S.C
function S.Muzzle(p,w)
    if S.Kind(w)~="gun" or not w.GetTrace then return end
    local cache=w.cache_trace
    w.cache_trace=nil
    -- NoTrace supplies the native transform without an extra 8000-unit
    -- ray. Some derived SWEPs still return the trace as their first value.
    local ok,src,ang,third=pcall(w.GetTrace,w,true,nil,nil,true)
    if not IsValid(w) then return end
    w.cache_trace=cache
    if third then src,ang=ang,third end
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
-- Use the full rectangular view, including its corners, instead of a
-- narrow dot-product cone. The server already receives the screen aspect.
local function front(s,a)
    local p,body=s.p,BZ.Body(a)
    local src,aim,angles=p:EyePos(),p:GetAimVector(),p:EyeAngles()
    local fov=p:GetFOV()
    local height=math.tan(math.rad(math.Clamp(fov>0 and fov or 90,1,150)*.5))*.75
    local width=height*(s.aspect or 16/9)
    local right,up=angles:Right(),angles:Up()
    local function onScreen(pos)
        local d=pos-src
        local depth=aim:Dot(d)
        return depth>0 and d:LengthSqr()<=C.range^2
            and math.abs(d:Dot(right))<=depth*width and math.abs(d:Dot(up))<=depth*height
    end
    return onScreen(body:WorldSpaceCenter()) or onScreen(S.BonePoint(body,'Head1') or body:WorldSpaceCenter())
end
S.active.quick=function(s)
    if s.assist then return S.Reject(s,'already charged') end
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
-- One reliable start, no per-frame aim packets. Each client command carries
-- the resulting view normally. An early server-side veto ends the window.
function S.EndAssist(s)
    s.assist=nil
    net.Start('bz_schultz_assist')
    net.WriteBool(false)
    net.Send(s.p)
end
function S.Track(s,t)
    local x=s.assist
    if t>=x.ends then s.assist=nil; return end
    local a=x.target
    if not S.Free(s.p,t) or s.p:GetActiveWeapon()~=s.gun or not S.Live(a)
        or S.Hidden(a) or not S.Torso(s,a) then S.EndAssist(s) end
end
function S.React(s,id,a,t,confirmed)
    if not s.quick then return S.Reject(s,'QUICK DRAW inactive') end
    if s.p==a or not S.Free(s.p,t) or not S.Live(a) or S.Hidden(a) then return false end
    if BZ.Body(a)==a then
        if not S.Free(a,t) then return false end
    elseif BZ.WOU.Forced(a,t) then return false end
    if S.Rounds(s.gun)==0 then return S.Reject(s,'empty drum') end
    local w=S.Held(a)
    local kind=S.Kind(w)
    if not kind then return S.Reject(s,'target unarmed') end
    if id=='instinct' then
        if kind~='gun' or (confirmed~=s.p and S.Muzzle(a,w)~=s.p) then return S.Reject(s,'muzzle off target') end
        local shot,why=S.Anatomy(s,a,'Head1')
        -- An exposed torso is a valid counter-shot if cover hides the head.
        shot=shot or S.Torso(s,a)
        if not shot then return S.Reject(s,why or 'line of sight blocked') end
        s.threat=a; s.reaction=id
        if not S.Precise(s,a,shot,t,nil,'instinct') then return false end
        -- The shot is immediate. Preserve the existing short follow-up
        -- aim window only if the opponent survives the reaction.
        if S.Live(a) and S.Free(s.p,t) and S.Personal(s.p,s.gun) and S.Torso(s,a) then
            s.assist={target=a,ends=t+C.assistTime}
            net.Start('bz_schultz_assist')
            net.WriteBool(true)
            net.WriteEntity(a)
            net.WriteFloat(t)
            net.Send(s.p)
        end
        return true
    end
    if id=='approach' and kind~='melee' then return S.Reject(s,'requires melee approach') end
    if id=='quick' and not front(s,a) then return S.Reject(s,'outside draw cone') end
    local shot,why=S.Anatomy(s,a,'Head1')
    if not shot then return S.Reject(s,why) end
    s.threat=a; s.reaction=id
    if s.six then
        s.notice='SIX IN ONE CHARGED'
        S.Sync(s)
        return S.Reject(s,'six charged')
    end
    if id=='quick' then return S.Precise(s,a,shot,t,nil,'quick') end
    if not S.Draw(s,t) then return false end
    S.Turn(s,shot)
    return true
end

function S.Draws(t)
    for _,a in ipairs(player.GetAll()) do
        local w=S.Held(a)
        local kind=S.Kind(w)
        for p,s in pairs(S.owners) do
            if s.quick and a~=p then
                local old=s.observed[a]
                s.observed[a]=w or false
                if old~=nil and old~=(w or false) and kind and front(s,a) then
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
                    elseif w.GetTrace and BZ.Body(a):GetPos():DistToSqr(p:GetPos())<=C.range^2 then
                        -- One real muzzle trace serves every owner in all directions.
                        local target=S.Muzzle(a,w)
                        traced=traced+1
                        local victim=watching[target]
                        if victim and victim.quick and target~=a then
                            S.React(victim,'instinct',a,t,target)
                        end
                        break
                    end
                end
            end
        end
        if traced>=C.budget then break end
    end
end
