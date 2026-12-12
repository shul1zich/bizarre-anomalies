-- TIME ERASURE. All projection and post-processing is local to the owner.
-- Keep Source's world, depth, collision and HUD. No second view or BSP scan.
local E=BZ.Erasure
local mode=CreateClientConVar('bz_erasure_void','1',true,false,'Crimson void (0: normal map with crimson filter)',0,1)
local state,space,rt,rtMat,rtW,rtH,scene
local SHATTER=0.58
local SKY='BZ.Erasure.VoidSky'

-- Use the native sky pass, behind scenery. No fullscreen galaxy over the map.
local function sky()
    local s=state
    if not s or not s.t0 or s.skyFrame==FrameNumber() then return end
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
    if not s or not s.t0 or s.failedGrade or s.graded==FrameNumber() then return end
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

-- One planar tessellation, rooted in world coordinates. Neighbours share
-- corner samples and each cell owns exactly two non-overlapping triangles.
-- No independently spawned strips, retiring layers or reconstructed platforms.
local STEP,RING=50,5
local function smooth(k)
    k=math.Clamp(k,0,1)
    return k*k*(3-2*k)
end
local function sample(ix,iy,z)
    -- Bounded jitter keeps the cells convex, even across a cache refresh.
    local x=ix*STEP+math.sin(ix*31+iy*17)*8
    local y=iy*STEP+math.cos(ix*23-iy*37)*8
    local tr=util.TraceLine({start=Vector(x,y,z+22),endpos=Vector(x,y,z-52),mask=MASK_SOLID_BRUSHONLY})
    if not tr.Hit or tr.StartSolid or tr.HitSky or tr.HitWorld==false or tr.HitNormal.z<0.76 then return false end
    return {pos=tr.HitPos+Vector(0,0,0.65),normal=tr.HitNormal}
end
local function addFace(grid,a,b,c,phase)
    if not a or not b or not c then return end
    -- Never span separate stair treads or the lip of a drop.
    if a.normal:Dot(b.normal)<0.99 or a.normal:Dot(c.normal)<0.99
        or math.abs((b.pos-a.pos):Dot(a.normal))>1.5
        or math.abs((c.pos-a.pos):Dot(a.normal))>1.5 then return end
    local centre=(a.pos+b.pos+c.pos)*(1/3)
    grid.faces[#grid.faces+1]={a.pos,b.pos,c.pos,centre=centre,phase=phase}
end
local function lattice(s,pos)
    local ix,iy=math.floor(pos.x/STEP+0.5),math.floor(pos.y/STEP+0.5)
    local grid=s.grid
    local newLevel=not grid or math.abs(pos.z-grid.z)>36
    if newLevel or grid.x~=ix or grid.y~=iy then
        local rows={}
        -- Only keep points in the new window, including cached misses.
        for x=ix-RING,ix+RING do
            local row={}
            local old=not newLevel and grid.rows[x]
            if old then
                for y=iy-RING,iy+RING do row[y]=old[y] end
            end
            rows[x]=row
        end
        grid={x=ix,y=iy,z=newLevel and pos.z or grid.z,rows=rows,pending=true}
        s.grid=grid
    end
    if not grid.pending then return grid end

    -- Seed centre first under the shatter. Bound work even after a teleport.
    local remaining=25
    grid.pending=false
    for ring=0,RING do
        for x=ix-ring,ix+ring do
            local row=grid.rows[x]
            for y=iy-ring,iy+ring do
                if row[y]==nil and (math.abs(x-ix)==ring or math.abs(y-iy)==ring) then
                    if remaining==0 then grid.pending=true; break end
                    row[y]=sample(x,y,grid.z)
                    remaining=remaining-1
                end
            end
            if grid.pending then break end
        end
        if grid.pending then break end
    end
    grid.faces={}
    for x=ix-RING+1,ix+RING do
        local prev,row=grid.rows[x-1],grid.rows[x]
        for y=iy-RING+1,iy+RING do
            local a,b,c,d=prev[y-1],row[y-1],row[y],prev[y]
            local phase=math.sin(x*63+y*41)*25
            if phase>0 then
                addFace(grid,a,b,c,phase); addFace(grid,a,c,d,-phase)
            else
                addFace(grid,a,b,d,phase); addFace(grid,b,c,d,-phase)
            end
        end
    end
    return grid
end
local function drawFloor(s,now)
    local p=LocalPlayer()
    if not IsValid(p) then return end
    local pos=p:GetPos()
    local grid=lattice(s,pos)
    -- Open from the feet, leave a continuous central void. The outer
    -- fragments contract inward to expose the real map as the player moves.
    local radius=220*smooth((now-s.t0)/0.42)*smooth((s.ends-now)/0.85)
    if radius<=0 then return end
    local n=0
    for _,face in ipairs(grid.faces) do
        local dx,dy=face.centre.x-pos.x,face.centre.y-pos.y
        face.open=smooth((radius+face.phase-math.sqrt(dx*dx+dy*dy))/54)
        if face.open>0.001 then n=n+1 end
    end
    if n==0 then return end
    local eye=EyePos()
    render.SetMaterial(space)
    mesh.Begin(MATERIAL_TRIANGLES,n)
    for _,face in ipairs(grid.faces) do
        local k=face.open
        if k>0.001 then
            local alpha=math.floor(255*math.min(1,k*2))
            for j=1,3 do
                local v=k==1 and face[j] or LerpVector(k,face.centre,face[j])
                -- A single projection across all faces, with slow parallax.
                mesh.Position(v)
                mesh.TexCoord(0,0.5+(v.x-eye.x)*0.00135,0.5+(v.y-eye.y)*0.00135)
                mesh.Color(255,148,174,alpha)
                mesh.AdvanceVertex()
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
    if not state or state.worldFrame==FrameNumber() then return end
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
    if not state.failed3D then
        local ok,err=pcall(drawFloor,state,CurTime())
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
    if not state or state.t0 or CurTime()-state.start<0.36 then return end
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
    if not state or not state.t0 or state.hudFrame==FrameNumber() then return end
    state.hudFrame=FrameNumber()
    -- Fallback when postprocessing is disabled. Never grade the HUD or shards.
    E.KCGrade()
    drawShards(CurTime())
end
