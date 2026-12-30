if BZ.Dimension and BZ.Dimension.CloseTest then BZ.Dimension.CloseTest('reload') end
if BZ.Dimension and BZ.Dimension.Cleanup then BZ.Dimension.Cleanup('reload') end
local D={
    class='weapon_bz_dimension',panel='bz_dimension_panel',
    range=400, thickness=16, sizes={1000,768,512,384}, heights={[1000]=400,[768]=320,[512]=256,[384]=192}, spacing=500,
    -- Both sides use the same timeline. A rendered blackout, not this
    -- clock alone, authorizes the move into the room.
    fallAt=.30,closeTime=.78,openTime=.76,holdTime=.12
}
BZ.Dimension=D
-- Floor centre is the single reference for collision, rendering and spawns.
function D.Panels(c,size)
    local r,t,h=size/2,D.thickness/2,D.heights[size]/2
    return {
        {c-Vector(0,0,t),Vector(r+2*t,r+2*t,t)},
        {c+Vector(0,0,2*h+t),Vector(r+2*t,r+2*t,t)},
        {c+Vector(r+t,0,h),Vector(t,r+2*t,h)},
        {c+Vector(-r-t,0,h),Vector(t,r+2*t,h)},
        {c+Vector(0,r+t,h),Vector(r,t,h)},
        {c+Vector(0,-r-t,h),Vector(r,t,h)}
    }
end
function D.Inside(s,pos,margin)
    local r=s.size/2+margin
    local v=pos-s.center
    return math.abs(v.x)<=r and math.abs(v.y)<=r and v.z>=-margin and v.z<=D.heights[s.size]+margin
end
