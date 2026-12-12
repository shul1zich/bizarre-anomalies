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
    ['$pp_colour_addr']=0.043,['$pp_colour_addg']=0.008,['$pp_colour_addb']=0.027,
    ['$pp_colour_brightness']=-0.018,['$pp_colour_contrast']=0.86,
    ['$pp_colour_colour']=0.53,['$pp_colour_mulr']=0.18,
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
-- Project irregular tears onto local BSP planes. Reject unsupported sections at
-- stairs, doors and ledges. Points never follow the camera, only the UVs do.
local SKY='BZ.Erasure.Fractures'
local function envelope(s,now)
    return math.Clamp(math.min((now-s.t0)/0.42,(s.ends-now)/0.48),0,1)
end
local function sky()
    local s=state
    if not s or not s.t0 then return end
    s.sky.a=math.floor(255*envelope(s,CurTime()))
    render.SetMaterial(space)
    render.DrawSphere(EyePos(),-8192,32,16,s.sky)
end
local function trace(a,b)
    local tr=util.TraceLine({start=a,endpos=b,mask=MASK_SOLID_BRUSHONLY})
    if tr.Hit and not tr.StartSolid and not tr.HitSky and tr.HitWorld~=false then return tr end
end
local function patch(origin,i,now)
    local a=i*2.39996323
    local dir=Vector(math.cos(a),math.sin(a),0)
    local wall=i%3==0
    local pos=origin+Vector(0,0,52)
    local tr
    if wall then
        tr=trace(pos,pos+dir*650+Vector(0,0,math.Rand(-15,144)))
    else
        local pivot=pos+dir*(i==1 and 28 or math.Rand(85,335))
        tr=trace(pivot,pivot-Vector(0,0,175))
    end
    if not tr then return end
    local n=tr.HitNormal
    if wall and math.abs(n.z)>0.25 or not wall and n.z<0.72 then return end
    local axis=n:Cross(wall and Vector(0,0,1) or dir)
    axis:Normalize()
    local side=axis:Cross(n)
    local angle=wall and math.Rand(-1.3,1.3) or math.Rand(-0.8,0.8)
    axis=axis*math.cos(angle)+side*math.sin(angle)
    side=axis:Cross(n)
    local length=math.Rand(32,64)
    local width=wall and 13 or math.Rand(16,35)
    local probe=n*3
    local function supported(p)
        local hit=trace(p+probe,p-probe)
        return hit and hit.HitPos:DistToSqr(p)<1 and hit.HitNormal:Dot(n)>0.98
    end
    local points={}
    for j=-3,3 do
        local mid=tr.HitPos+axis*(j*length)+side*math.Rand(-22,22)
        local span=width*(1-math.abs(j)/3)*math.Rand(0.55,1.45)
        if supported(mid) and (span==0 or (supported(mid+side*span) and supported(mid-side*span))) then
            points[j+4]={mid=mid+n*0.55,wing=side*span,rim=n*math.Rand(1,4),u=0.5+j*0.105,v=math.Rand(0.39,0.61)}
        end
    end
    local links={}
    for j=1,6 do
        local b,c=points[j],points[j+1]
        if b and c and supported((b.mid+c.mid)*0.5) then links[#links+1]={b,c} end
    end
    if #links>0 then return {at=now,origin=tr.HitPos,points=points,links=links,phase=a} end
end

-- Seed at most one patch per step. Stop tracing when the local set is ready.
-- Refresh only after significant travel, retaining the previous set as it heals.
local function seed(s,now)
    if now<s.nextSeed then return end
    local p=LocalPlayer()
    if not IsValid(p) then return end
    local pos=p:GetPos()
    if s.anchor:DistToSqr(pos)>185^2 and s.index>9 then
        s.anchor=pos; s.index=1
        for _,q in pairs(s.faults) do q.retire=now end
        s.old,s.faults=s.faults,{}
        s.motes=scatter(pos)
    end
    if s.index>18 then s.nextSeed=now+0.12; return end
    local i=s.index
    s.index=i+1; s.nextSeed=now+0.014
    s.faults[i]=patch(s.anchor,i,now)
end
local function vertex(p,u,v,a)
    mesh.Position(p); mesh.TexCoord(0,u,v); mesh.Color(255,185,217,a); mesh.AdvanceVertex()
end
local function bevel(p,lit,a)
    mesh.Position(p)
    if lit then mesh.Color(237,60,101,a) else mesh.Color(26,3,18,a) end
    mesh.AdvanceVertex()
end
local function drawFaults(s,now)
    seed(s,now)
    local strength=envelope(s,now)
    local eye=EyePos()
    local count=0
    for _,set in ipairs(s.sets) do
        local list=s[set]
        for i,q in pairs(list) do
            local life=q.retire and 1-(now-q.retire)/0.38 or (now-q.at)/0.35
            if life<=0 and q.retire then list[i]=nil
            else
                local f=math.Clamp(life,0,1)*strength
                local open=f*f*(3-2*f)*(0.86+0.14*math.sin(now*3+q.phase))
                q.alpha=math.floor(253*f)
                q.du=math.Clamp((eye.x-q.origin.x)*0.00028,-0.16,0.16)
                q.dv=math.Clamp((eye.y-q.origin.y)*0.00028,-0.2,0.2)
                for _,v in pairs(q.points) do
                    local wing=v.wing*open
                    v.l,v.r=v.mid-wing,v.mid+wing
                    v.top=v.l+v.rim*open
                end
                count=count+#q.links
            end
        end
    end
    if count==0 or strength<=0 then return end
    -- Two depth-tested batches across both generations. A lifted dark lip
    -- with a fine lit edge gives thickness to the exposed side of each tear.
    render.SetMaterial(space)
    mesh.Begin(MATERIAL_TRIANGLES,count*2)
    for _,set in ipairs(s.sets) do
        for _,q in pairs(s[set]) do
            for _,link in ipairs(q.links) do
                local b,c=link[1],link[2]
                local u,v,x,y=b.u+q.du,b.v+q.dv,c.u+q.du,c.v+q.dv
                vertex(b.l,u,v-0.09,q.alpha); vertex(b.r,u,v+0.09,q.alpha); vertex(c.l,x,y-0.09,q.alpha)
                vertex(c.l,x,y-0.09,q.alpha); vertex(b.r,u,v+0.09,q.alpha); vertex(c.r,x,y+0.09,q.alpha)
            end
        end
    end
    mesh.End()
    render.SetMaterial(s.bevel)
    mesh.Begin(MATERIAL_TRIANGLES,count*2)
    for _,set in ipairs(s.sets) do
        for _,q in pairs(s[set]) do
            for _,link in ipairs(q.links) do
                local b,c=link[1],link[2]
                bevel(b.l,false,q.alpha); bevel(c.l,false,q.alpha); bevel(b.top,true,q.alpha)
                bevel(c.l,false,q.alpha); bevel(c.top,true,q.alpha); bevel(b.top,true,q.alpha)
            end
        end
    end
    mesh.End()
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
        if ok then ok,err=pcall(drawFaults,state,CurTime()) end
        if not ok then state.failed3D=true; print('[BZR ERASURE] suspended world details:',err) end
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
    hook.Remove('PostDraw2DSkyBox',SKY)
    state=nil
end
function E.KCStart(session)
    E.KCStop()
    if not mode:GetBool() then return end
    local p=LocalPlayer(); if not IsValid(p) then return end
    space=space or CreateMaterial('bz_shattered_faults_v2','UnlitGeneric',{
        ['$basetexture']='bizarre_anomalies/kc_space',['$translucent']='1',
        ['$vertexcolor']='1',['$vertexalpha']='1',['$ignorez']='0',['$nocull']='1',['$nofog']='1'})
    if space:IsError() then return end
    state={start=CurTime(),origin=p:GetPos(),ends=session.ends or CurTime()+BZ.ErasureConfig.Duration,
        faults={},old={},sets={'old','faults'},index=1,nextSeed=0,sky=Color(255,155,192),
        bevel=CreateMaterial('bz_shattered_rim_v1','UnlitGeneric',{
            ['$basetexture']='vgui/white',['$translucent']='1',['$nocull']='1',
            ['$vertexalpha']='1',['$vertexcolor']='1',['$ignorez']='0'})}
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
    state.anchor=state.origin; hook.Add('PostDraw2DSkyBox',SKY,sky)
    state.shards=makeShards(); state.motes=scatter(state.origin); state.t0=CurTime()
end
function E.KCCapture()
    local ok,err=pcall(capture)
    if not ok then print('[BZR ERASURE] cosmic capture fallback:',err); E.KCStop() end
end
function E.KCDrawHUD()
    if not state or not state.t0 then return end
    if not state.failed2D and not state.shards then
        local ok,err=pcall(edgeLight,ScrW(),ScrH())
        if not ok then
            if render.OverrideBlend then render.OverrideBlend(false) end
            state.failed2D=true; print('[BZR ERASURE] suspended overlay:',err)
        end
    end
    drawShards(CurTime())
end
