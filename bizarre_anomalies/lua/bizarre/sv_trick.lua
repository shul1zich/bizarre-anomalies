-- Only the public event switch is replicated. The carrier, candidates and
-- all observation intervals live here, outside player/organism snapshots.
local T,S=BZ.Trick,BZ.Schultz
local id='BZ.CheapTrick'
local range=20*52.49 -- same scale as Z-City's distance display
local state
local function isolated(p)
    return p.BZPocket or p.BZPocketLink or BZ.Dimension.members[p]
end
local function available(p)
    return IsValid(p) and p:Alive() and not p:IsBot() and p:GetObserverMode()==OBS_MODE_NONE
        and not isolated(p) and not p:GetNWBool('BZ.Hidden') and not (p.organism and p.organism.alive==false)
end
local function randomCarrier(exclude)
    local list={}
    for _,p in ipairs(player.GetHumans()) do
        if p~=exclude and available(p) then list[#list+1]=p end
    end
    if #list>0 then return list[math.random(#list)] end
end

-- Construct a dorsal frame from the actual shoulders, not head yaw.
-- Conscious ragdolls supply their own skeleton. OFF AXIS may need exactly
-- the same transform as server bullet queries, never a second rotation.
local function torso(p)
    local body=BZ.Body(p)
    local hits=BZ.Axis.Hits
    local axis=body==p and hits.targets[p]
    local frame=axis and hits.Frame(axis)
    local function point(name)
        local pos=S.BonePoint(body,name)
        if pos and frame then pos=hits.Map(frame,pos,angle_zero) end
        return pos
    end
    local left,right=point('L_UpperArm'),point('R_UpperArm')
    local hip=point('Pelvis')
    local mid=left and right and (left+right)*.5
    local spine=point('Spine2') or mid or body:WorldSpaceCenter()
    local up=mid and hip and (mid-hip):GetNormalized()
    local back=up and up:Cross(left-right)
    if not back or back:LengthSqr()<4 then
        if body~=p then return end -- no reliable rear side on a boneless rag
        local ang=frame and frame.target or Angle(0,p:GetAngles().y,0)
        up,back=ang:Up(),-ang:Forward()
    else
        back=back:GetNormalized()
    end
    return {body=body,center=spine,back=back,up=up,point=spine+back*4}
end
local function direction(q,sample)
    if not sample or sample.x==0 and sample.y==0 then return q:GetAimVector() end
    local ang=q:EyeAngles()
    ang:RotateAroundAxis(ang:Up(),-sample.x)
    ang:RotateAroundAxis(ang:Right(),-sample.y)
    return ang:Forward()
end
local function clear(ray,from,to)
    ray.start,ray.endpos=from,to
    local tr=util.TraceLine(ray)
    return not (tr.Hit or tr.StartSolid or tr.AllSolid)
end
local function sees(s,q,b,t)
    if not BZ.Hitman.Eligible(q) or isolated(q) or BZ.Erasure.IsActive(q)
        or BZ.Mandom.IsProtected(q) then return false end
    local camera=q:GetViewEntity()
    if IsValid(camera) and camera~=q and camera~=BZ.Body(q) then return false end
    local sample=s.views[q]
    if sample and sample.untilTime<t then s.views[q]=nil; sample=nil end
    if sample and sample.blind then return false end
    local eye=S.Eyes(q)
    local delta=b.point-eye
    if delta:LengthSqr()>(range+40)^2 then return false end
    local f=direction(q,sample)
    if delta:Dot(f)+24<.88*delta:Length() or delta:Dot(b.back)>24 then return false end
    local body=BZ.Body(q)
    local pos=hg and hg.eye and hg.eye(q,1,body,f)
    if isvector(pos) and pos:DistToSqr(eye)<96^2 then eye=pos end
    delta=b.point-eye
    local distance=delta:Length()
    if distance>range or distance<1 or -delta:Dot(b.back)<.47*distance then return false end
    -- Central 9 degrees at normal FOV, with a torso-sized allowance up close.
    local fov=q:GetFOV()
    local cone=math.tan(math.rad(math.Clamp((fov>0 and fov or 90)*.1,2,11)))
    local ray={mask=MASK_VISIBLE,filter={q,body,s.holder,b.body,q:GetActiveWeapon()}}
    for i=1,3 do
        local offset=i==1 and vector_origin or b.up*(i==2 and 5 or -6)
        local target=b.point+offset
        local d=target-eye
        local along=f:Dot(d)
        -- Keep the far edge of the cone from covering a whole group.
        local radius=math.min(along*cone+4,16+along*.022)
        if along>0 and d:LengthSqr()-along*along<=radius^2
            and clear(ray,eye,target) and clear(ray,target,b.center+offset) then return true end
    end
    return false
end

util.AddNetworkString('bz_trick')
util.AddNetworkString('bz_trick_view')
-- The native camera computes flash opacity and freelook offsets locally.
-- Never accept a player ID, position, elapsed time or hit from a client.
net.Receive('bz_trick_view',function(len,q)
    local s=state
    if not s or len~=19 or not IsValid(q) then return end
    local t=CurTime()
    local prev=s.views[q]
    if prev and t<prev.next then return end
    local blind=net.ReadBool()
    local x=math.Clamp(net.ReadInt(9)/4,-55,55)
    local y=math.Clamp(net.ReadInt(9)/4,-45,45)
    s.views[q]={x=x,y=y,blind=blind,untilTime=t+1.25,next=t+.04}
    if blind then s.since[q]=nil end
end)
local function send(op,p,value)
    net.Start('bz_trick')
    net.WriteUInt(op,3)
    if value then net.WriteFloat(value) end
    if p then net.Send(p) else net.Broadcast() end
end
local function danger(s,stamp)
    if s.stamp==stamp then return end
    s.stamp=stamp
    send(T.WATCH,s.holder,stamp or -1)
end
local function assign(s,p,tear)
    local old=s.holder
    s.holder,s.since,s.stamp,s.away=p,{},nil,nil
    s.safe=CurTime()+T.grace
    if IsValid(old) then send(tear and T.TEAR or T.CLEAR,old) end
    if p then
        send(T.GAIN,p,s.safe)
        p:ViewPunch(Angle(-1.6,.6,1.1))
    end
end
local function lost(p)
    local s=state
    if not s then return end
    s.since[p],s.views[p],s.pending[p]=nil,nil,nil
    if not next(s.pending) and s.hooks.SetupMove then
        hook.Remove('SetupMove',id)
        s.hooks.SetupMove=nil
    end
    if s.holder==p then assign(s,randomCarrier(p)) end
end
local function died(p)
    if not OverrideSpawn and not isolated(p) then lost(p) end
end
local function tagged(s,q,b)
    local victim=s.holder
    -- Commit first. Kill synchronously invokes death/revival hooks which
    -- must never randomly transfer the curse a second time.
    assign(s,q,true)
    victim:ViewPunch(Angle(-3,1,-2))
    victim:Kill()
    local rag=victim.RagdollDeath
    if IsValid(rag) then
        local spine=S.BonePoint(rag,'Spine2')
        if spine then
            local from,to=spine+b.back*9,spine-b.back*2
            local ray={start=from,endpos=to,filter={victim,q},mask=MASK_SHOT}
            if util.TraceLine(ray).Entity==rag then util.Decal('Blood',from,to,ray.filter) end
        end
    end
end
local function scan(s,t)
    if t>=s.ends then T.Stop(); return end
    local p=s.holder
    if not p then
        if t>=(s.retry or 0) then
            s.retry=t+.5
            local nextPlayer=randomCarrier()
            if nextPlayer then assign(s,nextPlayer) end
        end
        return
    end
    if not IsValid(p) then lost(p); return end
    if isolated(p) then
        if not s.away then
            s.away,s.since,s.stamp=true,{},nil
            send(T.CLEAR,p)
        end
        return
    end
    if not p:Alive() then lost(p); return end
    if s.away then s.away=nil; send(T.RESUME,p,s.safe) end
    if t<s.safe then return end
    local hitman=BZ.Hitman.owners[p]
    local hidden=not available(p) or hitman and hitman.vanish or BZ.Erasure.IsActive(p)
        or BZ.Body(p)==p and S.Hidden(p)
    local b=not hidden and not BZ.Mandom.IsProtected(p) and torso(p)
    if not b or t-s.last>.25 then
        s.since={}
        if not b then danger(s,nil); return end
    end
    local first,winner
    for _,q in ipairs(player.GetHumans()) do
        if q~=p and sees(s,q,b,t) then
            local start=s.since[q] or t
            s.since[q]=start
            if not first or start<first or start==first and q:UserID()<winner:UserID() then
                first,winner=start,q
            end
        else
            s.since[q]=nil
        end
    end
    if first and t-first>=T.hold then tagged(s,winner,b) else danger(s,first) end
end
local function tick()
    local s=state
    if not s then return end
    local t=CurTime()
    local ok,err=xpcall(scan,debug.traceback,s,t)
    s.last=t
    if not ok then
        T.Stop()
        ErrorNoHalt('[CHEAP TRICK] '..err..'\n')
    end
end
local function add(event,fn)
    state.hooks[event]=true
    hook.Add(event,id,fn)
end
function T.Stop()
    if not state then return false,'ct.inactive' end
    local s=state
    state=nil
    timer.Remove(id)
    for event in pairs(s.hooks) do hook.Remove(event,id) end
    SetGlobalBool('BZ.Event.cheap_trick',false)
    send(T.OFF)
    return true,'ct.stopped'
end
local function joining(p)
    local s=state
    s.pending[p]=true
    add('SetupMove',function(q,_,cmd)
        if s.pending[q] and not cmd:IsForced() then
            s.pending[q]=nil
            send(T.ON,q)
            if s.holder==q and not s.away then send(T.RESUME,q,s.safe) end
            if not next(s.pending) then hook.Remove('SetupMove',id) end
        end
    end)
end
function T.Start()
    local p=randomCarrier()
    if not p then return false,'ct.empty' end
    if state then T.Stop() end
    local t=CurTime()
    state={ends=t+300,last=t,hooks={},views={},pending={}}
    add('PlayerInitialSpawn',joining)
    add('PlayerDeath',died)
    add('PlayerSilentDeath',died)
    add('PlayerDisconnected',lost)
    for _,event in ipairs({'ZB_EndRound','ZB_PreRoundStart','PreCleanupMap','ShutDown','OnReloaded'}) do
        add(event,function() T.Stop() end)
    end
    SetGlobalBool('BZ.Event.cheap_trick',true)
    send(T.ON)
    timer.Create(id,.1,0,tick)
    assign(state,p)
    return true,'ct.started'
end
local function command(name,fn)
    concommand.Add('bz_trick_'..name,function(admin,_,args)
        if IsValid(admin) and not (admin:IsAdmin() or admin:IsListenServerHost()) then return end
        local _,key=fn(args,admin)
        if key then BZ.Console(admin,key) end
    end)
end
command('start',T.Start)
command('stop',T.Stop)
command('give',function(args)
    if not state then return false,'ct.inactive' end
    local uid=tonumber(args[1])
    for _,p in ipairs(player.GetHumans()) do
        if uid==p:UserID() and available(p) and p~=state.holder then
            assign(state,p)
            return true,'ct.given'
        end
    end
    return false,'ct.invalid'
end)
command('status',function(_,admin)
    local s=state
    if not s then return false,'ct.inactive' end
    local t=CurTime()
    local left=math.max(0,math.ceil(s.ends-t))
    local p=s.holder
    if not IsValid(p) then BZ.Console(admin,'ct.wait',left); return end
    BZ.Console(admin,'ct.status',p:Nick(),p:UserID(),left,math.max(0,s.safe-t),
        s.stamp and t-s.stamp or 0,table.Count(s.since),{key=s.away and 'ct.away' or 'ct.world'})
end)
