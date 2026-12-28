local S=BZ.Schultz
local function out(p,msg)
    if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,'[SCHULTZ] '..msg..'\n')
    else print('[SCHULTZ] '..msg) end
end
local function find(id)
    for _,p in ipairs(player.GetAll()) do if p:UserID()==tonumber(id) then return p end end
end
local function command(name,fn)
    concommand.Add('bz_schultz_'..name,function(admin,_,args)
        if IsValid(admin) and not admin:IsAdmin() then return end
        if name=='debug_set' then
            S.debug=args[1]=='1'
            S.WatchSix()
            out(admin,'debug='..tostring(S.debug))
            return
        end
        if not S.debug then out(admin,'bz_schultz_debug_set 1'); return end
        if name=='list' then
            out(admin,'stance • quick • instinct • approach • pipe • ricochet • disarm • six')
            for p,s in pairs(S.owners) do out(admin,p:UserID()..' '..p:Nick()..' '..S.Forms[s.form].name) end
            return
        end
        local s=S.owners[find(args[1])]
        if not s then BZ.Console(admin,'schultz.owner'); return end
        local result=fn(s,args)
        if not result then
            return BZ.Console(admin,'schultz.refused',{key=S.RefusalKey(s.refusal)})
        end
        if result=='schultz.invalid' or result=='schultz.user' then return BZ.Console(admin,result) end
        out(admin,type(result)=='string' and result or 'OK')
    end)
end
command('debug_set')
command('list')
local function user(a) return IsValid(a) and tostring(a:UserID()) or '-' end
command('status',function(s)
    S.Reconcile(s)
    local drum=IsValid(s.gun) and s.gun.Drum or {}
    local f=S.Forms[s.form]
    local cd,reasons={},{}
    local n=0
    for _ in pairs(s.bullets) do n=n+1 end
    for why,num in pairs(s.reasons) do reasons[#reasons+1]=why..'='..num end
    for _,id in ipairs(f.order) do cd[#cd+1]=id..'='..math.ceil(math.max(0,(s.cd[id] or 0)-CurTime())) end
    local info=('ragdoll=%s six=%s crossings=%d blood_marks=%d\n'):format(
        tostring(BZ.Body(s.p)~=s.p),tostring(s.six==true),s.crossings or 0,S.BloodCount(s))
    return info..S.AmmoStatus(s)..'\n'..('%s • %s • rounds=%d drum=[%s] threat=%s reaction=%s refusal=%s\npipe=%s bounces=%d target=%s occluded=%d\nspecial=%d mask=%d quick=%s bullets=%d ricochets=%d removed=[%s] cooldowns=[%s]'):format(
        f.name,f.names[f.order[s.choice]],S.Rounds(s.gun),table.concat(drum,','),user(s.threat),s.reaction or '-',s.refusal or '-',
        tostring(IsValid(s.bomb)),s.bounces,user(s.bombTarget),s.blind,s.special,s.mask,s.quick and 'ACTIVE' or 'INACTIVE',n,
        s.ricochets,table.concat(reasons,' '),table.concat(cd,' '))
end)
command('reset',function(s) return S.Remove(s.p) end)
command('force',function(s,args)
    local id=args[2]
    local a=find(args[3])
    if args[3] and not S.Live(a) then return 'schultz.invalid' end
    if id=='stance' or id=='quick' and not a then return S.Use(s,'quick',CurTime()) end
    if id=='quick' or id=='instinct' or id=='approach' then
        if not S.Live(a) then return 'schultz.user' end
        return S.React(s,id,a,CurTime())
    end
    if not S.active[id] then return 'stance quick instinct approach pipe ricochet disarm six' end
    return S.Use(s,id,CurTime(),a)
end)
