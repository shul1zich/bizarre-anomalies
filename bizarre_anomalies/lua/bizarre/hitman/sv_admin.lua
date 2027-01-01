local H=BZ.Hitman
local function report(a,s)
    local t=CurTime()
    BZ.Console(a,'hit.status',s.uid,s.x,s.count,math.max(0,(s.vanish or 0)-t),math.max(0,s.ready-t),
        s.stock,math.max(0,s.due-t),s.muted and 1 or 0)
    if not H.debug then return end
    for _,q in ipairs(s.details or {}) do
        BZ.Console(a,'hit.observer',q.id,q.angle or -1,q.mask or 0,100*q.value,{key=q.reason})
    end
end
local function command(key,fn)
    concommand.Add('bz_hitman_'..key,function(a,_,args)
        if IsValid(a) and not a:IsAdmin() and not a:IsListenServerHost() then return end
        if key=='debug' then
            H.debug=args[1]=='1'
            if not H.debug then for _,s in pairs(H.owners) do s.details=nil end end
            return BZ.Console(a,'hit.debug',H.debug and 1 or 0)
        end
        local uid=tonumber(args[1])
        local p=uid and Player(uid) or (not args[1] and a)
        if not IsValid(p) then return BZ.Console(a,'hit.usage') end
        if key=='give' then
            if not H.Apply(p) then return BZ.Console(a,'admin.failed') end
        end
        local s=H.owners[p]
        if not s then return BZ.Console(a,'hit.missing') end
        if key=='remove' then H.Remove(p); return BZ.Console(a,'admin.removed') end
        if fn then
            if not H.Active(p) or fn(s,tonumber(args[2]))==false then return BZ.Console(a,'admin.failed') end
            H.Sync(s,true)
        end
        report(a,s)
    end)
end
command('give')
command('remove')
command('status')
command('debug')
command('exposure',function(s,n)
    if not n or n~=n or n<0 or n>100 then return false end
    s.x=n
    s.release=CurTime()+.5
end)
command('vanish',function(s) return H.Toggle(s.p) end)
command('resetcd',function(s) s.ready=0 end)
command('flash',function(s) return H.Refill(s,CurTime(),true) end)
