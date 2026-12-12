local W,C=BZ.WOU,BZ.WOUConfig
if W.ClearClient then W.ClearClient() end
local ID='BZ.WOU'
local owner,slow,jam
local function active(p) return IsValid(p) and p==LocalPlayer() and p:Alive() end
function W.FateLocked(p) return active(p) and owner~=nil and owner.fate>CurTime() end

local function stop(name)
    BZ.Audio.Stop('wou_'..name)
    timer.Remove(ID..'.'..name)
end
local function clearOwner()
    owner=nil
    hook.Remove('HUDPaint',ID)
    for _,k in ipairs({'ambient','grant','sense','fate'}) do stop(k) end
end
function W.ClearClient()
    clearOwner()
    for k in pairs(C.Sounds) do stop(k) end
    slow=nil; jam=nil
    hook.Remove('HG_MovementCalc_2',ID)
    hook.Remove('StartCommand',ID)
    timer.Remove(ID..'.slow')
    timer.Remove(ID..'.jam')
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
    if jam or (owner and owner.fate>CurTime()) then hook.Add('StartCommand',ID,commands)
    else hook.Remove('StartCommand',ID) end
end

net.Receive('bz_wou_cue',function()
    local k=net.ReadString()
    if not C.Sounds[k] or not active(LocalPlayer()) then return end
    local path=W.SoundPath(k)
    if not file.Exists('sound/bizarre_anomalies/'..path,'GAME') then return end
    stop(k)
    BZ.Audio.Play('wou_'..k,path,C.Sounds[k][2],false)
    timer.Create(ID..'.'..k,k=='ambient' and 20 or k=='fate' and C.Fate or C.Omen,1,function() stop(k) end)
end)

net.Receive('bz_wou_effect',function()
    local kind,ends,value=net.ReadString(),net.ReadFloat(),net.ReadFloat()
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
    if not IsValid(w) then return end
    if abort then
        if w.LastReload and w.LastReload>stamp+0.02 then return end
        w.reload=nil; w.countevent=nil; w.FakeSoundPlayed=nil; w.FakeEventPlayed=nil
        w.dwr_reverbDisable=nil
        if w.PlayAnim and w.ShouldUseFakeModel and w:ShouldUseFakeModel() then w:PlayAnim('idle',1,true) end
    end
    if w:GetOwner()~=LocalPlayer() then return end
    if ends>0 or abort then
        w:SetClip1(clip)
        if chamber==0 then w.drawBullet=nil else w.drawBullet=chamber==1 end
    end
    if abort then return end
    timer.Remove(ID..'.jam')
    jam=nil
    if ends>CurTime() then
        jam={w=w,ends=ends}
        timer.Create(ID..'.jam',ends-CurTime(),1,function() jam=nil; updateCommands() end)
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
    draw.SimpleText(txt,'BZ.WOU.'..font,d.cx+x*d.s,d.cy+y*d.s,col,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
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
    local text=on and string.format('%.1f с',ends-now) or ready and 'ГОТОВО' or string.format('КД %.1f с',cd-now)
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
    wing(-1,'OMEN','ЛКМ',owner.omen,owner.omenCD,C.Omen,C.OmenCD,now)
    wing(1,owner.fate>now and 'INEVITABLE FATE' or 'CALAMITY MARK','ПКМ',owner.fate,owner.fateCD,C.Fate,C.FateCD,now)
    poly(d.rim,owner.fate>now and rose or gold)
    poly(d.core,plum)
    label('WONDER OF U','title',0,-2,paper)
    local marked=owner.mark>now
    local stamp=marked and string.format('МЕТКА  %.1f с',owner.mark-now) or 'CALAMITY'
    label(stamp,'sub',0,16,marked and rose or gold)
    if marked and owner.mark-now>C.MarkDuration-1.6 then
        label('МЕТКА НАЛОЖЕНА','clock',0,-51,gold)
    end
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
local function atmosphere()
    local p=LocalPlayer()
    if not active(p) then clearOwner(); updateCommands(); return end
    local now=CurTime()
    local f,o=owner.fate-now,owner.omen-now
    if f<=0 and o<=0 then hook.Remove('HUDPaint',ID); updateCommands(); return end
    if f>0 then
        local strength=fade(f,C.Fate)*(18+4*math.cos(f*2))
        edge(1,strength); edge(3,strength)
    elseif owner.fate~=0 then owner.fate=0; updateCommands() end
    if o>0 and owner.sector>0 then
        edge(owner.sector,fade(o,C.Omen)*(12+owner.strength*11)*(1+0.18*math.cos(o*4)))
    end
end
net.Receive('bz_wou_state',function()
    if not net.ReadBool() then clearOwner(); updateCommands(); return end
    owner={omen=net.ReadFloat(),omenCD=net.ReadFloat(),fate=net.ReadFloat(),fateCD=net.ReadFloat(),
        sector=net.ReadUInt(3),strength=net.ReadUInt(2),mark=net.ReadFloat()}
    if owner.fate<=CurTime() then stop('fate') end
    if owner.omen<=CurTime() then stop('sense') end
    if math.max(owner.omen,owner.fate)>CurTime() then hook.Add('HUDPaint',ID,atmosphere)
    else hook.Remove('HUDPaint',ID) end
    updateCommands()
end)
