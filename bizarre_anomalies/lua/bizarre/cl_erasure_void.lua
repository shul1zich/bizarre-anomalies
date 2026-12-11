-- SHATTERED REALITY. Leave the BSP, players, props, doors and their depth
-- buffer to Source. All additional geometry is decorative and depth tested.
local E=BZ.Erasure
local mode=CreateClientConVar('bz_erasure_void','1',true,false,'Shattered Reality (0: normal map with crimson filter)',0,1)
local state,space,rt,rtMat,rtW,rtH
local SHATTER=0.58
local glow,white,outline
local function scatter(origin)
    local list={}
    for i=1,36 do
        local az=i*2.39996323
        local radius=math.Rand(64,330)
        local pos=origin+Vector(math.cos(az)*radius,math.sin(az)*radius,math.Rand(12,134))
        list[i]={pos=pos,phase=az,size=math.Rand(1.2,3.8),tint=Color(243,76,108,0)}
    end
    return list
end
local function drawDust(s)
    local t=CurTime()-s.t0
    local fade=math.Clamp(t*2,0,1)
    glow=glow or Material('sprites/light_glow02_add')
    white=white or Material('color')
    render.SetMaterial(white)
    for i,m in ipairs(s.motes) do
        local a=m.phase+t*0.8
        local pos=m.pos+Vector(math.sin(a)*8,math.cos(a)*7,math.sin(m.phase+t)*9)
        local c=m.tint
        c.a=math.floor(fade*(100+58*math.sin(2*a)))
        if i<=12 then
            local u=Vector(math.cos(a),math.sin(a),0)*m.size
            local v=Vector(-math.sin(a)*math.sin(a),math.cos(a)*math.sin(a),math.cos(a))*m.size
            local l,r,top,tip=pos-u,pos+u,pos+v*1.65,pos-v*0.42
            render.DrawQuad(l,top,r,tip,c)
            render.DrawQuad(tip,r,top,l,c)
        else
            if i==13 then render.SetMaterial(glow) end
            render.DrawSprite(pos,m.size,m.size,c)
        end
    end
end
local tone={
    ['$pp_colour_addr']=0.066,['$pp_colour_addg']=0.008,['$pp_colour_addb']=0.027,
    ['$pp_colour_brightness']=-0.018,['$pp_colour_contrast']=0.92,
    ['$pp_colour_colour']=0.42,['$pp_colour_mulr']=0.18,
    ['$pp_colour_mulg']=0,['$pp_colour_mulb']=0.05
}
function E.KCGrade()
    if state and state.t0 then DrawColorModify(tone) end
end
-- A faint shifted difference of the real scene marks changes of luminance.
-- No entity search, outline model pass, custom depth buffer or scene re-render.
local function edgeLight(w,h)
    if not render.OverrideBlend or not render.GetScreenEffectTexture or not BLENDFUNC_REVERSE_SUBTRACT then return end
    if not outline then
        local tex=render.GetScreenEffectTexture(0)
        if not tex then return end
        outline=CreateMaterial('bz_shattered_edges_v1','UnlitGeneric',{
            ['$basetexture']=tex:GetName(),['$ignorez']='1',['$vertexcolor']='1',['$vertexalpha']='1'})
    end
    render.UpdateScreenEffectTexture()
    local d=math.max(1,math.floor(h/900+0.5))
    surface.SetMaterial(outline)
    surface.SetDrawColor(79,9,23,255)
    render.OverrideBlend(true,BLEND_ONE,BLEND_ONE,BLENDFUNC_REVERSE_SUBTRACT)
    surface.DrawTexturedRect(0,0,w,h)
    render.OverrideBlend(true,BLEND_ONE,BLEND_ONE,BLENDFUNC_ADD)
    surface.DrawTexturedRect(d,d,w,h)
    render.OverrideBlend(false)
