-- Mirror Damage: one exclusive two-way link per player, native Z-CITY damage adapter.
-- Only installed while links exist: replace the native handler at its existing hook ID
-- (a separate hook has unspecified ordering and can run AFTER organ injuries).
local M,C=BZ.Mirror,BZ.MirrorConfig
local ID='BZ.Mirror.Active'
local byPlayer,byWeapon,pending,hints,redirecting={},{},{},{},{}
function M.IsRedirecting(p) return redirecting[p]==true end
local ready=setmetatable({},{__mode='k'})
local virtualBullets={}
local exitGuardActive=false
local ExitID='BZ.Mirror.VirtualExit'
local function valid(p)
    return IsValid(p) and p:IsPlayer() and p:Alive() and type(p.organism)=='table' and p.organism.owner==p
end
local function msg(p,s)
    if IsValid(p) and p:IsPlayer() and not p:IsBot() then p:ChatPrint('[Mirror] '..s) end
end
local function setReady(p,t)
    if p==nil then return end
    if not IsValid(p) then ready[p]=nil; return end
    ready[p]=t>0 and t or nil
    p:SetNWFloat('BZ.Mirror.ReadyAt',t)
    if t>0 and BZ.AudioCue then
        timer.Simple(math.max(0,t-CurTime()),function()
            if not valid(p) or ready[p]~=t then return end
            local w=p:GetWeapon(C.Class)
            if IsValid(w) and M.Authorized(p,w) then BZ.AudioCue(p,0) end
        end)
    end
end
function M.Authorized(p,w)
    return IsValid(p) and p:IsPlayer() and IsValid(w) and (p:IsAdmin() or w.BZMirrorAuthorized==p or pending[p]==true)
end
local function linkValid(s)
    return valid(s.owner) and valid(s.target) and IsValid(s.weapon) and s.weapon:GetOwner()==s.owner
        and M.Authorized(s.owner,s.weapon)
end
local function stopIfIdle()
    if next(byWeapon) then return end
    timer.Remove(ID)
    for _,event in ipairs({'ScalePlayerDamage','StartCommand','PlayerSwitchWeapon','PlayerDeath','PlayerDisconnected','PlayerSpawn','Player Spawn','PreCleanupMap','PostCleanupMap'}) do hook.Remove(event,ID) end
    BZ.Damage.Release('mirror')
end
local function release(s,why,cd)
    if not s or byWeapon[s.weapon]~=s then return false end
    byWeapon[s.weapon]=nil; byPlayer[s.owner]=nil; byPlayer[s.target]=nil
    hints[s.owner]=nil; hints[s.target]=nil
    if IsValid(s.weapon) then s.weapon:SetNWEntity('BZ.Mirror.Target',NULL); s.weapon:SetNWFloat('BZ.Mirror.RecallStart',0) end
    if IsValid(s.owner) then
        s.owner:SetNWEntity('BZ.Mirror.Partner',NULL)
        if cd then setReady(s.owner,CurTime()+C.Cooldown) end
        if why then msg(s.owner,why) end
    end
    if IsValid(s.target) then s.target:SetNWEntity('BZ.Mirror.Partner',NULL) end
    stopIfIdle()
    return true
