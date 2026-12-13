local S=BZ.Schultz
local C=S.C
function S.Muzzle(p,w)
    if not S.Gun(w) or not w.GetTrace then return end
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
local function turn(p,a)
    local ang=(S.Point(a,'Spine2')-p:EyePos()):Angle()
    p:SetEyeAngles(ang)
    net.Start('bz_schultz_turn'); net.WriteAngle(ang); net.Send(p)
end
local function swap(s,a)
    local p=s.p
    local x,y=p:GetPos(),a:GetPos()
    local delta=(y-x):GetNormalized()
    if p:GetForward():Dot(delta)>-.25 or a:GetForward():Dot(delta)>-.25 or
        x:DistToSqr(y)<45^2 or not a:OnGround() or not p:OnGround() then return false end
    local filter={p,a}
    if not S.Clear(x,filter) or not S.Clear(y,filter) then return false end
    p:SetPos(y); a:SetPos(x)
    turn(p,a)
    S.Sound(a,'swap')
    return true
end
local function draw(s,a,t)
    local p,w=s.p,s.gun
    if S.Combat(p:GetActiveWeapon()) or not S.Gun(a:GetActiveWeapon()) or S.Rounds(w)==0 or w.reload then return false end
    local pos=p:EyePos()
    local delta=S.Point(a,'Head1')-pos
    if delta:LengthSqr()>C.drawRange^2 or p:GetAimVector():Dot(delta:GetNormalized())<.65 then return false end
    local tr=util.TraceLine({start=pos,endpos=pos+delta,mask=MASK_SHOT,filter={p,w}})
    if tr.StartSolid or tr.Hit and tr.Entity~=a then return false end
    p:SelectWeapon(C.class)
    local W=BZ.WOU
    if W.owners and W.owners[a] and W.BeforeShot(p,w,t,true,delta:GetNormalized(),a) then
        return true -- a real WOU refusal consumes the reaction, never a second bullet
    end
    if not S.Spend(w) then return false end
    w.Primary.Next=t+w.Primary.Wait
    w:SetNextPrimaryFire(w.Primary.Next)
    local dir=delta:GetNormalized()
    S.Flash(p,pos,dir)
    S.Projectile(p,p,pos,dir,0)
    return true
end
function S.React(s,id,a,t)
    if not S.Available(s,t) or not S.Ready(s,id,t) or a==s.p or not S.Free(a,t) then return false end
    if id=='swap' then
        if not swap(s,a) then return false end
    elseif id=='quick' then
        if not draw(s,a,t) then return false end
    elseif id=='instinct' then turn(s.p,a)
    else return false end
    s.busy=t+.28
    S.Used(s,id,t)
    return true
end
function S.Threat(a,p)
    local s=S.owners[p]
    if s and a~=p and S.Live(a) and not s.aim[a] and not s.pending then s.incoming=a end
end
-- A shot can begin and end between scans. Verify the first segment of the
-- actual flight once, without returning anything to the shooting hook.
local function launched(a,src,dir)
    if not next(S.owners) or not S.Live(a) or not isvector(src) or not isvector(dir) or
        not S.Gun(a:GetActiveWeapon()) or not S.Free(a,CurTime()) then return end
    local tr=util.TraceLine({start=src,endpos=src+dir:GetNormalized()*C.range,mask=MASK_SHOT,
        filter={a,a:GetActiveWeapon(),BZ.Body(a)}})
    if not tr.StartSolid then S.Threat(a,BZ.PlayerOfBody(tr.Entity)) end
end
hook.Add('HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]','BZ.Schultz',function(b)
    if b and not b.BZSchultz and (b.DistanceTraveled or 0)==0 and (b.penetrated or 0)==0 then
        launched(b.Shooter,b.Pos,b.Vel)
    end
end)
hook.Add('EntityFireBullets','BZ.Schultz',function(e,b)
    if not b.BZSchultz then launched(b.Attacker or e,b.Src,b.Dir) end
end)
local function eligible(s,a)
    return a~=s.p and s.p:GetPos():DistToSqr(a:GetPos())<=C.range^2
end
local cursor=0
function S.Scan(t)
    local all=player.GetAll()
    if #all==0 then return end
    local draws,threats={},{}
    local traced=0
    for i=1,#all do
        cursor=cursor%#all+1
        local a=all[cursor]
        local w=a:GetActiveWeapon()
        local old=S.observed[a]
        S.observed[a]=w
        if S.Gun(w) and S.Free(a,t) then
            if old~=nil and old~=w then draws[#draws+1]=a end
            local check=false
            for _,s in pairs(S.owners) do
                if s.stage>=2 and eligible(s,a) then check=true; break end
            end
            if check then
                local p=S.Muzzle(a,w)
                traced=traced+1
                if S.owners[p] then threats[a]=p end
            end
        end
        for p,s in pairs(S.owners) do if threats[a]~=p then s.aim[a]=nil end end
        if traced>=C.budget then break end
    end
    for p,s in pairs(S.owners) do
        local fresh={}
        if s.incoming then fresh[s.incoming]=true; s.incoming=nil end
        for a,target in pairs(threats) do
            if target==p then
                if not s.aim[a] then fresh[a]=true end
                s.aim[a]=t
            end
        end
        if S.Available(s,t) then
            local reacted=false
            for a in pairs(fresh) do
                if threats[a]==p and S.React(s,'swap',a,t) then reacted=true; break end
            end
            if not reacted then
                for _,a in ipairs(draws) do
                    if S.React(s,'quick',a,t) then reacted=true; break end
                end
            end
            if not reacted then
                for a in pairs(fresh) do if S.React(s,'instinct',a,t) then break end end
            end
        end
    end
end
