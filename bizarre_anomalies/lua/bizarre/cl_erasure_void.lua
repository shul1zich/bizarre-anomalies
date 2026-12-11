-- Visual adaptation of z_stands_0_8_2/lua/zs/cl_kingcrimson.lua (user-supplied archive).
-- Retains its original space texture, screen-fragment and rock-slab geometry;
-- no stand system, timescale, entity history, world mutation or global render hook.
local E=BZ.Erasure
local ID='BZ.Erasure.Void'
local mode=CreateClientConVar('bz_erasure_void','1',true,false,'King Crimson cosmic world (0: normal map with crimson filter)',0,1)
local state,space,rt,rtMat,rtW,rtH
local SHATTER=0.58
local RISE,FALL,CELL=0.22,0.42,68
local floorMats,floorCount={},0
local function floorMat(tex)
    tex=tex or ''
    if floorMats[tex] then return floorMats[tex] end
    local base='concrete/concretefloor001a'
    if tex~='' and floorCount<8 then
        local m=Material(tex)
        if not m:IsError() then base=m:GetString('$basetexture') or m:GetString('$basetexture2') or base end
    end
    if floorCount>=8 then tex='' end
    if floorMats[tex] then return floorMats[tex] end
    floorCount=floorCount+1
    local m=CreateMaterial('bz_kcfloor_v1_'..floorCount,'UnlitGeneric',{['$basetexture']=base,['$vertexcolor']='1',['$nofog']='1'})
    floorMats[tex]=m
    return m
end
local sphere
local function buildSphere()
	if sphere then return sphere end
	sphere = Mesh()
	local R, SEG, RING = 1, 24, 12
	local function v(i, j)
		local lon = i / SEG * math.pi * 2
		local lat = j / RING * math.pi - math.pi / 2
		return Vector(math.cos(lat) * math.cos(lon), math.cos(lat) * math.sin(lon), math.sin(lat)) * R, i / SEG, 1 - j / RING
	end
	mesh.Begin(sphere, MATERIAL_TRIANGLES, SEG * RING * 2)
	for i = 0, SEG - 1 do
		for j = 0, RING - 1 do
			local quad = { { v(i, j) }, { v(i + 1, j) }, { v(i + 1, j + 1) }, { v(i, j + 1) } }
			for _, k in ipairs({ 1, 3, 2, 1, 4, 3 }) do
				local q = quad[k]
				mesh.Position(q[1])
				mesh.TexCoord(0, q[2], q[3])
				mesh.Color(255, 255, 255, 255)
				mesh.AdvanceVertex()
			end
		end
	end
	mesh.End()
	return sphere
end


local rockMat
local function rock()
	if rockMat then return rockMat end
	local m = Material("models/props_wasteland/rockgranite02a")
	local base = m and not m:IsError() and m:GetString("$basetexture") or "concrete/concretefloor001a"
	rockMat = CreateMaterial("bz_kcrock_v1", "UnlitGeneric", { ["$basetexture"] = base, ["$vertexcolor"] = "1", ["$nofog"]="1" })
	return rockMat