end
local function atmosphere()
    local w,h=ScrW(),ScrH()
    local fade=math.Clamp((CurTime()-state.t0)/SHATTER,0,1)
    -- Low opacity lets the world show even in enclosed rooms. The map always
    -- supplies the majority of the final pixel. UVs follow the viewing angle.
    local a=EyeAngles()
    -- The supplied VTF clamps both axes. Keep the whole crop in bounds
    -- and use periodic panning to avoid a seam at yaw +/-180.
    local u=0.5-0.28*math.sin(math.rad(a.y))
    local v=0.5+0.21*math.sin(math.rad(a.p))
    local span=math.min(0.27,0.42*h/w)
    surface.SetMaterial(space)
    surface.SetDrawColor(255,131,166,math.floor(62*fade))
    surface.DrawTexturedRectUV(0,0,w,h,u-0.21,v-span,u+0.21,v+span)
    if not state.shards then edgeLight(w,h) end
end

-- Entry cracks and frame fracture adapted from z_stands_0_8_2/lua/zs/cl_kingcrimson.lua.
local fissure
local function cracks()
    local lines={}
    for i=1,10 do
        local a=i*math.pi/5
        local v=state.origin
        local line={v+Vector(0,0,1.4)}
        for j=1,6 do
            local angle=a+math.Rand(-0.42,0.42)
            local p=v+Vector(math.cos(angle),math.sin(angle),0)*math.Rand(23,39)
            local tr=util.TraceLine({start=p+Vector(0,0,16),endpos=p-Vector(0,0,18),mask=MASK_SOLID_BRUSHONLY})
            if tr.StartSolid or not tr.Hit or tr.HitNormal.z<0.65 then break end
            v=tr.HitPos
            line[#line+1]=v+Vector(0,0,1.4)
        end
        lines[i]=line
    end
    return lines
end
function E.KCDetails()
    if not state then return end
    if not state.t0 then
        state.cracks=state.cracks or cracks()
        fissure=fissure or Material('sprites/laserbeam')
        render.SetMaterial(fissure)
        local progress=math.Clamp((CurTime()-state.start)/0.36,0,1)*6
        for _,line in ipairs(state.cracks) do
            for j=1,math.min(#line-1,math.ceil(progress)) do
                local b=LerpVector(math.min(1,progress-j+1),line[j],line[j+1])
                local width=7-j*0.8
                render.DrawBeam(line[j],b,width*1.7,0,1,Color(235,12,53,170))
                render.DrawBeam(line[j],b,width*0.36,0,1,Color(255,191,161,235))
            end
        end
        return
    end
    if not state.failed3D then
        local ok,err=pcall(drawDust,state)
        if not ok then state.failed3D=true; print('[BZR ERASURE] suspended dust:',err) end
    end
end
function E.KCGhostVisible(v)
    if not state or not state.t0 then return true end
    -- The unmodified world depth buffer clips the actual silhouette per pixel.
    return not IsValid(v.p) or (v.p:Alive() and not E.IsActive(v.p))
end
local function makeShards()
	local w, h = ScrW(), ScrH()
	local nx, ny = 7, 5
	local pts = {}
	for i = 0, nx do
		pts[i] = {}
		for j = 0, ny do
			local jx = (i > 0 and i < nx) and math.Rand(-0.35, 0.35) or 0
			local jy = (j > 0 and j < ny) and math.Rand(-0.35, 0.35) or 0
			pts[i][j] = { x = (i + jx) / nx * w, y = (j + jy) / ny * h }
		end
	end
	local shards = {}
	for i = 0, nx - 1 do
		for j = 0, ny - 1 do
			local a, b, c, d = pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j + 1]
			for _, tri in ipairs(math.random(2) == 1 and { { a, b, c }, { a, c, d } } or { { a, b, d }, { b, c, d } }) do
				local cx = (tri[1].x + tri[2].x + tri[3].x) / 3
				local cy = (tri[1].y + tri[2].y + tri[3].y) / 3
				local out = Vector(cx - w / 2, cy - h / 2, 0)
				out:Normalize()
				shards[#shards + 1] = { tri = tri, cx = cx, cy = cy, vx = out.x * math.Rand(200, 700), vy = out.y * math.Rand(200, 700) - math.Rand(0, 200),
					spin = math.Rand(-4, 4), delay = 0.18 * math.min(1, Vector(cx - w / 2, cy - h / 2, 0):Length() / (w*0.52)) }
			end
		end
	end
	return shards
end

local function drawShards(now)
    if ScrW()~=rtW or ScrH()~=rtH then state.shards=nil; return end
	local t = now - state.t0
	if not state.shards then return end
    if t >= SHATTER + 0.18 then state.shards=nil; return end
	surface.SetMaterial(rtMat)
	local w, h = ScrW(), ScrH()
	for _, s in ipairs(state.shards) do
		local k = math.max(0, t - s.delay)
		local scale = 1 - math.min(0.8, k * 1.2)
		local ang = s.spin * k * k
		local ox, oy = s.vx * k * w/1350, (s.vy * k + 1250 * k * k)*h/940 -- (pieces of the world falling away)
		local cs, sn = math.cos(ang), math.sin(ang)
		local poly = s.poly or {{},{},{}}; s.poly=poly
		for j, p in ipairs(s.tri) do
			local dx, dy = (p.x - s.cx) * scale, (p.y - s.cy) * scale
			local v=poly[j]; v.x,v.y=s.cx+ox+dx*cs-dy*sn,s.cy+oy+dx*sn+dy*cs; v.u,v.v=p.x/w,p.y/h
		end
		local a = 255 * math.Clamp((SHATTER-k)/0.42, 0, 1)
		-- red light runs over the cracking picture first (the reference: the world turns crimson as it breaks)
		local red = math.Clamp(t / 0.25, 0, 1)
		surface.SetDrawColor(255, 255 - 120 * red, 255 - 100 * red, a)
		surface.DrawPoly(poly)
	end
	-- the cracks themselves: white lines along the edges in the first moment
	if t < 0.3 then
		surface.SetDrawColor(255, 230, 240, 255 * (1 - t / 0.3))
		for _, s in ipairs(state.shards) do
			local p = s.tri
			surface.DrawLine(p[1].x, p[1].y, p[2].x, p[2].y)
		end
	end
end



function E.KCIsVoid() return state~=nil and state.t0~=nil end
function E.KCStop()
    state=nil
end
function E.KCStart(session)
    E.KCStop()
    if not mode:GetBool() then return end
    local p=LocalPlayer(); if not IsValid(p) then return end
    space=space or CreateMaterial('bz_shattered_sky_v1','UnlitGeneric',{
        ['$basetexture']='bizarre_anomalies/kc_space',['$translucent']='1',
        ['$vertexcolor']='1',['$vertexalpha']='1',['$ignorez']='1'})
    if space:IsError() then return end
    state={start=CurTime(),origin=p:GetPos()}
end
local function capture()
    if not state or state.t0 or CurTime()-state.start<0.36 then return end
    state.origin=LocalPlayer():GetPos()
    state.cracks=nil
    local w,h=ScrW(),ScrH()
    if not rt or not rtMat or rtMat:IsError() or w~=rtW or h~=rtH then
        local name='bz_kc_shatter_'..w..'x'..h
        local exact
        if GetRenderTargetEx then
            local ok,tex=pcall(GetRenderTargetEx,name,w,h,RT_SIZE_NO_CHANGE,MATERIAL_RT_DEPTH_NONE,bit.bor(4,8),0,IMAGE_FORMAT_BGRX8888 or IMAGE_FORMAT_BGRA8888)
            if ok then exact=tex end
        end
        rt=exact or GetRenderTarget(name..'_fallback',w,h)
        rtMat=CreateMaterial(name..'_mat','UnlitGeneric',{['$basetexture']=rt:GetName(),['$vertexcolor']='1',['$nofog']='1',['$vertexalpha']='1',['$translucent']='1',['$ignorez']='1'})
    end
    if not rt or not rtMat or rtMat:IsError() then error("shatter texture unavailable") end
    rtW,rtH=w,h
    render.CopyRenderTargetToTexture(rt)
    state.shards=makeShards(); state.motes=scatter(state.origin); state.t0=CurTime()
end
function E.KCCapture()
    local ok,err=pcall(capture)
    if not ok then print('[BZR ERASURE] cosmic capture fallback:',err); E.KCStop() end
end
function E.KCDrawHUD()
    if not state or not state.t0 then return end
    if not state.failed2D then
        local ok,err=pcall(atmosphere)
        if not ok then
            if render.OverrideBlend then render.OverrideBlend(false) end
            state.failed2D=true; print('[BZR ERASURE] suspended overlay:',err)
        end
    end
    drawShards(CurTime())
end
