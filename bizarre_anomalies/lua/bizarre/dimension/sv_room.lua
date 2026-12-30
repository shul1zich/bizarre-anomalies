-- Physical room harness. No session hooks, voice, damage, HG
-- organism or sleeping bodies are needed for this module.
local D=BZ.Dimension
local id='BZ.Pocket.Room'
local up=vector_up
D.sessions={}
util.AddNetworkString('bz_pd_room')
function D.RoomAccess(p)
    return not IsValid(p) or p:IsAdmin() or game.SinglePlayer() or (p.IsListenServerHost and p:IsListenServerHost())
end
local function report(p,text)
    local line='[POCKET] '..text
    print(line)
    if IsValid(p) and not p:IsBot() then
        for part in line:gmatch('[^\n]+') do
            for i=1,#part,190 do p:PrintMessage(HUD_PRINTCONSOLE,part:sub(i,i+189)..'\n') end
        end
    end
end
function D.Log(s,text,important)
    if important then s.detail=text end
    if not important and not D.debug then return end
    local p=s.admin
    report(IsValid(p) and D.RoomAccess(p) and p or nil,'#'..s.id..' '..text)
end
include('bizarre/dimension/sv_space.lua')

-- A diagnostic room is independent of the trial module. Debug observers
-- get the wireframe coordinates, only visitors get prediction solids.
function D.TestPanel(r,e)
    r.bound[e]=true
    e:SetCustomCollisionCheck(true)
    e:CollisionRulesChanged()
    for _,p in ipairs(player.GetHumans()) do e:SetPreventTransmit(p,true) end
end
local function view(p,room)
    if not IsValid(p) then return end
    local show=room and room.phase=='ready' and (room.visitors[p] or D.debug and D.RoomAccess(p))
    if room and room.phase~='closed' then
        for e in pairs(room.bound) do
            if IsValid(e) then e:SetPreventTransmit(p,not room.visitors[p]) end
        end
    end
    net.Start('bz_pd_room')
    net.WriteBool(not not show)
    if show then
        net.WriteVector(room.center)
        net.WriteUInt(room.size,12)
        net.WriteBool(D.debug and D.RoomAccess(p))
    end
    net.Send(p)
end
local function refresh(room)
    for _,p in ipairs(player.GetHumans()) do
        if D.RoomAccess(p) or room.visitors[p] then view(p,room) end
    end
end

-- A stored position may be blocked by a moved prop or a new player.
-- Sweep a standing hull down onto real support, then check it again.
local function safeReturn(p,pos)
    local low,high=p:GetHull()
    local filter={p,p.FakeRagdoll}
    local function try(v)
        local a=v+up*2
        if not util.IsInWorld(a) then return end
        local tr=util.TraceHull({start=a,endpos=v-up*64,mins=low,maxs=high,mask=MASK_PLAYERSOLID,filter=filter})
        if not tr.Hit or tr.StartSolid or tr.AllSolid or tr.HitSky or tr.HitNormal.z<.7 then return end
        local floor=tr.Entity
        if IsValid(floor) and (floor:GetClass()==D.panel or floor:IsPlayer() or floor:IsNPC() or floor:IsNextBot()) then return end
        local out=tr.HitPos+up
        if not util.IsInWorld(out) then return end
        local clear=util.TraceHull({start=out,endpos=out+up,mins=low,maxs=high,mask=MASK_PLAYERSOLID,filter=filter})
        if not clear.StartSolid and not clear.Hit and not clear.AllSolid then return out end
    end
    local result=try(pos)
    if result then return result end
    for _,r in ipairs({48,96,144}) do
        for i=0,7 do
            result=try(pos+Vector(math.cos(i*math.pi/4)*r,math.sin(i*math.pi/4)*r,12))
            if result then return result end
        end
    end
end
local function leave(p,home)
    if not IsValid(p) or not p:Alive() then return true end
    local dest=safeReturn(p,home.pos)
    if not dest then return false end
    local rag=p.FakeRagdoll
    if IsValid(rag) then
        local delta=dest+up*34-rag:WorldSpaceCenter()
        for i=0,rag:GetPhysicsObjectCount()-1 do
            local ph=rag:GetPhysicsObjectNum(i)
            if IsValid(ph) then ph:SetPos(ph:GetPos()+delta);ph:SetVelocity(vector_origin) end
        end
    end
    p:SetPos(dest)
    p:SetLocalVelocity(vector_origin)
    p:SetEyeAngles(home.ang)
    return true