end
local function buildChunk(r, wx, wy, topMat, tile)
	local n = 6
	local top, mid = {}, {}
	local depth = r * math.Rand(0.9, 1.5)
	for i = 1, n do
		local a = (i - 1) / n * math.pi * 2 + (tile and math.pi/6 or math.Rand(-0.25, 0.25))
		local rr = r * (tile and 1 or math.Rand(0.72, 1.0))
		top[i] = Vector(math.cos(a) * rr, math.sin(a) * rr, 0)
		mid[i] = Vector(math.cos(a) * rr * math.Rand(0.55, 0.8), math.sin(a) * rr * math.Rand(0.55, 0.8), -depth * math.Rand(0.35, 0.55))
	end
	local tip = Vector(math.Rand(-r, r) * 0.2, math.Rand(-r, r) * 0.2, -depth)
	local T = Mesh(topMat)
	mesh.Begin(T, MATERIAL_TRIANGLES, n)
	for i = 1, n do
		local a, b = top[i], top[i % n + 1]
		for _, v in ipairs({ Vector(0, 0, 0), b, a }) do
			mesh.Position(v) mesh.TexCoord(0, (wx + v.x) / 128, (wy + v.y) / 128) mesh.Color(190, 175, 195, 255) mesh.AdvanceVertex()
		end
	end
	mesh.End()
	local R = Mesh(rock())
	mesh.Begin(R, MATERIAL_TRIANGLES, n * 3)
	for i = 1, n do
		local j = i % n + 1
		local quad = { top[i], top[j], mid[j], mid[i] }
		local shade = 90 + 50 * ((i % 3) / 2)
		for _, v in ipairs({ quad[1], quad[2], quad[3], quad[1], quad[3], quad[4] }) do
			mesh.Position(v) mesh.TexCoord(0, (v.x + v.z) / 64, (v.y - v.z) / 64) mesh.Color(shade, shade * 0.85, shade * 0.85, 255) mesh.AdvanceVertex()
		end
		for _, v in ipairs({ mid[i], mid[j], tip }) do
			mesh.Position(v) mesh.TexCoord(0, (v.x + v.z) / 64, (v.y - v.z) / 64) mesh.Color(shade * 0.6, shade * 0.45, shade * 0.5, 255) mesh.AdvanceVertex()
		end
	end
	mesh.End()
	return { top = T, rock = R, topMat = topMat, rockMat = rock(), spin = AngleRand() * 0.15 }
end
local function freeChunk(c)
	if c and c.mesh then c.mesh.top:Destroy() c.mesh.rock:Destroy() c.mesh = nil end
end
local function drawChunk(c, pos, ang)
	local m = Matrix()
	m:Translate(pos)
	m:Rotate(ang)
	cam.PushModelMatrix(m); state.matrixDepth=(state.matrixDepth or 0)+1
	-- (an IMesh draws with whatever material is set: each its own - the floor's on top, stone below; without this they
	-- took the last one set, the picture of the world or the space)
	render.SetMaterial(c.mesh.topMat)
	c.mesh.top:Draw()
	render.SetMaterial(c.mesh.rockMat)
	c.mesh.rock:Draw()
	cam.PopModelMatrix(); state.matrixDepth=state.matrixDepth-1
end



local function cellAt(cx,cy,z,now,first)
    -- Staggered hexagons leave a narrow seam without overlapping faces.
    local x,y=(cx+(cy%2)*0.5)*CELL,cy*CELL*0.8660254
    local tr=util.TraceLine({start=Vector(x,y,z+38),endpos=Vector(x,y,z-96),mask=MASK_SOLID_BRUSHONLY})
    if not tr.Hit or tr.StartSolid or not tr.HitNormal or tr.HitNormal.z<0.55 then return end
    local c={x=x,y=y,z=tr.HitPos.z+0.7,born=first and now-RISE or now}
    c.mesh=buildChunk(CELL*0.552,x,y,floorMat(tr.HitTexture),true); return c
