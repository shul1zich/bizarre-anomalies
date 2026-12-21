-- TIME ERASURE. All projection and post-processing is local to the owner.
-- Keep Source's world, depth, collision and HUD. No second view or BSP scan.
local E=BZ.Erasure
local mode=CreateClientConVar('bz_erasure_void','1',true,false,BZ.L('settings.bz_erasure_void'),0,1)
local state,space,rt,rtMat,rtW,rtH,scene
local SHATTER=0.58
local SKY='BZ.Erasure.VoidSky'

-- Water / monitors can draw before the main view on the same FrameNumber.
-- Do not spend any of the one-shot frame guards on a secondary view.
local function secondaryView()
    return render.GetRenderTarget and render.GetRenderTarget()~=nil
end

-- Use the native sky pass, behind scenery. No fullscreen galaxy over the map.
local function sky()
    local s=state
    if not s or not s.t0 or s.skyFrame==FrameNumber() or secondaryView() then return end
    s.skyFrame=FrameNumber()
    s.sky.a=math.floor(255*math.Clamp(math.min(CurTime()-s.t0,s.ends-CurTime())/0.32,0,1))
    render.SetMaterial(space)
    render.DrawSphere(EyePos(),-8192,32,16,s.sky)
end

-- Extract thin contours directly from the visible scene, including dynamic
-- props. Four neighbours read the SAME frozen luminance image. Max minus
-- centre is a one-sided edge, so flat surfaces cannot accumulate red light.
local mono={
    ['$pp_colour_addr']=0,['$pp_colour_addg']=0,['$pp_colour_addb']=0,
    ['$pp_colour_brightness']=0,['$pp_colour_contrast']=1,
    ['$pp_colour_colour']=0,['$pp_colour_mulr']=0,
    ['$pp_colour_mulg']=0,['$pp_colour_mulb']=0
}
local function blend(src,dst,op)
    render.OverrideBlend(true,src,dst,op,BLEND_ZERO,BLEND_ONE,BLENDFUNC_ADD)
end
local function contours()
    local w,h=ScrW(),ScrH()
    local d=math.Clamp(math.floor(h/900+0.5),1,3)
    DrawColorModify(mono)
    render.UpdateScreenEffectTexture()
    render.SetMaterial(scene)
    blend(BLEND_ONE,BLEND_ONE,BLENDFUNC_MAX)
    render.DrawScreenQuadEx(-d,0,w,h)
    render.DrawScreenQuadEx(d,0,w,h)
    render.DrawScreenQuadEx(0,-d,w,h)
    render.DrawScreenQuadEx(0,d,w,h)
    blend(BLEND_ONE,BLEND_ONE,BLENDFUNC_REVERSE_SUBTRACT)
    render.DrawScreenQuad()

    -- Suppress blue/green, then amplify only the red edge. Retain a little
    -- diffuse light for dark corridors, steps, stars and orientation.
    draw.NoTexture()
    blend(BLEND_DST_COLOR,BLEND_SRC_COLOR,BLENDFUNC_ADD)
    surface.SetDrawColor(255,40,49,255)
    surface.DrawRect(0,0,w,h)
    surface.DrawRect(0,0,w,h)
    blend(BLEND_ONE,BLEND_ONE,BLENDFUNC_ADD)
    surface.SetMaterial(scene)
    surface.SetDrawColor(48,11,17,255)
    surface.DrawTexturedRect(0,0,w,h)
    render.OverrideBlend(false)
end
function E.KCGrade()
    local s=state
    if not s or not s.t0 or s.failedGrade or s.graded==FrameNumber() or secondaryView() then return end
    s.graded=FrameNumber()
    local ok,err=pcall(contours)
    if not ok then
        render.OverrideBlend(false)
        -- Restore the saved scene if the driver rejected a blend mode.
        render.SetMaterial(scene)
        render.DrawScreenQuad()
        s.failedGrade=true
        print('[BZR ERASURE] contours disabled:',err)
    end
end

-- Radius to the last joined shard, then the width of the broken edge (Source units).
local radius=CreateClientConVar('bz_erasure_floor_radius','112',true,false,BZ.L('settings.bz_erasure_floor_radius'),72,172)
local transition=CreateClientConVar('bz_erasure_floor_transition','88',true,false,BZ.L('settings.bz_erasure_floor_transition'),40,116)
local STEP,RING=48,8
local function smooth(k)
    k=math.Clamp(k,0,1)
    return k*k*(3-2*k)
