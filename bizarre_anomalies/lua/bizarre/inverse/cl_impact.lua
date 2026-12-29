-- One refraction copy per frame across all visible impacts. No attached
-- entities, particle emitters, through-wall sprites or per-effect timers.
local id='BZ.Inverse.Hit'
local marks={}
local lens=Material('sprites/heatwave')
local plane
local mathSin,mathCos=math.sin,math.cos
local pigment=Color(255,255,255,255)
local function paint(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local t,eye=CurTime(),EyePos()
    local ang=EyeAngles()
    local right,up=ang:Right(),ang:Up()
    local copied=false
    for _,v in ipairs(marks) do
        local f=(t-v.start)/v.life
        local delta=eye-v.pos
        local d=delta:LengthSqr()
        if f>=0 and f<1 and d<1600^2 and d>10^2 and delta:Dot(ang:Forward())<0 then
            local center=v.pos+delta:GetNormalized()*1.25
            local block,burst=v.dist==0,v.dist==7
            local power=block and 1 or .5+v.dist*.12
            local r=(1-(1-f)^3)*(burst and 48 or 11)*power
            local fade=(1-f)^1.45
            if block or burst then
                if not copied then render.UpdateRefractTexture(); copied=true end
                render.SetMaterial(lens)
                render.DrawSprite(center,r*1.75,r*1.75,Color(255,255,255,165*fade))
            end
            plane=plane or CreateMaterial('bz_inverse_glass','UnlitGeneric',{
                ['$basetexture']='vgui/white',['$vertexcolor']='1',['$vertexalpha']='1',
                ['$nocull']='1',['$translucent']='1'})
            render.SetMaterial(plane)
            local count=burst and 15 or block and 7 or 5
            for j=1,count do
                local a=j*2.39996+v.start+f*(j%2==0 and .51 or -.73)
                local radial=right*mathCos(a)+up*mathSin(a)
                local tangent=up*mathCos(a)-right*mathSin(a)
                local tail=center+radial*(r*(.58+j%4*.13))
                local len=(burst and 11 or 3.35)*(.75+j%3*.19)*power*fade
                local axis=(radial+tangent*(block and .9 or .25))*len
                local side=tangent*len*.31
                pigment.r=block and 45 or 255
                pigment.g=block and 252 or 37
                pigment.b=block and 211 or 111
                pigment.a=math.min(255,245*fade*power)
                render.DrawQuad(tail-axis*.42,tail+side,tail+axis,tail-side,pigment)
            end
        end
    end
end
local function clear()
    marks={}
    hook.Remove('Think',id)
    hook.Remove('PostDrawTranslucentRenderables',id)
end
local function expire()
    local t=CurTime()
    for i=#marks,1,-1 do
        local v=marks[i]
        if t>=v.start+v.life then table.remove(marks,i) end
    end
    if not marks[1] then clear() end
end
net.Receive('bz_inverse_impact',function()
    local pos,dist=net.ReadVector(),net.ReadUInt(3)
    if pos:DistToSqr(EyePos())>1600^2 then return end
    if not marks[1] then
        hook.Add('PostDrawTranslucentRenderables',id,paint)
        hook.Add('Think',id,expire)
    elseif #marks>=10 then table.remove(marks,1) end
    marks[#marks+1]={pos=pos,dist=dist,start=CurTime(),life=dist==7 and .56 or dist==0 and .245 or .17}
end)
hook.Add('PostCleanupMap',id,clear)
hook.Add('OnReloaded',id,clear)
