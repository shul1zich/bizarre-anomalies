-- Each source owns its own deadline. A second caster never overwrites
-- the first caster's cleanup responsibility.
local R,S=BZ.Revenant,BZ.Schultz
local C=R.C
local targets,adapters={},{}
function BZ.Suppressed(p)
    if BZ.Dimension and BZ.Dimension.actors and BZ.Dimension.actors[p] then return true end
    local x=targets[p]
    return x~=nil and x.ends>CurTime()
end
-- A pending native timer.Simple(0) needs an early recheck. Reuse the
-- existing owner Tick, not another repeating timer per affected player.
function R.RecheckSuppression(p)
    local x=targets[p]
    if x then x.review=CurTime() end
end
function R.RegisterSuppression(name,begin,finish,update)
    assert(type(name)=='string' and type(begin)=='function' and type(finish)=='function')
    adapters[name]={begin=begin,finish=finish,update=update}
end
local function message(p,ends,source)
    if not IsValid(p) then return end
    net.Start('bz_rev_visions')
    net.WriteFloat(ends)
    if ends>0 then net.WriteEntity(source or NULL); net.WriteFloat(targets[p].start) end
    net.Send(p)
end
local function invoke(fn,...)
    local ok,result=pcall(fn,...)
    if not ok then ErrorNoHalt('[REVENANT] adapter '..tostring(result)..'\n'); return end
    return result
end
function R.FilmLocked(p)
    local x=targets[p]
    return x and x.rag and x.rag==p.FakeRagdoll and CurTime()<x.start+C.film
end
local function release(q,x,reason)
    local rag=x.rag
    x.rag=nil
    if reason~='end' or not x.created or not S.Live(q) or not IsValid(rag) or q.FakeRagdoll~=rag then return end
    local org=q.organism
    if org.alive and not org.otrub and not org.needotrub and not org.incapacitated and org.canmove~=false
        and not q:InVehicle() and not org.llegamputated and not org.rlegamputated then
        -- Never force. Z-City checks Should Fake Up (including other
        -- owners' eyes), pelvis clearance, speed, stun and injuries.
        hg.FakeUp(q)
    end
end
local function finish(q,x,reason)
    if targets[q]~=x then return end
    targets[q]=nil
    if x.rag then release(q,x,reason) end
    for s in pairs(x.sources) do
        if not s.removed then
            s.finalEnd=nil
            R.Sync(s,reason=='death' and R.cue.death or nil)
        end
    end
    if not next(targets) then BZ.SuppressionActive=nil end
    message(q,0)
    for _,v in pairs(x.sessions) do invoke(v.finish,q,v.state,reason) end
    hook.Run('BZSuppressionChanged',q,false,0,reason)
end
local function refresh(q,x,now)
    local ends=0
    for src,endAt in pairs(x.sources) do
        if endAt<=now or src.removed then x.sources[src]=nil; src.finalEnd=nil
        else ends=math.max(ends,endAt) end
    end
    if ends==0 then return finish(q,x,'end') end
    if x.ends~=ends then x.ends=ends; message(q,ends) end
end
function R.DropSource(s)
    for q,x in pairs(targets) do
        if x.sources[s] then x.sources[s]=nil; refresh(q,x,CurTime()) end
    end
end
function R.DropTarget(q,reason)
    local x=targets[q]
    if x then finish(q,x,reason or 'lost') end
end
function R.Expire(t)
    for q,x in pairs(targets) do
        if not IsValid(q) then R.DropTarget(q,'disconnect')
        elseif not q:Alive() then R.DropTarget(q,'death')
        elseif t>=x.ends then refresh(q,x,t)
        elseif x.rag and t>=x.start+C.film then release(q,x,'end')
        elseif x.review and t>=x.review then
            x.review=t+.1
            for _,a in pairs(x.sessions) do if a.update then invoke(a.update,q,a.state) end end
        end
    end
end
function R.Final(s,t)
    local q=R.Focus(s.p)
    if not q then R.Sync(s,R.cue.miss); return false end
    local x=targets[q]
    if x and x.ends<=t then finish(q,x,'end'); x=nil end
    if x then
        s.finalEnd=t+C.silence
        x.sources[s]=t+C.silence
        refresh(q,x,t)
        return true
    end
    if q:InVehicle() or not hg.Fake or not hg.FakeUp then return false end
    local created=not IsValid(q.FakeRagdoll)
    if created then hg.Fake(q) end
    if not IsValid(q.FakeRagdoll) or not S.Live(q) then return false end
    s.finalEnd=t+C.silence
    x={start=t,rag=q.FakeRagdoll,created=created,sources={[s]=t+C.silence},ends=t+C.silence,sessions={}}
    targets[q]=x
    BZ.SuppressionActive=true
    for name,a in pairs(adapters) do
        local state=invoke(a.begin,q,x.ends)
        if state~=nil then
            x.sessions[name]={finish=a.finish,state=state,update=a.update}
            if a.update and not x.review then x.review=t+.1 end
        end
    end
    message(q,x.ends,s.p)
    hook.Run('BZSuppressionChanged',q,true,x.ends,'begin')
    return true
end
include('bizarre/revenant/sv_bizarre.lua')
include('bizarre/revenant/sv_theboys.lua')
include('bizarre/revenant/sv_oosd.lua')