end

-- Traces propose planes only. The visible depth, not the triangle or the
-- collision mesh, decides whether a pixel actually belongs to a plane.
local function sample(x,y,z)
    local tr=util.TraceLine({start=Vector(x,y,z+64),endpos=Vector(x,y,z-88),mask=MASK_SOLID_BRUSHONLY})
    if not tr.Hit or tr.StartSolid or tr.AllSolid or tr.HitSky or tr.HitWorld==false
        or tr.HitNormal.z<0.68 then return end
    return {p=tr.HitPos,n=tr.HitNormal}
end
local function corner(x,y)
    return Vector(x*STEP+math.sin(x*31+y*17)*7,y*STEP+math.cos(x*23-y*37)*7,0)
end
local function onPlane(v,plane)
    local p,n=plane.p,plane.n
    return Vector(v.x,v.y,p.z+((p.x-v.x)*n.x+(p.y-v.y)*n.y)/n.z)
end
local function face(a,b,c,phase)
    local flat=a.z==b.z and b.z==c.z and math.floor(a.z*16+0.5)
    return {a,b,c,centre=(a+b+c)*(1/3),phase=phase,flat=flat}
end
local function addPlane(cell,plane)
    if not plane then return end
    for _,old in ipairs(cell.planes) do
        if old.n:Dot(plane.n)>0.99999 and math.abs((plane.p-old.p):Dot(old.n))<0.1 then return end
    end
    cell.planes[#cell.planes+1]=plane
    local a,b,c,d=onPlane(cell.a,plane),onPlane(cell.b,plane),onPlane(cell.c,plane),onPlane(cell.d,plane)
    local t=cell.phase
    if t<0 then a,b,c,d=b,c,d,a end
    local list=cell.faces
    list[#list+1]=face(a,b,c,t)
    list[#list+1]=face(a,c,d,-t)
end
local function buildCell(grid,x,y)
    local row,prev=grid.rows[x],grid.rows[x-1]
    local a,b,c,d=prev[y-1],row[y-1],row[y],prev[y]
    local cell={a=a.xy,b=b.xy,c=c.xy,d=d.xy,faces={},planes={},phase=math.sin(x*63+y*41)*14}
    local low,high
    for _,node in ipairs({a,b,c,d}) do
        local plane=node.plane
        if plane then
            addPlane(cell,plane)
            if not low or plane.p.z<low.z then low=plane.p end
            if not high or plane.p.z>high.z then high=plane.p end
        end
    end
    -- Probe intermediate treads along the steepest diagonal. Never fit a
    -- single sloping polygon across a flight of stairs or the edge of a pit.
    if #cell.planes>1 and high.z-low.z>5 then
        cell.low,cell.high,cell.probe=low,high,1
    end
    return cell
end
local function lattice(s,pos)
    local ix,iy=math.floor(pos.x/STEP+0.5),math.floor(pos.y/STEP+0.5)
    local grid=s.grid
    local level=not grid or math.abs(pos.z-grid.z)>32
    if level or grid.x~=ix or grid.y~=iy then
        local rows,cells={},{}
        for x=ix-RING,ix+RING do
            local row,col={},{}
            rows[x],cells[x]=row,col
            for y=iy-RING,iy+RING do
                if not level and grid.rows[x] then row[y]=grid.rows[x][y] end
                local old=grid and grid.cells[x] and grid.cells[x][y]
                if old and x>ix-RING and y>iy-RING then
                    -- Keep the previous valid depths while resampling a new
                    -- height band. A change in Z must not flash the whole grid.
                    if level then old.stale=true end
                    col[y]=old
                end
            end
        end
        grid={x=ix,y=iy,z=level and pos.z or grid.z,rows=rows,cells=cells,pending=true}
        s.grid=grid
    end
    if not grid.pending then return grid.faces end
    local budget=48
    grid.pending=false
    grid.faces={}
    for ring=0,RING do
        for x=ix-ring,ix+ring do
            for y=iy-ring,iy+ring do
                if math.max(math.abs(x-ix),math.abs(y-iy))==ring then
                    local row=grid.rows[x]
                    if not row[y] and budget>0 then
                        local v=corner(x,y)
                        row[y]={xy=v,plane=sample(v.x,v.y,grid.z)}
                        budget=budget-1
                    end
                    if not row[y] then grid.pending=true end
                end
            end
        end
        -- Process each cell once, centre first, including partially cached rings.
        for x=ix-ring+1,ix+ring do
            for y=iy-ring+1,iy+ring do
                if math.max(math.abs(x-ix-0.5),math.abs(y-iy-0.5))==ring-0.5 then
                    local col,row,prev=grid.cells[x],grid.rows[x],grid.rows[x-1]
                    local cell=col[y]
                    if (not cell or cell.stale) and row[y] and row[y-1] and prev[y] and prev[y-1] then
                        cell=buildCell(grid,x,y)
                        col[y]=cell
                    end
                    if cell then
                        while cell.probe and not cell.stale and budget>0 do
                            local v=LerpVector(cell.probe/8,cell.low,cell.high)
                            addPlane(cell,sample(v.x,v.y,grid.z))
                            budget=budget-1
                            cell.probe=cell.probe<7 and cell.probe+1 or nil
                        end
                        if cell.probe or cell.stale then grid.pending=true end
                        for _,f in ipairs(cell.faces) do grid.faces[#grid.faces+1]=f end
                    else grid.pending=true end
                end
            end
        end
    end
    -- On a broad level floor the exterior can share one depth test instead
    -- of submitting hundreds of identical coplanar shells every frame.
    local counts={}
    local best=0
    grid.deck=nil
    for _,f in ipairs(grid.faces) do
        if f.flat then
            local n=(counts[f.flat] or 0)+1
            counts[f.flat]=n
            if n>best then best=n; grid.deck=f.flat end
        end
    end
    grid.spread=smooth((best-96)/180)
    if best<96 then grid.deck=nil end
    return grid.faces
end

-- Use two scratch bits only within this world pass. Z-fail parity of a CLOSED
-- thin prism selects scene depths inside the shell. An occluder crosses both
-- caps, a hole crosses neither. No fake plane can fill a gap in the BSP.
local VOID,REAL,BITS=64,128,192
local dz=Vector(0,0,0.18)
local function clearBits()
    render.SetStencilWriteMask(BITS)
    render.SetStencilTestMask(BITS)
    render.SetStencilReferenceValue(0)
    render.SetStencilCompareFunction(STENCIL_NEVER)
    render.SetStencilFailOperation(STENCIL_ZERO)
    render.SetStencilZFailOperation(STENCIL_KEEP)
    render.SetStencilPassOperation(STENCIL_KEEP)
    render.SetMaterial(scene)
    render.DrawScreenQuad()
    render.SetStencilFailOperation(STENCIL_KEEP)
end
local function vertex(p)
    mesh.Position(p)
    mesh.AdvanceVertex()
end
local function triangle(a,b,c)
    vertex(a); vertex(b); vertex(c)
end
local function shell(a,b,c)
    local u,v,w=a+dz,b+dz,c+dz
    local i,j,k=a-dz,b-dz,c-dz
    triangle(u,v,w); triangle(k,j,i)
    triangle(u,i,j); triangle(j,v,u)
    triangle(v,j,k); triangle(k,w,v)
    triangle(w,k,i); triangle(i,u,w)
end
local function volumes(faces,flag,count)
    count=count or #faces
    render.SetStencilWriteMask(flag)
    -- Stay below the dynamic mesh vertex limit, even on dense stairs.
    for first=1,count,512 do
        local last=math.min(first+511,count)
        mesh.Begin(MATERIAL_TRIANGLES,8*(last-first+1))
        for i=first,last do
            local f=faces[i]
            if flag==REAL and f.join<1 then
                shell(LerpVector(f.join,f.centre,f[1]),LerpVector(f.join,f.centre,f[2]),LerpVector(f.join,f.centre,f[3]))
            else shell(f[1],f[2],f[3]) end
        end
        mesh.End()
    end
end
local function selectBits(mask,value)
    render.SetStencilTestMask(mask)
    render.SetStencilReferenceValue(value)
    render.SetStencilCompareFunction(STENCIL_EQUAL)
    render.SetStencilZFailOperation(STENCIL_KEEP)
    render.SetStencilPassOperation(STENCIL_KEEP)
end
-- The VTF clamps its edges. Mirror in map coordinates instead of sliding it
-- with EyePos, or stretching the last texel across the rest of the map.
local function uv(x) return 1-math.abs((x+0.5)%2-1) end
-- Tile only the colour pass, aligned to the mirror seams of kc_space.
-- The two large stencil triangles still require a real visible depth at Z.
local function deck(s,pos,outer,strength)
    local grid=s.grid
    if not grid.deck then return end
    local z=grid.deck/16
    local alpha=255*strength*smooth((86-math.abs(z-pos.z))/32)
    if alpha<1 then return end
    local span=384
    local x,y=math.floor(pos.x/span)*span,math.floor(pos.y/span)*span
    local sheet=s.sheet
    if not sheet or sheet.x~=x or sheet.y~=y or sheet.z~=z then
        local l,t=x-3*span,y-3*span
        local a,b,c,d=Vector(l,t,z),Vector(l+7*span,t,z),Vector(l+7*span,t+7*span,z),Vector(l,t+7*span,z)
        sheet={x=x,y=y,z=z,mask={face(a,b,c,0),face(a,c,d,0)},tiles={}}
        s.sheet=sheet
        for u=l,l+6*span,span do
            for v=t,t+6*span,span do
                local tl,tr,br,bl=Vector(u,v,z),Vector(u+span,v,z),Vector(u+span,v+span,z),Vector(u,v+span,z)
                local tiles=sheet.tiles
                tiles[#tiles+1]=face(tl,tr,br,0)
                tiles[#tiles+1]=face(tl,br,bl,0)
            end
        end
    end
    local reach=365+700*grid.spread
    for _,f in ipairs(sheet.tiles) do
        f.fade=f.fade or {}
        local visible=false
        for j=1,3 do
            local dx,dy=f[j].x-pos.x,f[j].y-pos.y
            f.fade[j]=math.floor(alpha*smooth((reach-math.sqrt(dx*dx+dy*dy))/256))
            if f.fade[j]>0 then visible=true end
        end
        if visible then outer[#outer+1]=f end
    end
    return sheet.mask
end
local function exterior(faces)
    selectBits(BITS,VOID)
    render.SetStencilWriteMask(VOID)
    render.SetStencilPassOperation(STENCIL_ZERO)
    for first=1,#faces,2048 do
        local last=math.min(first+2047,#faces)
        mesh.Begin(MATERIAL_TRIANGLES,last-first+1)
        for i=first,last do
            local f=faces[i]
            for j=1,3 do
                local v=f[j]
                mesh.Position(v+dz)
                mesh.TexCoord(0,uv(v.x/1536),uv(v.y/768))
                mesh.Color(255,148,174,f.fade and f.fade[j] or f.alpha)
                mesh.AdvanceVertex()
            end
        end
        mesh.End()
    end
end

local live,liveMat,liveW,liveH
local function saveScene()
    local w,h=ScrW(),ScrH()
    if not live or w~=liveW or h~=liveH then
        local name='bz_kc_live_'..w..'x'..h
        local tex=GetRenderTargetEx(name,w,h,RT_SIZE_NO_CHANGE,MATERIAL_RT_DEPTH_NONE,bit.bor(4,8),0,
            IMAGE_FORMAT_BGRX8888 or IMAGE_FORMAT_BGRA8888)
        if not tex then error('live scene unavailable') end
        local mat=CreateMaterial(name..'_mat','UnlitGeneric',{
            ['$basetexture']=tex:GetName(),['$ignorez']='1',['$nofog']='1'})
        if mat:IsError() then error('live material unavailable') end
        live,liveMat,liveW,liveH=tex,mat,w,h
    end
    render.CopyRenderTargetToTexture(live)
end
local function drawFloor(s,now)
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then return end
    local pos=p:GetPos()
    local inner,outer={},{}
    local r,width=radius:GetFloat(),transition:GetFloat()
    local enter=smooth((now-s.t0)/0.42)
    local strength=enter*smooth((s.ends-now)/0.85)
    for _,f in ipairs(lattice(s,pos)) do
        local dx,dy=f.centre.x-pos.x,f.centre.y-pos.y
        local d=math.sqrt(dx*dx+dy*dy)
        local level=smooth((86-math.abs(f.centre.z-pos.z))/32)
        f.join=smooth((r+width+f.phase-d)/width)*level*enter
        if f.join>0.001 then inner[#inner+1]=f end
        f.alpha=math.floor(255*strength*level*smooth((365+f.phase-d)/64))
        if f.flat~=s.grid.deck and f.join<1 and f.alpha>0 then outer[#outer+1]=f end
    end
    local otherCount=#outer
    local large=deck(s,pos,outer,strength)
    if #inner+#outer==0 then return end

    -- Complete the depth-dependent work before Z-City outlines / viewmodels
    -- can clear depth or stencil. Never keep a stencil reservation across hooks.
    saveScene()
    s.saved=true
    render.SetStencilEnable(true)
    s.stencil=true
    clearBits()
    render.SetStencilCompareFunction(STENCIL_ALWAYS)
    render.SetStencilZFailOperation(STENCIL_INVERT)
    render.SetMaterial(space) -- translucent, two-sided, ordinary depth test
    blend(BLEND_ZERO,BLEND_ONE,BLENDFUNC_ADD)
    volumes(outer,VOID,otherCount)
    if large then volumes(large,VOID) end
    volumes(inner,REAL)
    render.OverrideBlend(false)
    exterior(outer)
    render.SetStencilEnable(false)
    cam.Start2D()
    s.in2D=true
    contours()
    render.SetStencilEnable(true)
    selectBits(REAL,REAL)
    render.SetMaterial(liveMat)
    render.DrawScreenQuad()
    s.graded=FrameNumber()
end
local function finishFloor(s,ok)
    if s.stencil then
        render.OverrideBlend(false)
        render.SetStencilEnable(true)
        clearBits()
        render.SetStencilEnable(false)
        render.SetStencilWriteMask(255)
        render.SetStencilTestMask(255)
        render.SetStencilCompareFunction(STENCIL_ALWAYS)
        s.stencil=nil
    end
    if not ok and s.saved then
        render.SetMaterial(liveMat)
        render.DrawScreenQuad()
    end
    if s.in2D then cam.End2D(); s.in2D=nil end
    s.saved=nil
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
    if not state or state.worldFrame==FrameNumber() or secondaryView() then return end
    state.worldFrame=FrameNumber()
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
    if not state.failed3D and state.graded~=FrameNumber() then
        local ok,err=pcall(drawFloor,state,CurTime())
        finishFloor(state,ok)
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
    space=space or CreateMaterial('bz_crimson_void_v3','UnlitGeneric',{
        ['$basetexture']='bizarre_anomalies/kc_space',['$translucent']='1',
        ['$vertexcolor']='1',['$vertexalpha']='1',['$ignorez']='0',['$nocull']='1',['$nofog']='1'})
    if space:IsError() then return end
    scene=scene or CreateMaterial('bz_crimson_scene_v3','UnlitGeneric',{
        ['$basetexture']=render.GetScreenEffectTexture():GetName(),['$ignorez']='1',
        ['$vertexcolor']='1',['$nofog']='1'})
    if scene:IsError() then return end
    state={start=CurTime(),origin=p:GetPos(),ends=session.ends or CurTime()+BZ.ErasureConfig.Duration,
        sky=Color(255,160,184)}
end
local function capture()
    if not state or state.t0 or secondaryView() or CurTime()-state.start<0.36 then return end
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
    hook.Add('PostDraw2DSkyBox',SKY,sky)
    state.shards=makeShards(); state.t0=CurTime(); state.graded=FrameNumber()
end
function E.KCCapture()
    local ok,err=pcall(capture)
    if not ok then print('[BZR ERASURE] cosmic capture fallback:',err); E.KCStop() end
end
function E.KCDrawHUD()
    if not state or not state.t0 or state.hudFrame==FrameNumber() or secondaryView() then return end
    state.hudFrame=FrameNumber()
    -- Fallback when postprocessing is disabled. Never grade the HUD or shards.
    E.KCGrade()
    drawShards(CurTime())
end
