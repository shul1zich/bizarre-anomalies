local D=BZ.Dimension
local function user(arg)
    local n=tonumber(arg)
    if not n then return end
    for _,p in ipairs(player.GetHumans()) do if p:UserID()==n then return p end end
end
local function command(name,fn)
    concommand.Add('bz_dimension_'..name,function(admin,_,args)
        if not D.RoomAccess(admin) then BZ.Console(admin,'admin.denied');return end
        fn(admin,args)
    end)
end
command('give',function(admin,args)
    local p=user(args[1])
    if not IsValid(p) or not p:Alive() or D.members[p] then BZ.Console(admin,'pd.user');return end
    if not p:HasWeapon(D.class) then p:Give(D.class,true) end
    BZ.Console(admin,p:HasWeapon(D.class) and 'pd.given' or 'pd.giveFailed')
end)
command('force',function(admin,args)
    local a,b=user(args[1]),user(args[2])
    if not IsValid(a) or not IsValid(b) then BZ.Console(admin,'pd.user');return end
    local ok,reason=D.Start(a,b,true,admin)
    BZ.Console(admin,ok and 'pd.prepare' or reason)
end)
command('end',function(admin,args)
    local m=D.members[user(args[1])]
    if not m then BZ.Console(admin,'pd.user');return end
    D.End(m.session,'admin')
    BZ.Console(admin,'pd.end')
end)
command('cleanup',function(admin)
    if not D.CloseTest('remove',admin) then return end
    D.Cleanup('admin_cleanup')
    BZ.Console(admin,'pd.empty')
end)
command('anchor',function(admin,args)
    local x,y,z=tonumber(args[1]),tonumber(args[2]),tonumber(args[3])
    local sizeArg=args[args[1]=='here' and 2 or 4]
    local size=tonumber(sizeArg)
    if sizeArg and not D.heights[size] then BZ.Console(admin,'pd.usage');return end
    if args[1]=='auto' then D.anchor=nil;size=nil
    elseif args[1]=='here' and IsValid(admin) then
        D.anchor=admin:GetPos()
        -- A standing admin selects the ground, not a point buried in it.
        -- Reserve room for the floor slab and its clearance.
        if admin:OnGround() then D.anchor=D.anchor+vector_up*(D.thickness+8) end
    elseif x and y and z and math.max(math.abs(x),math.abs(y),math.abs(z))<16380 then
        D.anchor=Vector(x,y,z)
    else BZ.Console(admin,'pd.usage');return end
    D.anchorSize=size
    BZ.Console(admin,'pd.anchor',tostring(D.anchor or 'auto')..(size and ' size='..size or ''))
end)
local function report(admin,line)
    if not IsValid(admin) then print(line);return end
    -- Keep multi-size reports within Source's individual console messages.
    for part in line:gmatch('[^|]+') do admin:PrintMessage(HUD_PRINTCONSOLE,part..'\n') end
end
local function org(o)
    if not o then return '-' end
    return ('alive=%s out=%s blood=%.0f bleed=%.1f pulse=%.0f brain=%.2f stamina=%.0f'):format(
        tostring(o.alive),tostring(o.otrub),o.blood or 0,o.bleed or 0,o.pulse or 0,o.brain or 0,
        o.stamina and o.stamina[1] or 0)
end
command('status',function(admin)
    report(admin,('[POCKET] debug=%s anchor=%s freeSlots=%d last=%s'):format(tostring(D.debug),
        tostring(D.anchor or 'auto'),game.MaxPlayers()-player.GetCount(),D.last or '-'))
    if D.lastSearch then report(admin,'[POCKET] last scan '..D.lastSearch) end
    if not next(D.sessions) then BZ.Console(admin,'pd.empty') end
    for _,s in pairs(D.sessions) do
        report(admin,('#%d %s floor=%s size=%d reason=%s'):format(s.id,s.phase,tostring(s.center),s.size or 0,s.reason or '-'))
        report(admin,' '..D.SearchReport(s.search))
        for _,m in ipairs(s.pair) do
            local r,b=m.rag,m.bot
            report(admin,(' user=%d active=%s camera=%s ack_age=%.2f input_age=%.2f'):format(
                m.uid,m.link and 'proxy' or 'real',tostring(m.camera or '-'),
                m.ready and CurTime()-m.ready or -1,m.input.at and CurTime()-m.input.at or -1))
            if IsValid(b) then
                report(admin,(' bat=%s active=%s weapons=%d class=%s superfighter=%s TB=%s'):format(
                    tostring(m.bat),tostring(IsValid(m.bat) and b:GetActiveWeapon()==m.bat),#b:GetWeapons(),
                    tostring(b.PlayerClassName or 'none'),tostring(m.temporary and m.temporary.superfighter or false),
                    tostring(b.TB and b.TB.ability or '-')))
            end
            report(admin,(' real %s rag=%s pos=%s'):format(org(m.real),tostring(r),IsValid(r) and tostring(r:GetPos()) or '-'))
            report(admin,(' temp %s bot=%s body=%s pos=%s'):format(org(m.temporary),tostring(b),
                tostring(BZ.Body(b)),IsValid(b) and tostring(BZ.Body(b):GetPos()) or '-'))
        end
    end
end)