end
function D.CloseTest(reason,admin)
    local r=D.testRoom
    if not r then return true end
    for p,home in pairs(r.visitors) do
        if not leave(p,home) then
            report(admin or r.admin,'return blocked for '..tostring(p)..', clear '..tostring(home.pos)..' then retry removal')
            if reason=='remove' then return false end
            -- During forced map teardown the panels cannot be kept.
            if IsValid(p) and p:Alive() then
                for _,start in ipairs(ents.FindByClass('info_player_*')) do
                    if leave(p,{pos=start:GetPos(),ang=home.ang}) then break end
                end
            end
        end
        view(p,nil)
        r.visitors[p]=nil
    end
    D.testRoom=nil
    hook.Remove('Tick',id)
    hook.Remove('PlayerDisconnected',id)
    hook.Remove('PlayerDeath',id)
    hook.Remove('PlayerSilentDeath',id)
    hook.Remove('PlayerSpawn',id)
    hook.Remove('PlayerInitialSpawn',id)
    hook.Remove('ShouldCollide',id)
    hook.Remove('EntityRemoved',id)
    for _,e in ipairs(r.panels) do if IsValid(e) then e:Remove() end end
    r.phase='closed'
    refresh(r)
    D.lastRoom=reason..' '..(r.detail or '')..' '..D.SearchReport(r.search)
    report(admin or r.admin,'test room closed '..reason)
    return true
end
local function step()
    local r=D.testRoom
    if not r then return end
    if r.lost then
        D.Log(r,r.lost,true)
        D.CloseTest('panel lost')
        return
    end
    if r.phase=='ready' then return end
    D.SearchBudget()
    local ok,why=D.Scan(r)
    if ok==nil then return end
    if not ok then D.CloseTest(why);return end
    r.phase,r.stage='ready','ready'
    hook.Remove('Tick',id)
    report(r.admin,('READY floor=%s size=%dx%dx%d panels=6. Use bz_dimension_room_tp'):format(
        tostring(r.center),r.size,r.size,D.heights[r.size]))
    refresh(r)
end
local function tick()
    local ok,err=xpcall(step,debug.traceback)
    if not ok and D.testRoom then
        D.Log(D.testRoom,'error at '..D.testRoom.stage..' '..err,true)
        D.CloseTest('error')
    end
end
local function start(p,here,args)
    if D.testRoom then report(p,'room already exists or is being built. Use bz_dimension_room_status or bz_dimension_room_remove');return end
    if next(D.sessions) then report(p,'active dimension session');return end
    if not scripted_ents.GetStored(D.panel) then
        report(p,'unregistered panel '..D.panel..', check lua/entities/'..D.panel..'/init.lua and server Lua errors')
        return
    end
    local side=tonumber(args[1]) or (here and 384 or nil)
    if args[1] and not D.heights[tonumber(args[1])] then report(p,'size must be 384, 512, 768 or 1000');return end
    local center
    if here then
        if not IsValid(p) then report(p,'room_here requires a player console');return end
        local yaw=math.rad(p:EyeAngles().y)
        local x,y=math.cos(yaw),math.sin(yaw)
        -- Move the entire box beyond the caller, including at a diagonal.
        local d=(side*.5+96)/math.max(math.abs(x),math.abs(y))
        center=p:GetPos()+Vector(x*d,y*d,D.thickness+8)
    end
    local r={test=true,here=here,admin=p,id='test',stage='start',phase='search',visitors={},bound={},panels={},pair={{p=p},{}}}
    D.testRoom=r
    report(p,'accepted '..(here and 'here '..tostring(center) or 'auto')..' size='..tostring(side or 'adaptive'))
    D.BeginSearch(r,center,side)
    hook.Add('Tick',id,tick)
    hook.Add('EntityRemoved',id,function(e)
        for i,panel in ipairs(r.panels) do
            if panel==e then
                r.lost='unexpected removal of panel '..i
                hook.Add('Tick',id,tick)
                break
            end
        end
    end)
    local function died(v)
        if r.visitors[v] then r.visitors[v]=nil;v:CollisionRulesChanged();view(v,r) end
    end
    hook.Add('PlayerDeath',id,died)
    hook.Add('PlayerSilentDeath',id,died)
    hook.Add('PlayerSpawn',id,function(v) if not OverrideSpawn then died(v) end end)
    hook.Add('ShouldCollide',id,function(a,b)
        local e=r.bound[a] and b or r.bound[b] and a
        if not e or e:IsWorld() or r.bound[e] or r.visitors[e] then return end
        if e:IsRagdoll() and hg and hg.RagdollOwner and r.visitors[hg.RagdollOwner(e)] then return end
        return false
    end)
    hook.Add('PlayerInitialSpawn',id,function(v) if not v:IsBot() then view(v,r) end end)
    hook.Add('PlayerDisconnected',id,function(v)
        r.visitors[v]=nil
        if v==p and not next(r.visitors) then D.CloseTest('disconnect') end
    end)
