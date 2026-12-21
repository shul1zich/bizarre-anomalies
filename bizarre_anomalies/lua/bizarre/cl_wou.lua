local W,C=BZ.WOU,BZ.WOUConfig
if W.ClearClient then W.ClearClient() end
local ID='BZ.WOU'
local owner,slow,jam,compass
local function active(p) return IsValid(p) and p==LocalPlayer() and p:Alive() end
function W.FateLocked(p) return active(p) and owner~=nil and owner.fate>CurTime() end

local function stop(name)
    BZ.Audio.Stop('wou_'..name)
    timer.Remove(ID..'.'..name)
end
local function clearOwner()
    owner=nil; compass=nil
    hook.Remove('HUDPaint',ID)
    for _,k in ipairs({'grant','mark','sense','awaken','death'}) do stop(k) end
end
-- Leave the command intact. Gated local HG effects and the resulting
-- clip arrive in one ordered message, independent of observer replication.
local guarded,raw,shootRaw,shootGuard
local function suppress() return false end
local function release()
    if IsValid(guarded) and guarded.PrimaryAttack==suppress then guarded.PrimaryAttack=raw end
    if IsValid(guarded) and guarded.Shoot==shootGuard then guarded.Shoot=shootRaw end
    guarded=nil; raw=nil; shootRaw=nil; shootGuard=nil
end
local function syncGuard()
    local p=LocalPlayer()
    local w=active(p) and p:GetActiveWeapon()
    if guarded~=w or guarded and (not IsValid(guarded) or guarded:GetOwner()~=p) then release() end
    if not guarded and IsValid(w) and not w.ismelee2 and w.FireBullet and w.Shoot and w.PrimaryAttack
        and (w.ishgweapon or w.Base=='homigrad_base' or weapons.IsBasedOn and weapons.IsBasedOn(w:GetClass(),'homigrad_base')) then
        guarded=w; raw=rawget(w:GetTable(),'PrimaryAttack'); w.PrimaryAttack=suppress
        -- Some derived SWEPs enter Shoot without going through PrimaryAttack.
        local old=w.Shoot
        shootRaw=rawget(w:GetTable(),'Shoot')
        shootGuard=function(self,confirmed,...)
            if not confirmed and self:GetOwner()==LocalPlayer() then return false end
            return old(self,confirmed,...)
        end
        w.Shoot=shootGuard
    end
end
local function gate(on)
    release()
    for _,name in ipairs({'Think','StartCommand'}) do
        if on then hook.Add(name,ID..'.gate',syncGuard) else hook.Remove(name,ID..'.gate') end
    end
    if on then syncGuard() end
end
net.Receive('bz_wou_gate',function() gate(net.ReadBool()) end)

local function releaseJam()
    if jam and IsValid(jam.w) and jam.w.Reload==suppress then jam.w.Reload=jam.raw end
    jam=nil
    timer.Remove(ID..'.jam')
end

-- HG's drawing method can survive Lua auto-refresh. Keep its references
-- stable while clearing the actual acknowledgements on reload and cleanup.
W.emptyAmmo=W.emptyAmmo or setmetatable({},{__mode='k'})
local empty=W.emptyAmmo
local function clearSymptom()
    hook.Remove('CreateMove',ID..'.sway')
    hook.Remove('PostHGCalcView',ID..'.roll')
    hook.Remove('PostPostHGCalcView',ID..'.roll')
    hook.Remove('HUDPaint',ID..'.shade')
    timer.Remove(ID..'.symptom')
end
function W.ClearClient()
    clearSymptom()
    for w in pairs(empty) do empty[w]=nil end
    gate(false)
    releaseJam()
    clearOwner()
    for k in pairs(C.Sounds) do stop(k) end
    slow=nil
    hook.Remove('HG_MovementCalc_2',ID)
    hook.Remove('StartCommand',ID)
    hook.Remove('SetupMove',ID)
    timer.Remove(ID..'.slow')
end
hook.Add('PostCleanupMap',ID,W.ClearClient)
hook.Add('ShutDown',ID,W.ClearClient)
hook.Add('OnReloaded',ID,W.ClearClient)

local function commands(p,cmd)
    if not active(p) then return end
    if W.FateLocked(p) then
        local w=p:GetWeapon(C.Class)
        -- Only forward OMEN to the server's non-combat input handler.
        if not IsValid(w) or p:GetActiveWeapon()~=w then cmd:RemoveKey(IN_ATTACK) end
        cmd:RemoveKey(IN_ATTACK2)
        if IsValid(w) then cmd:SelectWeapon(w) end
    elseif jam and jam.ends>CurTime() and jam.w==p:GetActiveWeapon() then cmd:RemoveKey(IN_ATTACK) end