end
function M.ReleaseWeapon(w,why) return release(byWeapon[w],why,true) end
function M.Reset()
    local list={}; for _,s in pairs(byWeapon) do list[#list+1]=s end
    for _,s in ipairs(list) do release(s,'Связь сброшена.',false) end
    for p in pairs(ready) do setReady(p,0) end
    stopIfIdle()
    return true
end
M.MapHit=BZ.DamageGeometry.MapHit
-- The native wound solver also schedules a real projectile at its exit hole.
-- For a remote mirrored hit, preserve its ballistic metadata in a private copy,
-- but suppress only that copy's outgoing projectile. The actual shooter/bullet
-- is untouched, and native armor/organ penetration still runs normally.
local function isolateBullet(dmg)
    local attacker,inf=dmg:GetAttacker(),dmg:GetInflictor()
    if not IsValid(inf) or inf:IsPlayer() then
        inf=IsValid(attacker) and attacker:IsPlayer() and attacker:GetActiveWeapon() or attacker
    end
    if IsValid(inf) and IsValid(inf.weapon) then inf=inf.weapon end
    if not IsValid(inf) or type(inf.bullet)~='table' then return end
    local real=inf.bullet
    local copy={}; for k,v in pairs(real) do copy[k]=v end
    virtualBullets[copy]=CurTime()+1
    if not exitGuardActive then
        exitGuardActive=true
        hook.Add('EntityFireBullets',ExitID,function(_,bullet)
            if virtualBullets[bullet] then return false end
        end)
        timer.Create(ExitID,0.5,0,function()
            local now=CurTime()
            for b,expiry in pairs(virtualBullets) do if expiry<=now then virtualBullets[b]=nil end end
            if not next(virtualBullets) then
                hook.Remove('EntityFireBullets',ExitID); timer.Remove(ExitID); exitGuardActive=false
            end
        end)
    end
    inf.bullet=copy
    return inf,real,copy
end
local function intercept(original,ent,dmg)
    if BZ.Mandom and BZ.Mandom.IsProtected(ent) then return true end
    local p=M.PlayerOf(ent)
    local s=p and byPlayer[p]
    if not s or redirecting[p] then return original(ent,dmg) end
    if not linkValid(s) then release(s,'Связь потеряна.',true); return original(ent,dmg) end
    -- These paths are ignored by Z-CITY or use a separate direct physiology API.
    if dmg:GetDamage()<=0 or dmg:IsDamageType(DMG_DISSOLVE) or dmg:IsDamageType(DMG_CRUSH) or p.organism.godmode then return original(ent,dmg) end
    local q=p==s.owner and s.target or s.owner
    local from,to=BZ.Body(p),BZ.Body(q)
    if not IsValid(from) or not IsValid(to) or type(to.organism)~='table' then
        release(s,'Не найдено тело зеркала.',true); return original(ent,dmg)
    end
    -- Hip Anomaly's captive render flag also marks a body that should not receive redirected hits.
    -- Let the regular pipeline handle that immunity rather than changing the Hip class.
    if from:GetMaterial()=='NULL' then return original(ent,dmg) end
    local hint=hints[p]; hints[p]=nil
    local group
    if hint and hint.tick==engine.TickCount() and hint.pos:DistToSqr(dmg:GetDamagePosition())<=4 and from==p then group=hint.group end
    local ok,pos,force,reported,bone=pcall(M.MapHit,from,to,dmg,group)
    if not ok or not pos then
        if not ok then ErrorNoHalt('[BZR] Mirror map: '..tostring(pos)..'\n') end
        release(s,'Не удалось сопоставить кости. Связь снята.',true)
        return original(ent,dmg)
    end
    -- Do not allocate a second DamageInfo inside a damage hook (GMod reuses it).
    -- Send the original type, amount, attacker, inflictor, ammo and penetration context
    -- to the other body, with translated geometry. Destination runs the normal hook pipeline.
    local oldPos,oldReported=dmg:GetDamagePosition(),dmg:GetReportedPosition()
    s.last={from=p,to=q,bone=bone,amount=dmg:GetDamage(),time=CurTime()}
    redirecting[p]=true; redirecting[q]=true
    local inf,realBullet,virtualBullet
    local applied,err=pcall(function()
        inf,realBullet,virtualBullet=isolateBullet(dmg)
        dmg:SetDamagePosition(pos); dmg:SetDamageForce(force); dmg:SetReportedPosition(reported)
        -- Engine TakeDamageInfo on a seated player may redirect to its vehicle or do nothing.
        -- Z-CITY's own handler operates on the body/organism, so use it in this case.
        if to==q and q:InVehicle() then original(to,dmg) else to:TakeDamageInfo(dmg) end
    end)
    if IsValid(inf) and inf.bullet==virtualBullet then inf.bullet=realBullet end
    redirecting[p]=nil; redirecting[q]=nil
    -- Cancel the original damage, never reflect the forwarded event a second time.
    dmg:SetDamage(0); dmg:SetDamageForce(vector_origin); dmg:SetDamagePosition(oldPos); dmg:SetReportedPosition(oldReported)
    if not applied then
        ErrorNoHalt('[BZR] Mirror native damage ('..tostring(bone)..'): '..tostring(err)..'\n')
        -- It might already have applied part of an injury. Do not retry on either body.
        release(s,'Ошибка обработки травмы; связь снята.',true)
    end
    return true
end
local function start()
    if next(byWeapon) then return true end
    if not BZ.Damage.Acquire('mirror',intercept) then return false end
    hook.Add('ScalePlayerDamage',ID,function(p,g,dmg)
        if byPlayer[p] and not redirecting[p] and g~=HITGROUP_GENERIC then
            hints[p]={group=g,pos=dmg:GetDamagePosition(),tick=engine.TickCount()}
        end
    end)
    hook.Add('StartCommand',ID,function(p,cmd)
        local s=byPlayer[p]
        if not s or s.owner~=p then return end
        local held=linkValid(s) and p:GetActiveWeapon()==s.weapon and cmd:KeyDown(IN_RELOAD)
            and not p:InVehicle() and BZ.Body(p)==p and not p:GetNWBool('BZ.Puppet.Busy',false)
        if not held then
            if s.recallStart then s.recallStart=nil; if IsValid(s.weapon) then s.weapon:SetNWFloat('BZ.Mirror.RecallStart',0) end end
            return
        end
        if not s.recallStart then s.recallStart=CurTime(); s.weapon:SetNWFloat('BZ.Mirror.RecallStart',s.recallStart); return end
        if CurTime()-s.recallStart>=C.Recall then M.Recall(s.weapon) end
    end)
    hook.Add('PlayerSwitchWeapon',ID,function(p,old,new)
        local s=byPlayer[p]
        if s and s.owner==p and s.recallStart and new~=s.weapon then
            s.recallStart=nil; if IsValid(s.weapon) then s.weapon:SetNWFloat('BZ.Mirror.RecallStart',0) end
        end
    end)
    local function gone(p) local s=byPlayer[p]; if s then release(s,'Связь потеряна.',true) end; setReady(p,0) end
    hook.Add('PlayerDeath',ID,gone); hook.Add('PlayerDisconnected',ID,gone)
    local function spawned(p) if not OverrideSpawn then gone(p) end end
    hook.Add('PlayerSpawn',ID,spawned); hook.Add('Player Spawn',ID,spawned)
    hook.Add('PreCleanupMap',ID,function() M.Reset() end); hook.Add('PostCleanupMap',ID,function() M.Reset() end)
    timer.Create(ID,0.5,0,function()
        local list={}; for _,s in pairs(byWeapon) do if not linkValid(s) then list[#list+1]=s end end
        for _,s in ipairs(list) do release(s,'Связь потеряна.',true) end
    end)
    return true
end
function M.Suppress(p)
    local s=byPlayer[p]
    if s and s.owner==p then release(s,'FINAL REQUIEM',true) end
end
function M.Select(w)
    if not IsValid(w) then return false end
    local p=w:GetOwner()
    if BZ.Suppressed and BZ.Suppressed(p) then return false end
    if not valid(p) or not M.Authorized(p,w) or p:GetActiveWeapon()~=w then return false end
    if byWeapon[w] then msg(p,'Сначала удерживай R 10 секунд, чтобы отозвать зеркало.'); return false end
    if (ready[p] or 0)>CurTime() then return false end
    if byPlayer[p] then msg(p,'Ты уже участвуешь в зеркальной связи.'); return false end
    local q=M.AimTarget(p)
    if not valid(q) then msg(p,'Наведи прицел на живого игрока.'); return false end
    if byPlayer[q] then msg(p,'Этот игрок уже участвует в зеркальной связи.'); return false end
    local body=BZ.Body(q)
    if not IsValid(body) or body:GetMaterial()=='NULL' or type(body.organism)~='table' then return false end
    if not start() then msg(p,'Обработчик травм Z-CITY не найден.'); return false end
    local s={owner=p,target=q,weapon=w}
    byPlayer[p]=s; byPlayer[q]=s; byWeapon[w]=s
    p:SetNWEntity('BZ.Mirror.Partner',q); q:SetNWEntity('BZ.Mirror.Partner',p)
    w:SetNWEntity('BZ.Mirror.Target',q)
    setReady(p,0)
    if BZ.MirrorArrival then BZ.MirrorArrival(p,q) end
    msg(p,'Зеркало установлено: '..q:Nick())
    return true
end
function M.Recall(w)
    if not IsValid(w) then return false end
    local p=w:GetOwner(); local s=byWeapon[w]
    if not s or s.owner~=p or not M.Authorized(p,w) or p:GetActiveWeapon()~=w or not s.recallStart or CurTime()-s.recallStart<C.Recall then return false end
    return release(s,'Зеркало отозвано.',true)
end
function M.Give(p)
    -- Called only through the server-authorized BZR admin registry.
    if not valid(p) then return false end
    pending[p]=true
    local ok,w=pcall(p.Give,p,C.Class)
    pending[p]=nil
    if not ok then ErrorNoHalt('[BZR] Mirror Give: '..tostring(w)..'\n'); return false end
    if not IsValid(w) then w=p:GetWeapon(C.Class) end
    if not IsValid(w) then return false end
    w.BZMirrorAuthorized=p
    return true
end
function M.Equip(w,p)
    if not IsValid(p) or not p:IsPlayer() then return end
    if pending[p] then w.BZMirrorAuthorized=p end
    if M.Authorized(p,w) then return end
    timer.Simple(0,function()
        if IsValid(w) and w:GetOwner()==p and not M.Authorized(p,w) then w:Remove() end
    end)
end
function M.OwnerChanged(w)
    local s=byWeapon[w]
    if s and w:GetOwner()~=s.owner then release(s,'Оружие потеряно. Связь снята.',true) end
    if w.BZMirrorAuthorized and w.BZMirrorAuthorized~=w:GetOwner() then w.BZMirrorAuthorized=nil end
end
-- Permission hook is event-only. Even if a third-party pickup hook bypasses it,
-- Equip and Select still enforce the weapon's server authorization.
hook.Add('PlayerCanPickupWeapon','BZ.Mirror.Permission',function(p,w)
    if IsValid(w) and w:GetClass()==C.Class and not M.Authorized(p,w) then return false end
end)
-- A read-only admin diagnostic: this is the input damage, not the final organ injury.
concommand.Add('bz_mirror_status',function(p)
    if IsValid(p) and (not p:IsPlayer() or not p:IsAdmin()) then return end
    local function out(text)
        if IsValid(p) then p:PrintMessage(HUD_PRINTCONSOLE,text..'\n') else print(text) end
    end
    if not next(byWeapon) then out('[BZR] Mirror: нет активных связей.'); return end
    local status,rebinds=BZ.Damage.Status(); out(string.format('[BZR] Mirror handler: %s | rebinds: %d',status,rebinds))
    for _,s in pairs(byWeapon) do
        if linkValid(s) then
            local a,b=s.owner,s.target
            out(string.format('[BZR] %s <-> %s | blood: %s / %s ml',a:Nick(),b:Nick(),tostring(a.organism.blood),tostring(b.organism.blood)))
            if s.last then local l=s.last
                out(string.format('  Последний перенос: %s -> %s | %s | %.2f входящего урона | %.1f сек назад',l.from:Nick(),l.to:Nick(),tostring(l.bone),l.amount,CurTime()-l.time))
            end
        end
    end
end)
resource.AddFile('materials/bizarre_anomalies/mirror/portrait.png')
resource.AddFile('materials/entities/weapon_bz_mirror.png')
