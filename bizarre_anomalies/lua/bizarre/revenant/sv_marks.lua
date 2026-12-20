local R,S=BZ.Revenant,BZ.Schultz
local watched={}
-- 6 is an empty row on a visible unmarked target. 0 hides the row.
local function visible(s,q)
    if not q then return 0 end
    return s.marks[q] and s.marks[q].n or 6
end
local function seals(s,count,pulse)
    if not IsValid(s.p) or s.removed or not pulse and s.shown==count then return end
    s.shown=count
    net.Start('bz_rev_marks')
    net.WriteUInt(count,3); net.WriteUInt(pulse or 0,3)
    net.Send(s.p)
end
local function shade(q)
    if not IsValid(q) then return end
    local source
    for s,m in pairs(watched[q] or {}) do
        if m.n>=3 and not BZ.Suppressed(s.p) then source=s.p; break end
    end
    net.Start('bz_rev_shade')
    net.WriteBool(source~=nil)
    if source then net.WriteEntity(source) end
    net.Send(q)
end
local function aura(s,q,m)
    local mode=m.aim and -1 or m.heal or 0
    if mode==m.mode or not IsValid(q) or not IsValid(s.p) then return end
    m.mode=mode
    net.Start('bz_rev_aura')
    net.WriteUInt(q:EntIndex(),16); net.WriteUInt(q:UserID(),32); net.WriteFloat(mode)
    net.Send(s.p)
end
local function healed(q)
    for s,m in pairs(watched[q] or {}) do
        if not s.death and S.Live(s.p) and not BZ.Suppressed(s.p) then
            m.heal=CurTime()+1
            aura(s,q,m)
        end
    end
end
function R.Mark(s,q)
    local m=s.marks[q]
    if not m then
        m={n=0,mode=0}
        s.marks[q]=m
        if not watched[q] then
            watched[q]={}
            S.TreatmentListener(q,healed)
        end
        watched[q][s]=m
    end
    if m.n==5 then return end
    m.n=m.n+1
    if m.n==3 then shade(q) end
    if not s.death then
        local f=S.Live(s.p) and R.Focus(s.p)
        seals(s,visible(s,f),m.n)
    end
end
function R.Unmark(s,q)
    local m=s.marks[q]
    if not m then return end
    m.aim=nil; m.heal=nil; aura(s,q,m)
    s.marks[q]=nil
    watched[q][s]=nil
    if not next(watched[q]) then S.TreatmentListener(q,nil); watched[q]=nil end
    if m.n>=3 then shade(q) end
    seals(s,0)
end
function R.ClearMarks(s)
    for q in pairs(s.marks) do R.Unmark(s,q) end
end
function R.EndSight(s)
    for q,m in pairs(s.marks) do
        m.aim=nil; m.heal=nil; aura(s,q,m)
        if m.n>=3 then shade(q) end
    end
    seals(s,0)
end
function R.MarkPVS(p)
    local s=R.owners[p]
    if not s or s.death or BZ.Suppressed(p) then return end
    for q,m in pairs(s.marks) do
        if (m.aim or m.heal and m.heal>CurTime()) and S.Live(q) then
            local b=BZ.Body(q)
            if not p:TestPVS(b) then AddOriginToPVS(b:WorldSpaceCenter()) end
        end
    end
end
-- Native NoTrace transform includes the WFA fake-model offsets. A ray
-- against actual bone-local boxes cannot light the empty space between legs.
local function barrel(p,w)
    if not isfunction(w.GetTrace) or S.Held(p)~=w or w.reload or w.deploy then return end
    local saved=w.cache_trace
    w.cache_trace=nil
    local ok,pos,angle=pcall(w.GetTrace,w,true,nil,nil,true)
    if IsValid(w) then w.cache_trace=saved end
    if ok and isvector(pos) and isangle(angle) and S.Eyes(p):DistToSqr(pos)<160^2 then
        return pos,angle:Forward()
    end
end
local function crosses(q,src,dir)
    local b=BZ.Body(q)
    local offset=b:WorldSpaceCenter()-src
    local dot=offset:Dot(dir)
    if dot< -80 or offset:LengthSqr()-dot*dot>90^2 then return false end
    local set=b:GetHitboxSet() or 0
    local ray=dir*R.C.range
    for i=0,(b:GetHitBoxCount(set) or 0)-1 do
        local bone=b:GetHitBoxBone(i,set)
        local mat=bone and b:GetBoneMatrix(bone)
        if mat then
            local lo,hi=b:GetHitBoxBounds(i,set)
            if lo and util.IntersectRayWithOBB(src,ray,mat:GetTranslation(),mat:GetAngles(),lo,hi) then return true end
        end
    end
    return false
end
function R.MarkTick(s,t)
    if t<(s.nextMark or 0) or BZ.Suppressed(s.p) then return end
    s.nextMark=t+(next(s.marks) and .06 or .1)
    -- One sight trace per caster at 10 Hz even for an empty row. No roster scan.
    local f=R.Focus(s.p)
    local pos,dir
    local check=R.Personal(s.p,s.gun)
    for q,m in pairs(s.marks) do
        if not S.Live(q) then R.Unmark(s,q)
        else
            if check and m.n>=2 then pos,dir=barrel(s.p,s.gun); check=false end
            if m.heal and m.heal<=t then m.heal=nil end
            m.aim=m.n>=2 and pos and not S.Hidden(q) and crosses(q,pos,dir)
            aura(s,q,m)
        end
    end
    seals(s,visible(s,f))
end