end
local function updateCommands()
    if jam or (owner and owner.fate>CurTime()) then
        hook.Add('StartCommand',ID,commands)
        hook.Add('SetupMove',ID,function(p,mv,cmd)
            if active(p) and jam and jam.ends>CurTime() and jam.w==p:GetActiveWeapon() then
                if cmd then cmd:RemoveKey(IN_ATTACK) end
                if mv.GetButtons and mv.SetButtons and bit then mv:SetButtons(bit.band(mv:GetButtons(),bit.bnot(IN_ATTACK))) end
            end
        end)
    else hook.Remove('StartCommand',ID); hook.Remove('SetupMove',ID) end
end

net.Receive('bz_wou_discharge',function()
    local src,dir,snd=net.ReadVector(),net.ReadVector(),net.ReadString()
    local personal=net.ReadBool()
    if snd~='' then sound.Play(snd,personal and LocalPlayer():EyePos() or src,85,100,0.9) end
    local fx=EffectData()
    fx:SetOrigin(src); fx:SetAngles(dir:Angle()); fx:SetScale(0.65)
    util.Effect('MuzzleFlash',fx)
end)

net.Receive('bz_wou_cue',function()
    local k=net.ReadString()
    if not C.Sounds[k] or not active(LocalPlayer()) then return end
    local path=W.SoundPath(k)
    if not file.Exists('sound/bizarre_anomalies/'..path,'GAME') then return end
    stop(k)
    BZ.Audio.Play('wou_'..k,path,C.Sounds[k][2],false)
    timer.Create(ID..'.'..k,12,1,function() stop(k) end)
end)

net.Receive('bz_wou_effect',function()
    local kind,ends,value=net.ReadString(),net.ReadFloat(),net.ReadFloat()
    if kind=='dizziness' or kind=='hand_spasm' or kind=='blackout' then
        clearSymptom()
        if ends<=CurTime() or value<=0 then return end
        local start=ends-value
        local function envelope(t) return math.sin(math.pi*math.Clamp(t/value,0,1)) end
        if kind=='blackout' then
            hook.Add('HUDPaint',ID..'.shade',function()
                if not active(LocalPlayer()) then clearSymptom(); return end
                surface.SetDrawColor(5,3,7,210*envelope(CurTime()-start))
                surface.DrawRect(0,0,ScrW(),ScrH())
            end)
        else
            -- Apply deltas once to the real command. The server sees the
            -- same angles. Never steer toward a target or touch CalcView.
            if kind=='dizziness' then
                -- Only roll around the current sight line. Aim deltas remain in the command.
                local function roll(p,view)
                    if not active(p) or not view or not view.angles then return end
                    local t=CurTime()-start
                    view.angles.r=view.angles.r+9*math.sin(3*t)*envelope(t)
                end
                hook.Add('PostHGCalcView',ID..'.roll',roll)
                hook.Add('PostPostHGCalcView',ID..'.roll',roll)
            end
            local oldP,oldY,seq=0,0,0
            hook.Add('CreateMove',ID..'.sway',function(cmd)
                if not active(LocalPlayer()) then clearSymptom(); return end
                local n=cmd:CommandNumber()
                if n<=0 or n==seq then return end
                seq=n
                local t=CurTime()-start
                local k=envelope(t)
                local pitch,yaw
                if kind=='hand_spasm' then
                    pitch=k*(math.sin(t*31)+0.43*math.sin(t*58))
                    yaw=k*(1.55*math.sin(t*25)+0.55*math.sin(t*46))
                else
                    pitch=k*3.25*math.sin(t*3.2)
                    yaw=k*5.25*math.sin(t*4.1)
                end
                local ang=cmd:GetViewAngles()
                ang.p=math.Clamp(ang.p+pitch-oldP,-89,89)
                ang.y=ang.y+yaw-oldY
                oldP,oldY=pitch,yaw
                cmd:SetViewAngles(ang)
            end)
        end
        timer.Create(ID..'.symptom',ends-CurTime(),1,clearSymptom)
        return
    end
    if kind~='slow' then return end
    local function clear()
        slow=nil
        hook.Remove('HG_MovementCalc_2',ID)
        timer.Remove(ID..'.slow')
    end
    clear()
    if ends<=CurTime() then return end
    slow={ends=ends,value=value}
    hook.Add('HG_MovementCalc_2',ID,function(mul,p)
        if active(p) and slow and slow.ends>CurTime() then mul[1]=mul[1]*slow.value end
    end)
    timer.Create(ID..'.slow',ends-CurTime(),1,clear)
end)

