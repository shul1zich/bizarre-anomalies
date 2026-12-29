-- Independent of the fight camera. Only visitors and debugging admins
-- receive these coordinates, including when outside the room's PVS.
local D=BZ.Dimension
local id='BZ.Pocket.Room'
local neutral=Color(174,184,196)
local outline=Color(117,220,255)
local function reset() hook.Remove('PostDrawTranslucentRenderables',id) end
reset()
net.Receive('bz_pd_room',function()
    reset()
    if not net.ReadBool() then return end
    local c,size,debugging=net.ReadVector(),net.ReadUInt(12),net.ReadBool()
    if not D.heights[size] then return end
    local boxes=D.Panels(c,size)
    local room={center=c,size=size}
    local tint=Color(115,183,224,45)
    hook.Add('PostDrawTranslucentRenderables',id,function(depth,sky)
        if depth or sky then return end
        local inside=D.Inside(room,EyePos(),0)
        if not inside and not debugging then return end
        render.SetColorMaterial()
        for _,box in ipairs(boxes) do
            local h=box[2]
            render.DrawBox(box[1],angle_zero,-h,h,inside and neutral or tint)
            if debugging then render.DrawWireframeBox(box[1],angle_zero,-h,h,outline,true) end
        end
    end)
end)
hook.Add('PreCleanupMap',id,reset)
hook.Add('ShutDown',id,reset)
