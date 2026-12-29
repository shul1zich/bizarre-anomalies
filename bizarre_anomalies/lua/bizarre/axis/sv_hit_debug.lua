local A=BZ.Axis
local H=A.Hits
local id='BZ.Axis.HitDebug'
local viewers={}
local nextFrame,shots,period=0,0,0
util.AddNetworkString('bz_axis_boxes')
util.AddNetworkString('bz_axis_shot')
function H.Watching(p)
    for _,q in pairs(viewers) do
        if q==true or q==p then return true end
    end
    return false
end
local function targets(p)
    local list={}
    for admin,q in pairs(viewers) do
        if IsValid(admin) and admin:IsAdmin() and (q==true or q==p) then list[#list+1]=admin end
    end
    if #list>0 then return list end
end
local function shot(p,kind,a,b,raw,g)
    local t=CurTime()
    if t>=period then shots=0;period=t+.1 end
    if shots>=32 then return end
    local send=targets(p)
    if not send then return end
    shots=shots+1
    net.Start('bz_axis_shot',true)
    net.WriteUInt(kind,2)
    net.WriteVector(a);net.WriteVector(b);net.WriteVector(raw)
    net.WriteUInt(math.Clamp(g or 0,0,255),8)
    net.Send(send)
end
function H.DrawShot(p,start,tr,raw,g)
    local body=BZ.Body(p)
    local group=g or (tr.Entity==body and tr.HitGroup)
    shot(p,group and 1 or 0,start,tr.HitPos,raw.HitPos,group)
end
function H.Registered(p,tr)
    shot(p,2,tr.HitPos,tr.HitPos,tr.HitPos,tr.HitGroup)
end
local function snapshot(p,s,send)
    local body=BZ.Body(p)
    local list={}
    if body==p then
        local f=H.Boxes(s)
        if f then list=f.boxes end
    else
        for i=0,(body:GetHitBoxCount(0) or 0)-1 do
            local bone=body:GetHitBoxBone(i,0)
            local mat=bone and bone>=0 and body:GetBoneMatrix(bone)
            local lo,hi=body:GetHitBoxBounds(i,0)
            if mat and lo and hi then
                list[#list+1]={lo=lo,hi=hi,pos=mat:GetTranslation(),ang=mat:GetAngles()}
            end
        end
    end
    local n=math.min(63,#list)
    net.Start('bz_axis_boxes',true)
    net.WriteUInt(p:UserID(),32);net.WriteUInt(n,6)
    for i=1,n do
        local b=list[i]
        net.WriteVector(b.lo);net.WriteVector(b.hi)
        net.WriteVector(b.pos);net.WriteAngle(b.ang)
        local changed=b.raw and (b.raw:DistToSqr(b.pos)>.01 or b.angle:Up():Dot(b.ang:Up())<.99999)
        net.WriteBool(changed or false)
        if changed then net.WriteVector(b.raw);net.WriteAngle(b.angle) end
    end
    net.Send(send)
end
function H.ClearDebug()
    viewers={}
    hook.Remove('Tick',id)
end
local function tick()
    if CurTime()<nextFrame then return end
    nextFrame=CurTime()+.1
    for p,q in pairs(viewers) do
        if not IsValid(p) or not p:IsAdmin() or q~=true and not IsValid(q) then viewers[p]=nil end
    end
    if not next(viewers) then H.ClearDebug();return end
    for p,s in pairs(A.owners) do
        local send=targets(p)
        if send and s.active and IsValid(p) and p:Alive() then snapshot(p,s,send) end
    end
end
concommand.Add('bz_axis_hitbox_debug',function(p,_,args)
    if IsValid(p) and not p:IsAdmin() then return end
    local on=args[1]=='1'
    local q=args[2] and Player(tonumber(args[2]) or -1)
    if args[2] and not IsValid(q) then return end
    local function change(admin)
        if not admin:IsAdmin() then return end
        viewers[admin]=on and (q or true) or nil
        admin:PrintMessage(HUD_PRINTCONSOLE,'OFF AXIS hitbox debug '..(on and 'ON' or 'OFF')..'\n')
    end
    if IsValid(p) then change(p) else
        for _,admin in ipairs(player.GetHumans()) do change(admin) end
    end
    if next(viewers) then hook.Add('Tick',id,tick) else H.ClearDebug() end
end)
