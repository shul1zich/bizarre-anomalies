local S=BZ.Schultz
local name='BZ.Schultz.Blood'
local lit={}
local material
function S.ClearSight()
    lit={}
    hook.Remove('PostDrawTranslucentRenderables',name)
end
local function drawSight(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local p,t=LocalPlayer(),CurTime()
    if not IsValid(p) or not p:Alive() then S.ClearSight(); return end
    for id,v in pairs(lit) do
        local left=v.ends-t
        local q=Entity(id)
        if left<=0 or IsValid(q) and (not q:IsPlayer() or q:UserID()~=v.uid or not q:IsDormant() and not q:Alive()) then
            lit[id]=nil
        elseif IsValid(q) and GetViewEntity()==p then
            local body=BZ.Body(q)
            if IsValid(body) and not body:IsDormant() then
                local fade=math.Clamp(left/S.C.bloodTime,0,1)
                local r,g,b=render.GetColorModulation()
                local alpha=render.GetBlend()
                material=material or Material('models/debug/debugwhite')
                cam.IgnoreZ(true)
                render.OverrideDepthEnable(true,false)
                render.SuppressEngineLighting(true)
                render.MaterialOverride(material)
                render.SetColorModulation(.88,.37,.14)
                render.SetBlend(.36*fade*(2-fade))
                local ok=pcall(body.DrawModel,body)
                render.SetBlend(alpha)
                render.SetColorModulation(r,g,b)
                render.MaterialOverride(nil)
                render.SuppressEngineLighting(false)
                render.OverrideDepthEnable(false,false)
                cam.IgnoreZ(false)
                if not ok then lit[id]=nil end
            end
        end
    end
    if not next(lit) then S.ClearSight() end
end
function S.Reveal(id,uid,ends)
    if ends<=CurTime() then return end
    lit[id]={uid=uid,ends=ends}
    hook.Add('PostDrawTranslucentRenderables',name,drawSight)
end
