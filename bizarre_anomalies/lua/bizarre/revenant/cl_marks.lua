local R=BZ.Revenant
local id='BZ.Revenant.Sight'
local auras,grips={},{}
local amber=Color(207,96,55)
local function reveal()
    local t=CurTime()
    local p=LocalPlayer()
    local bodies={}
    for index,m in pairs(auras) do
        local q=Entity(index)
        if not IsValid(p) or not p:Alive() or R.silenced or m.untilTime>=0 and m.untilTime<=t then
            auras[index]=nil
        elseif IsValid(q) and q:IsPlayer() and q:UserID()==m.user and q:Alive() then
            local body=BZ.Body(q)
            if IsValid(body) and not body:IsDormant() then bodies[#bodies+1]=body end
        end
    end
    if #bodies>0 then halo.Add(bodies,amber,1.4,1.4,1,true,true) end
    if not next(auras) then hook.Remove('PreDrawHalos',id) end
end
function R.ClearSight()
    hook.Remove('PreDrawHalos',id)
    auras={}
end
net.Receive('bz_rev_marks',function() R.HUDMarks(net.ReadUInt(3),net.ReadUInt(3)) end)
net.Receive('bz_rev_aura',function()
    local index,user,ends=net.ReadUInt(16),net.ReadUInt(32),net.ReadFloat()
    if ends==0 then
        if auras[index] and auras[index].user==user then auras[index]=nil end
        return
    end
    auras[index]={user=user,untilTime=ends}
    hook.Add('PreDrawHalos',id,reveal)
end)

local sigil
local function release()
    hook.Remove('HUDPaint',id)
    grips={}
end
local function struggle()
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then return release() end
    local x,y=ScrW()/2,ScrH()*.18
    local t=CurTime()
    for source,g in pairs(grips) do
        if t>=g.ends then grips[source]=nil
        else
            draw.SimpleTextOutlined(('СБЕЙТЕ ГЛАЗА    %.1f'):format(g.ends-t),'Trebuchet18',x,y,
                Color(244,214,177),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,color_black)
            surface.SetMaterial(sigil)
            surface.SetDrawColor(255,131,102,235)
            for i=1,g.count do surface.DrawTexturedRect(x+(i-(g.count+1)*.5)*29-13,y+8,26,26) end
            y=y+50
        end
    end
    if not next(grips) then release() end
end
net.Receive('bz_rev_grip',function()
    local source,ends,n=net.ReadUInt(32),net.ReadFloat(),net.ReadUInt(2)
    if ends<=0 or n==0 then grips[source]=nil; return end
    sigil=sigil or Material('bizarre_anomalies/mori/icon5.png','smooth mips')
    grips[source]={ends=ends,count=n}
    hook.Add('HUDPaint',id,struggle)
end)
local function clear() R.ClearSight(); release() end
for _,event in ipairs({'OnReloaded','PreCleanupMap','ShutDown'}) do hook.Add(event,id,clear) end