end
local function teleport(p)
    local r=D.testRoom
    if not r or r.phase~='ready' or r.lost then report(p,'no verified test room');return end
    if not IsValid(p) or not p:Alive() or p:InVehicle() or IsValid(p.FakeRagdoll) or p:GetMoveType()~=MOVETYPE_WALK
        or (BZ.Axis and BZ.Axis.Active(p)) or (BZ.Diver and BZ.Diver.active[p]) then
        report(p,'requires a living player on foot with ordinary gravity');return
    end
    if r.visitors[p] or D.Inside(r,p:GetPos(),16) then report(p,'already inside');return end
    for i=1,6 do
        local issue=D.PanelIssue(r.panels[i])
        if issue then report(p,'panel '..i..' '..issue..', remove and rebuild');return end
    end
    local pos=p:GetPos()
    if not safeReturn(p,pos) then report(p,'no safe return floor at '..tostring(pos)..', stand on clear ground');return end
    for _,m in ipairs(r.pair) do
        if D.SafeSpawn(r,m.spawn) then
            r.visitors[p]={pos=pos,ang=p:EyeAngles()}
            view(p,r)
            p:CollisionRulesChanged()
            p:SetPos(m.spawn);p:SetLocalVelocity(vector_origin);p:SetEyeAngles(m.angle)
            report(p,'entered '..tostring(m.spawn)..' return='..tostring(pos))
            return
        end
    end
    report(p,'both spawn locations blocked')
end
local function status(p)
    local r=D.testRoom
    local registered=scripted_ents.GetStored(D.panel)~=nil
    report(p,('module=loaded panel=%s registered=%s debug=%s multiplayer_module=%s'):format(
        D.panel,tostring(registered),tostring(D.debug==true),tostring(D.Start~=nil)))
    if not r then report(p,'state=absent panels=0 last='..(D.lastRoom or '-'));return end
    local count=0
    for i=1,6 do
        local e=r.panels[i]
        if IsValid(e) then
            count=count+1
            report(p,('panel %d #%d %s %s'):format(i,e:EntIndex(),tostring(e:GetPos()),D.PanelIssue(e) or 'solid/frozen'))
        end
    end
    local side=r.size or r.search.size or r.search.fixed or 0
    report(p,('state=%s floor=%s dimensions=%dx%dx%d panels=%d'):format(
        r.stage,tostring(r.center or r.search.anchor),side,side,D.heights[side] or 0,count))
    report(p,D.SearchReport(r.search))
    view(p,r)
end
local function command(key,fn)
    concommand.Add('bz_dimension_'..key,function(p,_,args)
        if not D.RoomAccess(p) then report(p,'admin or listen host required');return end
        if not IsValid(p) and game.SinglePlayer() then p=player.GetHumans()[1] end
        local before=D.testRoom
        local ok,err=xpcall(function() fn(p,args) end,debug.traceback)
        if not ok then
            report(p,key..' '..err)
            if D.testRoom and D.testRoom~=before then
                D.CloseTest('setup error')
            end
        end
    end)
end
command('room_test',function(p,args) start(p,false,args) end)
command('room_here',function(p,args) start(p,true,args) end)
command('room_status',status)
command('room_tp',teleport)
command('room_remove',function(p)
    if not D.testRoom then report(p,'no test room');return end
    D.CloseTest('remove',p)
end)
command('debug',function(p,args)
    if args[1]=='0' or args[1]=='1' then D.debug=args[1]=='1' end
    report(p,'debug='..tostring(D.debug==true))
    if D.testRoom then refresh(D.testRoom) end
end)
for _,event in ipairs({'PreCleanupMap','OnReloaded','ShutDown','ZB_EndRound','ZB_PreRoundStart'}) do
    hook.Add(event,id,function() D.CloseTest(event) end)
end
