local S=BZ.Schultz
local C=S.C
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
            out(admin,'debug='..tostring(S.debug))
            return
        end
        if not S.debug then out(admin,'bz_schultz_debug_set 1'); return end
        if name=='list' then
            out(admin,table.concat(C.order,' • '))
            for p,s in pairs(S.owners) do out(admin,p:UserID()..' '..p:Nick()..' stage '..s.stage) end
            return
        end
        local s=S.owners[find(args[1])]
        if not s then out(admin,'Укажите UserID владельца SCHULTZ'); return end
        if name~='status' and (s.pending or s.final or s.volley) and name~='reset' then
            out(admin,'Переход уже начат'); return
        end
        local result=fn(s,args)
        out(admin,type(result)=='string' and result or result and 'OK' or 'Условия не выполнены')
    end)
end
command('debug_set')
command('list')
command('status',function(s)
    local marks,cd={},{}
    for a in pairs(s.marks) do if IsValid(a) then marks[#marks+1]=a:UserID() end end
    for _,id in ipairs(C.order) do cd[#cd+1]=id..'='..math.ceil(math.max(0,(s.cd[id] or 0)-CurTime())) end
    return ('stage=%d lives=%d gun=%s rounds=%d marks=[%s] loss=%s bomb=%s triggers=%d final=%.2f pending=%s %s'):format(
        s.stage,7-s.stage,tostring(s.gun),S.Rounds(s.gun),table.concat(marks,','),s.reason or '-',
        tostring(IsValid(s.bomb)),s.triggers,math.max(0,(s.final or 0)-CurTime()),tostring(s.pending==true),table.concat(cd,' '))
end)
command('setstage',function(s,args)
    local stage=tonumber(args[2])
    if not stage or stage<1 or stage>6 or stage%1~=0 then return false end
    S.Cancel(s); s.stage=stage; S.Sync(s,'unlock'); return true
end)
command('rebirth',function(s) return S.Loss(s,'admin') end)
command('force_last',function(s) s.stage=6; return S.Loss(s,'admin final') end)
command('reset',function(s) return S.Remove(s.p) end)
command('force',function(s,args)
    local id=args[2]
    if not C.unlock[id] then return 'quick swap instinct pipe disarm curtain' end
    local a=find(args[3])
    if id=='quick' or id=='swap' or id=='instinct' then
        if not S.Live(a) or id=='swap' and S.Muzzle(a,a:GetActiveWeapon())~=s.p then return false end
        return S.React(s,id,a,CurTime())
    end
    if not S.Use(s,id,CurTime()) then return false end
    if id=='disarm' and s.disarm then return 'Следующий выстрел по вооружённому противнику' end
    if id=='curtain' then return 'ЛКМ назначает точку, ПКМ выпускает залп' end
    return true
end)
