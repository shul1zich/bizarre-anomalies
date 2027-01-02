-- Shared by active WORD WAR tables. A single bounded slice per server tick
-- during the existing wake / bid sequence, no hook or delayed GC timer.
local A=include('bizarre/locale/wordwar_letters.lua')
local L={alphabet=A}
local cache
local function add(b,w)
    local one,two=A.Head(w)
    -- Small buckets avoid a full rehash of 50k entries on a single tick.
    local bucket=b.words[one]
    if not bucket then bucket={};b.words[one]=bucket end
    if bucket[w] or b.exclude[w] then return end
    bucket[w]=true
    b.total=b.total+1
    b.count[one]=(b.count[one] or 0)+1
    if two then b.count[two]=(b.count[two] or 0)+1 end
end
local function load(b)
    local extra=include('bizarre/locale/wordwar_extra.lua')
    for line in extra:gmatch('[^\r\n]+') do
        local minus,text=line:match('^%s*(%-?)(.-)%s*$')
        local w=A.Normalize(text)
        if w then
            if minus=='-' then b.exclude[w]=true else add(b,w) end
        end
    end
    local source=assert(file.Read('bizarre/locale/wordwar_ru.lua','LUA'),'WORD WAR dictionary missing')
    local rows=0
    for line in source:gmatch('[^\r\n]+') do
        -- Generated rows are already normalized and validated offline.
        if line:find('^[\208\209]') then
            add(b,line)
            rows=rows+1
            if rows%1024==0 then coroutine.yield() end
        end
    end
    if b.total<1 then error('WORD WAR dictionary empty') end
    b.exclude=nil
end
function L.Acquire()
    if not cache then
        cache={refs=0,words={},count={},total=0,exclude={}}
        cache.loading=coroutine.create(load)
    end
    cache.refs=cache.refs+1
    return cache
end
function L.Step(b,t)
    if not b.loading or t and t==b.slice then return end
    b.slice=t
    local ok,err=coroutine.resume(b.loading,b)
    if not ok then error(err) end
    if coroutine.status(b.loading)=='dead' then b.loading=nil end
end
function L.Release(b)
    b.refs=b.refs-1
    if b.refs==0 and cache==b then cache=nil end
end
function L.Users() return cache and cache.refs or 0 end
function L.Unused(g,prefix)
    return (g.lexicon.count[prefix] or 0)-(g.spent[prefix] or 0)
end
function L.Draw(g)
    local options={}
    for _,c in ipairs(A.common) do
        if L.Unused(g,c)>0 then options[#options+1]=c end
    end
    if #options==0 then
        for c in pairs(g.lexicon.count) do
            local _,two=A.Head(c)
            if not two and L.Unused(g,c)>0 then options[#options+1]=c end
        end
    end
    if #options>0 then return options[math.random(#options)] end
end
function L.Next(g,word)
    local last,pair=A.Tail(word)
    if g.answers>=20 and pair and L.Unused(g,pair)>=15 then return pair end
    if last and L.Unused(g,last)>0 then return last end
    return L.Draw(g)
end
function L.Accept(g,raw)
    local w=A.Normalize(raw)
    if not w then return nil,1 end
    if g.used[w] then return nil,2 end
    local first,two=A.Head(w)
    if g.prefix~='' and first~=g.prefix and two~=g.prefix then return nil,3 end
    local bucket=g.lexicon.words[first]
    if not bucket then return nil,4 end
    -- A player may type the whole word again after the fixed initial.
    -- Prefer the exact word (legitimate doubled initials). Only remove
    -- one repeated, complete prompt when the combined form doesn't exist.
    local pre=g.prefix
    if not bucket[w] and pre~='' and w:find(pre..pre,1,true)==1 then
        w=w:sub(#pre+1)
        if g.used[w] then return nil,2 end
        first,two=A.Head(w)
    end
    if not bucket[w] then return nil,4 end
    g.used[w]=true
    g.answers=g.answers+1
    g.spent[first]=(g.spent[first] or 0)+1
    if two then g.spent[two]=(g.spent[two] or 0)+1 end
    return w
end
return L