end
local function refreshFloor(now,p)
    local py=math.floor(p.y/(CELL*0.8660254)+0.5)
    local px=math.floor(p.x/CELL-(py%2)*0.5+0.5)
    if state.gridX==px and state.gridY==py and math.abs(p.z-state.gridZ)<20 then return end
    if now<(state.floorAt or 0) then return end
    state.floorAt=now+0.085
    local layer=state.gridZ and math.abs(p.z-state.gridZ)>=20
    state.gridX,state.gridY,state.gridZ=px,py,p.z
    local want={}; local first=not next(state.cells)
    -- At most 21 nearby floor cells. No whole-map scan or outer 17x17 grid.
    for dx=-2,2 do for dy=-2,2 do
        if dx*dx+dy*dy<=6 then
            local cx,cy=px+dx,py+dy; local k=cx..':'..cy; want[k]=true
            local c=state.cells[k]
            if layer and c then
                -- Recheck height, but do not tear down the whole platform on a jump.
                local tr=util.TraceLine({start=Vector(c.x,c.y,p.z+38),endpos=Vector(c.x,c.y,p.z-96),mask=MASK_SOLID_BRUSHONLY})
                if not tr.Hit or tr.StartSolid or math.abs(tr.HitPos.z+0.7-c.z)>1 then
                    freeChunk(c); c=nil
                end
            end
            if c and c.died then c.died=nil; c.born=now-RISE*0.5 end
            if c==nil or (layer and c==false) then state.cells[k]=cellAt(cx,cy,p.z,now,first) or false end
        end
    end end
    for k,c in pairs(state.cells) do
        if not want[k] then
            if c then c.died=c.died or now else state.cells[k]=nil end
        end
    end
    -- Keep the retiring set bounded even with extreme teleport/movement.
    local retiring={}
    for k,c in pairs(state.cells) do if c and c.died then retiring[#retiring+1]={key=k,t=c.died} end end
    table.sort(retiring,function(a,b) return a.t<b.t end)
    for i=1,math.max(0,#retiring-12) do local k=retiring[i].key; freeChunk(state.cells[k]); state.cells[k]=nil end
end
local function drawFloor(now)
    for k,c in pairs(state.cells) do
        if c and c.mesh then
            local off=0; local ang=Angle(0,0,0)
            local rise=math.Clamp((now-c.born)/RISE,0,1)
            if rise<1 then local v=(1-rise)^3; off=-120*v; ang=c.mesh.spin*v*3 end
            local fall=c.died and (now-c.died)/FALL or 0
            if fall>=1 then freeChunk(c); state.cells[k]=nil
            else
                off=off-190*fall*fall; ang=ang+c.mesh.spin*fall*5
                drawChunk(c,Vector(c.x,c.y,c.z+off),ang)
            end
        end
    end
end
-- Eight meshes, reused in a distant orbit and the collapsing outer rim.
local function makeDebris()
    local list={}
    state.debris=list
    for i=1,8 do
        local a=i*math.pi/4+math.Rand(-0.14,0.14)
        local dir=Vector(math.cos(a),math.sin(a),0)
        local edge=state.origin+dir*math.Rand(240,390)
        local tr=util.TraceLine({start=edge+Vector(0,0,44),endpos=edge-Vector(0,0,96),mask=MASK_SOLID_BRUSHONLY})
        local ground=tr.Hit and not tr.StartSolid and tr.HitNormal.z>0.6
        list[i]={near=ground and tr.HitPos or nil,far=dir*math.Rand(980,1350)+Vector(0,0,math.Rand(140,560)),
            mesh=buildChunk(math.Rand(52,88),edge.x,edge.y,floorMat(tr.HitTexture)),rot=AngleRand(),delay=math.Rand(0.08,0.47)}
    end
    return list
end

-- Sample only nearby collision surfaces. Keep separate facets at corners
-- and never span a doorway with one continuous wall.
local function boundaries(now,p)
    if state.wallAt and now<state.wallAt then return end
    local center=p:GetPos()+Vector(0,0,32)
    state.wallAt=now+0.10
    local samples={}
    state.walls=samples
    for i=1,24 do
        local a=i*math.pi/12
        local dir=Vector(math.cos(a),math.sin(a),0)
        local tr=util.TraceLine({start=center,endpos=center+dir*125,mask=MASK_PLAYERSOLID,filter=p})
        local n=tr.HitNormal
        if tr.Hit and not tr.StartSolid and n and math.abs(n.z)<0.48 and
           not (IsValid(tr.Entity) and tr.Entity:IsPlayer()) then
            local dist=(tr.HitPos-center):Length()
            local base=tr.HitPos+n*0.8-Vector(0,0,31)
            local side=Vector(-n.y,n.x,0)*(dist*0.122)
            local height=32+38*(1-dist/125)
            local l,r=base-side,base+side
            samples[#samples+1]={l,r,r+Vector(0,0,height),l+Vector(0,0,height),alpha=math.floor(142*(1-dist/125))}
        end
    end
end
-- Radial fractures grow before the screen breaks. Sample once and stop at
-- voids or sudden height changes instead of stretching across empty space.
local edgeMat,fissure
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
    if not state.walls or #state.walls==0 then return end
    edgeMat=edgeMat or Material('vgui/gradient-d')
    render.SetMaterial(edgeMat)
    for _,q in ipairs(state.walls) do
        render.DrawQuad(q[4],q[3],q[2],q[1],Color(243,44,86,q.alpha))
    end
end
local function visible(pos,body)
    local p=LocalPlayer(); local tr=util.TraceLine({start=EyePos(),endpos=pos,mask=MASK_SOLID,filter={p,body}})
    return not tr.Hit or tr.Fraction>=0.98
end
function E.KCGhostVisible(v)
    if not state or not state.t0 then return true end
    if IsValid(v.p) and (not v.p:Alive() or E.IsActive(v.p)) then return false end
    local now=CurTime()
    if not v.kcAt or now>=v.kcAt then
        v.kcAt=now+0.15; v.kcVisible=visible(v.pos+Vector(0,0,36),IsValid(v.p) and BZ.Body(v.p) or nil)
    end
    return v.kcVisible
end
local function drawTargets(now)
    for _,v in ipairs(state.session.targets or {}) do
        local p=v.p
        if IsValid(p) and p:Alive() and not E.IsActive(p) then
            local b=BZ.Body(p)
            if IsValid(b) and not b:IsDormant() and b:GetMaterial()~='NULL' then
                if not v.kcLiveAt or now>=v.kcLiveAt then
                    v.kcLiveAt=now+0.085; v.kcLive=visible(b:WorldSpaceCenter(),b)
                end
                if v.kcLive and not (b.GetNoDraw and b:GetNoDraw()) then b:DrawModel() end
            end
        end
    end
end
local function drawVoid(depth,sky,sky3d)
    if depth or sky or sky3d or not state or not state.t0 then return end
    local p=LocalPlayer(); if not IsValid(p) or not p:Alive() then return end
    local now=CurTime()
    refreshFloor(now,p:GetPos())
    boundaries(now,p)
    render.Clear(0,0,0,255,true,true)
    -- Same spatial sky method as the source, only 576 triangles and one texture.
    render.OverrideDepthEnable(true,false)
    local m=Matrix(); m:Translate(EyePos()); m:Scale(Vector(2000,2000,2000)); m:Rotate(Angle(0,now*0.6,0))
    cam.PushModelMatrix(m); state.matrixDepth=(state.matrixDepth or 0)+1; render.SetMaterial(space); buildSphere():Draw(); cam.PopModelMatrix(); state.matrixDepth=state.matrixDepth-1
    render.OverrideDepthEnable(false,false); render.ClearDepth()
    local age=now-state.t0
    for i,c in ipairs(state.debris) do
        local pos=EyePos()+c.far+Vector(0,0,32*math.sin(age*0.8+i))
        drawChunk(c,pos,c.rot+c.mesh.spin*age*0.55)
    end
    render.ClearDepth()
    drawFloor(now)
    for _,c in ipairs(state.debris) do
        local k=math.max(0,age-c.delay)
        if c.near and k<2.8 then
            drawChunk(c,c.near+Vector(0,0,-155*k*k),c.mesh.spin*k*3)
        end
    end
    drawTargets(now)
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
    if ScrW()~=rtW or ScrH()~=rtH then return end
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
    hook.Remove('PostDrawOpaqueRenderables',ID)
    if state then
        for _,c in pairs(state.cells) do if c then freeChunk(c) end end
        for _,c in ipairs(state.debris or {}) do freeChunk(c) end
        state=nil
    end
    if sphere then sphere:Destroy(); sphere=nil end
end
function E.KCStart(session)
    E.KCStop()
    if not mode:GetBool() then return end
    space=space or Material('bizarre_anomalies/kc_space')
    if space:IsError() then return end
    local p=LocalPlayer(); if not IsValid(p) then return end
    state={session=session,start=CurTime(),origin=p:GetPos(),cells={}}
    -- Only the crack pattern is sampled before shatter. Meshes and RT stay lazy.
    hook.Add('PostDrawOpaqueRenderables',ID,function(...)
        local ok,err=pcall(drawVoid,...)
        if not ok then
            while state and (state.matrixDepth or 0)>0 do cam.PopModelMatrix(); state.matrixDepth=state.matrixDepth-1 end
            render.OverrideDepthEnable(false,false)
            print('[BZR ERASURE] cosmic render fallback:',err); E.KCStop()
        end
    end)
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
    state.shards=makeShards(); state.debris=makeDebris(); state.t0=CurTime()
end
function E.KCCapture()
    local ok,err=pcall(capture)
    if not ok then print('[BZR ERASURE] cosmic capture fallback:',err); E.KCStop() end
end
function E.KCDrawHUD()
    if state and state.t0 then drawShards(CurTime()) end
end