net.Receive('bz_wou_weapon',function()
    local w,ends,abort=net.ReadEntity(),net.ReadFloat(),net.ReadBool()
    local stamp,clip,chamber=net.ReadFloat(),net.ReadInt(16),net.ReadUInt(2)
    local manual,present=net.ReadBool(),net.ReadBool()
    if not IsValid(w) then return end
    if abort then
        if w.LastReload and w.LastReload>stamp+0.02 then return end
        w.reload=nil; w.countevent=nil; w.FakeSoundPlayed=nil; w.FakeEventPlayed=nil
        w.dwr_reverbDisable=nil
        if w.PlayAnim and w.ShouldUseFakeModel and w:ShouldUseFakeModel() then w:PlayAnim('idle',1,true) end
    end
    if w:GetOwner()~=LocalPlayer() then return end
    if present and not abort and w.PrimaryShoot and w==LocalPlayer():GetActiveWeapon() then
        -- Only replay HG's local shot effects. Calling Shoot again would
        -- also advance the revolver's networked drum a second time.
        w:SetClip1(clip+1)
        w.drawBullet=true
        local ok,err=pcall(w.PrimaryShoot,w)
        if not ok then ErrorNoHalt('[BZR WOU] confirmation '..tostring(err)..'\n') end
        if not IsValid(w) then return end
    end
    w:SetClip1(clip)
    -- HG Think copies a possibly older NWInt back to Clip1. Bridge the
    -- replication gap only for empty magazines, never during a fresh reload.
    empty[w]=nil
    if clip==0 and not abort then
        empty[w]={untilTime=CurTime()+0.75,stamp=stamp}
        if type(w.Drum)=='table' then
            for i,round in ipairs(w.Drum) do if round==1 then w.Drum[i]=0 end end
            w.DrumLastPredicted=CurTime()+0.5
        end
    end
    if chamber==0 then w.drawBullet=nil else w.drawBullet=chamber==1 end
    if abort or jam and jam.w~=w and ends<=CurTime() then return end
    releaseJam()
    if ends>CurTime() then
        jam={w=w,ends=ends}
        -- R must reach the server for the one-second hold. Defer local
        -- reload prediction until the server releases this instance.
        if manual and w.Reload then
            jam.raw=rawget(w:GetTable(),'Reload')
            w.Reload=suppress
        end
        timer.Create(ID..'.jam',ends-CurTime(),1,function() releaseJam(); updateCommands() end)
    end
    updateCommands()
end)

-- Private, bottom-centre twin wings following the BZR ability dial layout.
local gold=Color(228,193,129)
local paper=Color(245,233,206)
local dim=Color(157,146,153)
local ink=Color(14,12,20,236)
local plum=Color(49,31,44,247)
local rose=Color(204,109,113)
local d,gradient
local function layout(sw,sh)
    local scale=math.Clamp(math.min(sw/1540,sh/900),0.60,1.55)
    local t={sw=sw,sh=sh,s=scale,cx=sw/2,cy=sh-68*scale,wings={}}
    for name,size in pairs({title=16,sub=12,action=16,clock=14}) do
        surface.CreateFont('BZ.WOU.'..name,{font='Roboto',size=math.max(10,math.floor(size*scale+0.5)),
            weight=name=='sub' and 550 or 800,extended=true,antialias=true})
    end
    local function poly(points)
        local out={}
        for i,v in ipairs(points) do out[i]={x=t.cx+v[1]*scale,y=t.cy+v[2]*scale} end
        return out
    end
    for _,side in ipairs({-1,1}) do
        local function wing(inset)
            local a,b,c=77+inset,264-inset,28-inset
            local pts={{a,-c},{b,-c},{b+18-inset,0},{b,c},{a,c}}
            local out={}
            for i=1,5 do
                local v=pts[side==1 and i or 6-i]
                out[i]={v[1]*side,v[2]}
            end
            return poly(out)
        end
        t.wings[side]={wing(0),wing(1.5)}
    end
    t.rim=poly({{-74,-35},{74,-35},{92,0},{74,35},{-74,35},{-92,0}})
    t.core=poly({{-73,-33},{73,-33},{90,0},{73,33},{-73,33},{-90,0}})
    return t
end
local function poly(points,col)
    surface.SetDrawColor(col)
    surface.DrawPoly(points)
