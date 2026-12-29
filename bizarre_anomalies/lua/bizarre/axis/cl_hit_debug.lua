-- Private diagnostic geometry expires on packet loss or deactivation.
local id='BZ.Axis.HitDebug'
local frames,shots={},{}
local raw,oriented=Color(255,148,55),Color(72,235,255)
local path,impact,confirmed=Color(255,240,172),Color(255,83,115),Color(121,255,124)
local names={'axis.head','axis.chest','axis.abdomen','axis.larm','axis.rarm','axis.lleg','axis.rleg'}
local function draw3d(depth,sky)
    if depth or sky then return end
    local t=RealTime()
    for uid,q in pairs(frames) do
        if t>=q.ends then frames[uid]=nil else
            for _,b in ipairs(q) do
                if b.raw then render.DrawWireframeBox(b.raw,b.angle,b.lo,b.hi,raw,false) end
                render.DrawWireframeBox(b.pos,b.ang,b.lo,b.hi,oriented,false)
            end
        end
    end
    for i=#shots,1,-1 do
        local q=shots[i]
        if q.ends<t then table.remove(shots,i) else
            if q.kind~=2 then
                render.DrawLine(q.a,q.b,path,false)
                if q.raw:DistToSqr(q.b)>1 then render.DrawWireframeSphere(q.raw,1.3,5,5,raw,false) end
            end
            if q.kind>0 then render.DrawWireframeSphere(q.b,q.kind==2 and 2 or 1.15,7,5,q.kind==2 and confirmed or impact,false) end
        end
    end
    if not next(frames) and not next(shots) then
        hook.Remove('PostDrawTranslucentRenderables',id);hook.Remove('HUDPaint',id)
    end
end
local function labels()
    for i=#shots,1,-1 do
        local q=shots[i]
        if q.kind>0 then
            local scr=q.b:ToScreen()
            if scr.visible then
                draw.SimpleTextOutlined(names[q.group] and BZ.L(names[q.group]) or ('#'..q.group),'DermaDefaultBold',scr.x,scr.y-12,
                    q.kind==2 and confirmed or impact,TEXT_ALIGN_CENTER,TEXT_ALIGN_BOTTOM,1,color_black)
            end
            break
        end
    end
end
local function bind()
    if next(frames) or next(shots) then return end
    hook.Add('PostDrawTranslucentRenderables',id,draw3d)
    hook.Add('HUDPaint',id,labels)
end
net.Receive('bz_axis_boxes',function()
    bind()
    local uid=net.ReadUInt(32)
    local q={ends=RealTime()+.28}
    for i=1,net.ReadUInt(6) do
        local b={lo=net.ReadVector(),hi=net.ReadVector(),pos=net.ReadVector(),ang=net.ReadAngle()}
        if net.ReadBool() then b.raw=net.ReadVector();b.angle=net.ReadAngle() end
        q[i]=b
    end
    frames[uid]=q
end)
net.Receive('bz_axis_shot',function()
    bind()
    if #shots>=64 then table.remove(shots,1) end
    shots[#shots+1]={kind=net.ReadUInt(2),a=net.ReadVector(),b=net.ReadVector(),raw=net.ReadVector(),
        group=net.ReadUInt(8),ends=RealTime()+1.15}
end)