end
local function label(txt,font,x,y,col)
    BZ.DrawLabel((x==0 and 144 or 171)*d.s,txt,'BZ.WOU.'..font,d.cx+x*d.s,d.cy+y*d.s,col,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
end
local function line(x1,y1,x2,y2,col)
    surface.SetDrawColor(col)
    surface.DrawLine(d.cx+x1*d.s,d.cy+y1*d.s,d.cx+x2*d.s,d.cy+y2*d.s)
end
local function wing(side,action,key,ends,cd,duration,reload,now)
    local on=ends>now
    local ready=cd<=now
    local tint=on and rose or ready and gold or dim
    local fraction=on and (ends-now)/duration or 1-math.Clamp((cd-now)/reload,0,1)
    local text=on and string.format(BZ.L('wou.time'),ends-now) or ready and BZ.L('wou.ready') or string.format(BZ.L('wou.cd'),cd-now)
    local x=side*178
    poly(d.wings[side][1],tint)
    poly(d.wings[side][2],ink)
    label(action,'action',x,-9,paper)
    label(key..'   ·   '..text,'clock',x,9,tint)
    line(x-68,21,x+68,21,plum)
    line(x-68,21,x-68+136*fraction,21,tint)
end
function W.DrawHUD()
    if not owner or not active(LocalPlayer()) then return end
    if not d or d.sw~=ScrW() or d.sh~=ScrH() then d=layout(ScrW(),ScrH()) end
    local now=CurTime()
    draw.NoTexture()
    wing(-1,'OMEN',BZ.L('wou.lmb'),owner.omen,owner.omenCD,C.Omen,C.OmenCD,now)
    wing(1,owner.fate>now and 'INEVITABLE FATE' or 'CALAMITY MARK',BZ.L('wou.rmb'),owner.fate,owner.fateCD,C.Fate,C.FateCD,now)
    poly(d.rim,owner.fate>now and rose or gold)
    poly(d.core,plum)
    label('WONDER OF U','title',0,-2,paper)
    local marked=owner.mark>now
    local stamp=marked and BZ.L('wou.mark') or 'CALAMITY'
    if owner.omen>now then stamp=owner.strength>0 and BZ.L('wou.threat') or BZ.L('wou.quiet') end
    label(stamp,'sub',0,16,marked and rose or gold)
    for i=-2,2 do
        local h=5-math.abs(i)*1.5
        line(i*5,-21-h,i*5,-21+h,gold)
    end
    line(-50,-21,-19,-21,rose); line(19,-21,50,-21,rose)
end
local function edge(sector,opacity)
    gradient=gradient or Material('vgui/gradient-u')
    local w,h=ScrW(),ScrH()
    local a=math.Clamp(opacity,0,65)
    surface.SetMaterial(gradient)
    surface.SetDrawColor(157,97,88,a)
    local depth=math.min(w,h)*0.16
    if sector==1 then surface.DrawTexturedRect(0,0,w,depth)
    elseif sector==2 then surface.DrawTexturedRectRotated(depth/2,h/2,h,depth,90)
    elseif sector==3 then surface.DrawTexturedRectRotated(w/2,h-depth/2,w,depth,180)
    elseif sector==4 then surface.DrawTexturedRectRotated(w-depth/2,h/2,h,depth,-90) end
end
local function fade(left,length)
    return math.Clamp(math.min(left,length-left)*3,0,1)
end
-- Smooth only the world bearing. Apply the actual view yaw on every paint,
-- including Z-City freelook. A tapered crescent and diamond point outwards.
local arc={}
for i=-16,16 do
    local t=i/16
    arc[#arc+1]={math.sin(t*0.62),math.cos(t*0.62),1-t*t}
end
local function omen(now,left)
    if not compass then compass={yaw=owner.bearing,level=0,time=now} end
    local c=compass
    local dt=math.max(0,now-c.time)
    c.time=now
    local k=1-math.exp(-dt*13)
    if owner.strength>0 then
        if c.level<0.03 then c.yaw=owner.bearing end
        c.yaw=c.yaw+math.AngleDifference(owner.bearing,c.yaw)*k
    end
    c.level=c.level+(owner.strength-c.level)*k
    if c.level<0.03 then return end
    local yaw=math.rad(math.AngleDifference(c.yaw,EyeAngles().y))
    local u,v=-math.sin(yaw),-math.cos(yaw)
    local cx,cy=ScrW()/2,ScrH()/2
    local scale=math.Clamp(math.min(cx,cy)/480,0.72,1.8)
    local breath=0.5+0.5*math.cos(left*3.4)
    local radius=math.min(cx,cy)*0.335+scale*breath*3
    local opacity=fade(left,C.Omen)*math.min(1,c.level)*(0.63+0.1*c.level+0.07*breath)
    local px,py
    for _,point in ipairs(arc) do
        local x,y=u*point[2]-v*point[1],v*point[2]+u*point[1]
        local xx,yy=cx+x*radius,cy+y*radius
        if px then
            local f=point[3]*opacity
            surface.SetDrawColor(96,31,49,112*f)
            surface.DrawLine(px,py,xx,yy)
            surface.SetDrawColor(221,115,119,170*f)
            surface.DrawLine(px+x*scale,py+y*scale,xx+x*scale,yy+y*scale)
            surface.SetDrawColor(255,219,157,235*f*f)
            surface.DrawLine(px+x*scale*2,py+y*scale*2,xx+x*scale*2,yy+y*scale*2)
        end
        px,py=xx,yy
    end
    local x,y=cx+u*(radius+10*scale),cy+v*(radius+10*scale)
    surface.SetDrawColor(255,222,163,255*opacity)
    for side=-1,1,2 do
        local dx,dy=-v*side*5*scale,u*side*5*scale
        surface.DrawLine(x+dx,y+dy,x+u*10*scale,y+v*10*scale)
        surface.DrawLine(x+dx,y+dy,x-u*5*scale,y-v*5*scale)
    end
end
local function atmosphere()
    local p=LocalPlayer()
    if not active(p) then clearOwner(); updateCommands(); return end
    local now=CurTime()
    local f,o=owner.fate-now,owner.omen-now
    if f<=0 and o<=0 then compass=nil; hook.Remove('HUDPaint',ID); updateCommands(); return end
    if f>0 then
        local strength=fade(f,C.Fate)*(18+4*math.cos(f*2))
        edge(1,strength); edge(3,strength)
    elseif owner.fate~=0 then owner.fate=0; updateCommands() end
    if o>0 then omen(now,o) else compass=nil end
end
net.Receive('bz_wou_state',function()
    if not net.ReadBool() then clearOwner(); updateCommands(); return end
    owner={omen=net.ReadFloat(),omenCD=net.ReadFloat(),fate=net.ReadFloat(),fateCD=net.ReadFloat(),
        strength=net.ReadUInt(2),mark=net.ReadFloat(),bearing=net.ReadFloat()}
    if owner.fate<=CurTime() then stop('fate') end
    if owner.omen<=CurTime() then stop('sense'); compass=nil end
    if math.max(owner.omen,owner.fate)>CurTime() then hook.Add('HUDPaint',ID,atmosphere)
    else hook.Remove('HUDPaint',ID) end
    updateCommands()
end)

-- Z-City DrawAmmoMetods.Default calls owner:GetAmmoCount directly. A dropped
-- or NPC-owned SWEP may still render during a RenderView / ownership transition.
W.guardedAmmo=W.guardedAmmo or setmetatable({},{__mode='k'})
local guardedAmmo=W.guardedAmmo
W.ammoWrappers=W.ammoWrappers or setmetatable({},{__mode='k'})
local wrapped=W.ammoWrappers
local function guardAmmo(def)
        local methods=def and def.DrawAmmoMetods
        if type(methods)~='table' or type(methods.Default)~='function' or guardedAmmo[methods]==methods.Default or wrapped[methods.Default] then return end
        local original=methods.Default
        local wrapper=function(w,...)
            if not IsValid(w) then return end
            local owner=w:GetOwner()
            if not IsValid(owner) or type(owner.GetAmmoCount)~="function" then return end
            local ack=empty[w]
            if ack and owner==LocalPlayer() then
                if CurTime()>=ack.untilTime or w.reload or (w.LastReload or 0)>ack.stamp+0.02 then
                    empty[w]=nil
                else
                    w:SetClip1(0); w.drawBullet=false
                end
            end
            return original(w,...)
        end
        methods.Default=wrapper; guardedAmmo[methods]=wrapper; wrapped[wrapper]=true
end
local function patchAmmoHUD()
    if not weapons or not weapons.GetStored then return end
    guardAmmo(weapons.GetStored('homigrad_base'))
    if weapons.GetList then for _,w in ipairs(weapons.GetList()) do guardAmmo(w); if w.ClassName then guardAmmo(weapons.GetStored(w.ClassName)) end end end
    if ents and ents.GetAll then for _,e in ipairs(ents.GetAll()) do if IsValid(e) and e:IsWeapon() then guardAmmo(e) end end end
end
hook.Add('InitPostEntity','BZ.WOU.AmmoHUDGuard',patchAmmoHUD)
hook.Add('OnReloaded','BZ.WOU.AmmoHUDGuard',patchAmmoHUD)
if weapons then
    patchAmmoHUD()
    hook.Add('OnEntityCreated','BZ.WOU.AmmoHUDGuard',function(e)
        if IsValid(e) and e:IsWeapon() then guardAmmo(e) end
    end)
end
